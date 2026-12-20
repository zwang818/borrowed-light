extends "res://tests/manual/gameplay/thorax_salvage_check.gd"
## Snapshot fixtures go through the same JSON validation and room loading as a save.
const POWERED := {
	"pads": {"A":"pressure", "B":"socket", "C":"origin", "D":"temp"},
	"turns": {"A":0,"B":2,"C":0,"D":0},
	"pressure":true,"power":true,"heavy":true,"done":false,
}


func run() -> void:
	var passed := await check_gantry_save()
	await finish_check("THORAX_GANTRY_SAVE_", passed)


func check_gantry_save() -> bool:
	if not seed_legacy_save():
		return false
	var data := SAVE.read_save(save_path)
	data.thorax_flow = {"phase": SALVAGE.RUNNING}
	data.snapshot.player.global_position = [1840, 612] # Formerly bare deck, now the storage cradle.
	data.snapshot.room.escort_lights = {"p3_right_far_switch": 22.0}
	if SAVE.write_save(save_path, data, SAVE.THORAX) != OK or not await resume_from_title(SAVE.THORAX):
		return false
	var chest = current_scene
	var crane = chest.gantry.puzzle
	if not expect(chest.player.global_position.distance_to(chest.gantry_check.global_position) < 8
			and crane.snapshot().pads.A == "store" and not crane.snapshot().power
			and chest.gantry.generator_running and not chest.cabinet.is_unlocked(),
			"Old RUNNING saves start with ordinary power and all four loads"):
		return false
	crane.restore_snapshot(POWERED.duplicate(true), false)
	if not await save_and_continue(SAVE.THORAX):
		return false
	chest = current_scene
	crane = chest.gantry.puzzle
	if not expect(crane.snapshot().heavy and crane.snapshot().turns.B == 2 and crane.snapshot().pads.D == "temp"
			and not chest.cabinet.is_unlocked(), "Stable heavy layout survives save and Continue"):
		return false
	var zoom: Vector2 = chest.camera.zoom
	var pressure: int = chest.player.pressure
	await press(&"interact")
	if not expect(chest.gantry_session.active and paused and not chest.player.controls_enabled, "Clock acquired"):
		return false
	var lights: Dictionary = chest.night_encounter.clock.snapshot_remaining()
	var cleaner: Vector2 = chest.night_encounter.cleaner.global_position
	var foot: Vector2 = chest.player.global_position
	Input.action_press("move_right")
	await press(&"shoot")
	for tick in 120:
		await physics_frame
	Input.action_release("move_right")
	var driver = load(DRIVER).new()
	driver.bind(chest)
	if not expect(crane.manual.visible and not crane.snapshot().manual_read, "First boot releases manual"):
		return false
	await driver.settled()
	if not expect(SAVE.read_save(save_path).snapshot.room.right_gantry.manual_read, "Reading checkpoint in current journey"):
		return false
	PANEL_INPUTS.key(self, KEY_TAB)
	if not expect(is_zero_approx(chest.player.get_node("Facing/XiaoyiCombatVisual").global_rotation)
			and lights.size() > 0 and chest.night_encounter.clock.snapshot_remaining() == lights
			and chest.night_encounter.cleaner.global_position == cleaner and chest.player.global_position == foot
			and chest.player.pressure == pressure and not chest.inventory.visible and chest.camera.zoom != zoom,
			"Clock, cleaner, ammo and player are frozen while camera and console retain control"):
		return false
	var event := InputEventKey.new()
	event.physical_keycode = KEY_R
	event.keycode = KEY_R
	event.pressed = true
	Input.parse_input_event(event)
	for tick in 58:
		await physics_frame
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	await physics_frame
	if not expect(crane.snapshot().manual_read and not crane.snapshot().heavy and not crane.snapshot().pressure and crane.snapshot().pads.A == "store"
			and SALVAGE.phase(chest.save_data) == SALVAGE.RUNNING and chest.right_control_powered
			and chest.player.has_thermal_module() and chest.gantry.generator_running, "Hold R resets only the layout"):
		return false
	await driver.take("A")
	await driver.lift()
	if not expect(not driver.failed and crane.motion.airborne and crane.motion.pads.A.is_empty()
			and chest._save_journey() and SAVE.read_save(save_path).snapshot.room.right_gantry.pads.A == "store",
			"Window-close snapshot while carrying stores the last supported pose"):
		return false
	await press(&"pause")
	if not expect(await PANEL_INPUTS.wait_until(self, func(): return not paused, 100)
			and chest.player.controls_enabled and chest.camera.zoom.is_equal_approx(zoom)
			and crane.motion.held.is_empty() and crane.motion.pads.A == "store"
			and chest.menus.page == chest.menus.Page.CLOSED, "Esc restores exploration without pause menu"):
		return false
	await physics_frame
	await physics_frame
	if not expect(chest.night_encounter.clock.snapshot_remaining() != lights, "Clock advances after exit"):
		return false
	await press(&"inventory")
	if not expect(chest.inventory.visible, "Inventory reclaimed Tab"):
		return false
	await press(&"inventory")
	if not await save_and_continue(SAVE.THORAX):
		return false
	chest = current_scene
	crane = chest.gantry.puzzle
	driver.bind(chest)
	if not expect(crane.snapshot().manual_read and not crane.manual.visible, "Read flag survives a fresh title continue"):
		return false
	var reset := SAVE.read_save(save_path)
	if not expect(reset.snapshot.room.right_gantry.pads.A == "store", "Saved reset layout"):
		return false
	# The room must show its save error rather than hiding it beneath the crane UI.
	await press(&"interact")
	await driver.wait(105)
	if not expect(not crane.manual.visible and crane.snapshot().manual_read, "No repeat release after reset and re-entry"):
		return false
	await driver.settled()
	await driver.take("A")
	await driver.lift()
	await driver.above("pressure")
	chest.save_path = save_path.path_join("blocked.json")
	await driver.press(KEY_SPACE)
	var released := await PANEL_INPUTS.wait_until(self, func(): return not paused, 160)
	chest.save_path = save_path
	if not expect(released and crane.snapshot().pads.A == "store" and not crane.snapshot().pressure
			and chest.status.visible and chest.get_node("HUD").visible, "Failed pressure checkpoint restores the layout"):
		return false
	if not await _failed_landing(chest, driver):
		return false
	# Pre-puzzle MOVED saves never replay the crane or lose their open cabinet.
	return await _old_moved(reset)


func _failed_landing(chest, driver) -> bool:
	var crane = chest.gantry.puzzle
	crane.restore_snapshot(POWERED.duplicate(true), false)
	if not chest._save_journey():
		return false
	await press(&"interact")
	await driver.settled()
	await driver.take("C")
	await driver.lift()
	if not expect(not driver.failed and crane.motion.airborne, "Lift the baffle on restored heavy power"):
		return false
	chest.save_path = save_path.path_join("blocked.json")
	await driver.above("drop")
	await driver.press(KEY_SPACE)
	var released := await PANEL_INPUTS.wait_until(self, func(): return not paused, 230)
	chest.save_path = save_path
	return expect(released and SALVAGE.phase(chest.save_data) == SALVAGE.RUNNING and not chest.cabinet.is_unlocked()
		and crane.snapshot().heavy and crane.snapshot().pads.C == "origin" and not chest.gantry.is_baffle_moved(),
		"Final write failure restores the previous heavy checkpoint, leaving the cabinet locked")


func _old_moved(data: Dictionary) -> bool:
	current_scene.queue_free()
	await process_frame
	data.thorax_flow = {"phase": SALVAGE.MOVED}
	data.snapshot.room.erase("right_gantry")
	if SAVE.write_save(save_path, data, SAVE.THORAX) != OK or not await resume_from_title(SAVE.THORAX):
		return false
	var chest = current_scene
	return expect(chest.gantry.puzzle.snapshot().done and chest.gantry.is_baffle_moved()
			and chest.cabinet.is_unlocked() and not chest.cabinet.is_taken()
			and chest.map.get_node("RightBaffleOriginBlocker/Collision").disabled
			and not chest.map.get_node("RightBaffleDropBlocker/Collision").disabled, "Legacy MOVED layout and cable interlock")
