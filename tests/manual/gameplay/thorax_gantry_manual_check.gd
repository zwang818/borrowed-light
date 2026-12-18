extends SceneTree
## Same F6 scene and input path as a player. Pass an absolute capture directory
## after -- to also inspect the layout using a graphics driver.
const SCENE := preload("res://tests/manual/b_combat/thorax_gantry/gantry_playtest.tscn")
var driver := preload("res://tests/manual/b_combat/thorax_gantry/gantry_driver.gd").new()
var root_dir := ""
var failed := false


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		printerr("MANUAL ",message)


func _capture(label: String) -> void:
	if root_dir.is_empty(): return
	await process_frame
	RenderingServer.force_draw(false)
	var screenshot := root.get_texture().get_image()
	_expect(screenshot.save_png(root_dir.path_join(label+".png")) == OK,"snapshot "+label)


func _run() -> void:
	var options := OS.get_cmdline_user_args()
	if options.size() and options[0].is_absolute_path():
		root_dir = options[0]
		RenderingServer.viewport_set_update_mode(root.get_viewport_rid(),RenderingServer.VIEWPORT_UPDATE_ALWAYS)
	var room = SCENE.instantiate()
	root.add_child(room)
	current_scene = room
	driver.bind(room)
	await driver.wait(42)
	await driver.press(KEY_E)
	var crane = room.gantry.puzzle
	var page = crane.manual
	var m = crane.motion
	await driver.wait(102)
	_expect(page.visible and page.stage == "manual_release","first visit latch")
	await driver.wait(36)
	_expect(page.stage == "manual_unfold","folds")
	await driver.wait(48)
	_expect(page.stage == "manual_idle" and crane.snapshot().manual_read,"read checkpoint")
	await _capture("manual")
	await driver.press(KEY_DOWN)
	_expect(page.selected == 2,"spring cutaway")
	await driver.press(KEY_SPACE)
	await driver.wait(42)
	_expect(page.zoomed and m.held.is_empty(),"zoom consumed space")
	await _capture("limit")
	await driver.press(KEY_RIGHT)
	await driver.wait(66)
	_expect(page.selected == 3,"circuit cutaway")
	await _capture("circuit")
	await driver.press(KEY_SPACE)
	await driver.press(KEY_UP)
	await driver.wait(83)
	_expect(page.selected == 1 and not page.zoomed,"four claw comparison")
	await _capture("heavy")
	await driver.press(KEY_ESCAPE)
	await driver.wait(36)
	_expect(not page.visible and paused and crane.active,"Esc returns to controls")
	await _capture("worksite")
	var back := InputEventJoypadButton.new()
	back.button_index = JOY_BUTTON_BACK
	back.pressed = true
	root.push_input(back,true)
	await driver.wait(24)
	_expect(page.visible and page.stage == "manual_idle","Back reopens")
	var hover := InputEventMouseMotion.new()
	hover.position = page._offset()+page.BOXES[3].get_center()*page._ratio()
	root.push_input(hover,true)
	_expect(page.selected == 3,"mouse inspection")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	root.push_input(click,true)
	await driver.wait(37)
	_expect(not page.visible and m.action == "", "mouse confirmation")
	crane._idle = 29.9
	await driver.wait(10)
	_expect(crane._text == "也许可以再看看维修手册。","timed reminder")
	crane._idle = 59.9
	await driver.wait(10)
	await driver.press(KEY_H)
	await driver.wait(24)
	_expect(page._tip == "限位机构需要持续的外部压力。","principle only")
	await driver.press(KEY_SPACE)
	await driver.wait(35)
	_expect(not page.visible and m.action == "", "space on whole sheet")
	await driver.above("store")
	_expect(crane._idle > 60, "movement does not reset idle timer")
	await driver.press(KEY_SPACE)
	await driver.wait(12)
	var at: Vector3 = m.hook()
	var frame: int = m.frame
	await driver.press(KEY_H)
	await driver.wait(35)
	_expect(page.stage == "manual_idle" and m.hook() == at and m.frame == frame and m.action == "auto_lower","inspect during descent")
	await driver.press(KEY_E)
	await driver.wait(35)
	await driver.settled()
	_expect(m.held == "A" and m.airborne and not driver.failed and crane._idle < 4,"resume auto lift")
	driver.send(KEY_D,true)
	await driver.wait(10)
	driver.send(KEY_D,false)
	at = m.hook()
	var velocity: float = m.vx
	var angle: float = m.angle
	await driver.press(KEY_H)
	driver.send(KEY_R,true)
	await driver.wait(85)
	driver.send(KEY_R,false)
	_expect(page.visible and m.hook() == at and m.angle == angle and m.vx == velocity and m.airborne
		and m.held == "A" and crane.snapshot().pads.A == "store","no motion, no reset, stable save")
	await driver.press(KEY_H)
	await driver.wait(45)
	_expect(m.held == "A" and not page.visible and at != m.hook(),"preserve inertia")
	await driver.press(KEY_H)
	await driver.wait(24)
	room.gantry_session.abort()
	_expect(not paused and not page.visible and room.player.controls_enabled and m.pads.A == "store"
		and m.held.is_empty() and crane.snapshot().manual_read,"abort restores control")
	room.queue_free()
	await process_frame
	OS.delay_msec(120)
	await process_frame
	print("THORAX_GANTRY_MANUAL_", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)
