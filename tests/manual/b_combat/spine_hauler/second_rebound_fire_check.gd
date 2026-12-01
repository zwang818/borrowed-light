extends "second_claw_check.gd"

# Move the actual Valve4 only in this harness to reproduce neighboring first contacts.
const VALVE_OFFSETS := [Vector2(105, 36), Vector2(35, 20), Vector2.ZERO]
var title := Label.new()
var valve: Node2D
var default_valve := Vector2.ZERO


func run() -> void:
	create_timer(55.0, true, false, true).timeout.connect(func(): quit(1))
	room = SECOND.instantiate()
	room.preview_legacy_combat = true
	root.add_child(room)
	current_scene = room
	assert(await until(func(): return room.ready_for_input))
	hero = room.hero
	fight = room.combat
	claw = room.combat.opening_claw
	room.set_process(false)
	room.panel.hide()
	room.camera.position_smoothing_enabled = false
	var overlay := CanvasLayer.new()
	root.add_child(overlay)
	overlay.layer = 51
	title.position = Vector2(24, 20)
	title.add_theme_font_size_override("font_size", 23)
	title.add_theme_constant_override("outline_size", 7)
	overlay.add_child(title)
	valve = room.covers[-1].get_parent().get_parent()
	default_valve = valve.position
	for index in 3:
		if not await run_rebound(index):
			quit(1)
			return
	if DisplayServer.get_name() == "headless" and not await check_sockets_and_reset():
		quit(1)
		return
	print("REBOUND_FIRE_PASS")
	quit()


func run_rebound(index: int) -> bool:
	var expected := 34 + index
	var opener = room.combat.opening_claw
	valve.position = default_valve + room.second.global_transform.basis_xform(VALVE_OFFSETS[index])
	await frames(2)
	prepare(room.second.to_global(Vector2(-325, 85)))
	room.camera.position = room.second.to_global(Vector2(52, 35))
	room.camera.zoom = Vector2.ONE * 0.9
	room.camera.offset = Vector2.ZERO
	room.camera.reset_smoothing()
	title.text = "F%d · 等待重爪" % expected
	print("CLIP_BEGIN %d" % Engine.get_process_frames())
	assert(await until(func(): return opener.frame == 1, 12))
	assert(room.entry_frame == 170 and room.stage == room.Stage.COMBAT and hero.controls_enabled)
	assert(await until(func(): return opener.blocked, 130))
	print("REBOUND_LIVE requested %d actual %d branch %d collider %s" % [expected, opener.stopped_frame, opener.rebound_branch, opener.blocked_by])
	assert(opener.stopped_frame == expected and opener.rebound_branch == expected and opener.rebound_frame == 1)
	assert(opener.blocked_by == valve.get_node("Body") and opener.wall_impacts == 1 and opener.contacts == 0)
	assert(hero.health == hero.max_health and opener.wall_sparks.global_position.is_equal_approx(opener.block_point))
	assert(opener.body.texture.resource_path.ends_with("F%d/body/%s.png" % [expected, opener.clip]))
	var stopped_teeth: PackedVector2Array = opener._rebound_teeth(1) if opener.impact_pose == 0 \
		else opener._local_teeth(opener.impact_pose)
	assert(opener.to_global(opener._contact_mount(stopped_teeth) + opener.rebound_shift) \
		.distance_to(opener.impact_center) <= 0.01)
	var impact: Vector2 = opener.block_point
	var direction: String = opener.clip
	title.text = "F%d 初次撞阀 · %s · 小一 %d/%d" % [opener.stopped_frame, direction, hero.health, hero.max_health]
	await frames(13)
	assert(opener.wall_sparks.global_position.is_equal_approx(impact) and opener.wall_impacts == 1)
	var fire_stance := Vector2(-275, 5) if index == 0 else Vector2(-325, -35)
	await approach(room.second.to_global(fire_stance), true)
	assert(await until(func(): return room.combat.state != FIGHT.Step.OPENING_CLAW, 120))
	assert(opener.rebound_frame == 23 and opener.hurtbox.collision_layer == 0 and not opener.wall_sparks.visible)
	var finished_route: Curve2D = opener.recovered_route()
	assert(room.boss.parts[0].global_position.distance_to(finished_route.get_point_position(finished_route.point_count - 1)) <= 1.0)
	assert(room.boss.visual.has_recovered_mouth() and room.boss.visual.active_skin[0].atlas == room.boss.visual.RECOVERY_SKIN)
	assert(opener.scratches.all(func(points): return points.is_empty()))
	assert(await until(func(): return fight.state == FIGHT.Step.FIRE, 360), "The natural AI should choose fire after Xiaoyi leaves cover")
	title.text = "F%d 回弹收爪后 · AI 选出吐火" % expected
	assert(await until(func(): return fight.age >= 0.76, 80))
	var mouth = room.boss.visual
	assert(fight.state == FIGHT.Step.FIRE and mouth.fire_core.visible)
	var warm: Vector2 = mouth.fire_core.global_position
	assert(await until(func(): return fight.fire_released, 9))
	var projectile = fight.fire.shot
	assert(is_instance_valid(projectile) and not mouth.fire_core.visible)
	var birth: Vector2 = projectile.global_position
	var lips: PackedVector2Array = mouth.mouth_edges()
	var delta := birth.distance_to(lips[0].lerp(lips[1], 0.5))
	assert(delta <= 1.0 and warm.distance_to(birth) < 1.0)
	var on_screen := root.get_canvas_transform() * birth
	print("FIRE_BIRTH F%d frame=%d pixel=%s midpoint_error=%.3f" % [expected, Engine.get_process_frames(), on_screen, delta])
	var sizes := PackedFloat32Array()
	for n in 4:
		sizes.append(projectile.get_node("Fireball").scale.x)
		if n < 3:
			await physics_frame
	assert(sizes[0] < sizes[1] and sizes[1] < sizes[2] and sizes[2] < sizes[3])
	await frames(6)
	assert(projectile.get_node("Fireball").scale.x > 6.99)
	assert(opener.wall_impacts == 1 and hero.health == hero.max_health)
	print("REBOUND_CASE_PASS F%d dir=%s health=%d next=FIRE growth=%s" % [expected, direction, hero.health, sizes])
	await frames(12)
	print("CLIP_END %d" % Engine.get_process_frames())
	return true


func check_sockets_and_reset() -> bool:
	var opener = room.combat.opening_claw
	var mouth = room.boss.visual
	var canvas: Transform2D = opener.recovery_canvas()
	for index in 8:
		var name: String = opener.DIRECTIONS.data.directions_clockwise[index]
		var axis := Vector2.from_angle(index * PI / 4.0)
		mouth.bind_recovered(canvas, name)
		fight._enter(FIGHT.Step.REST)
		mouth.sync_fire_head(axis)
		var rest: PackedVector2Array = mouth.mouth_edges()
		fight._enter(FIGHT.Step.FIRE)
		fight.age = 0.80
		mouth.sync_fire_head(axis)
		var open: PackedVector2Array = mouth.mouth_edges()
		assert(open[0].is_finite() and open[1].is_finite() and open[0].distance_to(open[1]) > rest[0].distance_to(rest[1]))
		assert(fight.fire_origin().is_equal_approx(open[0].lerp(open[1], 0.5)))
		var previous_height := INF
		for number in [34, 35, 36]:
			var first: Dictionary = opener.REBOUND.data.branches[str(number)].tracks[name][0]
			var expected: Array = opener.DIRECTIONS.data.tracks[name][number - 1].teeth
			for i in 3:
				var p: Array = first.teeth_local[i]
				assert(Vector2(p[0], p[1]).distance_to(Vector2(expected[i][0], expected[i][1])) < 0.02)
			assert(float(first.height) < previous_height)
			previous_height = float(first.height)
	key(KEY_R)
	assert(opener.frame == 1 and opener.wall_impacts == 0 and not opener.wall_sparks.visible)
	assert(not mouth.fire_core.visible and fight.fire.shot == null and fight.fire.patches.is_empty())
	var inner: Vector2 = room.second.to_global(Vector2(65, 100))
	var beyond: Vector2 = room.second.to_global(Vector2(16, 100))
	var expected_wall := fight.cast_wall(inner, beyond)
	assert(expected_wall.get("collider") == valve.get_node("Body"))
	fight.fire.launch(beyond, inner.direction_to(beyond), true, inner)
	assert(fight.fire.shot == null and fight.fire.patches.size() == 1)
	assert(fight.fire.last_terminal == &"wall" and fight.fire.last_impact.is_equal_approx(expected_wall.position))
	key(KEY_R)
	assert(fight.fire.patches.is_empty() and not mouth.fire_core.visible)
	print("MOUTH_AND_RETRY_PASS eight jaw poses, 24 branch joins, first wall and reset")
	return true
