extends Control
## Compact exploration goal. The room supplies the current objective, including after a reload.

const ACCENT := Color("a3f6e6")
const COMPLETE := Color("86f7d4")
const TEXT := Color("f5f6ec")
const HEIGHT := 62
const TEXT_LEFT := 34
const BODY_TOP := 30
const ORIGIN := Vector2(20, 64)
const TRANSITION := 1.5
const SCAN_DURATION := 0.55

var _goal: Callable
var _notices: Control
var _title := Label.new()
var _body := Label.new()
var _fill := GradientTexture1D.new()
var _line := GradientTexture1D.new()
var _remaining := 0.0
var _scan_left := 0.0


func _init(goal: Callable, notices: Control) -> void:
	_fill.gradient = Gradient.new()
	_fill.gradient.offsets = PackedFloat32Array([0.0, 0.76, 1.0])
	_fill.gradient.colors = PackedColorArray([Color("06152388"), Color("05132380"), Color("05132300")])
	_line.gradient = Gradient.new()
	_line.gradient.colors = PackedColorArray([ACCENT, Color(ACCENT, 0)])
	name = "JourneyObjective"
	_goal = goal
	_notices = notices
	process_mode = PROCESS_MODE_ALWAYS
	mouse_filter = MOUSE_FILTER_IGNORE
	theme = preload("res://scenes/gameplay/spine_flow_theme.tres")
	for label: Label in [_title, _body]:
		label.mouse_filter = MOUSE_FILTER_IGNORE
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_shadow_color", Color.BLACK)
		label.add_theme_constant_override("shadow_offset_x", 0)
		label.add_theme_constant_override("shadow_offset_y", 1)
		label.add_theme_constant_override("shadow_outline_size", 2)
		add_child(label)
	_title.position = Vector2(TEXT_LEFT, 6)
	_title.size = Vector2(0, BODY_TOP - 6)
	_title.add_theme_font_size_override("font_size", 14)
	_title.add_theme_color_override("font_color", ACCENT)
	_body.position = Vector2(TEXT_LEFT, BODY_TOP)
	_body.add_theme_font_size_override("font_size", 17)
	hide()


func _process(delta: float) -> void:
	if get_tree().paused or not get_parent().visible:
		hide()
		return
	var next: String = _goal.call()
	visible = not next.is_empty()
	if not visible:
		return
	if _body.text.is_empty():
		_set_goal(next)
	elif _remaining > 0:
		_remaining = maxf(0, _remaining - delta)
		_body.modulate.a = minf(1, _remaining / 0.18)
		if _remaining == 0:
			_set_goal(next)
	elif _body.text != next:
		_remaining = TRANSITION
		_title.text = "已完成"
		_scan_left = 0
		_body.modulate.a = 1
		_body.add_theme_color_override("font_color", COMPLETE)
		queue_redraw()
	elif _scan_left > 0:
		_scan_left = maxf(0, _scan_left - delta)
		_body.modulate.a = minf(1, (SCAN_DURATION - _scan_left) / 0.16)
		queue_redraw()

	position = ORIGIN
	var bounds := _notices.get_global_rect()
	if _notices.is_visible_in_tree() and bounds.has_area() and bounds.grow(8).intersects(get_global_rect()):
		position.y = ceilf(bounds.end.y) + 8


func clear_goal() -> void:
	hide()
	_remaining = 0
	_body.text = ""


func _set_goal(text: String) -> void:
	_title.text = "当前目标"
	_body.text = text
	_body.add_theme_color_override("font_color", TEXT)
	_body.size = Vector2(ceilf(_body.get_minimum_size().x), HEIGHT - BODY_TOP - 6)
	size = Vector2(TEXT_LEFT + maxf(_title.size.x, _body.size.x) + 24, HEIGHT)
	_scan_left = SCAN_DURATION
	queue_redraw()


func _draw() -> void:
	draw_texture_rect(_fill, Rect2(Vector2.ZERO, size), false)
	draw_texture_rect(_line, Rect2(0, HEIGHT - 1, size.x, 1), false)
	draw_rect(Rect2(0, HEIGHT - 4, 4, 4), ACCENT)
	if _remaining > 0:
		var check := PackedVector2Array([Vector2(9, 18), Vector2(15, 24), Vector2(26, 12)])
		draw_polyline(check, Color(COMPLETE, 0.14), 7, true)
		draw_polyline(check, COMPLETE, 3, true)
	else:
		var diamond := PackedVector2Array([Vector2(11, 18), Vector2(18, 11), Vector2(25, 18),
			Vector2(18, 25), Vector2(11, 18)])
		draw_line(Vector2(5, 18), Vector2(11, 18), ACCENT, 1.5, true)
		draw_polyline(diamond, Color(ACCENT, 0.12), 6, true)
		draw_polyline(diamond, ACCENT, 1.5, true)
		draw_colored_polygon(PackedVector2Array([Vector2(15, 18), Vector2(18, 15),
			Vector2(21, 18), Vector2(18, 21)]), ACCENT)
	if _scan_left > 0:
		var x := roundi((size.x + 32) * (1 - _scan_left / SCAN_DURATION))
		for i in 8:
			var left := x - i * 4
			if left >= 0 and left <= size.x - 4:
				draw_rect(Rect2(left, 1, 4, HEIGHT - 2), Color(ACCENT, (8 - i) * 0.015))
