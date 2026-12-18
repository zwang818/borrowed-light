extends SceneTree
## Run as --script with Movie Maker. Drives the F6 scene with input events.
const DRIVER := preload("gantry_driver.gd")
const PLAY := preload("gantry_playtest.tscn")
var room
var driver := DRIVER.new()


func _initialize() -> void:
	call_deferred("_start")


func _start() -> void:
	var options := OS.get_cmdline_user_args()
	if "dry" not in options:
		RenderingServer.viewport_set_update_mode(root.get_viewport_rid(),RenderingServer.VIEWPORT_UPDATE_ALWAYS)
		process_frame.connect(_capture)
	room = PLAY.instantiate()
	root.add_child(room)
	current_scene = room
	driver.bind(room)
	for i in 200:
		if room.entry_ready: break
		await physics_frame
	await driver.wait(32)
	await driver.press(KEY_E)
	var ok: bool = room.gantry.puzzle.active
	if "probe" in options:
		await driver.wait(130)
	elif ok:
		if "manual" in options:
			await driver.wait(264)
			await driver.press(KEY_DOWN)
			await driver.press(KEY_SPACE)
			await driver.wait(93)
			await driver.press(KEY_RIGHT)
			await driver.wait(92)
			await driver.press(KEY_SPACE)
			await driver.press(KEY_UP)
			await driver.wait(125)
			await driver.press(KEY_E)
			await driver.wait(42)
		ok = await driver.solve(room,"direct" not in options)
		if ok: ok = await _pickup()
	print("GANTRY_MOVIE ", "PASS" if ok else "FAIL", " health=",room.player.health,
		" position=",room.player.global_position," frame=",Engine.get_process_frames())
	if process_frame.is_connected(_capture): process_frame.disconnect(_capture)
	room.queue_free()
	await process_frame
	OS.delay_msec(150)
	await process_frame
	quit(0 if ok else 1)


func _capture() -> void:
	RenderingServer.force_draw(false)


func _pickup() -> bool:
	for pos in [Vector2(2410,704),Vector2(2116,704),Vector2(2116,567)]:
		for i in 300:
			var d: Vector2 = pos - room.player.global_position
			if d.length()<10: break
			driver.send(KEY_A,d.x < -6)
			driver.send(KEY_D,d.x > 6)
			driver.send(KEY_W,d.y < -6)
			driver.send(KEY_S,d.y > 6)
			await physics_frame
		for code in [KEY_A,KEY_D,KEY_S,KEY_W]: driver.send(code,false)
		await driver.wait(4)
		print("GANTRY walk ",room.player.global_position)
	await driver.press(KEY_E)
	await driver.wait(85)
	return room.item_acquisition.visible and room.cabinet.is_taken()
