extends SceneTree
## --fixed-fps 30|60|120 --script res://tests/manual/gameplay/protocol_slider/patrol_feedback_check.gd
## Pass -- <directory> to capture the live viewport on a graphical renderer.

const PANEL := preload("res://scenes/gameplay/spine_slider/circuit_panel.gd")
const FIXTURE := preload("res://scenes/gameplay/spine_slider/slider_fixture.gd")
const ROUTE := [0, 1, 2, 5, 4, 7, 6, 3, 0]

var surface := SubViewport.new()
var panel := PANEL.new()
var failures: Array[String] = []
var solves := 0
var exits := 0
var fps := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	# A dedicated surface receives only our input, regardless of the desktop cursor.
	surface.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(surface)
	surface.add_child(panel)
	surface.notify_mouse_entered()
	panel.setup(FIXTURE.ROUTE)
	panel.closed.connect(func(done: bool):
		if done: solves += 1
		else: exits += 1)
	paused = true
	panel.reset()
	check(paused, "reset must release only a pause acquired by the dialog")
	paused = false
	check(FIXTURE.ROUTE == ROUTE and panel.HOLD == 0.65, "authored solution and hold")
	await frames(12)
	fps = roundi(1.0 / panel.get_process_delta_time())
	for display in [Vector2i(1280,720), Vector2i(1920,1080), Vector2i(2560,1440)]:
		await _exercise(display)
	check(solves == 3 and exits == 3, "one cancellation and one unlock per run")
	surface.queue_free()
	# The dummy audio mixer is on a separate clock even with --fixed-fps.
	var finish := Time.get_ticks_msec() + 180
	while Time.get_ticks_msec() < finish:
		OS.delay_msec(8)
		await process_frame
	print("PATROL FEEDBACK ", "PASS" if failures.is_empty() else "FAIL", " ", fps, " FPS")
	quit(int(not failures.is_empty()))

func _exercise(display: Vector2i) -> void:
	surface.size = display
	await process_frame
	panel.reset()
	panel.open()
	await frames(2)
	check(paused and panel.visible, "open")
	var viewport := surface.get_visible_rect().size
	var expected := 0.92 * minf(viewport.x / 920, viewport.y / 844)
	check(surface.size == display and is_equal_approx(panel.scale.x, expected), "viewport fit")
	for i in 9:
		var p := Vector2(254 + 206 * (i % 3), 270 + 145 * (i / 3))
		check(panel._point(i) == p and panel._hit(p + Vector2(48,0)) == i and panel._hit(p + Vector2(49,0)) == -1, "hit radius")
		var screen: Vector2 = panel.get_global_transform_with_canvas() * p
		check(screen.distance_to(viewport / 2 + (p - Vector2(460,422)) * expected) < 0.01, "scaled anchor")
		move_to(i)
		check(panel.mechanism.hover == i, "hover via viewport")
	await capture("idle")
	click(1)
	click(4)
	check(panel.step == 1 and panel.mistakes == 1 and panel.warning == 0.65, "wrong step retains prefix")
	check(panel.mechanism.fault_at == panel.clock, "short starts on input")
	await frames(ceili(fps * 0.12))
	await capture("fault")
	await frames(ceili(fps * 0.6))
	# One press and multiple mouse motions on a single input tick.
	mouse(1,true)
	move_to(2)
	move_to(5)
	move_to(4)
	check(panel.step == 4 and panel.holding and panel.mechanism.starts.size() == 4, "continuous drag without a frame gap")
	await frames(ceili(fps * 0.36))
	check(panel.charge > 0 and panel.charge < 0.65 and panel.mechanism.motor.playing, "clutch turning")
	await capture("partial")
	mouse(4,false)
	await frames(2)
	check(panel.charge == 0 and not panel.mechanism.motor.playing, "partial release")
	mouse(4,true)
	await frames(4)
	key(KEY_ESCAPE)
	check(not paused and not panel.visible and quiet(), "cancel stops all sound")
	panel.open()
	await frames(2)
	check(panel.step == 4 and panel.charge == 0 and panel.mechanism.starts.size() == 4, "resume at retained prefix")
	key(KEY_Z)
	check(panel.step == 3 and panel.mechanism.starts.size() == 3, "undo on retained prefix")
	key(KEY_R)
	check(panel.step == 0 and panel.mechanism.starts.is_empty(), "reset")
	for i in [1,2,5,4]: click(i)
	check(panel.step == 4, "rapid clicks")
	mouse(4,true)
	var started: float
	await frames(floori(0.64 * fps))
	check(panel.charge < panel.HOLD and panel._calibrating(), "no early grant")
	click(7)
	check(panel.step == 4, "cannot bypass calibration")
	# A mouse-up cancels the old hold. Check a fresh, uninterrupted hold to frame precision.
	await frames(2)
	started = panel.clock
	mouse(4,true)
	for i in ceili(fps * 0.70):
		await process_frame
		if panel.charge == panel.HOLD: break
	var elapsed := panel.clock - started
	check(panel.charge == 0.65 and elapsed >= 0.65 - 0.00001 and elapsed <= 0.65 + 1.0 / fps + 0.00001, "hold threshold")
	check(panel.mechanism.locked_at == panel.clock and not panel.mechanism.motor.playing, "arc and latch at hold event")
	await capture("lock")
	for i in [7,6,3,0]: move_to(i)
	mouse(0,false)
	var end := panel.clock
	check(panel.step == 8 and panel.mechanism.starts.size() == 8, "drag through the return route")
	key(KEY_R)
	check(panel.success > 0 and panel.step == 8, "success ignores repeat inputs")
	await frames(ceili(1.16 * fps))
	await capture("success")
	await frames(ceili(0.6 * fps))
	check(not panel.visible and not paused and quiet(), "close on the original countdown")
	print("DISPLAY ", display, " @ ", fps, " hold=", elapsed, " complete=", panel.clock - end,
		" solves=", solves, " faults=", failures.size())

func quiet() -> bool:
	if panel.mechanism.motor.playing: return false
	for voice in panel.mechanism.voices:
		if voice.playing: return false
	return true

func capture(label: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var path := args[0].path_join("patrol_%d_%d_%s.png" % [fps,surface.size.x,label])
	check(surface.get_texture().get_image().save_png(path) == OK, path)

func frames(count: int) -> void:
	for i in count: await process_frame

func key(code: int) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	surface.push_input(event, true)

func mouse(index: int, down: bool) -> void:
	var click_event := InputEventMouseButton.new()
	click_event.position = panel.get_global_transform_with_canvas() * panel._point(index)
	click_event.global_position = click_event.position
	click_event.button_index = MOUSE_BUTTON_LEFT
	click_event.pressed = down
	surface.push_input(click_event,true)

func click(index: int) -> void:
	mouse(index,true)
	mouse(index,false)

func move_to(index: int) -> void:
	var event := InputEventMouseMotion.new()
	event.position = panel.get_global_transform_with_canvas() * panel._point(index)
	event.global_position = event.position
	surface.push_input(event,true)

func check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)
		push_error(label)
