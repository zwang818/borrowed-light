extends "second_claw_check.gd"

var caption := Label.new()


func run() -> void:
	create_timer(20.0, true, false, true).timeout.connect(func(): quit(1))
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
	overlay.layer = 40
	root.add_child(overlay)
	caption.position = Vector2(24, 20)
	caption.add_theme_font_size_override("font_size", 23)
	caption.add_theme_constant_override("outline_size", 6)
	overlay.add_child(caption)
	if not await change_side():
		quit(1)
		return
	if not await adjust_reach():
		quit(1)
		return
	print("SECOND_CLAW_AIM_PASS")
	quit()


func stance(local: Vector2, title: String) -> void:
	prepare(room.second.to_global(local))
	room.entry_frame = 164
	room.entry_time = (room.entry_frame - 1) / room.ENTRY.FPS
	room.entry.show_frame(room.entry_frame)
	room.camera.position = room.second.to_global(Vector2(324, 30))
	room.camera.zoom = Vector2.ONE * 0.94
	room.camera.offset = Vector2.ZERO
	room.camera.reset_smoothing()
	caption.text = title
	print("CLIP_BEGIN %d" % Engine.get_process_frames())


func change_side() -> bool:
	stance(Vector2(365, 70), "撑爪前换边，撑爪后再绕回")
	var opener = room.combat.opening_claw
	assert(await until(func(): return opener.frame == 6, 100))
	var first: String = opener.clip
	var transition := [false]
	var observe_turn := func():
		var weighted := 0
		for layer in opener.turn_layers.values():
			if layer.visible and layer.modulate.a > 0.05 and layer.modulate.a < 0.95:
				weighted += 1
		transition[0] = transition[0] or weighted >= 2
	physics_frame.connect(observe_turn)
	await approach(room.second.to_global(Vector2(457, 70)), true)
	physics_frame.disconnect(observe_turn)
	assert(opener.frame < opener.BRACE_FRAME and opener.clip != first)
	assert(transition[0], "The outgoing and incoming poses overlap during the short turn")
	assert(await until(func(): return opener.frame == opener.BRACE_FRAME, 75))
	assert(opener.turn_from.is_empty() and opener.body.visible)
	var planted: Transform2D = opener.global_transform
	var facing: String = opener.clip
	hero.sprint_window_focused = true
	await approach(room.second.to_global(Vector2(388, 70)), true)
	var feet: Vector2 = room.second.to_local(hero.global_position)
	assert(opener.frame < opener.lock_frame and feet.x < room.second.to_local(opener.world_origin).x,
		"Crossed back before lock at frame %d, foot %s" % [opener.frame, feet])
	assert(await until(func(): return opener.locked, 55))
	assert(opener.clip == facing and opener.global_transform.is_equal_approx(planted))
	print("CLAW_RETARGET_SECTOR_PASS %s -> %s before frame %d, holds after crossing back" % [first, facing, opener.BRACE_FRAME])
	await frames(30)
	print("CLIP_END %d" % Engine.get_process_frames())
	return true


func adjust_reach() -> bool:
	stance(Vector2(235, 125), "支撑爪踩稳，钩齿修正后锁点")
	var opener = room.combat.opening_claw
	assert(await until(func(): return opener.frame == opener.BRACE_FRAME, 140))
	var planted: Transform2D = opener.global_transform
	var facing: String = opener.clip
	var goal: Vector2 = hero.global_position - room.second.global_transform.y.normalized() * 26.0
	await approach(goal)
	assert(opener.frame < opener.lock_frame)
	assert(await until(func(): return opener.locked, 40))
	assert(opener.clip == facing and opener.global_transform.is_equal_approx(planted))
	var tip_shift: Vector2 = opener._pose_aim(opener.contact_frame)
	assert(tip_shift.length() <= opener.AIM_REACH)
	if opener.aimed_body.visible:
		assert(opener.aimed_body.transform.is_equal_approx(opener.body.transform))
		assert(opener.aimed_body.region_rect == opener.body.region_rect)
	var locked: Vector2 = opener.landing
	var teeth: PackedVector2Array = opener.tooth_world_points(opener.contact_frame)
	await approach(goal - room.second.global_transform.y.normalized() * 49.0, true)
	assert(opener.clip == facing and opener.global_transform.is_equal_approx(planted) and hero.health == hero.max_health,
		"Locked pose and safe dodge at frame %d, health %d" % [opener.frame, hero.health])
	for i in 3:
		assert(teeth[i].is_equal_approx(opener.tooth_world_points(opener.contact_frame)[i]))
	print("CLAW_RETARGET_TIP_PASS correction %.1f px, held all three locked hooks" % tip_shift.length())
	await frames(12)
	print("CLIP_END %d" % Engine.get_process_frames())
	return true
