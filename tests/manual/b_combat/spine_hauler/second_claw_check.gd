extends "first_encounter_check.gd"

const SECOND := preload("spine_hauler_second_playtest.tscn")
const COMBAT := preload("second_combat.gd")
const CLAW := preload("heavy_claw_attack.gd")
const OPEN_STANCE := Vector2(550, 145)

var claw: CLAW
var ground_cues := 0
var wall_cues := 0
var health_changes := 0


func run() -> void:
	create_timer(70.0, true, false, true).timeout.connect(func(): quit(1))
	room = SECOND.instantiate()
	room.preview_legacy_combat = true
	root.add_child(room)
	current_scene = room
	assert(await until(func(): return room.ready_for_input))
	hero = room.hero
	fight = room.combat
	claw = room.combat.opening_claw
	assert(claw.get_script() == preload("heavy_claw_aim.gd"))
	claw.debug_tooth_points = true
	room.panel.hide()
	room.camera.position_smoothing_enabled = false
	claw.ground_contact.connect(func(_point, _collider): ground_cues += 1)
	claw.wall_contact.connect(func(_point, _collider): wall_cues += 1)
	hero.health_changed.connect(func(_health, _maximum): health_changes += 1)
	assert(await check_directions())
	assert(await check_ground_hit(false))
	assert(await check_ground_hit(true))
	assert(await check_valve(Vector2(-55, 115), false, "behind"))
	assert(await check_valve(Vector2(45, 145), true, "corner"))
	assert(await check_valve(Vector2(45, 125), true, "front"))
	assert(await check_skipped_frames_and_retry())
	assert(await check_rail_recovery())
	assert(await check_sweep_spacing())
	print("SECOND_CLAW_PASS")
	quit()


func prepare(player_at: Vector2) -> void:
	room._restart_at(room.Stage.SUCTION)
	room.stage = room.Stage.CLIMB
	room.entry_frame = 169
	room.entry_time = (room.entry_frame - 1) / room.ENTRY.FPS
	room.entry.show_frame(room.entry_frame)
	room.runner.encounter_velocity = Vector2.ZERO
	hero.global_position = player_at
	hero.sprint_window_focused = true
	room.camera.reset_smoothing()
	ground_cues = 0
	wall_cues = 0
	health_changes = 0


func check_rail_recovery() -> bool:
	prepare(room.second.to_global(Vector2(-26.85, -14.73)))
	assert(await until(func(): return fight.state != FIGHT.Step.OPENING_CLAW and claw.frame > 1, 240))
	assert(claw.clip == "W" and fight.state == FIGHT.Step.DECK_RECOVERY)
	var parts: Array = room.boss.parts
	var tail_at: Vector2 = parts[-1].global_position
	var head_at: Vector2 = parts[0].global_position
	assert(head_at.is_equal_approx(claw.recovered_route().get_point_position(2)))
	var visual = room.boss.visual
	assert(visual.connection(0, false).distance_to(visual.connection(1, true)) <= 0.1)
	assert(not room.boss._has_floor(tail_at, parts[-1].radius))
	var spacing: float = room.boss.section_spacing
	var travel := 0
	while fight.state == FIGHT.Step.DECK_RECOVERY and travel < 120:
		for i in parts.size():
			var at: Vector2 = room.boss.route.sample_baked(room.boss.progress - spacing * i)
			assert(parts[i].global_position.distance_to(at) < 0.5)
			if i > 0:
				assert(parts[i].global_position.distance_to(parts[i - 1].global_position) >= spacing * 0.9)
		travel += 1
		await physics_frame
	assert(fight.state == FIGHT.Step.REST and travel > 1)
	assert(parts[-1].global_position.distance_to(tail_at) > 100.0)
	assert(parts.all(func(part): return fight.body_fits(part.global_position, part.radius)))

	var settled_head: Vector2 = parts[0].global_position
	hero.global_position = room.second.to_global(Vector2(-620, -65))
	var charged := false
	for i in 240:
		if fight.state in [FIGHT.Step.PURSUE, FIGHT.Step.PURSUE_BACK, FIGHT.Step.DASH_PURSUIT]:
			for j in range(1, parts.size()):
				assert(parts[j].global_position.distance_to(parts[j - 1].global_position) >= spacing * 0.9)
		if fight.state == FIGHT.Step.DASH_PURSUIT:
			charged = true
			break
		await physics_frame
	assert(charged and parts[0].global_position.distance_to(settled_head) > 80.0 and not hero.is_dead)
	print("CLAW_RAIL_RECOVERY_PASS tail followed the same path, and pursuit and charge kept the section spacing")
	key(KEY_R)
	assert(hero.controls_enabled and fight.state == FIGHT.Step.OPENING_CLAW and fight.recovery_target < 0.0)
	return true


func check_sweep_spacing() -> bool:
	prepare(room.second.to_global(Vector2(-26.85, -14.73)))
	assert(await until(func(): return claw.frame > 1 and fight.state == FIGHT.Step.REST, 260))
	# Use the clear part of the deck where the normal AI can select a full swing.
	var route := Curve2D.new()
	route.add_point(room.second.to_global(Vector2(780, -48)))
	route.add_point(room.second.to_global(Vector2(395, -48)))
	room.boss.route = route
	room.boss.progress = route.get_baked_length()
	room.boss.section_spacing = room.boss.progress / 6.0
	room.boss._place_sections(true)
	var parts: Array = room.boss.parts
	var rest := PackedVector2Array()
	for part in parts:
		rest.append(part.global_position)
	hero.global_position = room.second.to_global(Vector2(708, 75))
	hero.invulnerability_remaining = 6.0
	fight._choose_attack(FIGHT.Step.PURSUE)
	assert(fight.state == FIGHT.Step.TAIL_WARN)
	var tail_travel := 0.0
	var spacing_error := 0.0
	for i in 210:
		if fight.state == FIGHT.Step.REST:
			break
		tail_travel = maxf(tail_travel, rest[-1].distance_to(parts[-1].global_position))
		for j in range(1, parts.size()):
			var gap: float = parts[j].global_position.distance_to(parts[j - 1].global_position)
			spacing_error = maxf(spacing_error, absf(gap - rest[j].distance_to(rest[j - 1])))
		await physics_frame
	assert(fight.state == FIGHT.Step.REST and tail_travel > 100.0 and spacing_error <= 0.05)
	print("SECOND_TAIL_SPACING_PASS max change %.3f px, tail moved %.1f px" % [spacing_error, tail_travel])
	return true


func check_directions() -> bool:
	var axes: Array = CLAW.DIRECTIONS.data.directions_clockwise
	var origin: Vector2 = room.entry.reference_canvas_transform() * claw.anchor
	for index in axes.size():
		var direction := Vector2.from_angle(index * PI / 4.0)
		var stance := Vector2.INF
		for distance: float in [120.0, 90.0, 55.0, 150.0, 210.0, 39.0]:
			var candidate := origin + direction * distance
			if fight.body_fits(candidate, fight.player_radius):
				stance = candidate
				break
		assert(stance.is_finite())
		var stamps := {}
		var record := func(number: int): stamps[number] = Engine.get_physics_frames()
		claw.frame_shown.connect(record)
		prepare(stance)
		assert(await until(func(): return claw.frame == 1, 12))
		assert(room.stage == room.Stage.COMBAT and room.entry_frame == 170 and room._tail_landed())
		assert(not room.entry.visible and not claw.body.visible and room.boss.modulate.a == 1.0)
		assert(claw.first_target.is_equal_approx(hero.get_node("CollisionShape2D").global_position))
		assert(claw.clip == axes[index] and shared_frame_matches())
		assert(claw.recovery_canvas().is_equal_approx(room.entry.reference_canvas_transform()))
		assert(await until(func(): return claw.frame == 2, 6))
		claw.frame_shown.disconnect(record)
		assert(stamps[1] == room.handoff_frame and stamps[2] - stamps[1] == 3)
		assert(claw.body.is_visible_in_tree() and room.boss.modulate.a == 0.0)
		# Even a clip interrupted by the physical perimeter uses the atlas coordinates.
		var points := claw.tooth_world_points(37)
		var teeth: Array = CLAW.DIRECTIONS.data.tracks[claw.clip][36].teeth
		for i in 3:
			var sprite_offset := Vector2(teeth[i][0], teeth[i][1]) - claw.cell_origin
			var expected: Vector2 = claw._pose_position(37) + claw.body.global_transform.basis_xform(claw.cell_origin + sprite_offset)
			assert(points[i].is_equal_approx(expected))
		assert(await until(func(): return claw.frame == 37 or claw.blocked, 118))
		assert(claw.clip == axes[index])
		print("CLAW_DIRECTION ", claw.clip, " frame=", claw.frame,
			" collider=", claw.blocked_by, " teeth=", points)
		hero.invulnerability_remaining = 6.0
		assert(await until(func(): return fight.state == FIGHT.Step.REST, 170))
		assert(room.boss.parts.all(func(part): return fight.body_fits(part.global_position, part.radius - 0.5)),
			"Every section must be on the deck at the end of the %s opener" % claw.clip)
	return true


func check_ground_hit(dodge: bool) -> bool:
	prepare(room.second.to_global(OPEN_STANCE))
	assert(await until(func(): return claw.frame == 33, 115))
	assert(claw.clip == "E" and claw.locked and hero.health == hero.max_health and hero.controls_enabled)
	var forecast := claw.landing
	var feet: Vector2 = hero.global_position
	if dodge:
		Input.action_press(&"move_up")
		Input.action_press(&"b_sprint")
	assert(await until(func(): return claw.frame == 36, 14))
	assert(hero.health == hero.max_health)
	assert(await until(func(): return claw.frame == 37, 6))
	release_movement()
	Input.action_release(&"b_sprint")
	assert(ground_cues == 1 and claw.contacts == 1 and wall_cues == 0)
	assert(hero.health == hero.max_health - (0 if dodge else fight.claw_damage))
	assert(health_changes == (0 if dodge else 1))
	assert(forecast.is_equal_approx(claw.landing))
	if dodge:
		assert(hero.global_position.distance_to(feet) > 28 and claw.hits.is_empty())
	else:
		assert(claw.hits.size() == 1 and claw.last_hit_tooth in [0, 1, 2])
		assert(claw.hit_sparks.global_position.is_equal_approx(claw.last_hit_point))
	await capture("oct_dodge" if dodge else "oct_hit")
	assert(await until(func(): return claw.frame == 45, 27))
	for scratch in claw.scratches:
		assert(scratch.size() == 7)
	var recorded: Array = claw.scratches.duplicate(true)
	var ground_transform := claw.scars.global_transform
	await capture("oct_rake")
	assert(await until(func(): return fight.state != COMBAT.Step.OPENING_CLAW, 48))
	assert(claw.frame == 56 and claw.hurtbox.collision_layer == 0)
	await frames(14)
	assert(claw.scars.global_transform.is_equal_approx(ground_transform) and claw.scratches == recorded)
	assert(ground_cues == 1 and health_changes == (0 if dodge else 1))
	print("CLAW_GROUND_PASS dodge=", dodge, " HP=", hero.health, " contact=", room.second.to_local(claw.landing),
		" tooth=", claw.last_hit_tooth, " grooves=", claw.scratches.size())
	return true


func check_valve(stance: Vector2, hit_player: bool, label: String) -> bool:
	prepare(room.second.to_global(stance))
	assert(await until(func(): return claw.blocked, 126))
	assert(claw.blocked_by == room.covers[-1].get_parent())
	assert(claw.clip == "SW" and claw.frame == claw.stopped_frame and claw.frame <= 37)
	assert(wall_cues == 1 and claw.wall_impacts == 1 and ground_cues == 0 and claw.contacts == 0)
	assert(not claw.sparks.visible and not claw.scars.visible)
	assert(hero.health == hero.max_health - (fight.claw_damage if hit_player else 0))
	assert(health_changes == (1 if hit_player else 0))
	if hit_player:
		assert(claw.last_hit_point.is_finite())
	for pose in range(34, claw.stopped_frame):
		assert(claw._first_wall(claw.tooth_world_points(pose - 1), claw.tooth_world_points(pose)).is_empty())
	var blocked_local: Vector2 = room.second.to_local(claw.block_point)
	assert(absf(blocked_local.x - 32.22) < 2.0)
	await frames(2)
	await capture("oct_valve_" + label)
	assert(await until(func(): return int(claw.get("rebound_frame")) > 1, 14))
	assert(await until(func(): return fight.state != COMBAT.Step.OPENING_CLAW, 90))
	assert(int(claw.get("rebound_frame")) == 23 and wall_cues == 1 and ground_cues == 0)
	for scratch in claw.scratches:
		assert(scratch.is_empty())
	print("CLAW_VALVE_PASS ", label, " stopped=", claw.stopped_frame, " HP=", hero.health, " contact=", blocked_local)
	return true


func check_skipped_frames_and_retry() -> bool:
	prepare(room.second.to_global(OPEN_STANCE))
	assert(await until(func(): return claw.frame == 33, 115))
	var shown := PackedInt32Array()
	var collect := func(number: int): shown.append(number)
	claw.frame_shown.connect(collect)
	claw.advance(0.62)
	claw.frame_shown.disconnect(collect)
	assert(shown.size() == 12)
	for i in shown.size():
		assert(shown[i] == i + 34)
	assert(claw.frame == 45 and ground_cues == 1 and claw.hits.size() == 1 and health_changes == 1)
	key(KEY_R)
	assert(claw.frame == 1 and not claw.body.visible and claw.contacts == 0 and claw.hits.is_empty())
	assert(hero.health == hero.max_health and hero.controls_enabled and not claw.locked)
	for scratch in claw.scratches:
		assert(scratch.is_empty())
	assert(not claw.sparks.visible and not claw.copper.visible and not claw.hit_sparks.visible)
	print("CLAW_SKIP_RETRY_PASS frames=", shown)
	return true


func shared_frame_matches() -> bool:
	var entry_image: Image = room.entry.texture.get_image().get_region(Rect2i(room.entry.region_rect))
	var boss_image := claw.body.texture.get_image().get_region(Rect2i(claw.body.region_rect))
	var entry_canvas := Image.create_empty(640, 360, false, Image.FORMAT_RGBA8)
	var boss_canvas := entry_canvas.duplicate() as Image
	var crop: Array = room.entry.METADATA.data.crop_xyxy
	entry_canvas.blit_rect(entry_image, Rect2i(Vector2i.ZERO, entry_image.get_size()), Vector2i(crop[0], crop[1]))
	boss_canvas.blit_rect(boss_image, Rect2i(Vector2i.ZERO, boss_image.get_size()), Vector2i(claw.anchor + claw.cell_origin))
	var a := entry_canvas.get_data()
	var b := boss_canvas.get_data()
	for i in range(0, a.size(), 4):
		if a[i + 3] == 0 and b[i + 3] == 0:
			continue
		if a[i] != b[i] or a[i + 1] != b[i + 1] or a[i + 2] != b[i + 2] or a[i + 3] != b[i + 3]:
			return false
	return true
