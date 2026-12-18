extends SceneTree
## Exercise the F6 controls through the same input route as a live playtest.
const DEMO := preload("gantry_playtest.tscn")
const PARTS := preload("res://assets/sprites/environment/thorax/gantry/frames.json")
const BINDING := preload("res://assets/sprites/environment/thorax/gantry/anchors.json")
var driver := preload("gantry_driver.gd").new()
var issues: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	if not ok:
		issues.append(label)
		printerr("GANTRY_CHECK ",label)


func press_pad(button: JoyButton) -> void:
	for pressed in [true, false]:
		var pad := InputEventJoypadButton.new()
		pad.button_index = button
		pad.pressed = pressed
		Input.parse_input_event(pad)
		await driver.wait(3)
	await driver.settled()


func _run() -> void:
	var room = DEMO.instantiate()
	root.add_child(room)
	current_scene = room
	driver.bind(room)
	await driver.wait(25)
	var crane = room.gantry.puzzle
	var m = crane.motion
	for key in PARTS.data.atlases:
		var spec: Dictionary = PARTS.data.atlases[key]
		var size: Vector2 = crane.visual._parts[key].get_size()
		check(size == Vector2(spec.size[0],spec.size[1]),"texture "+key)
		for r in spec.rects:
			check(Rect2(Vector2.ZERO,size).encloses(Rect2(r[0],r[1],r[2],r[3])),"UV "+key)
	for name in PARTS.data.actions:
		if m.LIMIT.has(name):
			check(m.LIMIT[name] == PARTS.data.actions[name].duration_frames,"duration "+name)
	var samples: Array = BINDING.data.frames
	check(samples.size() == PARTS.data.atlases.hook.rects.size(),"sample count")
	for sample in samples:
		check(sample.cable_top.size() == 4 and sample.cable_bottom.size() == 4,"ropes")
		for i in 2:
			check(absf(sample.cable_bottom[i][0]-sample.cable_top[i][0])<1.0,"swivel grip")
	print("BINDINGS samples=",samples.size()," atlases=",PARTS.data.atlases.size())
	for i in 8:
		await driver.press(KEY_F1)
		await driver.press(KEY_1+i)
		await driver.wait(8)
		check(crane.active and paused and not room.player.controls_enabled,"stage "+str(i+1))
		check(room.player.get_node("Facing/XiaoyiCombatVisual").global_rotation == 0.0,"operator upright")
		if i==5:
			check(m.action=="heavy_mode_transform" and not m.heavy,"start preview")
			await driver.settled()
			check(m.heavy and not room.cabinet.is_unlocked(),"preview interlock")
		await driver.press(KEY_P)
		await driver.wait(8)
		check(not paused and not crane.active and not crane.motion.done,"reset "+str(i+1))
	print("STAGES tested=8")
	await driver.press(KEY_E)
	await driver.settled()
	check(is_zero_approx(m.turn),"entry E consumed")
	check(crane.snapshot().manual_read and not crane.manual.visible,"first reading complete")
	await driver.press(KEY_F2)
	check(crane.debug_draw,"debug layer")
	await driver.press(KEY_F3)
	check(m.heavy,"heavy debug")
	await driver.press(KEY_F3)
	check(not m.heavy,"light debug")
	await driver.press(KEY_F4)
	await driver.settled()
	check(m.heavy and not crane.snapshot().heavy,"isolated preview")
	await driver.press(KEY_ESCAPE)
	await driver.wait(50)
	check(not m.heavy and not paused and room.player.controls_enabled,"preview exit")
	await driver.press(KEY_E)
	await driver.settled()
	await press_pad(JOY_BUTTON_Y)
	check(m.y==m.PADS.store.y,"pad Y")
	await driver.row(m.PADS.origin.y)
	await driver.row(m.PADS.store.y)
	check(m.z == m.TOP, "W/S switch rails without paying out cable")
	await driver.above("store")
	await press_pad(JOY_BUTTON_A)
	check(m.held == "A" and m.airborne and m.z == m.TOP, "pad A grabs and lifts")
	await press_pad(JOY_BUTTON_LEFT_SHOULDER)
	check(m.turn == 3, "pad turns left")
	await press_pad(JOY_BUTTON_RIGHT_SHOULDER)
	check(m.turn == 0, "pad turns right")
	await driver.above("pressure")
	var worker := CharacterBody2D.new()
	room.add_child(worker)
	worker.global_position = room.map.to_global(m.PADS.pressure)
	await driver.press(KEY_SPACE)
	check(m.held=="A" and m.reason=="actor" and not m.pressure,"blocked by actor")
	worker.queue_free()
	await driver.wait(3)
	await driver.press(KEY_SPACE)
	for tick in 80:
		if m.pressure: break
		await physics_frame
	await driver.press(KEY_ESCAPE)
	await driver.wait(70)
	check(not paused and crane.snapshot().pressure and crane.snapshot().pads.A=="pressure","exit after seat")
	check(not driver.failed,"input trace")
	room.queue_free()
	await process_frame
	OS.delay_msec(120)
	await process_frame
	print("GANTRY_CONTROL_", "PASS" if issues.is_empty() else "FAIL")
	quit(0 if issues.is_empty() else 1)
