extends SceneTree

const ROOM := preload("res://tests/manual/b_combat/spine_hauler/spine_hauler_boss_room.tscn")
const INPUTS := ["move_right", "move_left", "move_down", "move_up"]
var room
var boss
var hero
var failed := false


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> bool:
	if not ok:
		printerr("HEAVY_TAIL_FAIL ", label)
		failed = true
		quit(1)
	return ok


func until(test: Callable, limit := 900) -> bool:
	for i in range(limit):
		if test.call():
			return true
		await physics_frame
	return false


func walk(target: Vector2, frames: int, sprint := false) -> bool:
	if sprint:
		Input.action_press("b_sprint")
	for i in range(frames):
		var offset: Vector2 = target - hero.global_position
		if offset.length() < 5.0:
			break
		for action in INPUTS:
			Input.action_release(action)
		var direction := offset.normalized()
		Input.action_press(INPUTS[0 if direction.x >= 0.0 else 1], absf(direction.x))
		Input.action_press(INPUTS[2 if direction.y >= 0.0 else 3], absf(direction.y))
		await physics_frame
	for action in INPUTS:
		Input.action_release(action)
	Input.action_release("b_sprint")
	return hero.global_position.distance_to(target) < 7.0


func begin_attack(pass_index: int) -> bool:
	return await until(func(): return boss.phase == boss.Phase.WINDUP and boss.attack_is_tail and boss.rail_passes == pass_index)


func threatened_in_gap(side: float) -> Vector2:
	for i in range(42, 57):
		var point: Vector2 = boss.heavy.contact(boss.heavy.poses[i])
		var local: Vector2 = room.gate.to_local(point)
		if absf(local.x - side * 390.0) > 67.0 or not (22.0 < local.y and local.y < 58.0):
			continue
		for area in boss.heavy.outline:
			if boss.heavy.contains(area, point):
				return point
	return Vector2.INF


func warned(polygons: Array, point: Vector2, margin := 0.0) -> bool:
	return polygons.any(func(area): return boss.heavy.contains(area, point, margin))


func verify_occlusion(full_sweep: Array) -> bool:
	var gate: Node2D = room.gate
	var valve: Node2D = room.map.get_node("Covers/Valve0")
	valve.position = Vector2(-456, 59)
	valve.scale = Vector2(0.25, 0.25)
	room.map.cover.set_deferred("collision_layer", 1)
	var behind_valve := gate.to_global(Vector2(-470, 38))
	hero.global_position = behind_valve
	if not check(await begin_attack(0), "the stationary valve allows a shorter legal sweep"):
		return false
	if not check(warned(full_sweep, behind_valve, boss.foot_radius)
			and not warned(boss.heavy.outline, behind_valve, boss.foot_radius)
			and absf(rad_to_deg(boss.heavy.turn)) < 125.0, "the actual valve removes coverage from the warning"):
		return false
	var space := room.map.get_world_2d().direct_space_state as PhysicsDirectSpaceState2D
	var valve_ray := PhysicsRayQueryParameters2D.create(boss.heavy.pivot, behind_valve, 1)
	if not check(space.intersect_ray(valve_ray).get("collider") == room.map.cover, "the protection comes from the valve collider"):
		return false
	if not check(await until(func(): return boss.phase == boss.Phase.TAIL_HOLD, 80)
			and hero.health == hero.max_health, "standing behind the valve stays safe for the entire sweep"):
		return false
	for location in [Vector2(-250, 253), Vector2(-266, 21)]:
		var test_patch := PackedVector2Array()
		for offset in [Vector2(-3, -3), Vector2(3, -3), Vector2(3, 3), Vector2(-3, 3)]:
			test_patch.append(gate.to_global(location + offset))
		hero.global_position = gate.to_global(location)
		var ray := PhysicsRayQueryParameters2D.create(boss.heavy.pivot, hero.global_position, 1)
		if not check(not space.intersect_ray(ray).is_empty() and boss.heavy.clipped(test_patch).is_empty(),
				"rails and pipe bundles clip the same visibility polygon"):
			return false
		boss.attack_spent = false
		boss._sweep_hit([test_patch])
		if not check(not boss.attack_spent and hero.health == hero.max_health,
				"wall and pipe faces also block the real contact check"):
			return false
	print("HEAVY_OCCLUSION_PASS valve shrinks the real sweep to %.0f degrees; wall and pipe both clip coverage and block damage"
		% absf(rad_to_deg(boss.heavy.turn)))
	return true


func run() -> void:
	create_timer(63.0, true, false, true).timeout.connect(func(): quit(2))
	room = ROOM.instantiate()
	root.add_child(room)
	current_scene = room
	if not await until(func(): return room.ready_for_input):
		quit(1)
		return
	boss = room.boss
	hero = room.hero
	var gate: Node2D = room.gate
	hero.global_position = gate.to_global(Vector2(8, 171))
	if not check(await begin_attack(0), "left windup"):
		return
	var left_danger := threatened_in_gap(-1.0)
	if not check(left_danger.is_finite(), "left forecast covers the flank crossing"):
		return
	hero.global_position = left_danger
	var original_x: float = gate.to_local(left_danger).x
	var locked: Array = boss.heavy.outline.duplicate(true)
	var original_pivot: Vector2 = boss.heavy.pivot
	var actual_angle: float = boss.heavy.turn
	print("RECORD_LEFT ", Engine.get_process_frames())
	for i in range(4):
		await physics_frame
	# Walk the nearest opening with the actual player movement and collisions.
	if not check(await walk(gate.to_global(Vector2(original_x, -64)), 49), "nearest-gap escape with ordinary speed"):
		return
	if not check(hero.health == hero.max_health and boss.heavy.outline == locked and boss.heavy.pivot == original_pivot
			and boss.heavy.turn == actual_angle, "player moves out while the preview stays locked"):
		return
	if not check(await until(func(): return boss.blocked_crossing == 0 and not boss._scrap_shape.disabled, 76),
			"hit beat, then exactly one solid scrap pile"):
		return
	print("RECORD_BLOCK ", Engine.get_process_frames())
	if not check(not await walk(gate.to_global(Vector2(original_x, 20)), 21, true), "the same crossing now blocks the character"):
		return
	if not check(await walk(gate.to_global(Vector2(original_x, -69)), 22, true), "step back from debris"):
		return
	if not check(await walk(gate.to_global(Vector2(0, -69)), 125, true)
			and await walk(gate.to_global(Vector2(0, 68)), 45, true), "change route through the other crossing"):
		return
	print("RECORD_DETOUR ", Engine.get_process_frames())
	hero.global_position = gate.to_global(Vector2(0, 165))
	if not check(await begin_attack(1), "right windup on the next lap"):
		return
	var right_danger := threatened_in_gap(1.0)
	if not check(right_danger.is_finite(), "right forecast covers the mirrored crossing"):
		return
	hero.global_position = right_danger
	print("RECORD_RIGHT ", Engine.get_process_frames())
	if not check(await until(func(): return hero.health < hero.max_health, 72), "waiting in the sweep gets hit"):
		return
	if not check(hero.health == hero.max_health - 2 and boss.attack_spent, "one contact takes two health"):
		return
	# Remove normal i-frames to make the attack-instance limit observable.
	while boss.phase == boss.Phase.TAIL:
		hero.invulnerability_remaining = 0.0
		await physics_frame
	if not check(hero.health == hero.max_health - 2 and boss.phase == boss.Phase.TAIL_HOLD,
			"remaining sweep samples cannot hit again without i-frames"):
		return
	var end_pose: Vector2 = boss.parts[-1].global_position
	var held := 0
	while boss.phase == boss.Phase.TAIL_HOLD:
		if not check(boss.parts[-1].global_position.is_equal_approx(end_pose), "brush stays at contact during recovery"):
			return
		held += 1
		await physics_frame
	if not check(absf(held / float(Engine.physics_ticks_per_second) - 0.75) <= 0.035,
			"frozen recovery lasts 0.75 seconds"):
		return
	print("RECORD_RIGHT_END ", Engine.get_process_frames())
	if not check(boss._scrap_left > 0.0, "debris survives into recovery"):
		return
	var retry := InputEventKey.new()
	retry.physical_keycode = KEY_R
	retry.pressed = true
	room._unhandled_input(retry)
	await process_frame
	if not check(boss.heavy.outline.is_empty() and boss.heavy.slices.is_empty() and boss.blocked_crossing < 0
			and boss._scrap_shape.disabled and room.camera.offset == Vector2.ZERO and hero.health == hero.max_health
			and boss.visual.brush_trail.is_empty() and not boss.visual.brush_sparks.visible,
			"R clears the sweep, debris, camera and damage"):
		return
	print("HEAVY_TAIL_PASS real escape, solid single-gap detour, both signs, one 2 HP contact, 0.75 s hold, R cleanup")
	if not OS.get_cmdline_user_args().has("--record") and not await verify_occlusion(locked):
		return
	quit()
