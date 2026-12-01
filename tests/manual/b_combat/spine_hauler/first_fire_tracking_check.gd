extends "first_encounter_check.gd"

var caption := Label.new()
var health_readout := Label.new()


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	run.call_deferred()


func run() -> void:
	create_timer(30.0, true, false, true).timeout.connect(func(): quit(1))
	room = ROOM.instantiate()
	root.add_child(room)
	current_scene = room
	assert(await until(func(): return room.ready_for_input))
	hero = room.hero
	fight = room.boss.first_fight
	room.set_process(false)
	room.panel.hide()
	room.camera.position = fight.to_global(Vector2(301, 62))
	room.camera.zoom = Vector2.ONE * 0.84
	var slate := CanvasLayer.new()
	slate.layer = 50
	root.add_child(slate)
	caption.position = Vector2(24, 24)
	caption.add_theme_font_size_override("font_size", 22)
	caption.add_theme_constant_override("outline_size", 6)
	slate.add_child(caption)
	health_readout.position = Vector2(24, 56)
	health_readout.add_theme_constant_override("outline_size", 5)
	slate.add_child(health_readout)
	hero.health_changed.connect(_show_health)
	fight.recovery_seconds = 6.0
	fight.set_seals(true)
	fight.vulnerable = true
	fight.broken = true
	fight.health = fight.combat_health
	room.boss._enter_phase(BOSS.Phase.WATCH)
	room.boss.show()
	for scenario in [distant_drift, late_dodge, valve_cover]:
		if not await scenario.call():
			quit(1)
			return
	if DisplayServer.get_name() == "headless" and not await range_and_cone():
		quit(1)
		return
	print("HAULER_FIRE_TRACKING_PASS")
	quit()


func _show_health(current: int, maximum: int) -> void:
	health_readout.text = "小一耐久 %d/%d" % [current, maximum]


func prepare(head_y: float, player_at: Vector2, title: String) -> void:
	fight.clear_effects()
	var boss = room.boss
	boss.route = Curve2D.new()
	boss.route.add_point(fight.to_global(Vector2(1110.0, head_y)))
	boss.route.add_point(fight.to_global(Vector2(754.0, head_y)))
	boss.progress = boss.route.get_baked_length()
	boss._place_sections(true)
	stand(player_at.x, player_at.y)
	hero.controls_enabled = true
	hero.health = hero.max_health
	hero.invulnerability_remaining = 0.0
	_show_health(hero.health, hero.max_health)
	caption.text = title
	print("CLIP_BEGIN %s %d" % [title, Engine.get_process_frames()])
	fight._start_fire()


func released() -> void:
	assert(await until(func(): return fight.fire_released, 70))
	assert(is_equal_approx(fight.age, 0.80))
	assert(fight.fire.shot.global_position.distance_to(room.boss.visual.head_point("mouth")) < 0.5)
	assert(fight.fire.direction.dot(fight.fire_axis) > 0.99999)


func walk(direction: Vector2, strength := 1.0) -> void:
	release_movement()
	Input.action_press(MOVE[0 if direction.x > 0.0 else 1], absf(direction.x) * strength)
	Input.action_press(MOVE[2 if direction.y > 0.0 else 3], absf(direction.y) * strength)


func distant_drift() -> bool:
	prepare(106.0, Vector2(-145.0, 110.0), "01  远处慢速横移")
	await released()
	var fire := fight.fire
	var initial := fire.direction
	var from := fire.shot.global_position
	var previous := fire.direction
	var dt := 1.0 / Engine.physics_ticks_per_second
	var player_start := hero.global_position
	walk(fight.global_transform.y.normalized(), 0.76)
	while is_instance_valid(fire.shot) and not fire.tracking_locked:
		await physics_frame
		assert(absf(previous.angle_to(fire.direction)) <= deg_to_rad(fight.fireball_turn_rate_degrees) * dt + 0.00001)
		if fire.flight_age <= 0.20 + 0.00001:
			assert(absf(initial.angle_to(fire.direction)) < 0.00001)
			assert(absf(from.distance_to(fire.shot.global_position) - fight.fireball_speed * fire.flight_age) < 0.02)
		previous = fire.direction
	release_movement()
	assert(is_instance_valid(fire.shot) and hero.global_position.distance_to(player_start) > 15.0)
	assert(rad_to_deg(fire.turn_used) > 2.0 and rad_to_deg(fire.turn_used) <= 10.001)
	assert(fire.flight_age <= 0.85 + dt)
	var locked := fire.direction
	await frames(14)
	assert(fire.direction.is_equal_approx(locked))
	print("FIRE_DRIFT_PASS %.2f degrees, lock at %.3f s" % [rad_to_deg(fire.turn_used), fire.flight_age - 14.0 * dt])
	assert(await until(func(): return fire.last_impact.is_finite(), 175))
	await end_clip()
	return true


func late_dodge() -> bool:
	prepare(106.0, Vector2(170.0, 108.0), "02  近身横切 · 普通移动")
	await released()
	var fire := fight.fire
	assert(await until(func(): return fire.tracking_locked, 53))
	assert(is_instance_valid(fire.shot))
	var gap := fire.shot.global_position.distance_to(hero.global_position)
	assert(gap < fight.fireball_lock_distance and gap > fight.fireball_lock_distance - 12.0)
	var locked := fire.direction
	var lock_point := fire.shot.global_position
	var far := lock_point + locked * fire.remaining
	var wall := fight.cast_wall(lock_point, far)
	var expected := Vector2(wall.get("position", far))
	var sidestep := locked.orthogonal()
	if sidestep.dot(fight.global_transform.y) > 0.0:
		sidestep = -sidestep
	await approach(hero.global_position + sidestep * 73.0)
	assert(is_instance_valid(fire.shot) and hero.health == hero.max_health and fire.patches.is_empty())
	assert((hero.global_position - fire.shot.global_position).dot(locked) < -50.0)
	assert(await until(func(): return fire.last_impact.is_finite(), 175))
	assert(fire.last_terminal != &"player" and fire.patches.size() == 1 and fire.last_impact.distance_to(expected) < 0.08)
	assert(fire.last_impact.distance_to(hero.global_position) > fight.blast_radius and hero.health == hero.max_health)
	print("FIRE_LATE_DODGE_PASS lock gap %.1f px, blast %.1f px beyond player" % [gap, fire.last_impact.distance_to(hero.global_position)])
	await end_clip()
	return true


func valve_cover() -> bool:
	prepare(-42.0, Vector2(46.0, -20.0), "03  绕入阀体掩护")
	hero.sprint_window_focused = true
	assert(await until(func(): return fight.fire_locked, 45))
	await approach(fight.to_global(Vector2(46.0, 56.0)), true)
	var fire := fight.fire
	await approach(fight.to_global(Vector2(-57.0, 56.0)), true)
	assert(is_instance_valid(fire.shot) and not fire.tracking_locked and fire.turn_used > 0.0,
		"Clear beside the valve at %s after %.2f s, turning %.2f degrees" %
		[fight.to_local(hero.global_position), fire.flight_age, rad_to_deg(fire.turn_used)])
	await approach(fight.to_global(Vector2(-57.0, 12.0)), true)
	assert(is_instance_valid(fire.shot) and fire.tracking_locked)
	assert(fire.flight_age < 0.85 and fire.turn_used < deg_to_rad(10.0))
	var at := fire.shot.global_position
	assert(at.distance_to(hero.global_position) > fight.fireball_lock_distance)
	assert(fight.cast_wall(at, hero.global_position).get("collider") == room.boss.valve_body)
	var hit := fight.cast_wall(at, at + fire.direction * fire.remaining)
	assert(hit.get("collider") == room.boss.valve_body, "Locked direction still intersects the valve, got %s" % hit)
	assert(await until(func(): return fire.last_impact.is_finite(), 160))
	assert(fire.last_terminal == &"wall" and fire.last_impact.distance_to(hit.position) < 0.08)
	assert(hero.health == hero.max_health and fire.patches.size() == 1)
	print("FIRE_COVER_PASS valve contact %s" % fight.to_local(fire.last_impact))
	await end_clip()
	return true


func end_clip() -> void:
	await frames(57)
	print("CLIP_END %d" % Engine.get_process_frames())


func range_and_cone() -> bool:
	var fire := fight.fire
	fight.clear_effects()
	stand(470.0, -36.0)
	var launch_x := fight.far_line.position.x - 85.0
	var start := fight.to_global(Vector2(launch_x, 109.0))
	var direction := -fight.global_transform.x.normalized()
	fire.launch(start, direction)
	assert(await until(func(): return fire.turn_used > 0.0, 35))
	var locked := fire.direction
	stand(launch_x + 60.0, 116.0)
	await frames(2)
	assert(fire.tracking_locked and fire.direction.is_equal_approx(locked))
	stand(700.0, 66.0)
	await frames(4)
	assert(fire.direction.is_equal_approx(locked))
	stand(launch_x + 60.0, 116.0)
	assert(await until(func(): return fire.last_impact.is_finite(), 160))
	assert(fire.last_terminal == &"range" and fire.remaining < 0.01)
	assert(absf(fire.flight_age - fight.fireball_range / fight.fireball_speed) < 0.018)
	assert(fire.patches.size() == 1)
	print("FIRE_RANGE_CONE_PASS full path %.0f px, no reacquisition from behind" % fight.fireball_range)
	return true
