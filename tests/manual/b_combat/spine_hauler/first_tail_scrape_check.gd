extends "first_encounter_check.gd"

const SCRAPE := preload("first_tail_scrape.gd")

var caption: Label
var take := ""
var seen_step := -1
var visible_strikes := 0
var multi_sample := false
var middle_marks := 0
var previous_sample := 0
var first_turn := 0.0


func run() -> void:
	create_timer(60.0, true, false, true).timeout.connect(func(): quit(1))
	room = ROOM.instantiate()
	root.add_child(room)
	current_scene = room
	assert(await until(func(): return room.ready_for_input))
	hero = room.hero
	fight = room.boss.first_fight
	cut = room.first_encounter
	assert(fight.tail_scrape_atlas)
	key(KEY_F7)
	await start_walk()
	assert(await wait_for_armored_handoff())
	await verify_valve_break()
	_setup_caption()
	physics_frame.connect(_inspect)
	await watch_cycle(false, true)
	assert(await _check_fade())
	assert(await _reverse_and_retry())
	print("FIRST_TAIL_SCRAPE_PASS")
	quit()


func capture(name: String) -> void:
	if name == "tail_warning":
		first_turn = signf(room.boss.heavy.turn)
		_begin_take("first")


func _setup_caption() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 55
	root.add_child(layer)
	caption = Label.new()
	caption.position = Vector2(20, root.size.y - 36)
	caption.add_theme_font_override("font", room.FONT)
	caption.add_theme_font_size_override("font_size", 19)
	caption.add_theme_constant_override("outline_size", 6)
	layer.add_child(caption)
	caption.hide()


func _begin_take(name: String) -> void:
	var heavy = room.boss.heavy
	var bounds := Rect2(heavy.pivot, Vector2.ZERO)
	for polygon: PackedVector2Array in heavy.outline:
		for point in polygon:
			bounds = bounds.expand(point)
	for part in room.boss.parts:
		bounds = bounds.expand(part.global_position)
	bounds = bounds.expand(hero.global_position).grow(66.0)
	room.set_process(false)
	room.camera.position_smoothing_enabled = false
	room.camera.offset = Vector2.ZERO
	room.camera.global_position = bounds.get_center()
	room.camera.zoom = Vector2.ONE * minf(room.camera_zoom, minf(1110.0 / bounds.size.x, 605.0 / bounds.size.y))
	room.camera.force_update_scroll()
	take = name
	seen_step = -1
	visible_strikes = 0
	multi_sample = false
	middle_marks = 0
	previous_sample = 0
	caption.show()
	print("SCRAPE_TAKE ", take, " ", Engine.get_process_frames(), " turn=", rad_to_deg(heavy.turn))


func _inspect() -> void:
	if take.is_empty():
		return
	if fight.state != seen_step:
		seen_step = fight.state
		match seen_step:
			FIGHT.Step.TAIL_WARN:
				assert(fight.tail_fire.scrape == null and fight.tail_fire.burns.is_empty())
				caption.text = "尾齿预警 · 甲板范围"
				print("SCRAPE_WARN ", take, " ", Engine.get_process_frames())
			FIGHT.Step.TAIL_SWEEP:
				caption.text = "扫击 · 火星压住尾齿"
			FIGHT.Step.TAIL_HOLD:
				caption.text = "停尾 · 灼痕留在甲板"
				print("SCRAPE_HOLD ", take, " ", Engine.get_process_frames())
			FIGHT.Step.TAIL_RETRACT:
				caption.text = "收尾 · 地火继续燃烧"
	var scrape: SCRAPE = fight.tail_fire.scrape
	if fight.state != FIGHT.Step.TAIL_SWEEP or not is_instance_valid(scrape):
		return
	var heavy = room.boss.heavy
	assert(scrape.last_index == heavy.last_index)
	multi_sample = multi_sample or scrape.last_index - previous_sample > 1
	previous_sample = scrape.last_index
	if scrape.last_index < 45:
		middle_marks = maxi(middle_marks, scrape.marks.size())
	if scrape.contact.visible:
		visible_strikes += 1
		var index := scrape.last_index
		var at: Vector2 = heavy.contact(heavy.poses[index])
		var before: Vector2 = heavy.contact(heavy.poses[index - 1])
		assert(scrape.contact.global_position.distance_to(at) < 0.005)
		assert(scrape.contact.global_transform.x.normalized().dot(before.direction_to(at)) > 0.999)
		var frame := floori((scrape.age - scrape.contact_started_at) * 30.0)
		assert(scrape.contact.region_rect == scrape._frame(frame))


func _hold_track() -> SCRAPE:
	assert(fight.tail_fire.burns.size() == 1)
	var burn = fight.tail_fire.burns[0]
	var scrape: SCRAPE = burn.flames
	assert(is_instance_valid(scrape) and not scrape.contact.visible)
	assert(burn.floor == room.boss.heavy.outline and is_equal_approx(burn.left, fight.tail_burn_seconds))
	assert(visible_strikes > 5 and multi_sample and scrape.last_index == room.boss.heavy.SAMPLES)
	assert(middle_marks > 0 and scrape.marks.size() > middle_marks and scrape.embers.size() >= 6)
	for mark in scrape.marks:
		var center := Vector2.ZERO
		for point in mark.polygon:
			center += point / mark.polygon.size()
		assert(burn.floor.any(func(area): return Geometry2D.is_point_in_polygon(center, area)))
	for i in scrape.embers.size():
		var ember := scrape.embers[i]
		assert(ember.texture == SCRAPE.GROUND[i % SCRAPE.GROUND.size()] and is_zero_approx(ember.global_rotation))
		assert(burn.floor.any(func(area): return Geometry2D.is_point_in_polygon(ember.global_position, area)))
	print("SCRAPE_PATH_PASS ", take, " contact_frames=", visible_strikes,
		" marks=", scrape.marks.size(), " embers=", scrape.embers.size())
	return scrape


func _check_fade() -> bool:
	var scrape := _hold_track()
	var burn = fight.tail_fire.burns[0]
	var planted := scrape.embers[0].global_position
	var initial_mark: Vector2 = scrape.marks[0].polygon[0]
	var held_at := Engine.get_physics_frames()
	assert(await until(func(): return burn.left <= 0.20, 180))
	assert(not scrape.contact.visible and scrape.embers[0].global_position == planted)
	assert(scrape.marks[0].polygon[0] == initial_mark and scrape.global_transform.is_equal_approx(Transform2D.IDENTITY))
	assert(absf(scrape.modulate.a - burn.left / 0.38) < 0.001)
	caption.text = "灼痕和余火一起熄灭"
	print("SCRAPE_FADE ", take, " ", Engine.get_process_frames())
	assert(await until(func(): return fight.tail_fire.burns.is_empty(), 22))
	assert(absf((Engine.get_physics_frames() - held_at) / 60.0 - fight.tail_burn_seconds) <= 1.0 / 60.0)
	assert(not is_instance_valid(scrape) or not scrape.visible)
	await frames(21)
	print("SCRAPE_END ", take, " ", Engine.get_process_frames())
	take = ""
	return true


func _reverse_and_retry() -> bool:
	var boss = room.boss
	stand(815.0, -50.0)
	var found := false
	for lane: float in [-37.0, -12.0, 20.0, 66.0, 134.0, 174.0]:
		for head_x: float in [870.0, 1000.0, 1120.0, 670.0, 480.0]:
			for direction: float in [1.0, -1.0]:
				var route := Curve2D.new()
				route.add_point(fight.to_global(Vector2(head_x - direction * 480.0, lane)))
				route.add_point(fight.to_global(Vector2(head_x, lane)))
				var station := route.get_baked_length()
				if not fight._chassis_fits(route, station):
					continue
				boss.route = route
				boss.progress = station
				boss._place_sections(true)
				if fight._plan_tail(-first_turn):
					found = true
					break
			if found:
				break
		if found:
			break
	assert(found and signf(boss.heavy.turn) == -first_turn)
	fight._start_tail()
	_begin_take("reverse")
	assert(await wait_step(FIGHT.Step.TAIL_HOLD, 85))
	var scrape := _hold_track()
	var burn = fight.tail_fire.burns[0]
	await frames(27)
	assert(burn.left > 2.0 and is_instance_valid(scrape))
	print("SCRAPE_RETRY ", take, " ", Engine.get_process_frames())
	var camera_at: Vector2 = room.camera.global_position
	var zoom: Vector2 = room.camera.zoom
	key(KEY_R)
	room.camera.global_position = camera_at
	room.camera.zoom = zoom
	room.camera.force_update_scroll()
	assert_reset()
	assert(fight.tail_fire.scrape == null and fight.tail_fire.burns.is_empty() and fight.tail_fire.damage_left == 0.0)
	assert(not is_instance_valid(scrape) or not scrape.visible)
	seen_step = -1
	caption.text = "R 重试 · 火痕和伤害区清理"
	await frames(30)
	print("SCRAPE_END ", take, " ", Engine.get_process_frames())
	take = ""
	return true
