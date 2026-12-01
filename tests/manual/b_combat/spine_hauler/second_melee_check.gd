extends "second_skills_check.gd"


func run() -> void:
	create_timer(45.0, true, false, true).timeout.connect(func(): quit(1))
	assert(await open_room())
	stride = room.stride
	skills = room.skills
	room._restart_at(room.Stage.COMBAT)
	assert(await park())
	assert(await dash_into_new_wall())
	room._restart_at(room.Stage.COMBAT)
	assert(await park())
	assert(await dash_case(false))
	room._restart_at(room.Stage.COMBAT)
	assert(await park())
	assert(await dash_case(true))
	assert(death_count == 1)
	assert(await retry())
	assert(await cancel_pending_death())
	print("SECOND_MELEE_PASS")
	quit()


func dash_into_new_wall() -> bool:
	assert(pick(SKILLS.Skill.DASH))
	assert(await until(func(): return skills.frame == 8, 44))
	var start: Vector2 = skills.hull[0]
	var end: Vector2 = skills.dash_end
	var push := start.direction_to(end)
	assert(skills.ground_telegraph.has_warning() and start.distance_to(end) > 125.0)
	var wall := StaticBody2D.new()
	wall.collision_layer = 1
	wall.collision_mask = 0
	var collision := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(7, 170)
	collision.shape = rectangle
	wall.add_child(collision)
	wall.rotation = push.angle()
	wall.position = start.lerp(end, 0.49)
	root.add_child(wall)
	hero.global_position = start.lerp(end, 0.70)
	assert(await until(func(): return skills.frame >= SKILLS.DASH_BRAKE_FRAME, 110))
	assert(hero.health == hero.max_health and skills.last_melee_hit.is_empty())
	var head: Vector2 = skills.hull[0]
	assert(push.dot(head - wall.position) < 0.0)
	assert(not skills.ground_telegraph.has_warning())
	print("DASH_WALL_PASS HP=", hero.health, " head_before_wall=", push.dot(wall.position - head))
	wall.queue_free()
	await physics_frame
	return true


func cancel_pending_death() -> bool:
	var prior_scale := Engine.time_scale
	Engine.time_scale = 0.87
	var impact_count := [0]
	assert(room.apply_melee_hit(0, true, func(): impact_count[0] += 1))
	assert(is_equal_approx(Engine.time_scale, 0.05))
	assert(death_count == 2 and impact_count[0] == 1)
	assert(room.death_menu.page != room.MENUS.Page.DEATH)
	room._retry_checkpoint()
	assert(is_equal_approx(Engine.time_scale, 0.87))
	var deadline := Time.get_ticks_usec() + 460000
	while Time.get_ticks_usec() < deadline:
		await process_frame
	assert(room.death_menu.page != room.MENUS.Page.DEATH and not hero.is_dead)
	assert(death_count == 2 and impact_count[0] == 1)
	Engine.time_scale = prior_scale
	print("DASH_RETRY_TIMER_PASS restored=0.87 pending_menu_canceled=true")
	return true
