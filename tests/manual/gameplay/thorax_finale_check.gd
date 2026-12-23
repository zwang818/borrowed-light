extends "res://tests/manual/gameplay/thorax_salvage_check.gd"

const ARENA := preload("res://scenes/gameplay/thorax_finale.tscn")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		save_path = args[0]
	if args.size() > 1 and args[1].ends_with(".png"):
		capture_path = args[1]
	var passed := await route(0 if "empty" in args else 3)
	await finish_check("THORAX_FINALE_", passed)


func route(pressure: int) -> bool:
	if not seed_legacy_save():
		return false
	var data := SAVE.read_save(save_path)
	data.thorax_flow = {"phase": SALVAGE.PARTS_COLLECTED}
	data.spine_flow.ammo = pressure
	data.snapshot.player.global_position = [1425, 1596]
	# This route calibrates both live breakers without dodging patrols.
	data.snapshot.player.health = 5
	data.snapshot.room.lit_switches = []
	if SAVE.write_save(save_path, data, SAVE.THORAX) != OK or not await resume_from_title(SAVE.THORAX):
		return false
	var chest = current_scene
	for goal in [Vector2(1425,1322), Vector2(1906,1292), Vector2(2085,1194)]:
		if not await walk(chest.player,goal):
			return false
	await press(&"interact")
	if not expect(await PANEL_INPUTS.close_breaker(self, chest.calibrator), "Calibrate near breaker"):
		return false
	if not expect(chest.lighting.is_switch_on("p3_right_near_switch"), "Pull near breaker"):
		return false
	for goal in [Vector2(2265,1181), Vector2(2337,1010), Vector2(2337,835), Vector2(2170,709)]:
		if not await walk(chest.player,goal):
			return false
	await press(&"interact")
	# Leave the locked sweep on F17. The deck lights allow one second of
	# resistance, so the player should not wait for the shutters to close.
	var panel = chest.calibrator
	for tick in 540:
		if not panel.is_open() or chest.lighting.is_switch_on("p3_right_far_switch"):
			break
		var reel: int = panel.current_reel()
		if reel >= 0 and panel.is_lockable(reel):
			PANEL_INPUTS.key(self, KEY_SPACE)
		await physics_frame
	if not expect(panel.is_open() and chest.player.controls_enabled, "Control returns before the guard closes"):
		return false
	if not expect(chest.lighting.is_switch_on("p3_right_far_switch"), "Pull far breaker"):
		return false
	Input.action_press(&"b_sprint")
	var clear := await walk(chest.player, chest.baffle.global_position, 18)
	Input.action_release(&"b_sprint")
	if not clear or not await PANEL_INPUTS.wait_until(self, func(): return not panel.is_open(), 90):
		return false
	await physics_frame
	if not expect(chest.baffle._rectangle_focused and chest.switch_prompt.label.text.ends_with("检查挡板"), "Inspect baffle from the deck"):
		return false
	var before := SAVE.read_save(save_path)
	await press(&"interact")
	if not expect(chest.status.visible and chest.status.label.text == "右桥片好像被压在这下面了，得想办法启动吊臂装置"
			and SAVE.read_save(save_path) == before and not chest.cabinet.is_unlocked(), "Inspection only shows the clue"):
		return false
	if not capture_path.is_empty():
		var original := capture_path
		capture_path = original.get_basename() + "-baffle.png"
		await capture_frame()
		capture_path = original
	print("THORAX_BAFFLE_HINT_PASS")
	var tank_point: Vector2 = chest.tank.global_position + Vector2.DOWN * 29
	if not await walk(chest.player, Vector2(2170,709)) or not await walk(chest.player, tank_point, 18):
		return false
	if not expect(chest._salvage_target() == null and not chest.cooling_line.active, "No tank before chip"):
		return false
	if not await use(SALVAGE.UNLOCKED) or not expect(chest.objective.global_position == tank_point
			and not chest.status.label.text.contains("热工模块") and SALVAGE.inventory_items(chest.save_data).is_empty(), "Chip unlocks tank only"):
		return false
	if not await use(SALVAGE.SEEK_MODULE) or not expect(chest.status.label.text.contains("热工模块")
			and chest.player.pressure == pressure, "Tank reveals module clue"):
		return false
	print("THORAX_GENERATOR_HINT_PASS")
	if not await walk(chest.player, Vector2(2490,730)) or not await use(SALVAGE.COOLING):
		return false
	if not await walk(chest.player, Vector2(2320,835)) or not await walk(chest.player, Vector2(2320,1044)):
		return false
	if not await walk(chest.player, chest.objective.global_position):
		return false
	await press(&"interact")
	if not await solve_cooling(chest) or not await walk(chest.player, Vector2(2320,1044)):
		return false
	if not await walk(chest.player, Vector2(2320,835)) or not await use(SALVAGE.MODULE) or not chest.item_acquisition.visible:
		return false
	await press(&"pause")
	if not await walk(chest.player, Vector2(2490,730)):
		return false
	if not await walk(chest.player, chest.objective.global_position, 15):
		return false
	if pressure == 0:
		await press(&"interact")
		for line in chest.left_rescue.EMERGENCY_DRIP_LINES:
			if not expect(chest.left_rescue.is_dialogue_open() and not chest.player.controls_enabled
					and chest.left_rescue._dialogue._line.text == line[1], "Emergency drip dialogue"):
				return false
			await press(&"dialogue_next")
		if not expect(chest._current_goal() == "启动应急滴注" and chest._objective_label() == "启动应急滴注"
				and chest.player.pressure == 0 and SALVAGE.phase(chest.save_data) == SALVAGE.MODULE, "Manual emergency drip"):
			return false
	chest.save_path = save_path.path_join("blocked.json")
	await press(&"interact")
	chest.save_path = save_path
	if not expect(chest.player.pressure == pressure and SALVAGE.phase(chest.save_data) == SALVAGE.MODULE, "Failed fill refunded"):
		return false
	if not await use(SALVAGE.FILLED) or not await save_and_continue(SAVE.THORAX):
		return false
	chest = current_scene
	if not expect(chest.player.pressure == maxi(0, pressure - 1), "Correct fuel after continue"):
		return false
	print("THORAX_FUEL_PASS ", pressure)
	await capture_frame()
	if not await use(SALVAGE.RUNNING):
		return false
	if "fuel_only" in OS.get_cmdline_user_args():
		return true
	if not await solve_gantry():
		return false
	if not await walk(chest.player,Vector2(2170,709)) or not await use(SALVAGE.CARRYING):
		return false
	if not expect(chest.item_acquisition.visible, "Show right bridge award"):
		return false
	chest.item_acquisition.dismiss()
	print("THORAX_GANTRY_PASS")
	if not await save_and_continue(SAVE.THORAX):
		return false
	chest = current_scene
	if not expect(chest.cabinet.is_taken() and chest.gantry.is_baffle_moved(), "Restore carried bridge"):
		return false
	for goal in [Vector2(2169,709), Vector2(1893,720)]:
		if not await walk(chest.player,goal):
			return false
	if not await use(SALVAGE.READY):
		return false
	if not expect(chest.left_rescue.is_dialogue_open() and not chest.player.controls_enabled, "Bridge insertion opens the mainframe warning"):
		return false
	for line in chest.left_rescue.MAINFRAME_LINES:
		if not expect(chest.left_rescue.is_dialogue_open() and not chest.transfer_pending, "No fight during dialogue"):
			return false
		await press(&"dialogue_next")
	if not expect(not chest.left_rescue.is_dialogue_open() and chest.player.controls_enabled
			and not chest.transfer_pending and chest.status.label.text.contains("启动维护总机"), "Manual start after dialogue"):
		return false
	if not expect(not chest.cabinet.is_unlocked() or chest.cabinet.is_taken(), "No duplicate bridge"):
		return false
	if not await save_and_continue(SAVE.THORAX):
		return false
	chest = current_scene
	if not expect(chest.get_node("Map/Art/CoreService")._right_seated and not chest.night_encounter.visible, "Both seated"):
		return false
	var prepared = chest._prepared_finale
	if not expect(is_instance_valid(prepared) and prepared.initialized and not prepared.is_inside_tree(), "Arena prepared at chapter entry"):
		return false
	await press(&"interact")
	var transition = root.get_node_or_null("EntryLoading")
	if not expect(transition != null and not transition.status_group.visible
			and transition.crossfade and transition.thorax_copy == null and transition.minimum_seconds == 0.0,
			"Mainframe entry fades without the chapter loading card"):
		return false
	if not await wait_scene(ARENA.resource_path):
		return false
	var arena = current_scene
	if not expect(arena == prepared,
			"Enter the prepared arena"):
		return false
	if not expect(arena._encounter_started and arena.player.pressure == maxi(0,pressure-1), "Fight started with earned pressure"):
		return false
	if not expect(arena.selector == null and arena.contacts == null, "Practice tools disabled"):
		return false
	arena.player.apply_damage(99)
	if not await until(func(): return arena.menus.recovery_phase == arena.menus.RecoveryPhase.WAITING):
		return false
	if not click_button(arena.menus,"重试") or not await until(func(): return not paused):
		return false
	if not expect(not arena._encounter_started and arena.player.has_thermal_module() and arena.player.pressure == maxi(0,pressure-1), "Retry"):
		return false
	if not expect(arena.console_cue.visible and arena.console_cue._rectangle_focused
			and arena.controls.visible and arena.controls.label.text.ends_with("启动维护总机")
			and not arena.get_node("HUD/Help").visible, "Retry only shows the journey action strip"):
		return false
	print("THORAX_BOSS_RETRY_PASS")
	await press(&"interact")
	if not expect(arena._encounter_started, "Restart manually"):
		return false
	if not await save_and_continue(SAVE.THORAX) or SALVAGE.phase(current_scene.save_data) != SALVAGE.READY:
		return false
	await press(&"interact")
	if not await wait_scene(ARENA.resource_path):
		return false
	arena = current_scene
	arena.menus.toggle_pause()
	if not click_button(arena.menus, "重试本房间"):
		return false
	var loader = root.get_node("EntryLoading")
	loader.restart_session.path = save_path.path_join("blocked.json")
	if not await until(func(): return loader.failed):
		return false
	loader._cancel()
	await process_frame
	if not expect(paused and current_scene == arena and arena._encounter_started and
			SALVAGE.phase(SAVE.read_save(save_path)) == SALVAGE.READY, "Failed restart preserves the paused fight"):
		return false
	arena.menus.toggle_pause()
	return await restart_chapter_and_check() and current_scene.player.pressure == pressure


func use(next: String) -> bool:
	var chest = current_scene
	if not await walk(chest.player, chest.objective.global_position, 18):
		return false
	await press(&"interact")
	if next == SALVAGE.UNLOCKED and not await read_chip_monologue(chest):
		return false
	if next in [SALVAGE.UNLOCKED, SALVAGE.READY] and not click_button(chest.item_submission, "确认提交"):
		return false
	for tick in 100:
		if SALVAGE.phase(chest.save_data) == next:
			return true
		await physics_frame
	printerr("Expected ",next," at ",chest.player.global_position," got ",SALVAGE.phase(chest.save_data)," ",chest.status.label.text)
	return false
