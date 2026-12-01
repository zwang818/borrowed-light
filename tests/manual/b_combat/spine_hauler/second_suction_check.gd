extends "first_encounter_check.gd"

const SECOND := preload("spine_hauler_second_playtest.tscn")
const OPENING_ART := preload("claw_stride_art.gd")
const COVER := Vector2(12, 28)
const EXPOSED := Vector2(76, 28)

var death_count := 0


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
	print("SECOND_SUCTION_PASS")
	quit()


func open_room(with_low_sweep_valve := false, fixture_boss_size := 0.0) -> bool:
	room = SECOND.instantiate()
	room.preview_low_sweep_valve = with_low_sweep_valve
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


func press_direction(direction: Vector2) -> void:
	Input.action_press(MOVE[0 if direction.x > 0 else 1], absf(direction.x))
	Input.action_press(MOVE[2 if direction.y > 0 else 3], absf(direction.y))
