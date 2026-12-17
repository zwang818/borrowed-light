extends SceneTree
## Headless regression. Input-based playthrough followed by deterministic timing fixtures.

const PANEL := preload("res://power_calibrator/calibrator.tscn")
const TICK := 1.0 / 24.0
const PERIODS := [2.1, 1.8, 1.5]
const START_POSES := [6, 8, 13]

var panel
var failures: Array[String] = []
var attempts: Array[bool] = []
var finishes: Array[bool] = []
var connections: Array[int] = []
var cues: Array[StringName] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	panel = PANEL.instantiate()
	root.add_child(panel)
	current_scene = panel
	panel.powered.connect(func(): connections.append(panel.phase_frame()))
	panel.closed.connect(func(ok): finishes.append(ok))
	panel.attempted.connect(func(_index, ok): attempts.append(ok))
	panel.cue.connect(func(event, _index): cues.append(event))
	if not panel.open_panel():
		printerr("CALIBRATOR_MISSING_ASSETS")
		quit(1)
		return
	_check_sheets()
	await _live_run()
	_periods_and_pose_controls()
	_cancel_cases()
	_failure_and_power()
	_interrupted_connection()
	panel.queue_free()
	await process_frame
	_check(await _host_loop() == true, "Host integration reached calibration and both direct circuit pulls")
	print("CALIBRATOR_", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	quit(0 if failures.is_empty() else 1)


func _check(ok: bool, message: String) -> void:
	if not ok:
		printerr("CALIBRATOR_ASSERT ", message)
		failures.append(message)


func _check_sheets() -> void:
	var atlas: Dictionary = load("res://power_calibrator/frames.json").data
	var anchors: Dictionary = load("res://power_calibrator/anchors.json").data
	var frame_count := 0
	for key in atlas.clips:
		var clip: Dictionary = atlas.clips[key]
		var texture := load("res://power_calibrator/" + String(clip.file)) as Texture2D
		_check(texture != null and clip.fps == 24 and clip.pivot.size() == 2, "Import and metadata " + key)
		if texture == null:
			continue
		var atlas_bounds := Rect2(Vector2.ZERO, texture.get_size())
		for frame in clip.frames:
			var r: Array = frame.rect
			var piece := Rect2(r[0], r[1], r[2], r[3])
			_check(piece.has_area() and atlas_bounds.encloses(piece), "Packed frame inside " + key)
			frame_count += 1
		for event in clip.events:
			_check(event.frame >= 1 and event.frame <= clip.frames.size(), "In-range event " + key)
	for i in 3:
		var wheel: Dictionary = anchors.reels[i]
		for j in 24:
			var contact: Dictionary = wheel.contact_track[j]
			var frame: Dictionary = atlas.clips.reel_roll.frames[j]
			var aligned: bool = contact.visible and absf(contact.position[1] - anchors.slot.y) <= anchors.slot.half_height
			_check(contact.position == frame.contact_positions[i] and aligned == frame.lockable
				and aligned == (j in [23, 0, 1]), "Contact projection agrees with lock phase")
	print("CALIBRATOR_ATLAS sheets=", atlas.clips.size(), " frames=", frame_count, " contacts=72")


func _press(key: Key, echo := false, shift := false) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = key
		e.shift_pressed = shift
		e.pressed = down
		e.echo = echo and down
		root.push_input(e, true)


func _click(button: MouseButton) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = down
		root.push_input(e, true)


func _live_run() -> void:
	_check(not panel.open_panel(), "A running session rejects a second open")
	_check(panel.visible and panel.get_node("Shade").color.a == 0.25, "World remains visible")
	for i in 3:
		_check(panel.get_roll_frame(i) == START_POSES[i], "Opening pose for reel %d" % i)
	_press(KEY_SPACE)
	_check(attempts.is_empty(), "No locking before the slot is live")
	var started := Engine.get_physics_frames()
	var missed := false
	for i in 720:
		await physics_frame
		if not panel.is_open():
			break
		var reel: int = panel.current_reel()
		if reel < 0:
			continue
		if reel == 1 and not missed:
			if not panel.is_lockable(reel):
				_click(MOUSE_BUTTON_LEFT)
				missed = true
		elif panel.is_lockable(reel):
			_press(KEY_SPACE, true)
			_check(panel.current_reel() == reel, "Ignore keyboard echo")
			_press(KEY_SPACE)
			_click(MOUSE_BUTTON_LEFT)
			_check(panel.current_reel() == -1, "Swallow extra input during the pawl animation")
	_check(attempts == [true, false, true, true], "Natural input route includes a miss on the second wheel")
	_check(connections == [17] and finishes == [true] and not panel.visible, "Power only on F17 then close")
	_check(cues.count(&"sparks") == 1 and cues.count(&"clamp") == 3 and cues.count(&"lamp_on") == 3,
		"One miss and three pawls")
	print("CALIBRATOR_LIVE ticks=", Engine.get_physics_frames() - started, " attempts=", attempts,
		" powered=", connections, " closed=", finishes)


func _open_at(first := 6) -> void:
	panel.reset_panel()
	cues.clear()
	connections.clear()
	finishes.clear()
	attempts.clear()
	_check(panel.set_roll_frame(0, first) and panel.open_panel(), "Set initial pose and begin")
	panel.set_physics_process(false)


func _step(frames: float) -> void:
	panel._physics_process(TICK * frames)


func _lock_window_ms(i: int) -> float:
	# Subdivide a 60 Hz step to resolve the fractional millisecond edges of the slot.
	# Enter from pose 22, follow the real contact across the 23 -> 0 seam and stop at 2.
	var sample_rate := 2400
	var samples := 0
	_check(panel.set_roll_frame(i, 22), "Position before the lock window")
	for tick in sample_rate:
		if panel.is_lockable(i):
			samples += 1
		elif samples > 0:
			break
		panel._physics_process(1.0 / sample_rate)
	_check(panel.get_roll_frame(i) == 2, "The contact clears the slot at pose 2")
	return samples * 1000.0 / sample_rate


func _periods_and_pose_controls() -> void:
	_open_at()
	_step(16)
	_check(panel.phase == &"roll" and panel.current_reel() == 0, "Open lasts 16 frames")
	var windows: Array[float] = []
	for i in 3:
		var start: int = panel.get_roll_frame(i)
		var ticks := roundi(PERIODS[i] * 60)
		for j in ticks:
			panel._physics_process(1.0 / 60.0)
		_check(panel.get_roll_frame(i) == start, "Full rotation returns to the same pose for reel %d" % i)
		var actual := _lock_window_ms(i)
		windows.append(actual)
		_check(is_equal_approx(actual, [262.5, 225.0, 187.5][i]), "New contact duration for reel %d" % i)
		_check(panel.set_reel_period(i, [1.4, 1.2, 1.0][i]), "Select previous period for comparison")
		var previous := _lock_window_ms(i)
		_check(is_equal_approx(actual, previous * 1.5), "New lock duration increased by 50 percent")
		_check(panel.set_reel_period(i, PERIODS[i]), "Restore the new period")
		_check(panel.stop_reel(i), "Stop individual wheel")
		var at: int = panel.get_roll_frame(i)
		var neighbor := (i + 1) % 3
		var other: int = panel.get_roll_frame(neighbor)
		_step(5)
		_check(panel.get_roll_frame(i) == at, "Stopped wheel holds its pose")
		_check(panel.get_roll_frame(neighbor) != other, "Stopping one wheel does not freeze the next")
		for frame in 24:
			_check(panel.set_roll_frame(i, frame) and panel.get_roll_frame(i) == frame, "Seek any roll frame")
			_check(panel.is_lockable(i) == (frame in [23, 0, 1]), "Only the displayed contact poses latch")
		_check(panel.restart_reel(i, 11), "Restart at a chosen frame")
	_check(not panel.set_reel_period(0, 0) and not panel.set_reel_period(1, INF)
		and not panel.set_roll_frame(0, 24) and not panel.stop_reel(-1), "Reject invalid inputs")
	_check(panel.set_roll_frame(0, 11) and panel.set_reel_period(0, 2.0), "Set a custom period")
	_step(12)
	_check(panel.get_roll_frame(0) == 17, "Custom speed has no phase discontinuity")
	panel.set_reel_period(0, PERIODS[0])
	print("CALIBRATOR_WINDOWS periods=", PERIODS, " start=", START_POSES, " lock_ms=", windows)


func _cancel_cases() -> void:
	for f in range(1, 17):
		_open_at()
		_step(f - 1)
		_press(KEY_ESCAPE)
		_check(panel.phase == &"cancel", "Escape interrupts opening on frame %d" % f)
		_step(20)
		_check(finishes == [false] and connections.is_empty() and not cues.has(&"release"), "No lever on cancelled opening")
	_open_at(0)
	_step(16)
	_click(MOUSE_BUTTON_LEFT)
	_step(4)
	_click(MOUSE_BUTTON_RIGHT)
	_step(20)
	_check(finishes == [false] and connections.is_empty() and not cues.has(&"lamp_on"), "Cancel a pawl in motion")


func _last_power() -> void:
	for i in 3:
		panel.set_roll_frame(i, 0)
		_press(KEY_SPACE)
		_step(10)


func _failure_and_power() -> void:
	_open_at(23)
	_step(16)
	_press(KEY_SPACE)
	_step(2)
	_check(cues.has(&"flash") and not cues.has(&"clamp"), "Flash before the pawl")
	_step(1)
	_check(cues.has(&"clamp") and not cues.has(&"lamp_on"), "F4 pawl")
	_step(4)
	_check(cues.has(&"lamp_on"), "F8 lamp")
	_step(3)
	_check(panel.get_reel_state(0) == &"reel_locked", "Locked pose persists")
	panel.set_roll_frame(1, 9)
	var other: int = panel.get_roll_frame(2)
	_click(MOUSE_BUTTON_LEFT)
	_step(1)
	_check(not cues.has(&"sparks"), "F2 before sparks")
	_step(1)
	_check(cues.has(&"sparks") and panel.get_roll_frame(1) == 9, "F3 sparks over the missed pose")
	_step(6)
	_check(panel.get_reel_state(0) == &"reel_locked" and panel.get_roll_frame(1) == 9
		and panel.get_reel_state(1) == &"roll" and panel.get_roll_frame(2) != other,
		"Miss preserves old locks and the missed angle while the third reel turns")
	_check(panel.restart_reel(0, 2), "Explicit replay releases only one pawl")
	_last_power()
	_check(panel.phase == &"power_on" and not panel.cancel_panel(), "Power cycle is an atomic action")
	_step(15.99)
	_check(connections.is_empty() and panel.phase_frame() == 16, "No early light at the end of F16")
	_step(0.01)
	_check(connections == [17] and panel.phase_frame() == 17, "F17 is the only light event")
	_step(8)
	_check(panel.phase == &"close" and panel.phase_frame() == 1, "Full 24-frame power cycle")
	_step(11)
	_check(panel.visible and panel.phase_frame() == 12 and cues.has(&"shut"), "F12 cover is visible")
	_step(12)
	_check(not panel.is_open() and finishes == [true] and connections == [17], "No double completion")


func _interrupted_connection() -> void:
	_open_at()
	_step(16)
	_last_power()
	_step(15)
	panel.reset_panel()
	_step(60)
	_check(connections.is_empty() and finishes.is_empty(), "Reset before F17 discards the pending light")
	_open_at()
	_step(16)
	_last_power()
	panel.powered.connect(panel.reset_panel, CONNECT_ONE_SHOT)
	_step(45)
	_check(connections == [17] and finishes.is_empty() and not panel.is_open(), "Synchronous reset discards remaining cue time")
	_open_at()
	_step(16)
	_last_power()
	_step(60)
	_check(connections == [17] and finishes == [true], "One coarse update crosses all remaining cues exactly once")


func _host_loop() -> bool:
	var room = load("res://tests/manual/b_combat/power_calibrator/deck.tscn").instantiate()
	if not room.has_method("reset_playtest"):
		room.free()
		return false
	room.progress_file = ""
	root.add_child(room)
	current_scene = room
	for i in 900:
		if room.entry_ready:
			break
		await physics_frame
	if not room.entry_ready:
		_check(false, "F6 deck could not start")
		room.queue_free()
		return false
	panel = room.panel
	_check(not room.unlocked, "Test starts without any saved calibration")
	connections.clear()
	finishes.clear()
	var pulls: Array[String] = []
	panel.powered.connect(func(): connections.append(panel.phase_frame()))
	panel.closed.connect(func(ok): finishes.append(ok))
	room.lighting.switch_pulled.connect(func(id): pulls.append(id))
	_press(KEY_E)
	await physics_frame
	_check(panel.phase == &"open", "E at the real breaker")
	_press(KEY_P)
	_check(not panel.is_open() and not room.powered and not room.unlocked and finishes.is_empty(), "P aborts a pending open")
	_press(KEY_E)
	for i in 45:
		await physics_frame
	_check(panel.phase == &"roll", "Reopen after reset")
	_press(KEY_ESCAPE)
	for i in 50:
		await physics_frame
	_check(not panel.is_open() and not room.powered and not room.unlocked and pulls.is_empty() and finishes == [false],
		"Escape closes without power or a saved unlock")
	var circuit: String = room.breaker.object_id
	_press(KEY_E)
	for i in 600:
		await physics_frame
		var active: int = panel.current_reel()
		if active >= 0 and panel.get_roll_frame(active) == 0:
			_press(KEY_SPACE)
		if connections.is_empty():
			_check(not room.unlocked and pulls.is_empty(), "Calibration must wait for the first actual F17 pull")
		if not panel.is_open():
			break
	_check(not panel.is_open() and room.unlocked and room.powered and room.lighting.is_switch_on(circuit)
		and pulls == [circuit] and connections == [17], "Keyboard calibration powers and unlocks on F17")
	_press(KEY_E)
	_check(not panel.is_open() and pulls.size() == 1, "E on a live breaker cannot reconnect")
	_press(KEY_P)
	await physics_frame
	_check(room.unlocked and not room.powered and not room.lighting.is_switch_on(circuit)
		and room.lighting.can_pull_switch(circuit), "P clears illumination but preserves the calibration")
	_press(KEY_E)
	_check(room.powered and not panel.is_open() and room.lighting.is_switch_on(circuit)
		and pulls.size() == 2, "E immediately powers the unlocked breaker after P")
	_press(KEY_E)
	_check(not panel.is_open() and pulls.size() == 2, "Repeated E does not consume another direct pull")
	var hz := Engine.physics_ticks_per_second
	for tick in 26 * hz + 3:
		if tick == 18 * hz - 3:
			_check(room.powered and room.lighting.is_switch_on(circuit), "Light still on just before 18 seconds")
		if tick == 18 * hz + 3 or tick == 26 * hz - 3:
			_check(not room.powered and not room.lighting.is_switch_on(circuit) and room.unlocked
				and not room.lighting.can_pull_switch(circuit), "Eight second cooldown keeps the saved unlock")
			_press(KEY_E)
			_check(not panel.is_open() and not room.powered and pulls.size() == 2, "E ignored during cooldown")
		await physics_frame
	_check(room.lighting.can_pull_switch(circuit) and room.unlocked, "Breaker ready after 18 + 8 seconds")
	_press(KEY_E)
	_check(room.powered and room.lighting.is_switch_on(circuit) and not panel.is_open()
		and pulls == [circuit, circuit, circuit], "E immediately powers the cooled breaker without calibration")
	_check(connections == [17] and finishes == [false, true], "Only the first successful calibration ran the lever")
	_press(KEY_P, false, true)
	await physics_frame
	_check(not room.powered and not room.unlocked and not panel.is_open()
		and not room.lighting.is_switch_on(circuit), "Shift+P clears the remembered calibration")
	_press(KEY_E)
	_check(panel.phase == &"open" and not room.powered and pulls.size() == 3, "A cleared breaker requires calibration again")
	_press(KEY_P)
	print("CALIBRATOR_HOST pulls=", pulls, " powered=", connections, " closed=", finishes)
	room.queue_free()
	await process_frame
	return true
