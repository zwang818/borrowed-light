extends "second_suction_check.gd"

const LIMIT := 1350


func run() -> void:
	create_timer(100.0, true, false, true).timeout.connect(func(): quit(1))
	assert(await open_room())
	for fixture: String in ["front", "left", "right", "overlap"]:
		assert(await _stationary_opening(fixture))
	for side in [-1, 1]:
		assert(await _moving_retry(side))
	room.queue_free()
	await process_frame
	print("SECOND_OPENING_PASS")
	quit()


func _stationary_opening(fixture: String) -> bool:
	room._restart_at(room.Stage.COMBAT)
	await frames(3)
	var stride = room.stride
	assert(stride.opening_active)
	var head: Vector2 = stride._head()
	var axis := Vector2.from_angle(stride.direction * TAU / 8.0)
	if fixture == "left":
		axis = axis.rotated(-PI / 2.0)
	elif fixture == "right":
		axis = axis.rotated(PI / 2.0)
	var goal := _goal_from(head, axis, [170.0, 120.0, 90.0, 210.0, 70.0, 48.0, 35.0])
	if fixture == "overlap":
		goal = room.boss.parts[2].global_position
	assert(goal.is_finite())
	hero.global_position = goal
	return await _observe_opening(fixture)


func _moving_retry(side: int) -> bool:
	room._restart_at(room.Stage.COMBAT)
	key(KEY_R)
	await frames(3)
	var stride = room.stride
	var head: Vector2 = stride._head()
	var crossing: Vector2 = room.boss.parts[1].global_position
	if not room.combat.cast_wall(room.runner.feet.global_position, crossing).is_empty():
		crossing = head
	var axis := Vector2.from_angle(stride.direction * TAU / 8.0 + side * PI / 2.0)
	var goal := _goal_from(head, axis, [200.0, 155.0, 115.0, 80.0, 52.0], crossing)
	assert(goal.is_finite())
	return await _observe_opening("retry_left" if side < 0 else "retry_right", crossing, goal)


func _goal_from(start: Vector2, axis: Vector2, distances: Array, crossing := Vector2.INF) -> Vector2:
	for distance: float in distances:
		var point := start + axis * distance
		if (room.combat._inside(point) and room.combat.body_fits(point, room.combat.player_radius)
				and (not crossing.is_finite() or room.combat.cast_wall(crossing, point).is_empty())):
			return point
	return Vector2.INF


func _observe_opening(fixture: String, crossing := Vector2.INF, destination := Vector2.INF) -> bool:
	var stride = room.stride
	var started: int = stride.opening_started_tick
	var health: int = hero.health
	var rise_finished := -1
	var risen_root := Vector2.INF
	var first_root_translation := -1
	var first_turn := -1
	var first_turn_clip := ""
	var overlap := -1
	var clear_after_input := -1
	var ingress := Vector2.INF
	var signal_at := [-1]
	var caption := "回流清运机 %d/%d" % [room.combat.combat_health, room.combat.combat_health]
	var hud_at_release := [false]
	stride.opening_finished.connect(func():
		signal_at[0] = Engine.get_physics_frames() - started
		hud_at_release[0] = room.combat.health_bar.visible and room.combat_text.text.contains(caption), CONNECT_ONE_SHOT)
	var previous_turn := {}
	var last_clip := ""
	for frame in LIMIT:
		var tick := Engine.get_physics_frames() - started
		var feet: Vector2 = room.runner.feet.global_position
		var gap: float = stride._opening_player_clearance(feet, stride._section_positions())
		if rise_finished < 0 and stride.state not in [stride.State.LANDING, stride.State.RISE]:
			rise_finished = tick
			risen_root = stride.origin
		if rise_finished >= 0 and first_root_translation < 0 and risen_root.distance_to(stride.origin) >= 0.05:
			first_root_translation = tick
		if first_turn < 0 and not stride.opening_turn_segment.is_empty():
			first_turn = tick
			first_turn_clip = stride.opening_turn_segment
		if stride.state == stride.State.TURN and stride.clip != last_clip:
			var next: int = stride.transfer.dir
			if not previous_turn.is_empty() and previous_turn.from == next and previous_turn.to == stride.direction:
				assert(feet.distance_to(previous_turn.feet) > stride.RETRY_TARGET_DRIFT,
					"Opening turn reversed over essentially unchanged player footing")
			previous_turn = {"from": stride.direction, "to": next, "feet": feet}
			last_clip = stride.clip
		if gap < 0.0 and overlap < 0:
			overlap = tick
			ingress = feet
		if overlap >= 0 and clear_after_input < 0 and gap > 0.0 and ingress.distance_to(feet) > 12.0:
			clear_after_input = tick
		if not stride.opening_active:
			release_movement()
			var angle := absf(rad_to_deg(Vector2.from_angle(stride.direction * TAU / 8.0).angle_to(feet - stride._head())))
			var restored: int = stride.opening_finished_tick - started
			var first_motion: int = stride.opening_first_motion_tick - started if stride.opening_first_motion_tick >= 0 else -1
			assert(stride._safe_support() and gap > 0.0 and angle <= 22.5)
			assert(stride._opening_can_restore(feet))
			assert(room.boss.parts.all(func(part): return (part.collision_layer & 32) != 0 and not part.player_passable))
			assert(room.skills.combat_released and room.combat.vulnerable and room.combat.health_bar.visible)
			assert(signal_at[0] == restored and hud_at_release[0] and tick <= restored + 1 and hero.health == health)
			assert(room.combat_text.text.contains(caption))
			if fixture == "front":
				assert(first_turn < 0 and restored <= rise_finished)
			else:
				assert(first_turn >= 0 and first_motion >= 0 and first_motion - rise_finished <= 15)
				assert(first_turn_clip.begins_with("turn/"))
			if fixture == "overlap":
				assert(overlap >= 0 and ingress.distance_to(feet) < 0.1)
			if crossing.is_finite():
				assert(overlap >= 0 and clear_after_input > overlap)
			print("OPENING_PASS ", fixture, " rise=", rise_finished, " first_motion=", first_motion,
				" first_root_translation=", first_root_translation,
				" first_turn=", first_turn, " clip=", first_turn_clip, " overlap=", overlap,
				" exit_overlap=", clear_after_input, " restore_and_health=", restored,
				" clearance=", gap, " angle=", angle, " turns=", stride.turn_history)
			return true
		assert(not room.skills.combat_released and not room.combat.health_bar.visible)
		assert(not room.combat_text.text.contains(caption))
		assert(room.skills.active == room.skills.Skill.NONE and hero.health == health)
		assert(room.boss.parts.all(func(part): return part.collision_layer == 0 and part.player_passable))
		if crossing.is_finite():
			if overlap < 0:
				_steer(crossing)
			elif tick <= overlap + 45:
				release_movement()
			else:
				_steer(destination)
		await physics_frame
	release_movement()
	print("OPENING_STALL ", fixture, " ", stride.debug_line(), " layout=", room.second.to_local(stride.origin))
	return false


func _steer(point: Vector2) -> void:
	release_movement()
	var feet: Vector2 = room.runner.feet.global_position
	if feet.distance_to(point) <= 5.0:
		return
	var axis := feet.direction_to(point)
	Input.action_press(MOVE[0 if axis.x > 0.0 else 1], absf(axis.x))
	Input.action_press(MOVE[2 if axis.y > 0.0 else 3], absf(axis.y))
