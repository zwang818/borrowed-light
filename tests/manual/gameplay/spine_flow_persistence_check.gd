extends SceneTree
const FLOW := preload("res://scenes/gameplay/spine_flow_state.gd")
const SAVE := preload("res://scenes/gameplay/journey_save.gd")
const PATH := "user://test_spine_flow_persistence.json"
var failures: Array[String] = []
func _initialize() -> void: call_deferred("run")
func check(value: bool, text: String) -> void:
	if not value:
		failures.append(text)
		printerr("FAIL: ",text)
func submit_blueprint(workshop: Node) -> void:
	workshop._try_interact()
	var submission = workshop.blueprint_submission
	check(paused and submission.visible and not workshop.inventory_panel.visible
		and submission._required_item == workshop.ITEMS.SCATTER_BLUEPRINT,
		"The workbench requests the saved scatter blueprint directly")
	check(submission._item_name.text == "散弹图纸"
		and submission._preview.texture == workshop.ITEMS.ITEMS[workshop.ITEMS.SCATTER_BLUEPRINT].image,
		"The confirmation displays the scatter blueprint artwork")
	submission._confirm.pressed.emit()
	check(paused and not submission.visible and workshop.visit_busy, "Confirming submission begins scatter assembly")

func run() -> void:
	var personal: Array = []
	for path in [SAVE.DEFAULT_PATH,"user://achievements.cfg","user://settings.cfg"]:
		personal.append(FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray())
	var state := FLOW.fresh()
	state.first_fall = true
	state.hatch_open = true
	state.scatter_blueprint = true
	state.room = "workshop"
	state.baseline = {"gate":true,"exit":false,"units":[{"id":"p2_sentry_01","health":0,"position":[3262.6,1290.5]}]}
	check(FLOW.save(PATH,{},state)==OK,"Extended journey writes through the original atomic save interface")
	var read := SAVE.read_save(PATH)
	check(read.spine_flow.room == "workshop" and not read.spine_flow.assembled
		and read.spine_flow.baseline.gate and read.spine_flow.baseline.units[0].health == 0
		and not read.get("scatter_unlocked", true), "Knowledge and room baseline persist before assembly")
	check(FLOW.sanitize({"assembled": true, "calibrated": false}).assembled
		and FLOW.sanitize({"calibrated": true}).assembled, "Older scatter progress converts to assembled")
	var old_ammo := FLOW.sanitize({"capacity": 4, "ammo": 4})
	check(old_ammo.capacity == 5 and old_ammo.ammo == 4,
		"Old saves gain five slots and keep the ammo they had")
	check(FLOW.sanitize({"capacity": 12, "ammo": 9}).ammo == 5,
		"Stored ammo above the current capacity is clamped")
	var title = load("res://scenes/main.tscn").instantiate()
	title.game_save_path = PATH
	title.settings_path = "user://test_spine_flow_settings.cfg"
	root.add_child(title)
	current_scene = title
	title._continue_journey()
	var until := Time.get_ticks_msec()+90000
	while Time.get_ticks_msec()<until:
		await process_frame
		if current_scene != null and current_scene.scene_file_path=="res://scenes/gameplay/spine_workshop_visit.tscn" and current_scene.visit_ready and not paused and not root.has_node("EntryLoading"): break
	check(current_scene.scene_file_path=="res://scenes/gameplay/spine_workshop_visit.tscn","Continue resumes the actual pending abdomen workshop, not the spine entrance")
	if current_scene.scene_file_path=="res://scenes/gameplay/spine_workshop_visit.tscn":
		var workshop = current_scene
		check(not workshop.player.scatter_unlocked, "Continuing to an unfinished workbench carries only the blueprint")
		check(workshop.game_menus.achievements.has("spine_hatch") and not workshop.game_menus.achievements.has("spine_scatter_assembled"),
			"The workshop restores the saved hatch milestone and leaves unfinished assembly locked")
		check(not workshop.pressure_panel.visible, "The workshop hides pressure before scatter assembly")
		var bench: Node2D = workshop.interaction_points[&"pulse_workbench"]
		var duct: Node2D = workshop.ducts[&"duct_arrival"].point
		workshop.player.velocity = Vector2.RIGHT * 100.0
		workshop.player.global_position = duct.global_position + Vector2(0, 36)
		workshop._process(0.0)
		check(duct.prompt_ready and workshop.interact_bg.visible
			and workshop.interact_label.text.ends_with("返回输能脊柱"), "The return duct prompt appears while moving")
		workshop.player.global_position = bench.global_position + Vector2(0, 36)
		workshop._process(0.0)
		check(bench.prompt_ready and workshop.interact_bg.visible
			and workshop.interact_label.text.ends_with("接入散射制造台"), "The workbench prompt appears while moving")
		workshop.player.velocity = Vector2.ZERO
		workshop.flow_state.scatter_blueprint = false
		workshop._try_interact()
		check(not paused and not workshop.blueprint_submission.visible and not workshop.inventory_panel.visible
			and workshop.notify_label.text == "这台设备似乎还在等待一份图纸。",
			"A missing scatter blueprint leaves the workbench in the world")
		workshop.flow_state.scatter_blueprint = true
		submit_blueprint(workshop)
		workshop._toggle_pause()
		check(not paused and not workshop.player.scatter_unlocked and not workshop.flow_state.assembled,
			"Cancelling assembly leaves the arm locked")
		workshop.flow_path = PATH + "/journey.json"
		submit_blueprint(workshop)
		workshop.interaction_sheet._advance_or_finish()
		workshop.interaction_sheet._advance_or_finish()
		check(not paused and not workshop.flow_state.assembled and not workshop.player.scatter_unlocked,
			"A failed save leaves assembly available to retry")
		check(not workshop.game_menus.achievements.has("spine_scatter_assembled"), "Cancelled or rolled back assembly grants no achievement")
		workshop.flow_path = PATH
		submit_blueprint(workshop)
		workshop.interaction_sheet._advance_or_finish()
		workshop.interaction_sheet._advance_or_finish()
		check(not paused and workshop.flow_state.assembled and workshop.player.scatter_unlocked
			and workshop.player.selected_mode == workshop.player.AttackMode.SCATTER
			and workshop.player.inspection_remaining > 0.0 and workshop.player.pressure == 0,
			"Completing assembly unlocks the empty scatter arm and starts inspection")
		check(workshop._inventory_items().is_empty(), "Completed assembly consumes the scatter blueprint")
		check(workshop.game_menus.achievements.has("spine_scatter_assembled"), "Successful assembly unlocks its achievement")
		var visual = workshop.robot_visual
		visual._show_frame()
		var left_angle: float = visual.arm_nodes[0].rotation
		var right_angle: float = visual.arm_nodes[1].rotation
		workshop.player.inspection_remaining = workshop.player.INSPECTION_DURATION * 0.5
		visual._show_frame()
		check(is_equal_approx(visual.arm_nodes[0].rotation, left_angle)
			and absf(angle_difference(visual.arm_nodes[1].rotation, right_angle)) > 0.5,
			"The inspection animation lifts the scatter arm")
		check(workshop.notify_bg.visible and workshop.notify_label.text == "按 [R] 切换攻击手臂。",
			"The top notice first explains how to switch attack arms")
		var font: Font = workshop.notify_label.get_theme_font("font")
		for character in str(workshop.notify_label.text):
			check(font.has_char(character.unicode_at(0)), "The HUD font covers the switch reminder character " + character)
		var assembled := SAVE.read_save(PATH)
		check(assembled.get("scatter_unlocked", false) and assembled.get("spine_flow", {}).get("assembled", false),
			"Assembly writes the unlock without a shot")
		check("spine_scatter_assembled" in assembled.get("achievements", []), "The successful transaction saves the assembly achievement")
		await process_frame
		await process_frame
		var ammo_box: Rect2 = workshop.pressure_panel.get_global_rect()
		var health_box: Rect2 = workshop.health_display.get_global_rect()
		check(workshop.pressure_panel.is_visible_in_tree() and workshop.pressure_panel.title_label.text == "右臂弹量"
			and workshop.pressure_panel.value_label.text == "0 / 5" and ammo_box.end.y < health_box.position.y
			and is_equal_approx(ammo_box.position.x, health_box.position.x) and is_equal_approx(ammo_box.size.x, health_box.size.x),
			"The ammo panel aligns with the health panel and shows the empty count")
		var original_scale := Engine.time_scale
		Engine.time_scale = 5.0
		await create_timer(4.2).timeout
		check(workshop.notify_bg.visible and workshop.notify_label.text == "散弹装置有弹量限制，补充弹量需要前往脊液补能处。",
			"The limited-ammo and refill reminder follows the switch reminder")
		for character in str(workshop.notify_label.text):
			check(font.has_char(character.unicode_at(0)), "The HUD font covers the refill reminder character " + character)
		await create_timer(5.1).timeout
		check(workshop.notify_bg.visible and workshop.notify_label.text == "请通过管道返回",
			"The persistent return reminder follows the two assembly notices")
		await create_timer(11.0).timeout
		Engine.time_scale = original_scale
		check(workshop.notify_bg.visible and workshop.notify_label.text == "请通过管道返回",
			"The return reminder remains after the normal notification lifetime")
		for character in str(workshop.notify_label.text):
			check(font.has_char(character.unicode_at(0)), "The HUD font covers the return reminder character " + character)
		workshop.player.global_position = workshop._duct_landing(&"duct_arrival")
		workshop.player.health = 2
		paused = true
		workshop.game_menus.unlock_achievement("first_web", false)
		check(workshop._save_journey()==OK,"The workshop writes a real version-2 snapshot")
		var saved := SAVE.read_save(PATH)
		check(saved.get("version")==2 and SAVE.resume_scene(saved)==SAVE.SCENE,"Workshop snapshot owns the abdomen scene, never the previous spine scene")
		workshop.game_menus.achievements.clear()
		workshop.queue_free()
		await process_frame
		paused = false
		title = load("res://scenes/main.tscn").instantiate()
		title.game_save_path = PATH
		title.settings_path = "user://test_spine_flow_settings.cfg"
		root.add_child(title)
		current_scene = title
		title._continue_journey()
		until = Time.get_ticks_msec()+90000
		while Time.get_ticks_msec()<until:
			await process_frame
			if current_scene.scene_file_path=="res://scenes/gameplay/spine_workshop_visit.tscn" and current_scene.visit_ready and not paused and not root.has_node("EntryLoading"): break
		check(current_scene.player.health==2 and current_scene.player.global_position.distance_to(current_scene._duct_landing(&"duct_arrival"))<0.01,"Workshop continue resumes at the duct landing with saved health")
		check(current_scene.flow_state.assembled and current_scene.player.scatter_unlocked,
			"Workshop continue retains the manufactured arm")
		check(current_scene.game_menus.achievements.has("spine_scatter_assembled") and current_scene.game_menus.achievements.has("first_web"),
			"Continuing from disk restores achievements from both levels with an empty in-memory ledger")
		check(current_scene.pressure_panel.visible and current_scene.pressure_panel.value_label.text == "0 / 5",
			"Workshop continue restores the ammo display")
		check(current_scene.notify_bg.visible and current_scene.notify_label.text == "请通过管道返回",
			"Continuing an assembled workshop save immediately restores the return reminder")
	current_scene.queue_free()
	await process_frame
	SAVE.erase(PATH)
	var index := 0
	for path in [SAVE.DEFAULT_PATH,"user://achievements.cfg","user://settings.cfg"]:
		var now := FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
		check(now==personal[index],"Personal file preserved: "+path)
		index += 1
	print("SPINE FLOW PERSISTENCE: ","PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)
