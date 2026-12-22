extends Panel

signal closed(solved: bool)

const GREEN := Color("83ffba")
const RED := Color("ff6549")
const HOLD := 0.65
const PANEL_SIZE := Vector2(920, 844)
const CREAM := Color("ffe9ba")
const INK := Color("160f17")

var shade := ColorRect.new()
var counter := Label.new()
var hint := Label.new()
var buttons: Array[Button] = []
var route: Array
var step := 0
var clock := 0.0
var charge := 0.0
var holding := false
var dragging := false
var mistakes := 0
var wrong := -1
var warning := 0.0
var success := 0.0
var font := _terminal_font(preload("res://assets/fonts/noto_sans_sc_spine_flow.ttf"))
var mechanism := preload("patrol_terminal.gd").new()
var _owns_pause := false

static func _terminal_font(source: FontFile) -> FontVariation:
	var face := FontVariation.new()
	face.base_font = source
	face.variation_embolden = 0.43
	return face

func setup(path: Array) -> void:
	route = path
	process_mode = PROCESS_MODE_WHEN_PAUSED
	texture_filter = TEXTURE_FILTER_LINEAR
	# Godot does not propagate emboldening to fallback glyphs.
	font.fallbacks = [
		_terminal_font(preload("res://assets/fonts/noto_sans_sc_protocol_glyphs.ttf")),
		_terminal_font(preload("res://assets/fonts/noto_sans_sc_gameplay_ui.ttf")),
		_terminal_font(preload("res://assets/fonts/noto_sans_sc_thorax_salvage.ttf")),
	]
	name = "MaintenanceDialog"
	size = PANEL_SIZE
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	shade.color = Color("0d0710bc")
	shade.show_behind_parent = true
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	add_child(mechanism)
	mouse_exited.connect(mechanism.point_at.bind(-1))
	_label(Label.new(), "蜘蛛巡检终端", Rect2(291,23,338,81), 39, Color("361b1b"))
	_label(Label.new(), "回路校验", Rect2(158,143,158,51), 30, CREAM)
	_label(counter, "", Rect2(612,143,150,51), 30, CREAM)
	_label(hint, "", Rect2(93,747,734,66), 28, CREAM)
	_button("退出   Esc", Rect2(704,39,146,55), 24, _close)
	_button("撤 销", Rect2(209,627,218,76), 32, _undo)
	_button("重 置", Rect2(493,627,218,76), 32, _restart)
	reset()

func _label(node: Label, caption: String, bounds: Rect2, pixels: int, tint: Color) -> void:
	node.text = caption
	node.position = bounds.position
	node.size = bounds.size
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_font_override("font", font)
	node.add_theme_font_size_override("font_size", pixels)
	node.add_theme_color_override("font_color", tint)
	add_child(node)

func _button(caption: String, bounds: Rect2, pixels: int, callback: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.position = bounds.position
	button.size = bounds.size
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", font)
	button.add_theme_font_size_override("font_size", pixels)
	button.add_theme_color_override("font_color", CREAM)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_outline_color", INK)
	button.add_theme_constant_override("outline_size", 4)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.pressed.connect(callback)
	buttons.append(button)
	add_child(button)

func _release_pause() -> void:
	# setup() calls reset while EntryLoading still owns the scene pause.
	# A fresh Control is visible and input-enabled before it has ever opened.
	if _owns_pause:
		_owns_pause = false
		get_tree().paused = false

func reset() -> void:
	_release_pause()
	hide()
	set_process_input(false)
	set_process(false)
	step = 0
	charge = 0.0
	mistakes = 0
	warning = 0.0
	success = 0.0
	mechanism.settle()

func open() -> void:
	clock = 0.0
	dragging = false
	holding = false
	if not get_tree().paused:
		_owns_pause = true
		get_tree().paused = true
	show()
	set_process(true)
	set_process_input(true)
	_fit()
	_refresh()
	mechanism.settle()
	mechanism.activate()

func _close() -> void:
	mechanism.settle()
	hide()
	set_process_input(false)
	set_process(false)
	_release_pause()
	closed.emit(step == route.size()-1)

func _fit() -> void:
	var viewport_size := get_viewport_rect().size
	var ratio := viewport_size / PANEL_SIZE
	scale = Vector2.ONE * minf(ratio.x,ratio.y) * 0.92
	position = (viewport_size - PANEL_SIZE * scale) * 0.5
	shade.position = -position / scale
	shade.size = viewport_size / scale

func _calibrating() -> bool:
	return route[step] == 4 and charge < HOLD

func _process(delta: float) -> void:
	_fit()
	clock += delta
	warning = maxf(0.0,warning-delta)
	if success > 0:
		success -= delta
		if success <= 0:
			_close()
			return
	elif _calibrating():
		charge = minf(HOLD,charge+delta) if holding else 0.0
		if charge == HOLD:
			mechanism.calibrate()
	mechanism.advance(delta)
	_refresh()

func _undo() -> void:
	if success > 0: return
	step = maxi(0, step-1)
	if step < route.find(4): charge = 0.0
	holding = false
	warning = 0.0
	mechanism.reverse(0.82)

func _select(index: int) -> void:
	if index < 0 or index > 8 or success > 0 or warning > 0: return
	var current: int = route[step]
	if index == current or _calibrating(): return
	# Adjacency belongs to the grid, independent of how the art is scaled.
	if absi(index - current) != 3 and (absi(index - current) != 1 or index / 3 != current / 3):
		return
	if index != route[step+1]:
		mistakes += 1
		wrong = index
		warning = 0.65
		dragging = false
		mechanism.short_circuit()
		return
	step += 1
	mechanism.engage()
	if step == route.size()-1:
		success = 1.65

func _input(event: InputEvent) -> void:
	if success > 0:
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey: return
	get_viewport().set_input_as_handled()
	if event.is_echo(): return
	if event.keycode in [KEY_SPACE,KEY_E]:
		holding = event.pressed and _calibrating()
	if not event.pressed: return
	var current: int = route[step]
	match event.keycode:
		KEY_ESCAPE: _close()
		KEY_BACKSPACE, KEY_Z: _undo()
		KEY_R: _restart()
		KEY_UP, KEY_W: _select(current-3)
		KEY_DOWN, KEY_S: _select(current+3)
		KEY_LEFT, KEY_A: _select(current-1)
		KEY_RIGHT, KEY_D: _select(current+1)

func _gui_input(event: InputEvent) -> void:
	if success > 0: return
	if event is InputEventMouse:
		mechanism.point_at(_hit(event.position))
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_undo()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			var hit := _hit(event.position)
			dragging = event.pressed and hit >= 0
			if dragging: _select(hit)
			holding = dragging and hit == 4 and _calibrating()
	elif event is InputEventMouseMotion and dragging:
		var hit := _hit(event.position)
		if hit >= 0: _select(hit)
		holding = hit == 4 and _calibrating()

func _restart() -> void:
	step = 0
	charge = 0.0
	warning = 0.0
	clock = 0.0
	mechanism.reverse(0.72)

func _hit(pos: Vector2) -> int:
	for i in 9:
		if pos.distance_to(_point(i)) < 49: return i
	return -1

func _point(i: int) -> Vector2:
	var cell := Vector2(i%3,floori(i/3.0))
	return Vector2(254,270) + cell * Vector2(206,145)

func _refresh() -> void:
	counter.text = "%d / %d" % [step, route.size()-1]
	counter.modulate = GREEN if success > 0 else Color.WHITE
	for button in buttons:
		button.disabled = success > 0
	hint.modulate = Color.WHITE
	if success > 0:
		hint.text = "回路校验通过 · 正在接入维护协议"
		hint.modulate = GREEN
	elif warning > 0:
		hint.text = "线路偏离 · 已保留正确接点" if mistakes < 2 else "按 Esc 回甲板观察蜘蛛 · 进度保留"
		hint.modulate = RED
	elif _calibrating():
		hint.text = "按住中心接点或空格，完成校准"
	elif step > 0:
		hint.text = "沿巡检路线回到起点，闭合回路" if charge == HOLD else "点击相邻接点，或用方向键连接线路"
	else:
		hint.text = "按巡检顺序连接接点 · Esc 返回甲板观察"
