extends SceneTree
## Tests the Spine wreck, one-way handoff and right-chest inventory.

const SAVE := preload("res://scenes/gameplay/journey_save.gd")
const PANEL_INPUTS := preload("res://tests/manual/b_combat/thorax_interactions/panel_inputs.gd")
const SALVAGE := preload("res://scenes/gameplay/thorax_salvage.gd")
const MAP_PLAYER := preload("res://scenes/player/xiaoyi_map_player.gd")
const DRIVER := "res://tests/manual/b_combat/thorax_gantry/gantry_driver.gd"
const TITLE := "res://scenes/main.tscn"
const MOVE_ACTIONS := [&"move_left", &"move_right", &"move_up", &"move_down"]

var save_path := "user://test_thorax_salvage_%d.json" % OS.get_process_id()
var capture_path := ""


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		save_path = args[0]
	if args.size() > 1 and args[1].ends_with(".png"):
		capture_path = args[1]
	var passed := await check_round_trip()
	await finish_check("THORAX_SALVAGE_", passed)


func finish_check(label: String, passed: bool) -> void:
	move(Vector2.ZERO)
	paused = false
	if is_instance_valid(current_scene):
		current_scene.queue_free()
		await process_frame
		# The mixer retires old music on its own real-time thread.
		if DisplayServer.get_name() == "headless":
			OS.delay_msec(90)
			await process_frame
	SAVE.erase(save_path)
	print(label, "PASS" if passed else "FAIL")
	quit(0 if passed else 1)


func check_round_trip() -> bool:
	if not seed_legacy_save():
		return false
	var data := SAVE.read_save(save_path)
	var trip := data.duplicate(true)
	trip.spine_departure = data.snapshot
	trip.thorax_flow = {"phase": "await_salvage", "spine_visit": true, "parked_room": data.snapshot.room}
	if SAVE.write_save(save_path, trip, SAVE.SPINE) != OK:
		return false
	var migrated := SAVE.read_save(save_path)
	if not expect(migrated.scene == SAVE.THORAX and not migrated.has("thorax_flow") and not migrated.has("spine_departure")
			and migrated.snapshot.room.thorax_twin.phase == "COMPLETE" and has_chip_only(migrated), "Migrate old visit"):
		return false
	data.spine_flow.completed = false
	data.spine_flow.hauler_second_cleared = false
	data.snapshot = {"player": {"global_position": [7687, -958], "health": 2}, "room": {}, "enemies": {}}
	if SAVE.write_save(save_path, data, SAVE.SPINE) != OK or not await resume_from_title(SAVE.SPINE):
		return false
	var spine = current_scene
	if not expect(not spine.salvage_wreck.visible and not spine._interaction_candidates().has("HaulerSalvage"), "Hidden before victory"):
		return false
	spine.hauler_second.story_defeated.emit(2)
	if not expect(spine.salvage_wreck.visible and spine._interaction_candidates().has("HaulerSalvage"), "Wreck after victory"):
		return false
	spine.hero().global_position = spine.anchor("HaulerSalvage")
	await physics_frame
	spine.save_path = save_path.path_join("blocked.json")
	await press(&"interact")
	if not expect(not spine.state.hauler_parts_collected and not paused, "Failed save keeps pickup"):
		return false
	spine.save_path = save_path
	await press(&"interact")
	if not await check_part_awards(spine):
		return false
	print("PART_AWARDS_PASS")
	if not await save_and_continue(SAVE.SPINE):
		return false
	spine = current_scene
	if not expect(spine.salvage_wreck.visible and spine._inventory_items() == [&"startup_chip"] and not spine._interaction_candidates().has("HaulerSalvage"), "No duplicate pickup"):
		return false
	spine.hero().global_position = spine.anchor("ThoraxEntry")
	if not await wait_scene(SAVE.THORAX):
		return false
	var chest = current_scene
	var saved := SAVE.read_save(save_path)
	if not expect(saved.spine_flow.hauler_parts_collected and has_chip_only(saved) and not saved.has("spine_departure") and not saved.has("thorax_flow")
			and not chest.map.has_node("Markers/SpineServicePassage") and not chest.gantry.control_powered, "Direct handoff"):
		return false
	chest.left_rescue.restore_snapshot({"phase": "SEAT_BRIDGE"})
	chest.player.global_position = chest.left_rescue.get_objective_position()
	await physics_frame
	await press(&"interact")
	if not click_button(chest.item_submission, "确认提交") or not chest.gantry.control_powered:
		return false
	chest.player.global_position = chest.objective.global_position
	await physics_frame
	for attempt in 3:
		var action := "取消" if attempt == 0 else "确认提交"
		await press(&"interact")
		if attempt == 0 and not await read_chip_monologue(chest):
			return false
		if not expect(chest.item_submission.visible and chest.item_submission._required_item == SALVAGE.CATALOG.STARTUP_CHIP,
				"Only request the chip at the console"):
			return false
		var blocked := attempt == 1
		if blocked:
			chest.save_path = save_path.path_join("blocked.json")
		if not click_button(chest.item_submission, action):
			return false
		chest.save_path = save_path
		if (blocked or action == "取消") and not has_chip_only(SAVE.read_save(save_path)):
			return false
	await press(&"interact")
	if not expect(SALVAGE.phase(chest.save_data) == SALVAGE.UNLOCKED and not chest.item_submission.visible
			and not chest.gantry_session.active and not chest._advance_right(SALVAGE.MOVED),
			"Repeated interaction cannot spend another chip or lift before ignition"):
		return false
	if not expect(SALVAGE.inventory_items(chest.save_data).is_empty() and not chest.player.has_thermal_module(), "Chip consumed, heat still locked"):
		return false
	chest.player.global_position = chest.objective.global_position
	await physics_frame
	await press(&"interact")
	if not expect(SALVAGE.phase(chest.save_data) == SALVAGE.SEEK_MODULE, "Inspect generator"):
		return false
	chest.player.global_position = chest.objective.global_position
	await physics_frame
	await press(&"interact")
	if not expect(SALVAGE.phase(chest.save_data) == SALVAGE.COOLING, "Inspect hot rack"):
		return false
	chest.player.global_position = chest.objective.global_position
	await physics_frame
	await press(&"interact")
	if not expect(chest.cooling.visible and paused, "Open cooling panel"):
		return false
	await capture_frame()
	await press(&"pause")
	if not expect(not paused and not chest.cooling.visible, "Cancel cooling"):
		return false
	await press(&"interact")
	if not await solve_cooling(chest):
		return false
	if not await save_and_continue(SAVE.THORAX):
		return false
	chest = current_scene
	if not expect(chest.cooling_line.progress == 1.0 and not chest.player.has_thermal_module(), "Resume cooled rack"):
		return false
	chest.player.global_position = chest.objective.global_position
	await physics_frame
	chest.save_path = save_path.path_join("blocked.json")
	await press(&"interact")
	chest.save_path = save_path
	if not expect(SALVAGE.phase(chest.save_data) == SALVAGE.COOLED and not chest.player.has_thermal_module(), "Failed pickup stays available"):
		return false
	await press(&"interact")
	if not expect(chest.item_acquisition.visible and chest.player.has_thermal_module(), "Take module"):
		return false
	await press(&"pause")
	if not await save_and_continue(SAVE.THORAX):
		return false
	return expect(SALVAGE.inventory_items(SAVE.read_save(save_path)) == [&"thermal_module"]
			and current_scene.player.has_thermal_module(), "Restore module")


func read_chip_monologue(chest) -> bool:
	if not expect(not paused and chest.player.controls_enabled and chest.status.visible
			and chest.status.label.text.contains("启动芯片") and not chest.item_submission.visible, "Nonblocking chip hint"):
		return false
	await press(&"interact")
	return expect(paused and not chest.status.visible and chest.item_submission.visible, "Second press opens chip submission")


func solve_cooling(chest) -> bool:
	var panel = chest.cooling
	if not expect(panel.visible and panel.start.disabled, "Need four units"):
		return false
	for index in [0, 2, 5, 2, 0, 2]:
		panel.controls[index].pressed.emit()
	if not expect(panel.liters == [4, 3] and not panel.start.disabled, "Measured four units"):
		return false
	await press(&"interact")
	# The panel runs during the tree pause, then the map receives the fluid.
	# Budget 1.25 s + 1.35 s and handoff slack independent of display FPS.
	var deadline := create_timer(3.2, true)
	while deadline.time_left > 0.0:
		if SALVAGE.phase(chest.save_data) == SALVAGE.COOLED and chest.objective.visible:
			return true
		await process_frame
	return expect(false, "Cooling flow did not finish")


func solve_gantry() -> bool:
	var chest = current_scene
	if not await walk(chest.player, chest.objective.global_position, 12):
		return false
	await press(&"interact")
	if not expect(paused and chest.gantry_session.active and SALVAGE.phase(chest.save_data) == SALVAGE.RUNNING
			and not chest.cabinet.is_unlocked() and not chest._advance_right(SALVAGE.MOVED),
			"Operating the crane keeps the bridge locked"):
		return false
	var driver = load(DRIVER).new()
	if not await driver.solve(chest):
		return false
	if not await PANEL_INPUTS.wait_until(self, func(): return not chest.gantry_session.active, 180):
		return false
	var saved := SAVE.read_save(save_path)
	return expect(not paused and chest.player.controls_enabled and chest.cabinet.is_unlocked()
		and SALVAGE.phase(saved) == SALVAGE.MOVED and saved.snapshot.room.right_gantry.done
		and saved.snapshot.room.right_gantry.pads.C == "drop" and not chest.item_acquisition.visible,
		"Landing unlocks the cabinet and saves once, without auto-awarding the bridge")


func check_part_awards(spine) -> bool:
	var item := SALVAGE.CATALOG.STARTUP_CHIP
	var panel = spine.item_acquisition
	if not expect(paused and panel.visible and panel._picture.texture == SALVAGE.CATALOG.ITEMS[item].image
			and spine._inventory_items() == [item], "Award only the startup chip"):
		return false
	await press(&"pause")
	return not paused and not panel.visible


func restart_chapter_and_check() -> bool:
	var previous = current_scene
	previous.menus.toggle_pause()
	if not click_button(previous.menus, "重试本房间") or not await wait_scene(SAVE.THORAX):
		return false
	return expect(not paused and current_scene != previous and initial_chest(), "Pause restart resets the entire chapter")


func initial_chest() -> bool:
	var chest = current_scene
	var saved := SAVE.read_save(save_path)
	return saved.scene == SAVE.THORAX and not saved.has("thorax_flow") and saved.spine_flow.completed and \
		saved.snapshot.room.thorax_twin.phase == "GATE" and chest.player.global_position.is_equal_approx(chest.spawn.global_position) and \
		not chest.right_control_powered and not chest.player.has_thermal_module() and not chest.gantry.is_baffle_moved() and \
		not chest.cabinet.is_unlocked() and chest.lighting.lit_switch_ids().is_empty() and chest.night_encounter.visible and \
		not chest.get_node("Map/CoreGateBlocker/Collision").disabled and not chest.left_rescue.twin.visible


func seed_legacy_save() -> bool:
	return SAVE.write_save(save_path, {
		"blueprint_known": true, "pulse_learned": true, "workshop_seen": true,
		"first_level_cleared": true, "ducts": [], "explored": [],
		"spine_flow": {"first_fall": true, "hatch_open": true, "receipt_learned": true, "assembled": true,
			"completed": true, "hauler_second_cleared": true, "hauler_second_valves": 2, "ammo": 3},
		"snapshot": {"player": {"global_position": [1272.76, 601.6], "health": 2,
			"selected_mode": MAP_PLAYER.AttackMode.SCATTER, "attack_mode": MAP_PLAYER.AttackMode.SCATTER}, "enemies": {},
			"room": {"lit_switches": ["p3_right_near_switch"], "thorax_twin": {"phase": "COMPLETE"}}},
	}, SAVE.THORAX) == OK


func has_chip_only(data: Dictionary) -> bool:
	return SALVAGE.inventory_items(data) == [&"startup_chip"]


func resume_from_title(scene: String) -> bool:
	if not is_instance_valid(current_scene):
		var title = load(TITLE).instantiate()
		title.game_save_path = save_path
		title.settings_path = save_path + ".cfg"
		root.add_child(title)
		current_scene = title
	await process_frame
	current_scene.game_save_path = save_path
	current_scene._continue_journey()
	return await wait_scene(scene)


func save_and_continue(scene: String) -> bool:
	current_scene.menus.toggle_pause()
	if not click_button(current_scene.menus, "返回首页") or not await wait_scene(TITLE):
		return false
	return await resume_from_title(scene)


func click_button(menu: Node, label: String) -> bool:
	for button: Button in menu.find_children("*", "Button", true, false):
		if button.text == label and button.is_visible_in_tree() and not button.disabled:
			button.pressed.emit()
			return true
	return false


func wait_scene(path: String) -> bool:
	return await until(func(): return is_instance_valid(current_scene) and current_scene.scene_file_path == path and \
		not root.has_node("EntryLoading"))


func until(predicate: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 150000
	while Time.get_ticks_msec() < deadline:
		if predicate.call():
			return true
		if DisplayServer.get_name() == "headless" and root.has_node("EntryLoading"):
			OS.delay_msec(2)
		await process_frame
	return false


func walk(player: CharacterBody2D, goal: Vector2, reach := 12.0) -> bool:
	for frame in 720:
		var offset := goal - player.global_position
		if offset.length() <= reach:
			move(Vector2.ZERO)
			await physics_frame
			return true
		move(offset.normalized())
		await physics_frame
	move(Vector2.ZERO)
	printerr("Walk stopped at ", player.global_position, " going to ", goal)
	return false


func move(direction: Vector2) -> void:
	var strengths := [-direction.x, direction.x, -direction.y, direction.y]
	for index in MOVE_ACTIONS.size():
		if strengths[index] > 0.01:
			Input.action_press(MOVE_ACTIONS[index], strengths[index])
		else:
			Input.action_release(MOVE_ACTIONS[index])


func press(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		root.push_input(event, true)
	await physics_frame


func capture_frame() -> void:
	if capture_path.is_empty():
		return
	RenderingServer.viewport_set_update_mode(root.get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_ALWAYS)
	await process_frame
	RenderingServer.force_draw(false)
	var frame := root.get_texture().get_image()
	expect(frame.save_png(capture_path) == OK, "Capture the visible salvage interaction")


func expect(condition: bool, message: String) -> bool:
	if not condition:
		printerr("THORAX_SALVAGE_FAIL ", message)
	return condition
