extends "second_stride_check.gd"

const STUCK := Vector2(103, -91)
const TARGET := Vector2(-354, 20)
const COVER_STUCK := Vector2(103, -109)
const COVER_FEET := Vector2(-62, 14)
const WEST := 4

var center: Vector2


func run() -> void:
	create_timer(80.0, true, false, true).timeout.connect(func(): quit(1))
	assert(await open_room())
	stride = room.stride
	center = room._valve_center(room.covers[-1])
	assert(await stuck_case())
	assert(await natural_stop_case())
	assert(await skill_case())
	print("SECOND_VALVE_RECOVERY_PASS")
	quit()


func arrange(at: Vector2, target: Vector2, key: String) -> bool:
	room._restart_at(room.Stage.COMBAT)
	stride.attack_window = Callable()
	assert(await until(func(): return stride.state == stride.State.IDLE, 130))
	stride.origin = center + at
	stride.direction = WEST
	stride.wanted = WEST
	stride.state = stride.State.IDLE if key == "idle" else stride.State.HOLD
	stride.clip = key
	stride.frame = 0
	stride.retry_left = 0.0
	hero.global_position = center + target
	hero.invulnerability_remaining = 0.0
	stride._present()
	stride._replant_visible()
	stride.attack_window = room.skills.try_start
	assert(room.combat._inside(room.runner.feet.global_position))
	return true


func stuck_case() -> bool:
	assert(await arrange(COVER_STUCK, COVER_FEET, "idle"))
	stride.held_footing = true
	assert(not stride._feet_fit(stride.art.visible_tips[0]) and stride._feet_fit(stride.art.visible_tips[1]))
	assert(room.skills.space.first_cover(stride._head(), room.runner.feet.global_position) == room.covers[-1])
	var rejected := false
	for key: String in ["start/W_01", "start/W_17"]:
		var obstruction: Dictionary = stride._path_blockage(key, 0, ART.motion_count(key) - 1, stride.origin)
		if not obstruction.is_empty():
			rejected = rejected or (obstruction.obstacle == "Valve4" and obstruction.part.begins_with("left_"))
			print("VALVE_START_REJECT ", key, " frame=", int(obstruction.frame) + 1, " ", obstruction.part)
	assert(rejected)
	var player: Vector2 = room.runner.feet.global_position
	var initial: Vector2 = stride.origin
	var support: PackedVector2Array = stride.art.visible_tips[1].duplicate()
	room.set_process(false)
	room.camera.position_smoothing_enabled = false
	room.camera.offset = Vector2.ZERO
	room.camera.zoom = Vector2.ONE
	room.camera.global_position = center + Vector2(12, -60)
	room.camera.force_update_scroll()
	var restored := false
	var drift := 0.0
	var crossed_at := Vector2.INF
	print("VALVE_TAKE_BEGIN ", Engine.get_process_frames())
	await capture("valve_before")
	for tick in 300:
		if not restored and stride.transfer.get("withdrawing", -1) == 0 and stride.frame < 8:
			for toe in 3:
				drift = maxf(drift, stride.art.visible_tips[1][toe].distance_to(support[toe]))
		if not restored and stride.transfer.has("withdrawing") and stride.frame >= 8:
			assert(stride._feet_fit(stride.art.visible_tips[0]))
			restored = true
		assert(room.runner.feet.global_position.is_equal_approx(player))
		if room.skills.active == SKILL.Skill.NONE:
			assert(stride._hull_fits(stride._section_positions(), false))
		# Pursuit can turn toward the player again after clearing the valve.
		# Measure the crossing itself while both the root and nose are past it.
		if restored and stride.origin.x < center.x and stride._head().x < center.x:
			if stride.origin.distance_to(initial) > 90.0 and not crossed_at.is_finite():
				crossed_at = stride.origin
		if tick == 239:
			print("VALVE_AFTER_4S root_delta=", stride.origin - initial, " ", stride.debug_line())
		await frames(1)
	assert(restored and drift <= stride.pixel_scale)
	assert(crossed_at.is_finite())
	print("VALVE_PASSED root=", crossed_at - center, " travel=", crossed_at.distance_to(initial),
		" support_drift=", drift)
	await capture("valve_passed")
	await frames(10)
	print("VALVE_TAKE_END ", Engine.get_process_frames())
	return true


func natural_stop_case() -> bool:
	assert(await arrange(Vector2(145, -139), TARGET, "idle"))
	# Let an ordinary pursuit take a few half-steps before inviting a stop.
	room.skills.available_at = room.skills.clock + 6.0
	assert(await until(func(): return stride.half_count >= 2, 150))
	assert(stride.state == stride.State.WALK)
	var at: Vector2 = stride._head() + Vector2.LEFT * 77.0
	assert(room.combat.body_fits(at, room.combat.player_radius))
	hero.global_position = at
	assert(await until(func(): return stride.state == stride.State.STOP, 100))
	assert(await until(func(): return stride.state == stride.State.IDLE, 85))
	assert(stride.stance_fits(stride.art.presented_pose, stride.art.global_transform))
	var stopped: Vector2 = stride.origin
	hero.global_position = center + TARGET
	assert(await until(func(): return stride.origin.x < stopped.x - 20.0, 150))
	assert(stride._hull_fits(stride._section_positions(), false))
	print("VALVE_NATURAL_STOP_PASS stopped=", stopped - center, " resumed=", stride.origin - center)
	return true


func skill_case() -> bool:
	assert(await arrange(STUCK, Vector2(-77, -111), "walk/W"))
	var skills = room.skills
	skills.available_at = 0.0
	skills.decision_age = 0.0
	assert(stride.stance_fits(stride.art.presented_pose, stride.art.global_transform))
	assert(not stride._idle_fits(0))
	assert(skills.try_start(SKILL.Skill.CLAW))
	assert(await until(func(): return skills.recoveries == 1, 140))
	assert(stride.held_footing and stride.origin.is_equal_approx(center + STUCK))
	assert(stride.stance_fits(stride.art.presented_pose, stride.art.global_transform))
	assert(stride._both_planted())
	print("VALVE_SKILL_HELD_PASS ", stride.debug_line())
	await capture("valve_skill_support")
	assert(await until(func(): return not stride.held_footing and stride.origin.distance_to(center + STUCK) > 35.0, 270))
	assert(stride._hull_fits(stride._section_positions(), false))
	print("VALVE_SKILL_RESUME_PASS at=", stride.origin - center)
	return true
