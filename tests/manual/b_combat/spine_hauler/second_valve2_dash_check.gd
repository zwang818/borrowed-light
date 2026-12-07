extends "second_suction_check.gd"

const BOSS_AT := Vector2(-172.0, 0.0)
const PLAYER_AT := Vector2(75.0, 0.0)
const EXIT_AT := Vector2(-58.0, 0.0)


func run() -> void:
	create_timer(75.0, true, false, true).timeout.connect(func(): quit(1))
	assert(await open_room())
	room._restart_at(room.Stage.COMBAT)
	var stride = room.stride
	var skills = room.skills
	assert(await until(func(): return skills.combat_released, 1000))
	assert(room.combat.health_bar.visible and skills.hurtboxes[0].collision_layer == 4)

	room.set_physics_process(false)
	var valve: CollisionPolygon2D = room.covers[1]
	var center: Vector2 = room._valve_center(valve)
	var intact_outline := valve.global_transform * valve.polygon
	var entry := center + PLAYER_AT
	var exit := center + EXIT_AT
	assert(room.combat.body_fits(entry, room.combat.player_radius))
	assert(room.combat.body_fits(exit, room.combat.player_radius))
	assert(room.is_breakable_valve2_wall(room.combat.cast_wall(entry, exit)))
	hero.global_position = entry
	stride._clear_route_queries()
	stride.direction = 0
	stride.wanted = 0
	stride.origin = center + BOSS_AT
	stride._enter_idle()
	assert(stride._both_planted() and stride.stance_fits(stride.art.presented_pose, stride.art.global_transform))
	assert(skills.try_start(skills.Skill.DASH, true))
	assert(not room.valve2_broken and not valve.disabled and skills.active == skills.Skill.NONE)
	assert(room.is_breakable_valve2_wall(room.combat.cast_wall(entry, exit)))

	room.set_physics_process(true)
	assert(await until(func(): return skills.active != skills.Skill.NONE, 220))
	assert(skills.active == skills.Skill.DASH)
	assert(not room.valve2_broken and skills.ground_telegraph.has_warning())
	assert(await until(func(): return room.valve2_broken, 160))
	assert(skills.dash_stop.frame == 15 and skills.dash_stop.wall_hit.section == 0)
	assert(skills.frame == skills.DASH_BRAKE_FRAME and hero.health == hero.max_health)
	assert(not skills.ground_telegraph.has_warning() and stride._hull_fits(skills.hull, false))
	var point: Vector2 = skills.dash_stop.wall_hit.point
	assert(room.valve2_impact == point)
	print("VALVE2_DASH_HIT_PASS active_frame=", skills.dash_stop.frame, " point=", point, " HP=", hero.health)
	assert(await until(func(): return skills.counter_kind == &"valve2", 120))
	var opened := Engine.get_physics_frames()
	assert(is_equal_approx(skills.counter_remaining, 2.20) and skills.copper_core.solid)
	assert(await until(func(): return skills.counter_remaining <= 0.0, 134))
	assert(absi(Engine.get_physics_frames() - opened - 132) <= 1 and not skills.copper_core.solid)
	assert(await until(func(): return skills.active == skills.Skill.NONE, 120))
	assert(stride._both_planted() and stride._hull_fits(stride._section_positions(), false))
	assert(valve.disabled and room.combat.cast_wall(entry, exit).is_empty())
	assert(room.combat.body_fits(center, room.combat.player_radius))

	room.set_physics_process(false)
	Input.action_press(&"move_left")
	var crossed := await until(func(): return _crossed_valve(intact_outline, center), 150)
	Input.action_release(&"move_left")
	var feet: Vector2 = room.runner.feet.global_position
	assert(crossed, "Expected to walk through Valve2's gap. Reached %s." % [feet - center])
	print("VALVE2_DASH_PASSAGE_PASS exit=", feet - center)
	room.set_physics_process(true)
	key(KEY_R)
	assert(await until(func(): return not room.valve2_broken and not valve.disabled, 8))
	assert(room.valve_art(&"Valve2").visible and room.is_breakable_valve2_wall(room.combat.cast_wall(entry, exit)))
	assert(stride.opening_active and not skills.combat_released and not room.combat.health_bar.visible)
	print("SECOND_VALVE2_DASH_PASS")
	quit()


func _crossed_valve(outline: PackedVector2Array, center: Vector2) -> bool:
	var feet: Vector2 = room.runner.feet.global_position
	if feet.x >= center.x or Geometry2D.is_point_in_polygon(feet, outline):
		return false
	var radius: float = room.combat.player_radius
	for i in outline.size():
		var edge := Geometry2D.get_closest_point_to_segment(feet, outline[i], outline[(i + 1) % outline.size()])
		if edge.distance_squared_to(feet) <= radius * radius:
			return false
	return true
