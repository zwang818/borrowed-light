extends "res://scenes/gameplay/thorax_puzzle_panel.gd"
## Only a seated valve changes the BFS. The relay commits at F21, and the
## original solved signal is deferred until the cover actually closes.
const Model := preload("pipe_board.gd")
const ROOT := "res://pipe_calibrator/"
const SOUND := {
	"release": ["03_bulkhead_unlock", 1.22, -15],
	"slide": ["07_duct_slide", 1.28, -14],
	"stop": ["08_duct_latch", 0.95, -13],
	"pressure": ["01_connector_seat", 1.7, -17],
	"unlock": ["disconnect_contact", 1.72, -14],
	"rotate": ["09_scatter_mechanism", 1.32, -16],
	"latch": ["08_duct_latch", 1.36, -13],
	"flow": ["04_compressor_spinup", 1.76, -23],
	"vent": ["05_web_break", 1.33, -23],
	"commit": ["01_connector_seat", 0.79, -9],
	"surge": ["06_terminal_power", 0.76, -15],
}
const TRACKS := {&"open":"pipe_open", &"rotate":"pipe_rotate", &"complete":"pipe_complete", &"close":"pipe_close"}
const TOP_LEFT := Vector2(170, 50)
@export_range(0, 2) var layout_index := 0
@export var show_labels := true

var model := Model.new()
var pipes: Array[int]:
	get: return model.pipes
var connected: Dictionary:
	get: return model.connected
var phase := &"hidden"
var selected := 0
var _meta: Dictionary
var _points: Dictionary
var _textures := {}
var _voices: Array[AudioStreamPlayer] = []
var _frame := 0
var _clock := 0
var _fraction := 0.0
var _idle := 0
var _rotor := -1
var _dir := 1
var _pending := -1
var _pending_dir := 1
var _liquid := {}
var _steam := -1
var _exhaust := Vector2i.ZERO
var _standalone := false


func _ready() -> void:
	super._ready()
	_meta = load(ROOT + "frames.json").data
	# JSON numbers are floats. Array.find() compares element types as well as
	# values, so using the raw arrays would select the final atlas strip (-1).
	for i in _meta.masks.size():
		_meta.masks[i] = int(_meta.masks[i])
	for i in _meta.routes.size():
		_meta.routes[i] = [int(_meta.routes[i][0]), int(_meta.routes[i][1])]
	_points = load(ROOT + "anchors.json").data
	for name_ in _meta.clips:
		_textures[name_] = load(ROOT + _meta.clips[name_].file)
	for i in 6:
		var v := AudioStreamPlayer.new()
		add_child(v)
		_voices.append(v)
	board.draw.connect(_draw_panel)
	closed.connect(_silence)
	_standalone = get_tree().current_scene == self
	reset()
	if _standalone:
		present()


func reset() -> void:
	super.reset()
	model.load_layout(layout_index)
	selected = 0
	phase = &"hidden"
	_clear_motion()


func _clear_motion() -> void:
	_fraction = 0.0
	_clock = 0
	_idle = 0
	_rotor = -1
	_pending = -1
	_steam = -1
	_liquid.clear()


func _silence(_success: bool) -> void:
	phase = &"hidden"
	for v in _voices:
		v.stop()
	_clear_motion()


func present() -> void:
	if not _open():
		return
	_clear_motion()
	model.trace()
	_begin(&"open")


func phase_frame() -> int:
	return _frame


func cell_screen_position(index: int) -> Vector2:
	return board.get_global_transform_with_canvas() * (TOP_LEFT + _center(index))


func _center(i: int) -> Vector2:
	var socket: Array = _points.sockets[i]
	return Vector2(socket[0], socket[1])


func _cell_at(screen_position: Vector2) -> int:
	var local: Vector2 = board.get_global_transform_with_canvas().affine_inverse() * screen_position - TOP_LEFT
	var p := (local - _center(0)) / float(_points.tile) + Vector2.ONE * 0.5
	if Rect2(0, 0, 4, 4).has_point(p):
		return floori(p.x) + floori(p.y) * 4
	return -1


func _input(event: InputEvent) -> void:
	if event.is_echo():
		return
	var key := 0
	if event is InputEventKey and event.pressed:
		key = event.physical_keycode if event.physical_keycode else event.keycode
	if _standalone and key in [KEY_R, KEY_1, KEY_2, KEY_3]:
		if key != KEY_R:
			layout_index = key - KEY_1
		reset()
		present()
		get_viewport().set_input_as_handled()
		return
	if not visible:
		return
	if key == KEY_ESCAPE or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		dismiss()
		return
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		var index := _cell_at(event.position)
		if index >= 0:
			selected = index
			if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
				rotate_pipe(index, 1 if event.button_index == MOUSE_BUTTON_LEFT else -1)
			board.queue_redraw()
		get_viewport().set_input_as_handled()
		return
	if key in [KEY_E, KEY_SPACE] or event.is_action_pressed("interact"):
		rotate_pipe(selected)
	else:
		match key:
			KEY_W, KEY_UP: selected = maxi(0, selected - 4) if selected >= 4 else selected
			KEY_S, KEY_DOWN: selected = selected + 4 if selected < 12 else selected
			KEY_A, KEY_LEFT: selected -= int(selected % 4 != 0)
			KEY_D, KEY_RIGHT: selected += int(selected % 4 != 3)
			_: return
	get_viewport().set_input_as_handled()
	board.queue_redraw()


func rotate_pipe(index: int, direction := 1) -> void:
	if not visible or complete or not model.movable(index):
		return
	if phase == &"rotate" and _pending < 0:
		_pending = index
		_pending_dir = direction
	elif phase == &"idle":
		_rotor = index
		_dir = direction
		_begin(&"rotate")


func _play(event: String) -> void:
	if not SOUND.has(event) or DisplayServer.get_name() == "headless":
		return
	var s: Array = SOUND[event]
	var v: AudioStreamPlayer = _voices.pop_front()
	_voices.append(v)
	v.stream = load("res://assets/audio/mechanicals/" + s[0] + ".wav")
	v.pitch_scale = s[1]
	v.volume_db = s[2]
	v.play()


func _begin(next: StringName) -> void:
	phase = next
	_frame = 1
	_event()


func _event() -> void:
	if not TRACKS.has(phase):
		return
	for cue in _meta.clips[TRACKS[phase]].events:
		if cue.frame != _frame:
			continue
		_play(cue.event)
		if cue.event == "commit":
			_commit()
			return


func _physics_process(_delta: float) -> void:
	if not visible:
		return
	_fraction += 24.0 / Engine.physics_ticks_per_second
	while visible and _fraction + 0.000001 >= 1:
		_fraction -= 1
		_tick()
		board.queue_redraw()


func _tick() -> void:
	_clock += 1
	_idle += 1
	if _steam >= 0:
		_steam -= 1
	for i in _liquid.keys():
		var cell: Dictionary = _liquid[i]
		cell.age += 1
		if cell.state == "fill" and cell.age == 11 and phase == &"idle" and not model.leaks.is_empty() and model.leaks.back().x == i:
			_leak()
		if cell.state == "fill" and cell.age >= 12:
			cell.state = "flow"
		elif cell.state == "drain" and cell.age >= 8:
			_liquid.erase(i)
	if phase == &"idle" or phase == &"fill":
		if phase == &"fill" and _all_filled():
			_begin(&"complete")
		elif phase == &"idle" and _idle % 108 == 0:
			_leak()
		return
	var duration: int = _meta.clips[TRACKS[phase]].cycle
	if _frame < duration:
		_frame += 1
		_event()
		return
	match phase:
		&"open":
			_begin(&"fill" if model.powered else &"idle")
			_update_fluid()
		&"rotate":
			var progress := connected.size()
			model.rotate(_rotor, _dir)
			_rotor = -1
			if connected.size() > progress:
				_idle = 0
			_update_fluid()
			if model.powered:
				_pending = -1
				_begin(&"fill")
			else:
				_begin(&"idle")
				if _pending >= 0:
					var slot := _pending
					_pending = -1
					rotate_pipe(slot, _pending_dir)
		&"complete": _begin(&"close")
		&"close": _finish()


func _all_filled() -> bool:
	for i in connected:
		if _liquid[i].state != "flow":
			return false
	return true


func _update_fluid() -> void:
	_steam = -1
	var entered := false
	for i in _liquid.keys():
		if not connected.has(i) and _liquid[i].state != "drain":
			if _liquid[i].age <= 0 or _liquid[i].mask != pipes[i]:
				_liquid.erase(i)
			else:
				_liquid[i].state = "drain"
				_liquid[i].age = 0
	var delay := {}
	# The trace is breadth first. Feed every new branch from its actual
	# upstream opening, keeping still-connected branches at their current fill.
	for i in connected:
		var port: int = model.entry[i]
		var preceding := Model.neighbor(i, port)
		if _liquid.has(i) and _liquid[i].mask == pipes[i] and _liquid[i].port == port and _liquid[i].state != "drain":
			delay[i] = maxi(0, 12 - int(_liquid[i].age))
			continue
		var wait: int = delay.get(preceding, 0)
		delay[i] = wait + 12
		_liquid[i] = {"port":port, "mask":pipes[i], "state":"fill", "age":-wait,
			"track":_meta.routes.find([pipes[i], port])}
		entered = true
	if entered:
		_play("flow")
	if not model.powered:
		_leak()


func _leak() -> void:
	if model.leaks.is_empty():
		return
	_exhaust = model.leaks.back()
	if _liquid[_exhaust.x].age >= 9:
		_steam = 9
		_play("vent")


func _stamp(name_: String, at: Vector2, frame := 0) -> void:
	var clip: Dictionary = _meta.clips[name_]
	var r: Array = clip.frames[frame].rect
	var dest := TOP_LEFT + at - Vector2(clip.pivot[0], clip.pivot[1])
	board.draw_texture_rect_region(_textures[name_], Rect2(dest, Vector2(r[2],r[3])), Rect2(r[0],r[1],r[2],r[3]))


func _draw_cell(i: int) -> void:
	var at := _center(i)
	_stamp("rotating_base", at)
	var mask := pipes[i]
	if _rotor == i:
		var group: int = 2 * _meta.masks.find(mask) + int(_dir < 0)
		_stamp("pipe_rotate", at, group * 8 + _frame - 1)
		_stamp("lock_pin", at, [1,5,7,7,7,7,5,0][_frame-1])
		return
	match mask:
		0: _stamp("sealed", at)
		5,10: _stamp("straight", at, int(mask == 10))
		3,6,12,9: _stamp("elbow", at, [3,6,12,9].find(mask))
		15: _stamp("cross", at)
		_: _stamp("junction", at, [7,14,13,11].find(mask))
	if _liquid.has(i) and _liquid[i].age >= 0:
		var cell: Dictionary = _liquid[i]
		var track: String = "pipe_" + cell.state
		var length: int = _meta.clips[track].cycle
		_stamp(track, at, int(cell.track) * length + int(cell.age) % length)
	if i in model.fixed:
		_stamp("fixed_pipe", at)
	elif connected.has(i) and (phase == &"close" or (phase == &"complete" and _frame >= 15 + int(connected[i]) / 3)):
		_stamp("lock_pin", at)


func _draw_panel() -> void:
	if not visible:
		return
	var finish := (30 if phase == &"close" else _frame) if model.powered and phase != &"fill" else 0
	var opening := _frame if phase == &"open" else 18
	var pressure := clampi(connected.size() / 2 + 2 + maxi(0, finish - 8) * 2, 0, 16)
	_stamp("background", Vector2.ZERO)
	_stamp("gauge", Vector2(25,30), roundi(pressure * clampf((opening - 13.0)/5.0, 0, 1)))
	_stamp("lamp", Vector2(274,30), int(finish >= 19))
	_stamp("relay", Vector2(150,244), clampi(finish - 17, 0, 4))
	_stamp("inlet", Vector2(25,61), maxi(0, opening-13) if opening < 18 else 12 + _clock % 12)
	_stamp("outlet", Vector2(242,199), clampi(roundi(finish * 11.0 / 8), 0, 11))
	_stamp("gear", Vector2(26,140), _clock % 16)
	_stamp("gear", Vector2(274,227), 15 - _clock % 16)
	_stamp("output_valve", Vector2(26,212), clampi(9 - _steam if _steam >= 0 else finish, 0, 9))
	for i in 16:
		_draw_cell(i)
	if phase in [&"idle", &"rotate"]:
		_stamp("selection", _center(selected), _clock % 16)
		if _idle >= 240 and _clock % 36 < 8:
			for leak in model.leaks:
				var near := Model.neighbor(leak.x, leak.y)
				if model.movable(near) or model.movable(leak.x):
					_stamp("selection", _center(near if model.movable(near) else leak.x), 9)
					break
	if _steam >= 0:
		var tip: Array = _points.tips[_exhaust.y]
		var at := _center(_exhaust.x) + Vector2(tip[0],tip[1])
		for track in ["pipe_leak","sparks"]:
			_stamp(track, at, _exhaust.y * 10 + 9 - _steam)
	if phase in [&"open",&"close",&"complete"]:
		_stamp(TRACKS[phase], Vector2.ZERO, _frame-1)
	if not show_labels:
		return
	var font := preload("res://scenes/gameplay/inventory_theme.tres").default_font
	board.draw_string(font,Vector2(0,30),"脊液管路换向台",HORIZONTAL_ALIGNMENT_CENTER,640,15,Color("ffda93"))
	var help := "方向键选管件    E / 空格 / 左键顺转    右键逆转    Esc 返回"
	if phase == &"fill" or phase == &"complete" or phase == &"close":
		help = "管路已接通，正在供电"
	board.draw_string(font,Vector2(0,336),help,HORIZONTAL_ALIGNMENT_CENTER,640,11,Color("e3f4f7"))
