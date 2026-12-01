extends "second_suction_check.gd"


func run() -> void:
	create_timer(40.0, true, false, true).timeout.connect(func(): quit(1))
	assert(await open_room())
	room._restart_at(room.Stage.COMBAT)
	room.set_physics_process(false)
	await physics_frame
	var valve: CollisionPolygon2D = room.covers[1]
	var body := valve.get_parent() as StaticBody2D
	var original_layer := body.collision_layer
	var original_mask := body.collision_mask
	var center: Vector2 = room._valve_center(valve)
	var along := valve.to_global(valve.polygon[0]).direction_to(valve.to_global(valve.polygon[1]))
	var from := center - along * 43.0
	var to := center + along * 43.0
	var wall: Dictionary = room.skills.space.wall_sweep(from, to, 1.5)
	assert(room.is_breakable_valve2_wall(wall))
	assert(not room.is_breakable_valve2_wall({"collider": room.covers[0].get_parent()}))
	assert(room.skills.space.first_cover(from, to) == valve and room._blocking_valve(from, to) == valve)
	var fixture: Node2D = room.valve_art(&"Valve2")
	var scraps := fixture.get_parent().get_node("BrokenValve2") as Node2D
	assert(fixture.visible and not scraps.visible)

	assert(room.break_valve2_from_dash(wall))
	assert(room.valve2_broken and not room.break_valve2_from_dash(wall))
	assert(room.valve2_impact.is_equal_approx(wall.point))
	assert(room._blocking_valve(from, to) == null)
	assert(not fixture.visible and scraps.visible)
	assert(await until(func(): return valve.disabled and room.combat.cast_wall(from, to).is_empty()))
	assert(body.collision_layer == 0 and body.collision_mask == 0)
	assert(room.skills.space.first_cover(from, to) == null)
	assert(room.skills.space.wall_sweep(from, to, 1.5).is_empty())
	assert(room.skills.space.claw_wall(Vector3(from.x, from.y, 0.0),
		Vector3(to.x, to.y, 0.0), 1.5, 1.0).is_empty())
	assert(room.combat.body_fits(center, 1.5))
	var head_radius: float = room.boss.parts[0].radius
	assert(room.combat.body_fits(center, head_radius))
	assert(room.skills.space.wall_sweep(from, to, head_radius).is_empty())
	assert(room.covers[0].get_parent().collision_layer == original_layer and room.cover_is_live(room.covers[0]))
	assert(not room.combat.body_fits(room.second.to_global(Vector2(140.0, 360.0)), room.combat.player_radius))

	room._restart_at(room.Stage.COMBAT)
	assert(await until(func(): return not valve.disabled and room.skills.space.first_cover(from, to) == valve))
	assert(not room.valve2_broken and room.valve2_impact == Vector2.INF)
	assert(body.collision_layer == original_layer and body.collision_mask == original_mask)
	assert(fixture.visible and not scraps.visible)
	# A retry before deferred collider removal must not let an old break
	# unlink the newly restored trap.
	assert(room.break_valve2_from_dash(wall))
	room._restart_at(room.Stage.COMBAT)
	await physics_frame
	assert(not room.valve2_broken and not valve.disabled and body.collision_layer == original_layer)
	assert(await check_suction_cover(valve, center))
	print("VALVE2_STATE_PASS one_shot=true body_layer=", original_layer,
		" physical_passage=true no_cover=true checkpoint_restored=true same_tick_retry=true suction_cover=true")
	room.queue_free()
	await process_frame
	quit()


func check_suction_cover(valve: CollisionPolygon2D, center: Vector2) -> bool:
	room._restart_at(room.Stage.SUCTION)
	var downwind: Vector2 = room.intake.direction_to(center)
	for distance: float in [42.0, 58.0, 85.0, 105.0]:
		for across: float in [0.0, -12.0, 12.0, -24.0, 24.0]:
			var feet := center + downwind * distance + downwind.orthogonal() * across
			if not room.combat.body_fits(feet, room.combat.player_radius):
				continue
			if room._blocking_valve(room.intake, feet) != valve:
				continue
			hero.global_position = feet
			room.stage_age = 4.5
			room.set_physics_process(true)
			await frames(5)
			return room.sheltered and room.pull.is_zero_approx() and hero.global_position.distance_to(feet) < 0.1
	return false
