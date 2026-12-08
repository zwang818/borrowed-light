extends "second_stride_check.gd"

const BOSS_OFFSET := Vector2(137, -75)
const PLAYER_OFFSET := Vector2(-38, 24)
const SOUTHWEST := 3


func run() -> void:
	create_timer(60.0, true, false, true).timeout.connect(func(): quit(1))
	assert(await open_room())
	stride = room.stride
	assert(await check_flank(false))
	assert(await check_flank(true))
	if not record_only:
		for valve_number: int in [1, 3, 4]:
			assert(await check_flank(false, valve_number))
	print("SECOND_VALVE_FLANK_PASS")
	quit()


func check_flank(dodge: bool, valve_number := 2) -> bool:
	room._restart_at(room.Stage.COMBAT)
	stride.attack_window = Callable()
	assert(await settle_frontal_opening_fixture())
	assert(await until(func(): return stride.state == stride.State.IDLE, 135))
	var valve: CollisionPolygon2D = room.get_node("Map/Covers/Valve%d/Body/Collision" % valve_number)
	var center: Vector2 = room._valve_center(valve)
	# The upper two valves need a west-facing stance to fit the deck.
	var upper := valve_number in [1, 3]
	var start := center + (Vector2(120, 0) if upper else BOSS_OFFSET)
	var feet := center + (Vector2(-37.477, 37.477) if upper else PLAYER_OFFSET)
	stride.direction = 4 if upper else SOUTHWEST
	stride.wanted = stride.direction
	stride.origin = start
	hero.global_position = feet
	stride._enter_idle()
	var skills: SKILL = room.skills
	assert(skills.space.first_cover(stride._head(), feet) == valve)
	assert(stride.stance_fits(stride.art.presented_pose, stride.art.global_transform))
	room.set_process(false)
	if not physics_frame.is_connected(room._refresh_hud):
		physics_frame.connect(room._refresh_hud)
	room.camera.position_smoothing_enabled = false
	room.camera.zoom = Vector2.ONE * 1.16
	room.camera.global_position = feet.lerp(stride._section_positions()[-1], 0.47)
	room.camera.force_update_scroll()
	stride.attack_window = skills.try_start
	var tick := Engine.get_physics_frames()
	var name := "dodge" if dodge else "stand"
	if valve_number != 2:
		name = "valve%d_" % valve_number + name
	print("TAKE_BEGIN ", name, " ", Engine.get_process_frames())
	# This fixture exercises the legacy suction-to-flank handoff explicitly.
	assert(skills.try_start(SKILL.Skill.BREATH))
	assert(await until(func(): return skills.frame == 31, 250))
	assert(skills.intake_cover == valve and hero.health == hero.max_health)
	assert(room.runner.feet.global_position.is_equal_approx(feet))
	var max_drift := 0.0
	var anchors: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]
	while skills.active != SKILL.Skill.CLAW and Engine.get_physics_frames() - tick < 450:
		if stride.state == stride.State.FLANK:
			assert(stride._hull_fits(stride._section_positions(), true))
			for side in 2:
				var locked: PackedVector2Array = stride.pins[side]
				anchors[side] = locked.duplicate()
				for toe in anchors[side].size():
					max_drift = maxf(max_drift, anchors[side][toe].distance_to(stride.art.visible_tips[side][toe]))
		await frames(1)
	assert(skills.active == SKILL.Skill.CLAW and skills.frame == 1)
	assert(hero.health == hero.max_health and max_drift <= stride.pixel_scale)
	assert(room.runner.feet.global_position.is_equal_approx(feet))
	var traveled := Vector2(stride.origin).distance_to(start)
	var startup := (Engine.get_physics_frames() - tick) / 60.0
	assert(skills.over_valve or traveled > (8.0 if upper else 18.0))
	var before: int = hero.health
	if dodge:
		var escape := dodge_point(skills, feet)
		assert(escape.is_finite())
		assert(await until(func(): return skills.frame >= 9, 45))
		await approach(escape)
		assert(room.runner.feet.global_position.distance_to(feet) > 22.0)
		assert(hero.health == before)
	else:
		assert(await until(func(): return hero.health < before, 80))
		assert(hero.health == before - room.combat.claw_damage)
		assert(Engine.get_physics_frames() - tick < 480)
		assert(room.runner.feet.global_position.is_equal_approx(feet))
		print("VALVE", valve_number, "_HIT F", skills.frame, " time=", (Engine.get_physics_frames() - tick) / 60.0)
	await capture("valve%d_%s_after_flank" % [valve_number, name])
	var hold_ticks := ceili(SKILL.SWEEP_COUNTER_SECONDS * Engine.physics_ticks_per_second) if dodge else 0
	assert(await until(func(): return skills.active != SKILL.Skill.CLAW, 120 + hold_ticks))
	assert(hero.health == before - (0 if dodge else room.combat.claw_damage))
	print("VALVE", valve_number, "_", "DODGE" if dodge else "STAND", " claw_started=", startup, " moved=", traveled,
		" planted_drift=", max_drift, " hp=", hero.health)
	print("TAKE_END ", name, " ", Engine.get_process_frames())
	return true


func dodge_point(skills: SKILL, from: Vector2) -> Vector2:
	for distance: float in [45.0, 63.0, 78.0]:
		for angle: int in [2, 1, 3, 0, 4, 5, 7, 6]:
			var at := from + Vector2.from_angle(angle * TAU / 8.0) * distance
			if not room.combat.body_fits(at, room.combat.player_radius) or not room.combat.cast_wall(from, at).is_empty():
				continue
			if skills.locked_zone.any(func(zone): return Geometry2D.is_point_in_polygon(at, zone)):
				continue
			return at
	return Vector2.INF
