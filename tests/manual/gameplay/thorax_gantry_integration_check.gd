extends "res://tests/manual/gameplay/thorax_left_rescue_integration_check.gd"
## One formal journey from a defeated hauler to the mainframe, with no debug
## stages or checkpoint rewrites between scenes. Optional Movie Maker capture.

const SALVAGE := preload("res://scenes/gameplay/thorax_salvage.gd")
const ARENA := "res://scenes/gameplay/thorax_finale.tscn"
const DRIVER := "res://tests/manual/b_combat/thorax_gantry/gantry_driver.gd"
var recording := false


func run() -> void:
	recording = "record" in OS.get_cmdline_user_args()
	if recording:
		RenderingServer.viewport_set_update_mode(root.get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_ALWAYS)
		process_frame.connect(_draw_movie)
	var passed := await _route()
	if not passed and is_instance_valid(player):
		printerr("Stopped at ", player.global_position, " health=", player.health, " paused=", paused)
	Input.action_release(&"b_sprint")
	stop_moving()
	paused = false
	if recording:
		process_frame.disconnect(_draw_movie)
	if is_instance_valid(current_scene):
		current_scene.queue_free()
		await process_frame
		OS.delay_msec(120)
		await process_frame
	SAVE.erase(save_path)
	print("THORAX_GANTRY_INTEGRATION_", "PASS" if passed else "FAIL")
	quit(0 if passed else 1)


func _draw_movie() -> void:
	RenderingServer.force_draw(false)


func _mark(text: String) -> void:
	print("GANTRY_JOURNEY ", text, " frame=", Engine.get_process_frames())


func _route() -> bool:
	if not await _wreck():
		return false
	_mark("THORAX_ENTRY")
	if not await check_wake_and_dialogue():
		return false
	_mark("ESCORT")
	if not await cross_dual_cleaners() or not await seal_and_collect():
		return false
	_mark("LEFT_PICKUP")
	if not await walk_near(room.map.get_node("Markers/CoreMaintenanceConsole").global_position):
		return false
	if not await _submit() or not room.right_control_powered:
		return false
	_mark("LEFT_SUBMITTED")
	Input.action_press(&"b_sprint")
	for point in [Vector2(1412,865), Vector2(1425,1322), Vector2(1906,1292), Vector2(2085,1194)]:
		if not await walk_local(point):
			return false
	if not await operate_breaker():
		return false
	for point in [Vector2(2265,1181), Vector2(2337,1010), Vector2(2337,835), Vector2(2170,709)]:
		if not await walk_local(point):
			return false
	if not await operate_breaker():
		return false
	if not await _use(SALVAGE.UNLOCKED) or not await _recover_module() or not await _use(SALVAGE.FILLED):
		return false
	_mark("FILLED")
	if not await _use(SALVAGE.RUNNING) or not expect(player.pressure == 2, "Fuel once"):
		return false
	_mark("IGNITED")
	if not await walk_near(room.objective.global_position, 12):
		return false
	await press(&"interact")
	if not expect(room.gantry_session.active and paused and not room.cabinet.is_unlocked(), "Enter the crane"):
		return false
	var manual = room.gantry.puzzle.manual
	if not await until(func(): return manual.visible and manual.stage == "manual_idle", 220):
		return expect(false, "First powered visit unfolds the maintenance manual")
	var stored := SAVE.read_save(save_path)
	if not expect(stored.snapshot.room.right_gantry.get("manual_read",false)
			and SALVAGE.phase(stored) == SALVAGE.RUNNING, "Manual checkpoint belongs to this journey"):
		return false
	_mark("MANUAL")
	for option in OS.get_cmdline_user_args():
		if option.begins_with("capture="):
			RenderingServer.viewport_set_update_mode(root.get_viewport_rid(),RenderingServer.VIEWPORT_UPDATE_ALWAYS)
			await process_frame
			RenderingServer.force_draw(false)
			var path := option.trim_prefix("capture=")
			if not expect(root.get_texture().get_image().save_png(path) == OK, "Formal manual screenshot"):
				return false
	var driver = load(DRIVER).new()
	if not await driver.solve(room):
		return false
	if not await until(func(): return not room.gantry_session.active, 180):
		return false
	if not expect(SALVAGE.phase(room.save_data) == SALVAGE.MOVED and not room.item_acquisition.visible, "Manual pickup"):
		return false
	_mark("MOVED")
	if not await walk_near(Vector2(2170,709), 18) or not await _use(SALVAGE.CARRYING):
		return false
	if not room.item_acquisition.visible:
		return false
	_mark("RIGHT_PICKUP")
	await ticks(72)
	await press(&"pause")
	if not await walk_near(Vector2(2170,709), 18) or not await walk_near(Vector2(1893,720), 18):
		return false
	if not await _use(SALVAGE.READY):
		return false
	Input.action_release(&"b_sprint")
	_mark("READY")
	for line in room.left_rescue.MAINFRAME_LINES:
		await ticks(90 if recording else 2)
		await press(&"interact")
	if not expect(room.cabinet.is_taken() and SALVAGE.inventory_items(room.save_data) == [&"thermal_module"], "Both rods seated"):
		return false
	await ticks(52)
	await press(&"interact")
	if not await wait_for_scene(ARENA):
		return false
	_mark("BOSS")
	await ticks(150)
	return expect(current_scene._encounter_started and current_scene.player.pressure == 2, "Playable mainframe encounter")


func _wreck() -> bool:
	var state := FLOW.sanitize({"first_fall":true, "hatch_open":true, "receipt_learned":true, "assembled":true,
		"hauler_second_cleared":true, "hauler_second_valves":2, "ammo":3, "checkpoint":"return"})
	var data := {"first_level_cleared":true, "blueprint_known":true, "pulse_learned":true,
		"workshop_seen":true, "ducts":[], "explored":[], "spine_flow":state,
		"snapshot":{"player":{"global_position":[10250,-1852], "health":5}, "room":{}, "enemies":{}}}
	if SAVE.write_save(save_path,data,SAVE.SPINE) != OK or not await continue_from_title(SAVE.SPINE):
		return false
	var spine = current_scene
	player = spine.hero()
	_mark("WRECK")
	if not await walk_near(spine.anchor("HaulerSalvage"), 20):
		return false
	await ticks(40)
	await press(&"interact")
	if not expect(spine.item_acquisition.visible and spine._inventory_items() == [&"startup_chip"], "Salvage only the startup chip"):
		return false
	_mark("startup_chip")
	await ticks(68)
	await press(&"pause")
	var exit: Vector2 = spine.anchor("ThoraxEntry")
	for tick in 600:
		if spine.thorax_transfer_pending:
			break
		set_move(player.global_position.direction_to(exit))
		await physics_frame
	stop_moving()
	if not expect(spine.thorax_transfer_pending, "Walk to the chest exit " + str(exit)):
		return false
	return await wait_for_scene(SAVE.THORAX) and use_current_thorax()


func _recover_module() -> bool:
	if not await _use(SALVAGE.SEEK_MODULE) or not await walk_local(Vector2(2490,730)) or not await _use(SALVAGE.COOLING):
		return false
	for point in [Vector2(2320,835), Vector2(2320,1044)]:
		if not await walk_local(point):
			return false
	if not await walk_near(room.objective.global_position, 16):
		return false
	await press(&"interact")
	if not expect(room.cooling.visible and paused, "Operate the twin tanks"):
		return false
	for index in [0, 2, 5, 2, 0, 2]:
		await click(room.cooling.controls[index])
	await click(room.cooling.start)
	if not await until(func(): return SALVAGE.phase(room.save_data) == SALVAGE.COOLED and room.objective.visible, 180):
		return false
	_mark("COOLED")
	if not await walk_local(Vector2(2320,1044)) or not await walk_local(Vector2(2320,835)):
		return false
	if not await _use(SALVAGE.MODULE) or not room.item_acquisition.visible or not player.has_thermal_module():
		return false
	await press(&"pause")
	_mark("MODULE")
	return await walk_local(Vector2(2490,730))


func _submit() -> bool:
	await press(&"interact")
	if not room.item_submission.visible:
		return false
	await ticks(38)
	await click(room.item_submission._confirm)
	return not room.item_submission.visible


func _use(next: String) -> bool:
	if not await walk_near(room.objective.global_position, 16):
		return false
	if next == SALVAGE.UNLOCKED:
		await press(&"interact")
		if not expect(not paused and room.status.visible and not room.item_submission.visible, "First press only hints"):
			return false
	if next in [SALVAGE.UNLOCKED, SALVAGE.READY]:
		if not await _submit():
			return false
	else:
		await press(&"interact")
	return expect(await until(func(): return SALVAGE.phase(room.save_data) == next, 120), "Advance to " + next)
