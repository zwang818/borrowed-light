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
	for slot in [chest.empty_left_slot, chest.empty_right_slot]:
		chest.player.global_position = slot.global_position
		await physics_frame
		await press(&"interact")
		var panel = chest.item_submission
		var item := ITEMS.LEFT_BRIDGE if slot == chest.empty_left_slot else ITEMS.RIGHT_BRIDGE
		if not expect(panel.visible and panel._required_item == item and panel._quantity.text == "0 / 1"
				and panel._confirm.disabled, "Empty socket " + item):
			return false
		panel._confirm_submission()
		if not panel.visible or not click_button(panel, "取消"):
			return false
	if not await check_bridge(chest.left_rescue.get_objective_position(), ITEMS.LEFT_BRIDGE):
		return false
	if not chest.right_control_powered or not chest._save_journey(SALVAGE.MOVED):
		return false
	chest._refresh_salvage_points()
	return await check_bridge(chest.objective.global_position, ITEMS.RIGHT_BRIDGE) and SALVAGE.phase(chest.save_data) == SALVAGE.READY


func check_bridge(pickup: Vector2, item: StringName) -> bool:
	var chest = current_scene
	chest.player.global_position = pickup
	await physics_frame
	await press(&"interact")
	if item == ITEMS.LEFT_BRIDGE:
		var rescue = chest.left_rescue
		for tick in 400:
			if rescue.phase == rescue.Phase.TAKE_BRIDGE:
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
		await press(&"interact")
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
	chest.player.global_position = chest.left_rescue.get_objective_position() if item == ITEMS.LEFT_BRIDGE else chest.objective.global_position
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
