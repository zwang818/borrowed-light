extends "first_encounter_check.gd"

const SECOND := preload("spine_hauler_second_playtest.tscn")
const OPENING_ART := preload("claw_stride_art.gd")
const COVER := Vector2(12, 28)
const EXPOSED := Vector2(76, 28)
const WRECK_PARTS: Array[StringName] = [&"pedestal_foot", &"sensor_head", &"pedestal_shaft",
	&"tray", &"copper_shard", &"steel_shard", &"casing_shard"]
const WRECK_SENTRY_COUNT := 5
const WRECK_LAST_ENTRY := 4.80

var death_count := 0
var wreck_contacts: Dictionary = {}
var wreck_releases: Array[float] = []
var wreck_checkpoint: Array[Dictionary] = []
var wreck_checkpoint_ground := PackedVector2Array()
var wreck_checkpoint_start := Vector2.INF


func run() -> void:
	create_timer(75.0, true, false, true).timeout.connect(func(): quit(1))
	assert(await open_room())
	assert(await start_suction())
	assert(await check_death_and_menu())
	assert(await check_last_tick_cover())
	root.remove_child(room)
	room.queue_free()
	assert(await open_room())
	assert(await start_suction())
	assert(await check_leaving_cover_and_retry())
	root.remove_child(room)
	room.queue_free()
	assert(await open_room(false, 0.0, true))
	assert(await check_stationary_suction())
	print("SECOND_SUCTION_PASS")
	quit()


func open_room(with_low_sweep_valve := false, fixture_boss_size := 0.0, use_stationary_barrage := false) -> bool:
	room = SECOND.instantiate()
	room.preview_low_sweep_valve = with_low_sweep_valve
	room.stationary_barrage = use_stationary_barrage
	if fixture_boss_size > 0.0:
		room.boss_size_ratio = fixture_boss_size
	root.add_child(room)
	current_scene = room
	assert(await until(func(): return room.ready_for_input))
	hero = room.hero
	hero.died.connect(func(): death_count += 1)
	assert(room.stage == room.Stage.SENTRIES and room.live_ids.size() == 5)
	return true


func settle_frontal_opening_fixture() -> bool:
	var gait = room.stride
	if not gait.opening_active:
		return true
	# The isolated post-opening checks start from the original entry heading.
	var feet := hero.global_position
	var head: Vector2 = gait._world(gait.origin, 0.0) * OPENING_ART.socket(
		OPENING_ART.data("idle", gait.direction, 0).head_ground)
	var forward := Vector2.from_angle(gait.direction * TAU / 8.0)
	for offset: float in [0.0, -0.17, 0.17, -0.31, 0.31]:
		for distance: float in [150.0, 110.0, 190.0, 75.0]:
			var at := head + forward.rotated(offset) * distance
			if not room.combat.body_fits(at, room.combat.player_radius):
				continue
			hero.global_position = at
			var settled := await until(func(): return not gait.opening_active, 175)
			hero.global_position = feet
			return settled
	return false


func start_suction() -> bool:
	var sentries: Array = room.sentries.get_children()
	for i in 4:
		sentries[i].apply_damage(99)
	assert(room.live_ids.size() == 1 and room.wrecks.size() == 4 and room.stage == room.Stage.SENTRIES)
	hero.global_position = room.second.to_global(Vector2(55, 33))
	sentries[4].apply_damage(sentries[4].health - 1)
	var target: Vector2 = sentries[4].global_position
	hero.aim_at(target)
	hero.pulse_gun.pending_direction = hero.global_position.direction_to(target)
	hero.pulse_gun.launch_wave(target, 220.0)
	assert(await until(func(): return room.stage == room.Stage.SUCTION, 45))
	assert(room.live_ids.is_empty() and room.wrecks.size() == 5 and room.entry_frame == 1)
	return true


func check_death_and_menu() -> bool:
	var exposed_at: Vector2 = room.second.to_global(EXPOSED)
	hero.global_position = exposed_at
	var samples := {}
	for mark: float in [0.9, 2.5, 4.5]:
		assert(await until(func(): return room.stage_age >= mark and room.stage == room.Stage.SUCTION, 350))
		samples[mark] = room.pull.length()
		assert(hero.controls_enabled and hero.health == hero.max_health)
	print("SUCTION_RAMP ", samples, " sheltered=", room.sheltered, " foot=", room.second.to_local(room.runner.feet.global_position))
	assert(samples[0.9] == 0.0 and samples[2.5] > 30.0 and samples[4.5] > samples[2.5])
	assert(hero.global_position.distance_to(exposed_at) > 30.0)
	hero.invulnerability_remaining = 10.0
	hero.holster_remaining = 2.0
	assert(hero.pulse_gun.request_fire(Vector2.RIGHT))
	assert(await until(func(): return room.stage == room.Stage.INTAKE_CAPTURE, 42))
	var art = room.capture_art
	var captured_at: Vector2 = room.runner.feet.global_position
	assert(art.frame == 1 and art.foot.is_equal_approx(captured_at) and room.entry_frame == 45)
	assert(room.map.is_walkable_point(captured_at) and not room.runner.feet.disabled)
	assert(art.global_position.is_equal_approx(captured_at - art.FEET_OFFSET))
	assert(not hero.visible and not hero.controls_enabled and hero.health == hero.max_health)
	assert(hero.pulse_gun.state == hero.pulse_gun.State.IDLE)
	assert(room.death_menu.page == room.MENUS.Page.CLOSED and not paused)
	await capture("intake_f01")
	assert(await until(func(): return art.frame >= 21, 48))
	assert(room.runner.feet.global_position.is_equal_approx(captured_at) and room.entry.shown_frame == 45)
	await capture("intake_f21")
	assert(await until(func(): return art.frame >= 33, 40))
	assert(art.z_index == 7 and not hero.is_dead and hero.invulnerability_remaining > 0.0)
	await capture("intake_f33")
	assert(await until(func(): return hero.is_dead, 14))
	assert(art.frame == 36 and not art.body.visible and art.global_position.is_equal_approx(room.intake))
	assert(death_count == 1 and room.death_menu.page == room.MENUS.Page.DEATH and paused)
	assert(not room.suction_sound.playing and room.entry_frame == 45)
	await capture("intake_death_menu")
	await frames(12)
	assert(death_count == 1)
	var buttons: Array[Node] = room.death_menu._content.find_children("*", "Button", false, false)
	assert(not buttons.is_empty())
	var retry := buttons[0] as Button
	retry.pressed.emit()
	assert(room.stage == room.Stage.SUCTION and room.stage_age == 0.0 and room.entry_frame == 1)
	assert(room.live_ids.is_empty() and room.wrecks.size() == 5 and room.suction_sound.playing)
	assert(hero.controls_enabled and hero.visible and hero.health == hero.max_health and not paused)
	assert(art.frame == 0 and not art.visible)
	print("SUCTION_DEATH_PASS pull=", samples, " foot=", room.second.to_local(captured_at), " single_menu=", death_count)
	return true


func check_last_tick_cover() -> bool:
	var safe: Vector2 = room.second.to_global(COVER)
	var open: Vector2 = room.second.to_global(EXPOSED)
	assert(room._cover_blocks(room.intake, safe) and not room._cover_blocks(room.intake, open))
	hero.global_position = safe
	assert(await until(func(): return room.stage_age >= 5.0 - 1.01 / 60.0, 320))
	assert(room.stage == room.Stage.SUCTION and room.sheltered and room.pull.is_zero_approx())
	while safe.distance_to(open) > 0.35:
		var midpoint := safe.lerp(open, 0.5)
		if room._cover_blocks(room.intake, midpoint):
			safe = midpoint
		else:
			open = midpoint
	hero.global_position = open
	assert(not room._cover_blocks(room.intake, room.runner.feet.global_position))
	var tick_before: int = Engine.get_physics_frames()
	press_direction(open.direction_to(safe))
	await frames(1)
	release_movement()
	assert(room._cover_blocks(room.intake, room.runner.feet.global_position))
	assert(room.stage == room.Stage.CLIMB and room.entry_frame == 46 and room.pull.is_zero_approx())
	assert(Engine.get_physics_frames() == tick_before + 1 and hero.controls_enabled)
	assert(await until(func(): return room.stage == room.Stage.COMBAT, 390))
	assert(room.entry_frame == 170 and room.stride.state == room.stride.State.LANDING and hero.controls_enabled)
	assert(await until(func(): return room.stride.state == room.stride.State.RISE, 40))
	await capture("intake_safe_handoff")
	assert(death_count == 1 and room.capture_art.frame == 0)
	key(KEY_R)
	assert(room.stage == room.Stage.COMBAT and room.entry_frame == 170 and not room.suction_sound.playing)
	print("SUCTION_LAST_TICK_PASS exposed_before_move=true sheltered_after_move=true climbed_46_to_170")
	return true


func check_leaving_cover_and_retry() -> bool:
	hero.global_position = room.second.to_global(COVER)
	assert(await until(func(): return room.stage_age >= 4.0, 270))
	assert(room.sheltered and room.runner.encounter_velocity.is_zero_approx())
	await approach(room.second.to_global(EXPOSED))
	assert(room.stage == room.Stage.SUCTION and not room.sheltered and room.pull.length() > 25.0)
	assert(await until(func(): return room.capture_art.frame >= 17, 100))
	assert(not hero.is_dead and not hero.controls_enabled and room.capture_art.visible)
	key(KEY_R)
	assert(room.stage == room.Stage.SUCTION and room.stage_age == 0.0 and room.entry_frame == 1)
	assert(not room.capture_art.visible and room.runner.encounter_velocity.is_zero_approx())
	assert(hero.controls_enabled and hero.visible and hero.health == hero.max_health)
	await frames(90)
	assert(room.stage == room.Stage.SUCTION and room.capture_art.frame == 0 and death_count == 1)
	assert(room.death_menu.page == room.MENUS.Page.CLOSED and not paused and room.live_ids.is_empty())
	print("SUCTION_R_MID_REEL_PASS left_cover=true old_finish_cancelled=true")
	return true


func check_stationary_suction() -> bool:
	var intake_wrecks = room.sentry_wreck_intake
	assert(is_instance_valid(intake_wrecks) and room.barrage_chase_enabled)
	intake_wrecks.piece_entered.connect(_on_wreck_piece_entered)
	room.sentry_intake_vfx.pressure_released.connect(_on_wreck_pressure_released)
	assert(await kill_stationary_sentries())
	var all_pieces := WRECK_SENTRY_COUNT * WRECK_PARTS.size()
	assert(intake_wrecks.remaining_count() == all_pieces and wreck_contacts.is_empty())
	assert(intake_wrecks.contact_schedule().size() == all_pieces, "The suction timeline must schedule every saved part.")
	wreck_checkpoint = room.wrecks.duplicate(true)
	wreck_checkpoint_ground = intake_wrecks.framing_points()
	wreck_checkpoint_start = room.suction_location
	assert(wreck_checkpoint_ground.size() == all_pieces)
	var safe := suction_footing(true)
	var exposed := suction_footing(false)
	assert(safe.is_finite() and exposed.is_finite())
	set_suction_feet(safe)
	assert(await until(func(): return wreck_contacts.size() >= 4, 290))
	assert(room.sheltered and room.pull.is_zero_approx(), "Live intake must preserve cover at %s." % room.runner.feet.global_position)
	assert(room.sentry_intake_vfx.visible)
	assert(intake_wrecks.remaining_count() == all_pieces - wreck_contacts.size()
		and intake_wrecks.remaining_count() in range(1, all_pieces))
	await capture("sentry-wrecks-partial-intake")
	assert(await retry_stationary_suction(all_pieces))
	print("SECOND_SUCTION_WRECK_PARTIAL_P_PASS pieces=", all_pieces)

	var deaths_before := death_count
	set_suction_feet(exposed)
	assert(await until(func(): return room.stage == room.Stage.SUCTION and room.stage_age >= 4.58, 310))
	assert(not room.sheltered and room.pull.length() > 30.0 and hero.controls_enabled)
	assert(await until(func(): return wreck_contacts.size() == all_pieces, 35))
	assert_stationary_wreck_contacts()
	assert(intake_wrecks.remaining_count() == 0)
	assert(await until(func(): return room.stage == room.Stage.INTAKE_CAPTURE, 35))
	assert(not hero.controls_enabled and room.capture_art.visible)
	assert(await until(func(): return hero.is_dead, 180))
	assert(room.death_menu.page == room.MENUS.Page.DEATH and paused and death_count == deaths_before + 1)
	assert(intake_wrecks.remaining_count() == 0 and wreck_contacts.size() == all_pieces)
	assert(wreck_releases.size() == 1 and not room.sentry_intake_vfx.visible)
	await capture("sentry-wrecks-exposed-death")
	assert(await retry_stationary_suction(all_pieces))
	print("SECOND_SUCTION_WRECK_EXPOSED_P_PASS pieces=", all_pieces)

	set_suction_feet(safe)
	assert(await until(func(): return room.stage == room.Stage.CLIMB, 320))
	assert(room.entry_frame == 46 and room.pull.is_zero_approx() and not room.suction_sound.playing)
	assert(hero.controls_enabled and hero.health == hero.max_health and death_count == deaths_before + 1)
	assert_stationary_wreck_contacts()
	assert(intake_wrecks.remaining_count() == 0 and intake_wrecks.framing_points().is_empty())
	assert(room.barrage.salvage_charge == 0)
	await capture("sentry-wrecks-safe-climb-handoff")
	await frames(32)
	assert(room.stage == room.Stage.CLIMB and wreck_releases.size() == 1)
	assert(not room.sentry_intake_vfx.visible and intake_wrecks.framing_points().is_empty())
	assert(await until(func(): return room.stage == room.Stage.COMBAT, 390))
	assert(wreck_contacts.size() == all_pieces and intake_wrecks.remaining_count() == 0)
	assert(room.entry_frame == room.ENTRY.BATTLE_READY and room.barrage.state == &"crawl_to_mount")
	assert(await until(func(): return room.barrage.state == &"rest", 620))
	assert(room.barrage.salvage_charge == 0)
	press_stationary_retry()
	await frames(3)
	assert(room.stage == room.Stage.COMBAT and room.barrage.state in [&"rest", &"aim"])
	assert(room.barrage.health == 30 and room.barrage.salvage_charge == 0 and room.barrage_art.visible)
	assert(intake_wrecks.remaining_count() == 0 and not room.suction_sound.playing)
	assert(room.chase_valves.size() == 4)
	for index in room.chase_valves.size():
		assert(room.chase_valve_health(index) == 2 and room.cover_is_live(room.chase_valves[index]))
	print("SECOND_SUCTION_WRECK_CLIMB_AND_BATTLE_P_PASS pieces=", all_pieces)
	return true


func kill_stationary_sentries() -> bool:
	var sentries: Array = room.sentries.get_children()
	assert(sentries.size() == WRECK_SENTRY_COUNT)
	var expected := {}
	for i in WRECK_SENTRY_COUNT - 1:
		var unit: Node2D = sentries[i]
		if i == 0:
			var moved: Vector2 = unit.global_position + room.second.global_transform.x.normalized() * 13.0
			assert(room.map.is_walkable_point(moved))
			unit.global_position = moved
			unit.global_rotation = 0.32
			unit.model.aim_angle = -PI / 4.0
			unit.model.update_pose()
		expected[unit.entity_id] = take_sentry_wreck_snapshot(unit)
		unit.apply_damage(99)
	assert(room.wrecks.size() == 4 and room.stage == room.Stage.SENTRIES and room.live_ids.size() == 1)
	assert(room.sentry_wreck_intake.remaining_count() == 4 * WRECK_PARTS.size())
	var initial: Array[Dictionary] = room.wrecks.duplicate(true)
	var ground: PackedVector2Array = room.sentry_wreck_intake.framing_points()
	assert(ground.size() == 4 * WRECK_PARTS.size())
	await frames(36)
	assert(room.wrecks == initial and room.stage == room.Stage.SENTRIES and not room.suction_sound.playing)
	assert(room.sentry_wreck_intake.framing_points() == ground)
	assert(wreck_contacts.is_empty(), "Fewer than five sentry deaths must keep their pieces on the deck.")
	await capture("sentry-wrecks-four-ground-piles")
	var last: Node2D = sentries[-1]
	last.apply_damage(last.health - 1)
	last.died.connect(func(id: StringName): expected[id] = take_sentry_wreck_snapshot(last), CONNECT_ONE_SHOT)
	var target := last.global_position
	for angle in 16:
		var foot := target + Vector2.from_angle(angle * TAU / 16.0) * 72.0
		if not room.combat.body_fits(foot, room.combat.player_radius + 1.0) or not room.combat.cast_wall(foot, target).is_empty():
			continue
		set_suction_feet(foot)
		await frames(2)
		target = last.global_position
		hero.aim_at(target)
		hero.pulse_gun.pending_direction = hero.global_position.direction_to(target)
		hero.pulse_gun.launch_wave(target, 220.0)
		assert(await until(func(): return room.stage == room.Stage.SUCTION, 45))
		break
	assert(room.live_ids.is_empty() and room.stage == room.Stage.SUCTION and room.wrecks.size() == WRECK_SENTRY_COUNT)
	var distinct := {}
	for wreck: Dictionary in room.wrecks:
		var id: StringName = wreck.entity_id
		assert(expected.has(id) and not distinct.has(id))
		assert(Vector2(wreck.at).is_equal_approx(expected[id].at) and is_equal_approx(wreck.angle, expected[id].angle))
		assert(wreck.head_region == expected[id].head_region and is_equal_approx(wreck.head_angle, expected[id].head_angle))
		distinct[id] = true
	print("SECOND_SUCTION_WRECK_ACTUAL_SNAPSHOTS_PASS count=", distinct.size())
	return true


func take_sentry_wreck_snapshot(unit: Node2D) -> Dictionary:
	var head: Sprite2D = unit.model.head
	var tile := head.texture.get_size() / Vector2(head.hframes, head.vframes)
	return {"at": unit.global_position, "angle": unit.global_rotation,
		"head_region": Rect2(Vector2(head.frame_coords) * tile, tile), "head_angle": unit.model.aim_angle}


func _on_wreck_piece_entered(id: StringName, part: StringName, at: Vector2, inbound: Vector2, mass: float) -> void:
	assert(room.stage == room.Stage.SUCTION and WRECK_PARTS.has(part))
	assert(at.distance_to(room.intake) <= 1.0 and is_equal_approx(inbound.length(), 1.0) and mass > 0.0)
	var signature := "%s/%s" % [id, part]
	assert(not wreck_contacts.has(signature), "A fragment may reach the intake only once per attempt.")
	wreck_contacts[signature] = room.stage_age


func _on_wreck_pressure_released(at: Vector2, clip_time: float) -> void:
	assert(at.distance_to(room.intake) <= 1.0)
	assert(wreck_contacts.size() == WRECK_SENTRY_COUNT * WRECK_PARTS.size() and wreck_releases.is_empty())
	assert(clip_time > wreck_contacts.values().max())
	wreck_releases.append(clip_time)


func assert_stationary_wreck_contacts() -> void:
	assert(wreck_contacts.size() == WRECK_SENTRY_COUNT * WRECK_PARTS.size())
	for wreck: Dictionary in wreck_checkpoint:
		for part: StringName in WRECK_PARTS:
			var signature := "%s/%s" % [wreck.entity_id, part]
			assert(wreck_contacts.has(signature) and wreck_contacts[signature] <= WRECK_LAST_ENTRY + 0.00001)
	print("SECOND_SUCTION_WRECK_35_CONTACTS_PASS last_seconds=", wreck_contacts.values().max())


func retry_stationary_suction(all_pieces: int) -> bool:
	wreck_contacts.clear()
	wreck_releases.clear()
	press_stationary_retry()
	assert(room.stage == room.Stage.SUCTION and room.entry_frame == 1 and is_zero_approx(room.stage_age))
	assert(room.death_menu.page == room.MENUS.Page.CLOSED and not paused)
	assert(hero.visible and hero.controls_enabled and hero.health == hero.max_health and not hero.is_dead)
	assert(hero.global_position.is_equal_approx(wreck_checkpoint_start) and room.wrecks == wreck_checkpoint)
	assert(room.live_ids.is_empty() and not room.capture_art.visible)
	assert(room.barrage_audio.voices.any(func(voice: AudioStreamPlayer2D) -> bool:
		return voice.playing and voice.get_meta(&"cue", &"") == &"entry/suction"))
	assert(room.sentry_wreck_intake.remaining_count() == all_pieces and room.barrage.salvage_charge == 0)
	assert(room.sentry_wreck_intake.framing_points() == wreck_checkpoint_ground)
	assert(room.sentry_intake_vfx.visible and room.sentry_intake_vfx._contacts.is_empty()
		and room.sentry_intake_vfx._pending.is_empty())
	await frames(2)
	assert(wreck_contacts.is_empty() and wreck_releases.is_empty())
	return true


func press_stationary_retry() -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_P
		event.physical_keycode = KEY_P
		event.pressed = pressed
		root.push_input(event, true)


func suction_footing(covered: bool) -> Vector2:
	var seeds: Array[Vector2] = [room.second.to_global(COVER if covered else EXPOSED)]
	for valve: CollisionPolygon2D in room.chase_valves:
		var center: Vector2 = room._valve_center(valve)
		for distance: float in [54.0, 70.0, 91.0]:
			seeds.append(center + room.intake.direction_to(center) * distance)
	for point: Vector2 in seeds:
		if room._cover_blocks(room.intake, point) == covered and room.combat.body_fits(point, room.combat.player_radius):
			return point
	return Vector2.INF


func set_suction_feet(at: Vector2) -> void:
	hero.global_position += at - room.runner.feet.global_position
	room.camera.reset_smoothing()


func press_direction(direction: Vector2) -> void:
	Input.action_press(MOVE[0 if direction.x > 0 else 1], absf(direction.x))
	Input.action_press(MOVE[2 if direction.y > 0 else 3], absf(direction.y))
