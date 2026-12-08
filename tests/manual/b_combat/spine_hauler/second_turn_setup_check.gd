extends "second_suction_check.gd"

const ART := preload("claw_stride_art.gd")
const SOUTHWEST := 3
const WALK_SEVENTEEN := 16
const VALVE_BOSS := Vector2(85, -65)
const VALVE_PLAYER := Vector2(255, -108)


func run() -> void:
	create_timer(90.0, true, false, true).timeout.connect(func(): quit(1))
	assert(await open_room())
	room._restart_at(room.Stage.COMBAT)
	var stride = room.stride
	stride.attack_window = Callable()
	assert(await settle_frontal_opening_fixture())

	var valve: CollisionPolygon2D = room.covers[1]
	assert(valve.get_parent().get_parent().name == "Valve2" or valve.get_parent().name == "Valve2")
	var center: Vector2 = room._valve_center(valve)
	var feet := center + VALVE_PLAYER
	hero.global_position = feet
	stride.origin = center + VALVE_BOSS
	stride.direction = SOUTHWEST
	stride.wanted = SOUTHWEST
	for hand: PackedVector2Array in stride.pins:
		hand.clear()
	stride._begin_motion(stride.State.WALK, ART.motion_key("walk", SOUTHWEST), WALK_SEVENTEEN)
	stride._hold()
	stride.retry_left = 0.0
	stride._clear_response()
	assert(stride._both_planted() and stride.stance_fits(stride.art.presented_pose, stride.art.global_transform))
	var available := func() -> bool: return true
	var left_block: Dictionary = await stride._turn_path_blockage(available, "shuffle/SW_L", stride.origin)
	var right_block: Dictionary = await stride._turn_path_blockage(available, "shuffle/SW_R", stride.origin)
	assert(left_block.is_empty(), "Valve2 should allow the left-first shuffle: %s" % left_block)
	assert(right_block.get("frame", -1) == 6 and right_block.get("part") == "right_plant"
		and right_block.get("obstacle") == "Valve2", "Expected right plant blocked at F7: %s" % right_block)
	stride.attack_window = room.skills.try_start

	var left_end := PackedVector2Array()
	var last_shuffle_tick := -1
	var turn_tick := -1
	var handed_off := false
	var crossing_feet := Vector2.INF
	var max_pin_drift := 0.0
	for tick in 1050:
		if stride.state in [stride.State.SHUFFLE, stride.State.TURN]:
			assert(stride._hull_fits(stride._section_positions(), false))
			for hand in 2:
				for toe in stride.pins[hand].size():
					var drift: float = stride.pins[hand][toe].distance_to(stride.art.visible_tips[hand][toe])
					max_pin_drift = maxf(max_pin_drift, drift / stride.pixel_scale)
		if stride.state == stride.State.SHUFFLE and stride.clip == "shuffle/SW_L" and stride.frame == 11:
			left_end = stride.art.visible_tips[0] + stride.art.visible_tips[1]
			last_shuffle_tick = tick
			var plan: Dictionary = stride.transfer.turn_setup
			var invalid := plan.duplicate()
			invalid.at = Vector2(plan.at) + Vector2(20, 0) * stride.pixel_scale
			assert(not stride.next_turn_segment_clear(invalid, feet), "A stale root joined the turn")
			if not crossing_feet.is_finite():
				# Cross the tracking sector at F12 while leaving the committed
				# segment physically clear; the planted claws must still hand off.
				for sector in 8:
					var point: Vector2 = stride._head() + Vector2.from_angle(sector * PI / 4.0) * 108.0
					if (sector == plan.wanted or not room.combat._inside(point)
							or not room.combat.body_fits(point, room.combat.player_radius)):
						continue
					hero.global_position = point
					if stride._opening_player_clearance(point, stride._section_positions()) > 0.0 and stride.next_turn_segment_clear(plan, point):
						crossing_feet = point
						break
				assert(crossing_feet.is_finite(), "Fixture requires a safe change of bearing")
		if turn_tick < 0 and stride.state == stride.State.TURN and stride.clip == "turn/SW_S" and stride.frame == 0:
			assert(left_end.size() == 6)
			var turn_start: PackedVector2Array = stride.art.visible_tips[0] + stride.art.visible_tips[1]
			for toe in turn_start.size():
				assert(left_end[toe].distance_to(turn_start[toe]) <= stride.pixel_scale)
			turn_tick = tick
			assert(turn_tick == last_shuffle_tick + 1)
			assert(crossing_feet.is_finite() and room.runner.feet.global_position.is_equal_approx(crossing_feet))
			hero.global_position = feet
		if turn_tick >= 0 and (room.skills.active == room.skills.Skill.CLAW or stride.state == stride.State.WALK):
			handed_off = true
			break
		assert(room.runner.feet.global_position.is_equal_approx(crossing_feet if crossing_feet.is_finite() and turn_tick < 0 else feet))
		await physics_frame

	assert(turn_tick >= 0 and handed_off and max_pin_drift <= 1.0)
	assert(stride.response_started_tick >= 0 and stride.response_motion_tick >= 0 and not stride.response_late)
	var reply_ticks: int = stride.response_motion_tick - stride.response_started_tick
	assert(float(reply_ticks) / Engine.physics_ticks_per_second <= 0.25)
	print("SECOND_TURN_SETUP_PASS valve=Valve2 right_rejected=", int(right_block.frame) + 1,
		" part=", right_block.part, " shuffle_to_turn_ticks=", turn_tick - last_shuffle_tick,
		" drift_native_px=", max_pin_drift, " reply_ticks=", reply_ticks)
	room.queue_free()
	await process_frame
	quit()
