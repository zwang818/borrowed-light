extends SceneTree
## Starts from a pre-salvage Thorax save and walks the new production route.

const SAVE := preload("res://scenes/gameplay/journey_save.gd")
const SALVAGE := preload("res://scenes/gameplay/thorax_salvage.gd")
const MAP_PLAYER := preload("res://scenes/player/xiaoyi_map_player.gd")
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
	var passed: bool
	if "parts" in args:
		passed = await check_part_submission()
	elif "departure" in args:
		passed = await check_spine_departure()
	elif "passage" in args:
		passed = await check_free_passage()
	else:
		passed = await check_round_trip()
	move(Vector2.ZERO)
	paused = false
	if is_instance_valid(current_scene):
		current_scene.queue_free()
		await process_frame
	SAVE.erase(save_path)
	print("THORAX_SALVAGE_", "PASS" if passed else "FAIL")
	quit(0 if passed else 1)


func check_spine_departure() -> bool:
	if not seed_legacy_save():
		return false
	var data := SAVE.read_save(save_path)
	data.spine_flow.completed = false
	data.spine_flow.hauler_first_cleared = true
	data.snapshot.player.global_position = [10540.644, -2050.2766]
	data.snapshot.room = {"story_runtime": {"record_cued": true}, "story_defense": {"elapsed": 137.0}}
	if SAVE.write_save(save_path, data, SAVE.SPINE) != OK or not await resume_from_title(SAVE.SPINE):
		return false
	var spine = current_scene
	var sentry = spine.get_node("SpawnPoints/SentrySpawn/Sentry")
	var defeated: Dictionary = sentry.get_combat_state()
	defeated.health = 0
	defeated.alive = false
	sentry.restore_combat_state(defeated)
	spine.hero().global_position = spine.anchor("ThoraxEntry")
	if not await until(func(): return spine.thorax_transfer_pending):
		return false
	var transition := get_first_node_in_group(&"achievement_toast_cover")
	transition.call("_finish")
	if not await wait_scene(SAVE.THORAX) or not await save_and_continue(SAVE.THORAX):
		return false
	var chest = current_scene
	chest.player.health = 1
	chest.player.pressure = 1
	if not await walk(chest.player, chest.spine_passage.global_position, 22):
		return false
	await press(&"interact")
	if not await wait_scene(SAVE.SPINE):
		return false
	spine = current_scene
	if not expect(spine.record_cued and spine.defense.elapsed >= 137.0 and spine.exit_gate.is_open
			and spine.get_node("SpawnPoints/SentrySpawn/Sentry").health == 0 and spine.hero().health == 1
			and spine.hero().pressure == 1 and spine._interaction_candidates().has("SpinalFluidTapUse")
			and spine.hero().global_position.is_equal_approx(spine.anchor("LandingEntry")),
			"Restore the departed Spine with the incoming player"):
		return false
	print("SPINE_DEPARTURE_RESTORED")
	spine.hero().apply_damage(99)
	if not await until(func(): return spine.menus.recovery_phase == spine.menus.RecoveryPhase.WAITING):
		return false
	if not click_button(spine.menus, "重试") or not await until(func(): return not paused):
		return false
	if not expect(spine.get_node("SpawnPoints/SentrySpawn/Sentry").health == 0, "Retry keeps defeated sentry down"):
		return false
	spine.defense.elapsed = 222.0
	if not await walk(spine.hero(), spine.anchor("ThoraxEntry"), 23):
		return false
	await press(&"interact")
	if not await wait_scene(SAVE.THORAX):
		return false
	chest = current_scene
	if not await walk(chest.player, chest.spine_passage.global_position, 22):
		return false
	await press(&"interact")
	if not await wait_scene(SAVE.SPINE):
		return false
	return expect(current_scene.defense.elapsed >= 222.0 and current_scene.get_node("SpawnPoints/SentrySpawn/Sentry").health == 0,
			"Repeat visits restore the most recent departure")


func check_free_passage() -> bool:
	if not seed_legacy_save():
		return false
	var data := SAVE.read_save(save_path)
	data.snapshot.room.thorax_twin.phase = "INSPECT"
	data.snapshot.player.global_position = [1425, 1596]
	if SAVE.write_save(save_path, data, SAVE.THORAX) != OK or not await resume_from_title(SAVE.THORAX):
		return false
	for step in [SALVAGE.AWAIT_CROSS_CONNECT, SALVAGE.CARRYING]:
		var chest = current_scene
		if step == SALVAGE.CARRYING:
			chest.left_rescue.restore_snapshot({"phase": "COMPLETE"})
			if not chest._save_journey(step):
				return false
			chest._refresh_salvage_points()
		var twin: Dictionary = chest.left_rescue.snapshot()
		if not chest.spine_passage.visible or not await walk(chest.player, chest.spine_passage.global_position, 22):
			return false
		await press(&"interact")
		if not await wait_scene(SAVE.SPINE):
			return false
		if step == SALVAGE.AWAIT_CROSS_CONNECT and not await save_and_continue(SAVE.SPINE):
			return false
		var spine = current_scene
		if not expect(spine.thorax_salvage_visit and spine._interaction_candidates().has("ToThorax")
				and not spine._interaction_candidates().has("HaulerSalvage")
				and SALVAGE.phase(spine.save_data) == step, "Travel without unlocking or repeating pickup"):
			return false
		if not await walk(spine.hero(), spine.anchor("ThoraxEntry"), 23):
			return false
		await press(&"interact")
		if not await wait_scene(SAVE.THORAX):
			return false
		chest = current_scene
		if not expect(chest.left_rescue.snapshot() == twin and SALVAGE.phase(chest.save_data) == step
				and chest.spine_passage.visible and not SALVAGE.visiting_spine(chest.save_data), "Preserve chest progression"):
			return false
		print("THORAX_PASSAGE_PASS ", step)
	return true


func check_part_submission() -> bool:
	if not seed_legacy_save():
		return false
	var data := SAVE.read_save(save_path)
	data.thorax_flow = {"phase": SALVAGE.AWAIT_SALVAGE, "spine_visit": true, "parked_room": data.snapshot.room}
	data.snapshot = {"player": {"global_position": [10540.644, -2050.2766], "health": 2}, "room": {}, "enemies": {}}
	if SAVE.write_save(save_path, data, SAVE.SPINE) != OK or not await resume_from_title(SAVE.SPINE):
		return false
	var spine = current_scene
	spine.hero().global_position = spine.anchor("HaulerSalvage")
	await physics_frame
	await press(&"interact")
	if not await check_part_awards(spine):
		return false
	print("PART_AWARDS_PASS")
	spine.hero().global_position = spine.anchor("ThoraxEntry")
	await physics_frame
	await press(&"interact")
	if not await wait_scene(SAVE.THORAX):
		return false
	var chest = current_scene
	chest.player.global_position = chest.objective.global_position
	await physics_frame
	for attempt in 3:
		var action := "取消" if attempt == 0 else "确认提交"
		await press(&"interact")
		if not expect(chest.item_submission.visible and chest.item_submission._required_item == SALVAGE.CATALOG.STARTUP_CHIP,
				"Only request the chip at the console"):
			return false
		var blocked := attempt == 1
		if blocked:
			chest.save_path = save_path.path_join("blocked.json")
		if not click_button(chest.item_submission, action):
			return false
		chest.save_path = save_path
		if (blocked or action == "取消") and not has_both_parts(SAVE.read_save(save_path)):
			return false
	return expect(SALVAGE.inventory_items(SAVE.read_save(save_path)) == [&"thermal_module"]
			and chest.player.has_thermal_module(), "Submit only the startup chip")


func check_part_awards(spine) -> bool:
	for item in [SALVAGE.CATALOG.STARTUP_CHIP, SALVAGE.CATALOG.THERMAL_MODULE]:
		var panel = spine.item_acquisition
		if not expect(paused and panel.visible and panel._picture.texture == SALVAGE.CATALOG.ITEMS[item].image
				and item in spine._inventory_items(), "Award " + item):
			return false
		await press(&"pause")
	return not paused and not spine.item_acquisition.visible


func check_round_trip() -> bool:
	if not expect(seed_legacy_save() and await resume_from_title(SAVE.THORAX), "Open old completed-left-bridge save"):
		return false
	var chest = current_scene
	if not expect(chest.right_control_powered and chest.cross_connect.visible and chest.spine_passage.visible,
			"Left bridge exposes the console and keeps the passage open"):
		return false
	if not expect(await walk(chest.player, chest.cross_connect.global_position, 20.0), "Walk from left socket to console"):
		return false
	chest.save_path = save_path.path_join("blocked.json")
	await press(&"interact")
	chest.save_path = save_path
	if not expect(chest.cross_connect.visible and chest.spine_passage.visible and
			SALVAGE.phase(SAVE.read_save(save_path)) == SALVAGE.AWAIT_CROSS_CONNECT, "Failed cross-connect save leaves the console retryable"):
		return false
	await press(&"interact")
	if not expect(chest.spine_passage.visible and chest.get_node("Map/Art/RightGantry").control_powered and
			SALVAGE.phase(SAVE.read_save(save_path)) == SALVAGE.AWAIT_SALVAGE, "Cross-connect commits and lights the standby console"):
		return false
	print("THORAX_SALVAGE_CROSS_CONNECT_PASS")
	if not expect(await save_and_continue(SAVE.THORAX), "Continue after cross-connect"):
		return false
	chest = current_scene
	if not expect(chest.spine_passage.visible and not chest.cross_connect.visible and chest.get_node("Map/Art/RightGantry").control_powered,
			"Chest restores the open passage and standby indicator"):
		return false
	if not expect(await walk_chest_to_passage(chest), "Walk the central deck to the south passage"):
		return false
	await press(&"interact")
	if not expect(await fail_destination_save(chest) and chest.player.controls_enabled and
			SAVE.resume_scene(SAVE.read_save(save_path)) == SAVE.THORAX, "Spine destination save failure rolls back to an interactive Chest"):
		return false
	await press(&"interact")
	if not expect(await wait_scene(SAVE.SPINE), "Use the south passage to load Spine"):
		return false
	var spine = current_scene
	if not expect(spine.thorax_salvage_visit and spine.exit_gate.is_open and not spine.hauler_second.story_active and
			spine.hauler_second_roster.size() == 5 and spine.state.hauler_second_valves == 2 and
			spine.hero().global_position.is_equal_approx(spine.anchor("LandingEntry")) and preserved_player(spine.hero(), 2),
			"Land at the opened Spine gate with battle cleared, health, ammo and arm preserved"):
		return false
	for sentry in spine.hauler_second_roster:
		if not expect(sentry.health == 0, "Cleared Spine sentry remains defeated"):
			return false
	if not expect(await walk_spine_to_wreck(spine), "Walk through the open Spine gate to the wreck"):
		return false
	if not expect(await walk(spine.hero(), spine.exit_gate.to_global(Vector2(-115, 40))) and
			await walk(spine.hero(), spine.anchor("ThoraxEntry"), 23), "Return without parts"):
		return false
	await press(&"interact")
	if not await wait_scene(SAVE.THORAX):
		return false
	chest = current_scene
	if not expect(chest.spine_passage.visible and await walk(chest.player, chest.spine_passage.global_position, 22), "Empty return permits revisit"):
		return false
	await press(&"interact")
	if not await wait_scene(SAVE.SPINE):
		return false
	spine = current_scene
	if not await walk_spine_to_wreck(spine):
		return false
	var wreck_approach: Vector2 = spine.hero().global_position
	if not expect(await save_and_continue(SAVE.SPINE), "Continue at Spine before collecting"):
		return false
	spine = current_scene
	if not expect(SALVAGE.visiting_spine(SAVE.read_save(save_path)) and preserved_player(spine.hero(), 2) and
			spine.hero().global_position.distance_to(wreck_approach) < 6 and spine._interaction_candidates().has("HaulerSalvage"),
			"Resume at the saved wreck approach in the pickup visit"):
		return false
	spine.save_path = save_path.path_join("blocked.json")
	await press(&"interact")
	spine.save_path = save_path
	if not expect(spine._inventory_items().is_empty() and spine._interaction_candidates().has("HaulerSalvage"),
			"Failed pickup save grants neither part and keeps the action available"):
		return false
	await capture_frame()
	await press(&"interact")
	if not await check_part_awards(spine):
		return false
	var picked := SAVE.read_save(save_path)
	if not expect(SALVAGE.phase(picked) == SALVAGE.PARTS_COLLECTED and has_both_parts(picked) and
			not spine._interaction_candidates().has("HaulerSalvage"), "One pickup commits both parts and consumes the interaction"):
		return false
	await press(&"interact")
	if not expect(picked == SAVE.read_save(save_path), "Repeated input at the wreck cannot collect again"):
		return false
	if not expect(await save_and_continue(SAVE.SPINE), "Continue at Spine after collecting"):
		return false
	spine = current_scene
	if not expect(spine._inventory_items().size() == 2 and not spine._interaction_candidates().has("HaulerSalvage"),
			"Continue restores the parts and the used pickup point"):
		return false
	print("THORAX_SALVAGE_SPINE_CONTINUE_PASS")
	spine.hero().apply_damage(99)
	if not expect(await until(func(): return spine.menus.recovery_phase == spine.menus.RecoveryPhase.WAITING), "Spine death opens the retry menu"):
		return false
	if not expect(click_button(spine.menus, "重试") and await until(func(): return not paused), "Retry from the death menu"):
		return false
	if not expect(spine.hero().global_position.is_equal_approx(spine.anchor("LandingEntry")) and
			preserved_player(spine.hero(), spine.hero().max_health) and has_both_parts(SAVE.read_save(save_path)),
			"Death retry preserves parts, ammo and selected arm at the Spine landing"):
		return false
	print("THORAX_SALVAGE_RETRY_PASS")
	if not expect(await walk(spine.hero(), spine.anchor("ThoraxEntry"), 23.0) and current_scene == spine and not root.has_node("EntryLoading"),
			"Walking into the old automatic exit radius stays in Spine"):
		return false
	await press(&"interact")
	if not expect(await fail_destination_save(spine) and spine.hero().controls_enabled and
			SALVAGE.visiting_spine(SAVE.read_save(save_path)) and has_both_parts(SAVE.read_save(save_path)),
			"Chest destination save failure rolls back to Spine with both parts"):
		return false
	await press(&"interact")
	if not expect(await wait_scene(SAVE.THORAX), "Return via the original Spine exit"):
		return false
	chest = current_scene
	var returned := SAVE.read_save(save_path)
	if not expect(chest.player.global_position.is_equal_approx(chest.spawn.global_position) and chest.right_control_powered and
			chest.lighting.is_switch_on("p3_right_near_switch") and chest.get_node("Map/Art/RightGantry").control_powered and
			chest.spine_passage.visible and has_both_parts(returned) and not SALVAGE.visiting_spine(returned) and
			preserved_player(chest.player, chest.player.max_health), "Return to the Chest landing with room state and both parts restored"):
		return false
	if not expect(await save_and_continue(SAVE.THORAX), "Continue after returning with the parts"):
		return false
	chest = current_scene
	await press(&"inventory")
	if not expect(chest.inventory.visible and chest.inventory._items.size() == 2, "Chest inventory displays both parts after continue"):
		return false
	print("THORAX_SALVAGE_ROUND_TRIP_PASS")
	await press(&"inventory")
	if not await restart_chapter_and_check():
		return false
	if not await save_and_continue(SAVE.THORAX) or not initial_chest():
		return false
	# Replay the real in-transit save and restart while carrying the parts in Spine.
	current_scene.queue_free()
	await process_frame
	if SAVE.write_save(save_path, picked, SAVE.SPINE) != OK or not await resume_from_title(SAVE.SPINE):
		return false
	return await restart_chapter_and_check()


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
		saved.snapshot.room.thorax_twin.phase == "INSPECT" and chest.player.global_position.is_equal_approx(chest.spawn.global_position) and \
		not chest.right_control_powered and not chest.player.has_thermal_module() and not chest.gantry.is_baffle_moved() and \
		not chest.cabinet.is_unlocked() and chest.lighting.lit_switch_ids().is_empty() and chest.night_encounter.visible and \
		not chest.get_node("Map/CoreGateBlocker/Collision").disabled and chest.left_rescue.twin.visible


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


func preserved_player(player, health: int) -> bool:
	return player.health == health and player.pressure == 3 and player.scatter_unlocked and player.pulse_gun_equipped and \
		player.selected_mode == MAP_PLAYER.AttackMode.SCATTER


func has_both_parts(data: Dictionary) -> bool:
	return SALVAGE.inventory_items(data) == [&"startup_chip", &"thermal_module"]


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


func fail_destination_save(source: Node) -> bool:
	var loader = root.get_node_or_null("EntryLoading")
	if loader == null:
		return false
	loader.payload.path = save_path.path_join("blocked.json")
	if not await until(func(): return loader.failed):
		return false
	loader._cancel()
	await process_frame
	return current_scene == source and not paused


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
		await process_frame
	return false


func walk_chest_to_passage(chest) -> bool:
	return await walk(chest.player, Vector2(1425, 860)) and await walk(chest.player, chest.spawn.global_position) and \
		await walk(chest.player, chest.spine_passage.global_position, 22.0)


func walk_spine_to_wreck(spine) -> bool:
	return await walk(spine.hero(), spine.exit_gate.to_global(Vector2(-115, 40))) and \
		await walk(spine.hero(), spine.anchor("HaulerSalvage"), 20.0)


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
