extends "second_suction_check.gd"

const RETRY_BEHIND := Vector2(272, -106)


func run() -> void:
	create_timer(70.0, true, false, true).timeout.connect(func(): quit(1))
	assert(await open_room())
	await _retry_tracks_without_fire()
	await _stale_requests_cannot_commit()
	assert(_clearance_step_survives_heading_boundary())
	assert(_empty_retreat_rechecks_cancelled_turn())
	assert(_rear_target_releases_attack_settle())
	room.queue_free()
	await process_frame
	print("SECOND_STRIDE_FSM_PASS")
	quit()


func _retry_tracks_without_fire() -> void:
	room._restart_at(room.Stage.COMBAT)
	key(KEY_R)
	var stride = room.stride
	var goal: Vector2 = room.second.to_global(RETRY_BEHIND)
	var ready := -1
	var gap_at_ready := 0.0
	var nearest_gap := INF
	var angle_at_ready := 0.0
	var first_attack := -1
	var hull_contacts := 0
	for tick in 730:
		release_movement()
		if ready < 0 or tick <= ready + 5:
			var feet: Vector2 = room.runner.feet.global_position
			if feet.distance_to(goal) > 4.5:
				var axis := feet.direction_to(goal)
				Input.action_press(MOVE[0 if axis.x > 0.0 else 1], absf(axis.x))
				Input.action_press(MOVE[2 if axis.y > 0.0 else 3], absf(axis.y))
		if ready < 0 and stride.response_started_tick >= 0:
			ready = tick
			var aim: Vector2 = room.runner.feet.global_position - stride._head()
			gap_at_ready = aim.length()
			angle_at_ready = absf(rad_to_deg(Vector2.from_angle(stride.direction * PI / 4.0).angle_to(aim)))
		if ready >= 0 and stride.state in [stride.State.FLANK, stride.State.START, stride.State.WALK, stride.State.SHUFFLE, stride.State.TURN]:
			if not stride._hull_fits(stride._section_positions(), false):
				hull_contacts += 1
		if ready >= 0:
			nearest_gap = minf(nearest_gap, stride._head().distance_to(room.runner.feet.global_position))
		if not stride.turn_history.is_empty() and room.skills.active != room.skills.Skill.NONE:
			first_attack = tick
			break
		await physics_frame
	release_movement()
	assert(ready >= 0 and stride.response_motion_tick >= 0 and not stride.response_late)
	var response_ticks: int = stride.response_motion_tick - stride.response_started_tick
	var response_seconds := float(response_ticks) / Engine.physics_ticks_per_second
	assert(response_seconds <= 0.25 and angle_at_ready >= 45.0,
		"Expected a 0.25 s response to the side/rear target moved by input only")
	assert(first_attack >= 0 and hull_contacts == 0 and gap_at_ready - nearest_gap >= 10.0,
		"Expected a legal turn and approach, then an ordinary combat attack")
	print("STRIDE_RETRY_PASS reply_ticks=", response_ticks, " reply_seconds=", response_seconds,
		" facing_error_at_ready=", angle_at_ready, " first_attack=", first_attack,
		" hull_contacts=", hull_contacts, " turns=", stride.turn_history)


func _stale_requests_cannot_commit() -> void:
	room._restart_at(room.Stage.COMBAT)
	var stride = room.stride
	stride.attack_window = Callable()
	assert(await settle_frontal_opening_fixture())
	room.set_physics_process(false)
	stride._clear_route_queries()
	var target: Vector2 = room.runner.feet.global_position
	var slow_key := ["footed_turn", "stale test"]
	var long_plan := func(_budget: Callable) -> Dictionary:
		await physics_frame
		await physics_frame
		return {"stale": true}
	stride._route_query(slow_key, long_plan)
	var old_job: int = stride.route_job
	assert(stride.route_pending)
	var moved_target := target + Vector2(44.0, 0.0)
	stride._poll_route_requests(moved_target)
	assert(stride.route_job > old_job and not stride.route_pending)
	await frames(3)
	assert(not stride.route_results.has(slow_key), "A cancelled coroutine published a stale turn")
	var stage: CollisionPolygon2D = room.covers[1]
	var old_disabled := stage.disabled
	var old_flank_id: int = stride.flank_search_id
	var actual_footing: Dictionary = stride._visible_footing()
	stride.state = stride.State.FLANK_PLAN
	stride.flank_request = stride._route_snapshot(old_flank_id, target, stride.footing_recovery.obstacle_layout())
	stage.disabled = not old_disabled
	stride._poll_route_requests(target)
	stage.disabled = old_disabled
	assert(stride.flank_search_id > old_flank_id and stride.state == stride.State.IDLE)
	assert(stride._same_visible_footing(actual_footing, 1.0), "Cancelled search changed the displayed support")
	print("STRIDE_STALE_REQUEST_PASS turn_job=", old_job, "→", stride.route_job,
		" flank_job=", old_flank_id, "→", stride.flank_search_id)


func _clearance_step_survives_heading_boundary() -> bool:
	var stride = room.stride
	var head: Vector2 = stride._head()
	var start := Vector2.from_angle(deg_to_rad(-18.0)) * 160.0
	var moved := Vector2.from_angle(deg_to_rad(-30.0)) * 210.0
	stride.flank_request = stride._route_snapshot(stride.flank_search_id, head + start,
		stride.footing_recovery.obstacle_layout())
	stride.flank_step_plan = {"chase": true, "plans_turn": true}
	assert(stride._active_flank_is_current(head + moved),
		"Crossing E/NE should keep a clearance step aimed along the same bearing")
	assert(not stride._active_flank_is_current(head - moved),
		"Crossing behind the boss should replan at the next support")
	stride.flank_request.clear()
	stride.flank_step_plan.clear()
	print("STRIDE_CLEARANCE_BEARING_PASS")
	return true


func _empty_retreat_rechecks_cancelled_turn() -> bool:
	var stride = room.stride
	stride.state = stride.State.RETREAT
	stride.retreat_cells.clear()
	stride.turn_reseat = true
	stride.pursue_player = true
	stride.response_started_tick = Engine.get_physics_frames() - 1
	stride.response_motion_tick = Engine.get_physics_frames()
	var target: Vector2 = stride._head() - Vector2.from_angle(stride.direction * PI / 4.0) * 80.0
	hero.global_position = target
	stride._update_wanted()
	assert(stride._both_planted() and stride._player_needs_turn())
	var turn_at_landing := func(_budget: Callable) -> Dictionary:
		await physics_frame
		return {}
	stride._route_query(["footed_turn", "empty retreat test"], turn_at_landing)
	assert(stride.route_pending)
	stride._tick_footing_retreat(1.0 / Engine.physics_ticks_per_second)
	assert(stride.state == stride.State.RETREAT and stride.turn_reseat,
		"The landing must retain its turn intent while a query is pending")
	stride._poll_route_requests(Vector2.INF)
	assert(not stride.route_pending)
	stride.pursue_player = false
	stride._tick_footing_retreat(1.0 / Engine.physics_ticks_per_second)
	assert(stride.state == stride.State.IDLE and not stride.turn_reseat,
		"A cancelled query must release the exhausted retreat state")
	print("STRIDE_RETREAT_CANCEL_PASS")
	return true


func _rear_target_releases_attack_settle() -> bool:
	var stride = room.stride
	var saved: Dictionary = stride.art.footing_snapshot()
	var head: Vector2 = stride._head()
	for sector in 8:
		if stride._heading_distance(stride.direction, sector) < 2:
			continue
		var point := head + Vector2.from_angle(sector * TAU / 8.0) * 100.0
		if not room.combat._inside(point) or not room.combat.body_fits(point, room.combat.player_radius):
			continue
		hero.global_position = point
		if stride._opening_player_clearance(point, stride._section_positions()) <= 0.0:
			continue
		var cooldown: float = room.skills.available_at
		stride.resume_skill(stride.origin, stride.direction, 0.0, stride.pins.duplicate(), 2.0, saved)
		assert(stride.state == stride.State.IDLE and stride.retry_left == 0.0)
		assert(room.skills.available_at == cooldown)
		print("STRIDE_FLANK_RELEASE_PASS")
		return true
	return false
