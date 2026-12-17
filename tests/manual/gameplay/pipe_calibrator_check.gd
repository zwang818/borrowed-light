extends SceneTree
## Each clockwise/keyed and anticlockwise turn is an actual viewport input.
## A shortest-path oracle independently checks minimum turn counts, including
## paths that exploit an apparently decorative junction.
const PANEL := preload("res://pipe_calibrator/pipe_calibrator.tscn")
const BOARD := preload("res://pipe_calibrator/pipe_board.gd")
const STEPS := [[4,8,9,10,7,15],[6,2,3,7,11,14,15],[-3,7,6,5,9,13]]
var panel
var failures: Array[String] = []
var commits: Array[int] = []
var solved := 0
var screenshots := ""


func _initialize() -> void:
	_run.call_deferred()


func _check(value: bool, label: String) -> void:
	if not value:
		failures.append(label)
		printerr("PIPE_FAIL ",label," ",panel.phase," ",panel.model.pipes)


func _wait(phase: StringName, frames := 480) -> bool:
	for tick in frames:
		if panel.phase == phase:
			return true
		await physics_frame
	_check(false, "phase " + phase)
	return false


func _click(i: int, forward := true) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = panel.cell_screen_position(i)
		e.button_index = MOUSE_BUTTON_LEFT if forward else MOUSE_BUTTON_RIGHT
		e.pressed = down
		root.push_input(e, true)


func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.pressed = down
		root.push_input(e, true)


func _minimum_turns(i: int, incoming: int, seen: int) -> int:
	if i == -1 or seen & (1 << i):
		return 99
	var best := 99
	var mask: int = panel.pipes[i]
	for k in (4 if panel.model.movable(i) else 1):
		if mask & (1 << incoming):
			for d in 4:
				if d == incoming or not mask & (1 << d):
					continue
				var cost := mini(k,4-k)
				if i != 15 or d != 1:
					cost += _minimum_turns(i + [-4,1,4,-1][d] if BOARD.neighbor(i,d) >= 0 else -1,
						(d+2)%4,seen|(1<<i))
				best = mini(best,cost)
		mask = BOARD.turn(mask,1)
	return best


func _capture(tag: String) -> void:
	if not screenshots.is_empty():
		RenderingServer.force_draw(false)
		root.get_texture().get_image().save_png(screenshots.path_join(tag + ".png"))


func _run() -> void:
	for path in OS.get_cmdline_user_args():
		if DirAccess.dir_exists_absolute(path) and DisplayServer.get_name() != "headless":
			screenshots = path
	panel = PANEL.instantiate()
	root.add_child(panel)
	current_scene = panel
	panel.committed.connect(func(): commits.append(panel.phase_frame()))
	panel.solved.connect(func(): solved += 1)
	for mask in [3,6,12,9,5,10,7,14,13,11,15]:
		var group: int = panel._meta.masks.find(mask)
		_check(group >= 0, "rotor atlas mask")
		for d in 4:
			if not mask & (1 << d):
				continue
			var liquid_track: int = panel._meta.routes.find([mask,d])
			_check(liquid_track >= 0, "liquid atlas input")
			for state in ["pipe_fill","pipe_flow","pipe_drain"]:
				var clip: Dictionary = panel._meta.clips[state]
				var source: Dictionary = clip.frames[int(clip.cycle)*liquid_track]
				_check(source.mask == mask and source.entry == d, "liquid atlas entry")
	for m in 16:
		var rotated := m
		for r in 4:
			var after := BOARD.turn(rotated,1)
			_check(BOARD.turn(after,-1) == rotated,"port rotation inverse")
			rotated = after
		_check(rotated == m, "full turn")
	panel.present()
	_check(paused, "full stop")
	_key(KEY_ESCAPE)
	_check(not panel.visible and not paused and commits.is_empty(),"cancel")
	panel.present()
	await _wait(&"idle")
	for tick in 120: await physics_frame
	_capture("initial")
	_click(0)
	_check(panel.phase == &"idle", "fixed")
	_click(1)
	await _wait(&"idle")
	_check(panel.connected.size() == 2 and panel._liquid[5].state == "drain", "upstream maintained, downstream drains")
	for tick in 24: await physics_frame
	_check(not panel._liquid.has(5),"disconnected clears")
	_click(1,false)
	await _wait(&"idle")
	_check(panel.connected.size() == 4,"undo")
	_click(1)
	_click(1,false)
	_click(1)
	await _wait(&"idle")
	_check(panel.pipes[1] == 12,"only one queued rotation")
	for layout in STEPS.size():
		panel.layout_index = layout
		panel.reset()
		var start := Engine.get_physics_frames()
		panel.present()
		await _wait(&"idle")
		var opening := float(Engine.get_physics_frames()-start)/Engine.physics_ticks_per_second
		_check(absf(opening - 0.75) <= 0.02,"opening duration")
		var best := _minimum_turns(0,3,0)
		var initial: int = panel.connected.size()
		_check(initial == 4 and not panel.model.powered and best >= 5 and best <= 8,"solvable with teaching cost")
		for cell: int in STEPS[layout]:
			var index := absi(cell)
			var before: int = panel.pipes[index]
			if layout == 0 and index == 4:
				_key(KEY_S)
				_key(KEY_E)
			else:
				_click(index,cell>0)
			_check(panel.phase == &"rotate" and panel.pipes[index] == before,"visible rotation before seat")
			if index == STEPS[layout].back():
				await _wait(&"fill",50)
			else:
				await _wait(&"idle",50)
			_check(panel.pipes[index] == BOARD.turn(before,signi(cell)), "seated port")
		_check(panel.model.powered and commits.size() == layout, "fluid travel precedes the relay")
		_click(1)
		await _wait(&"complete")
		for t in 50:
			if panel.phase_frame() == 19: _capture("lit")
			if panel.phase_frame() == 21: break
			await physics_frame
		_check(commits.size() == layout + 1 and commits.back() == 21 and paused and panel.complete, "once at F21")
		_key(KEY_ESCAPE)
		_check(paused and panel.visible,"post-commit cover cannot be skipped")
		await _wait(&"hidden")
		_check(not paused and solved == layout + 1, "only closed success resumes story")
		print("PIPE_LAYOUT ",layout," initial=",initial," best=",best," opening=",opening," commits=",commits)
	panel.queue_free()
	await process_frame
	# Uncapped captures finish much faster than the asynchronous audio mixer.
	if DisplayServer.get_name() != "headless":
		for i in 12:
			OS.delay_msec(10)
			await process_frame
	print("PIPE_CALIBRATOR_", "PASS" if failures.is_empty() else "FAIL", " ", failures)
	quit(int(not failures.is_empty()))
