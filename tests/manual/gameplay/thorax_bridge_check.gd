extends "res://tests/manual/gameplay/thorax_salvage_check.gd"

const ITEMS := preload("res://scenes/gameplay/inventory_items.gd")


func check_round_trip() -> bool:
	if not seed_legacy_save():
		return false
	var data := SAVE.read_save(save_path)
	data.snapshot.room.thorax_twin.phase = "SEAL"
	if SAVE.write_save(save_path, data, SAVE.THORAX) != OK or not await resume_from_title(SAVE.THORAX):
		return false
	var chest = current_scene
	for marker in ["LeftBridgeSocket", "RightBridgeSocket"]:
		chest.player.global_position = chest.map.get_node("Markers/" + marker).global_position
		await physics_frame
		if not expect(chest._salvage_target() == null, "No interaction at " + marker):
			return false
	if not await check_empty(ITEMS.LEFT_BRIDGE):
		return false
	if not await check_bridge(chest.left_rescue.get_objective_position(), ITEMS.LEFT_BRIDGE):
		return false
	var console = chest.map.get_node("Art/CoreService")
	if not expect(console._left_seated and not console._right_seated, "Upper rod only"):
		return false
	if not expect(chest.gantry.control_powered and chest.objective.visible and chest._salvage_target() == null
			and SALVAGE.phase(chest.save_data) == SALVAGE.PARTS_COLLECTED, "Single submission powers gantry"):
		return false
	if not await check_empty(ITEMS.RIGHT_BRIDGE) or not chest._save_journey(SALVAGE.MOVED):
		return false
	chest._refresh_salvage_points()
	if not await check_bridge(chest.objective.global_position, ITEMS.RIGHT_BRIDGE):
		return false
	return expect(console._left_seated and console._right_seated and SALVAGE.phase(chest.save_data) == SALVAGE.READY,
			"Both rods seated, waiting for manual mainframe activation")


func check_empty(item: StringName) -> bool:
	var chest = current_scene
	chest.player.global_position = chest.map.get_node("Markers/CoreMaintenanceConsole").global_position
	await physics_frame
	await press(&"interact")
	return expect(not chest.item_submission.visible, "No empty submission for " + item)


func check_bridge(pickup: Vector2, item: StringName) -> bool:
	var chest = current_scene
	chest.player.global_position = pickup
	await physics_frame
	await press(&"interact")
	if item == ITEMS.LEFT_BRIDGE:
		var rescue = chest.left_rescue
		var dark_tick := -1
		var flashed := false
		for tick in 400:
			if rescue.twin._flash > 0.0:
				flashed = true
			if rescue.core_extinguished and dark_tick < 0:
				dark_tick = tick
				if not expect(rescue._chamber.is_door_closed() and not rescue._cabinet.is_unlocked(), "Lock before power loss"):
					return false
				paused = true
				var elapsed: float = rescue._seal_elapsed
				for frame in 6:
					await physics_frame
				paused = false
				if not expect(rescue._seal_elapsed == elapsed, "Pause holds the shutdown"):
					return false
			if rescue.phase == rescue.Phase.TAKE_BRIDGE:
				if not expect(flashed and dark_tick >= 0 and tick - dark_tick >= 2 * Engine.physics_ticks_per_second
						and not rescue._motor.playing and chest.player.controls_enabled, "Final pulse and silence before release"):
					return false
				break
			await physics_frame
		if not expect(rescue.phase == rescue.Phase.TAKE_BRIDGE and not rescue.has_left_bridge and not paused, "Seal only opens cabinet"):
			return false
		chest.player.global_position = rescue.get_objective_position()
		await physics_frame
		await press(&"interact")
		if not expect(rescue.is_dialogue_open() and not rescue.has_left_bridge and not paused
				and item not in SALVAGE.inventory_items(SAVE.read_save(save_path)), "Dialogue before pickup"):
			return false
		await press(&"dialogue_next")
	for tick in 400:
		if chest.item_acquisition.visible:
			break
		await physics_frame
	if not expect(chest.item_acquisition.visible and paused and chest.item_acquisition._picture.texture != null, "Award " + item):
		return false
	chest.item_acquisition.dismiss()
	await press(&"inventory")
	if not expect(chest.inventory.visible and item in chest.inventory._items and item in SALVAGE.inventory_items(SAVE.read_save(save_path)), "Carry " + item):
		return false
	await press(&"inventory")
	chest.player.global_position = chest.map.get_node("Markers/CoreMaintenanceConsole").global_position
	await physics_frame
	await press(&"interact")
	if not expect(chest.item_submission._quantity.text == "1 / 1" and not chest.item_submission._confirm.disabled, "Ready " + item):
		return false
	if not expect(click_button(chest.item_submission, "取消") and item in SALVAGE.inventory_items(chest.save_data), "Cancel " + item):
		return false
	await press(&"interact")
	chest.save_path = save_path.path_join("blocked.json")
	var clicked := click_button(chest.item_submission, "确认提交")
	chest.save_path = save_path
	if not expect(clicked and item in SALVAGE.inventory_items(chest.save_data), "Failed save retains " + item):
		return false
	await press(&"interact")
	if not expect(click_button(chest.item_submission, "确认提交") and item not in SALVAGE.inventory_items(SAVE.read_save(save_path)), "Submit " + item):
		return false
	print("BRIDGE_PASS ", item)
	return true
