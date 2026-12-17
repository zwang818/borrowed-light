extends SceneTree
## Real key and pointer input under a fully paused world. Set the render rate
## with --fixed-fps and the optional matching physics rate with -- hz=120.
const DEVICE := preload("res://core_synchronizer/core_synchronizer.tscn")
var panel
var commits := 0
var solutions := 0
var wrong := 0
var correct := 0
var failures: Array[String] = []
var warning_seen := false
var capture := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("hz="):
			Engine.physics_ticks_per_second = int(arg.trim_prefix("hz="))
		if arg.begins_with("frames="):
			capture = arg.trim_prefix("frames=")
	_run.call_deferred()


func _check(ok: bool, why: String) -> void:
	if not ok:
		failures.append(why)
		printerr("CORE_SYNC_ERROR ", why)


func _run() -> void:
	var host := Node2D.new()
	root.add_child(host)
	current_scene = host
	panel = DEVICE.instantiate()
	host.add_child(panel)
	panel.attempted.connect(func(_stage, ok):
		if ok:
			correct += 1
		else:
			wrong += 1)
	panel.committed.connect(func():
		_check(panel.phase == &"sync_complete" and panel.phase_frame() == 25 and paused, "F25 committed while paused")
		commits += 1)
	panel.solved.connect(func():
		_check(not panel.visible and not paused and warning_seen, "handoff follows brownout and closure")
		solutions += 1)
	panel.present()
	_check(paused and panel.visible and not host.can_process(), "world paused")
	_press(KEY_ESCAPE)
	_check(not panel.visible and not paused and commits == 0, "escape during open")
	panel.present()
	_validate_windows()
	_check(await _until(func(): return panel.phase == &"core_idle", 2), "boot")
	_capture("idle")
	for i in 3:
		_check(not panel.can_sync(), "miss is outside both slots")
		_press(KEY_SPACE)
		_check(panel.phase == &"sync_fail" and panel.stage == 0, "failure does not progress")
		_press(KEY_SPACE)
		_check(wrong == i + 1, "failure debounce")
		if i == 1:
			_capture("miss")
		_check(await _until(func(): return panel.phase == &"core_idle", 0.37), "failed contact resumes")
	_check(is_equal_approx(panel.window_seconds(), 0.576), "three misses widen window")
	_check(await _until(panel.can_sync, 3), "first contact")
	_capture("ready")
	_press(KEY_E)
	_check(panel.stage == 1 and panel.phase == &"sync_success", "E contact")
	_check(await _until(func(): return panel.phase == &"core_idle", 0.75), "next round")
	_check(is_equal_approx(panel.window_seconds(), 0.36), "assist reset")
	_check(await _until(func(): return panel.logic.in_slot(1), 2.2), "right brush arrives early")
	_click()
	_check(wrong == 4 and panel.stage == 1 and panel._missed == [true, false], "one-sided miss keeps first stage")
	_check(await _until(panel.can_sync, 3), "second contact")
	_click()
	_check(panel.stage == 2, "mouse contact")
	_check(await _until(panel.can_sync, 3), "third contact")
	_press(KEY_SPACE)
	_check(panel.stage == 3 and correct == 3, "Space contact")
	_check(await _until(func(): return panel.phase == &"sync_complete" and panel.phase_frame() == 24, 2), "before relay")
	_check(not panel.complete and paused and commits == 0 and solutions == 0, "no early commit")
	_capture("stable")
	_check(await _until(func(): return commits == 1, 0.1), "relay event")
	_press(KEY_ESCAPE)
	_press(KEY_E)
	_check(panel.visible and panel.complete and paused, "committed sequence is atomic")
	_check(await _until(func(): return panel.phase_frame() == 29, 0.35), "brownout")
	warning_seen = panel._dim_right() and panel._level(1) < 8 and panel._level(0) == 19
	_capture("warning")
	_check(await _until(func(): return not panel.visible, 1.2), "shutters close")
	_check(not paused and commits == 1 and solutions == 1, "one successful handoff")
	panel.present()
	_check(not panel.visible, "cannot reopen committed puzzle")
	panel.reset()
	panel.present()
	_check(paused and panel.stage == 0 and not panel.complete, "fresh replay")
	panel.reset()
	_check(not paused and commits == 1 and solutions == 1, "reset releases pause")
	panel.present()
	host.queue_free()
	await process_frame
	await process_frame
	_check(not paused, "scene exit releases pause")
	print("CORE_SYNCHRONIZER_", "PASS" if failures.is_empty() else "FAIL", " physics_hz=", Engine.physics_ticks_per_second,
		" correct=", correct, " wrong=", wrong, " commits=", commits, " solved=", solutions, " warning=", warning_seen, " ", failures)
	quit(0 if failures.is_empty() else 1)


func _validate_windows() -> void:
	var logic := preload("res://core_synchronizer/sync_logic.gd").new()
	logic.configure(panel.logic.timing)
	for stage in 3:
		for fps in [30, 60, 120]:
			logic.start_round(stage)
			var frames := 0
			var count := 0
			var previous := -1
			var entered := false
			var max_wait := 0.0
			for tick in (fps * 29):
				var visible: bool = absf(logic.angle.x) <= logic.half_angle() + 0.0000001 and absf(logic.angle.y) <= logic.half_angle() + 0.0000001
				_check(logic.aligned() == visible, "visible angles match contact")
				if visible:
					frames += 1
					if not entered:
						if previous >= 0:
							max_wait = maxf(max_wait, float(tick - previous) / fps)
						previous = tick
				elif entered:
					_check(absf(float(frames) / fps - logic.window_seconds()) <= 1.01 / fps, "measured overlap")
					count += 1
					frames = 0
				entered = visible
				logic.advance(1.0 / fps)
			_check(max_wait < 3.0 and count >= 10, "repeated common windows")
			print("CORE_WINDOWS round=", stage + 1, " fps=", fps, " duration=", logic.window_seconds(), " max_interval=", max_wait)


func _until(condition: Callable, seconds: float) -> bool:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func _press(code: Key) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = down
		root.push_input(key, true)


func _click() -> void:
	for down in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.position = root.get_visible_rect().get_center()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = down
		root.push_input(mouse, true)


func _capture(label: String) -> void:
	if capture.is_empty() or DisplayServer.get_name() == "headless":
		return
	RenderingServer.viewport_set_update_mode(root.get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_ALWAYS)
	panel.board.queue_redraw()
	RenderingServer.force_draw(false)
	root.get_texture().get_image().save_png(capture.path_join("live_" + label + ".png"))
