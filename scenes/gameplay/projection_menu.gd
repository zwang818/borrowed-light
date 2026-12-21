extends PanelContainer
## Soft projection shared by journey menus, maintenance ducts and achievements.

enum Kind { NONE, PAUSE, LOSS, DUCT, HANDBOOK, TOAST, INVENTORY, AWARD, SUBMIT }
const OPTICAL := preload("res://scenes/gameplay/optical_ui.gd")
const MEDAL := preload("res://scenes/gameplay/achievement_medal.gd")
const GOLD := Color("ffd18a")
const CYAN := Color("91eadc")
const AMBER := Color("ffad78")
const MINT := Color("6fffd6")
var kind := Kind.NONE
var accent := CYAN
var _shade: GradientTexture1D
var _edge: GradientTexture1D
var _highlight: GradientTexture1D


static func _fade(color: Color, ramp: float) -> GradientTexture1D:
	var texture := GradientTexture1D.new()
	texture.gradient = Gradient.new()
	texture.gradient.offsets = PackedFloat32Array([0.0, ramp, 1.0 - ramp, 1.0])
	texture.gradient.colors = PackedColorArray([Color(color, 0), color, color, Color(color, 0)])
	return texture


func configure(mode: Kind) -> void:
	kind = mode
	queue_redraw()
	if mode == Kind.NONE:
		return
	accent = AMBER if mode == Kind.LOSS else CYAN
	if mode == Kind.TOAST:
		accent = GOLD
	_shade = _fade(Color("04121bf5"), 0.09 if mode == Kind.TOAST else 0.16)
	_edge = _fade(accent, 0.49)
	_highlight = _fade(Color(accent, 0.18), 0.43)
	var padding := StyleBoxEmpty.new()
	padding.set_content_margin_all(30)
	padding.content_margin_left = 90 if mode == Kind.DUCT else 108
	if mode == Kind.TOAST:
		padding.set_content_margin_all(14)
		padding.content_margin_left = 36
	elif _is_item_panel():
		accent = MINT
		padding.set_content_margin_all(26)
		padding.content_margin_left = 54
		_highlight = GradientTexture1D.new()
		_highlight.gradient = Gradient.new()
		_highlight.gradient.colors = PackedColorArray([Color("5cffe641"), Color("60ffce0a")])
	elif mode == Kind.HANDBOOK:
		padding.set_content_margin_all(22)
		padding.content_margin_left = 120
	if mode in [Kind.PAUSE, Kind.LOSS, Kind.HANDBOOK, Kind.INVENTORY, Kind.AWARD, Kind.SUBMIT, Kind.DUCT]:
		accent = OPTICAL.LIGHT
		padding.set_content_margin_all(24)
		padding.content_margin_left = 36
		_shade = OPTICAL.gradient(Color("032030db"), Color("031c2a88"))
		_edge = OPTICAL.gradient(Color("63f6e978"), Color("63f6e900"))
	padding.content_margin_right = padding.content_margin_left
	add_theme_stylebox_override("panel", padding)


func _is_item_panel() -> bool:
	return kind in [Kind.INVENTORY, Kind.SUBMIT, Kind.AWARD]


func _draw_scan_frame() -> void:
	var bounds := Rect2(Vector2.ZERO, size)
	draw_rect(bounds, Color("03171aeb"))
	for y in range(0, int(size.y), 4):
		draw_rect(Rect2(0, y, size.x, 1), Color("33ffd907"))
	draw_rect(bounds, Color("52ccb154"), false, 1)
	for side in [0, 1]:
		var y: float = side * (size.y - 2)
		for edge in [0, 1]:
			draw_rect(Rect2(edge * (size.x - 24), y, 24, 2), MINT)
			draw_rect(Rect2(edge * (size.x - 2), side * (size.y - 24), 2, 24), MINT)
		for tick in range(-5, 6):
			draw_rect(Rect2(roundf(size.x / 2) + tick * 9, side * (size.y - 6), 1, 6), Color(MINT, 0.65))


func _draw() -> void:
	if kind in [Kind.PAUSE, Kind.LOSS]:
		return
	if kind in [Kind.HANDBOOK, Kind.INVENTORY, Kind.AWARD, Kind.SUBMIT, Kind.DUCT]:
		draw_texture_rect(_shade, Rect2(Vector2.ZERO, size), false)
		for y in range(0, int(size.y), 4):
			draw_rect(Rect2(0, y, size.x, 1), Color("3efafa06"))
		draw_rect(Rect2(0, 0, 2, size.y), accent)
		draw_rect(Rect2(0, 0, 58, 2), accent)
		_rules(self, 1)
		return
	if _is_item_panel():
		_draw_scan_frame()
	elif kind != Kind.NONE:
		draw_texture_rect(_shade, Rect2(Vector2.ZERO, size), false)
		_rules(self, 2)


func _rules(target: Control, thickness: int) -> void:
	for y in [0, target.size.y - thickness]:
		target.draw_texture_rect(_edge, Rect2(0, y, target.size.x, thickness), false)


func decorate_title(label: Label) -> void:
	var parent := label.get_parent()
	var inset := MarginContainer.new()
	inset.add_theme_constant_override("margin_left", 36)
	parent.add_child(inset)
	label.reparent(inset, false)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", Color("fff1ca"))
	label.add_theme_constant_override("outline_size", 0)
	if _is_item_panel():
		if kind == Kind.INVENTORY:
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.add_theme_color_override("font_color", MINT)
		label.add_theme_color_override("font_outline_color", Color("04eec833"))
		label.add_theme_constant_override("outline_size", 3)
	label.draw.connect(_draw_title.bind(label))


func _draw_title(label: Label) -> void:
	var length := label.get_theme_font("font").get_string_size(label.text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
	var origin := ((label.size - Vector2(length, 24)) / 2 - Vector2(36, 0)).round()
	if kind == Kind.INVENTORY:
		origin.x = -36
	label.draw_set_transform(origin)
	match kind:
		Kind.INVENTORY:
			label.draw_rect(Rect2(3, 6, 18, 16), MINT, false, 2)
			label.draw_rect(Rect2(8, 2, 8, 4), MINT, false, 2)
			label.draw_rect(Rect2(7, 13, 10, 5), MINT, false, 2)
		Kind.AWARD, Kind.SUBMIT:
			var direction := 1 if kind == Kind.AWARD else -1
			label.draw_line(Vector2(12, 1), Vector2(12, 15), MINT, 2)
			for side in [-1, 1]:
				label.draw_line(Vector2(12, 8 + 7 * direction), Vector2(12 + side * 6, 8), MINT, 2)
			label.draw_polyline(PackedVector2Array([Vector2(2, 15), Vector2(2, 21),
				Vector2(22, 21), Vector2(22, 15)]), MINT, 2)
		Kind.PAUSE:
			for x in [5, 15]:
				label.draw_rect(Rect2(x, 2, 4, 20), GOLD, false, 2)
		Kind.LOSS:
			label.draw_polyline(PackedVector2Array([Vector2(0,13), Vector2(5,13),
				Vector2(8,4), Vector2(12,20), Vector2(16,10), Vector2(19,13), Vector2(24,13)]), GOLD, 2)
			label.draw_line(Vector2(4,23), Vector2(20,1), GOLD, 2)
		Kind.DUCT:
			label.draw_polyline(PackedVector2Array([Vector2(2,3), Vector2(14,3),
				Vector2(14,10), Vector2(21,10), Vector2(21,21), Vector2(15,21),
				Vector2(15,16), Vector2(8,16), Vector2(8,9), Vector2(2,9), Vector2(2,3)]), GOLD, 2)
			label.draw_line(Vector2(6,1), Vector2(6,11), GOLD, 2)
			label.draw_line(Vector2(13,18), Vector2(23,18), GOLD, 2)
	if not _is_item_panel() and kind != Kind.DUCT:
		label.draw_texture_rect(_edge, Rect2(-68, 11, 58, 2), false)
		label.draw_texture_rect(_edge, Rect2(length + 48, 11, 58, 2), false)
	label.draw_set_transform(Vector2.ZERO)


static func item_display(parent: Control) -> TextureRect:
	var image := TextureRect.new()
	image.mouse_filter = MOUSE_FILTER_IGNORE
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	parent.add_child(image)
	var grid := Control.new()
	grid.mouse_filter = MOUSE_FILTER_IGNORE
	grid.show_behind_parent = true
	image.add_child(grid)
	grid.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var line := Color("6affd51c")
	grid.draw.connect(_draw_scan_grid.bind(grid, line, _fade(line, 0.225)))
	return image


static func _draw_scan_grid(grid: Control, line: Color, fade: GradientTexture1D) -> void:
	var half := (grid.size / 2).floor()
	var step := 22
	for x in range(0, int(half.x), step):
		var opacity := clampf((half.x - x) / maxf(half.x * 0.45, 1), 0, 1)
		for side in [-1, 1]:
			if x == 0 and side == -1:
				continue
			grid.draw_rect(Rect2(half.x + x * side, 0, 1, grid.size.y), Color(line, line.a * opacity))
	for y in range(0, int(grid.size.y), step):
		grid.draw_texture_rect(fade, Rect2(0, y, grid.size.x, 1), false)


func decorate_button(button: Button) -> void:
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		button.add_theme_stylebox_override(state, empty)
	# Keep the native text for layout, accessibility and input. Only scale its visual copy.
	for state in ["font_color", "font_disabled_color", "font_focus_color", "font_hover_color",
			"font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, Color.TRANSPARENT)
	button.add_child(MenuCaption.new(button, accent))
	button.mouse_entered.connect(_focus_enabled.bind(button))
	button.draw.connect(_draw_button.bind(button))


func _focus_enabled(button: Button) -> void:
	if not button.disabled:
		button.grab_focus()


func _draw_button(button: Button) -> void:
	var active := not button.disabled and (button.has_focus() or (button.toggle_mode and button.button_pressed))
	if _is_item_panel():
		_draw_item_button(button, active)
		return
	if not active:
		return
	button.draw_texture_rect(_highlight, Rect2(Vector2.ZERO, button.size), false)
	_rules(button, 1)
	if kind == Kind.DUCT or button.size.x < 136:
		return
	for side in [-1, 1]:
		var x := 22.0 if side == -1 else button.size.x - 22
		var y := button.size.y / 2
		button.draw_polyline(PackedVector2Array([Vector2(x, y - 7), Vector2(x - side * 6, y),
			Vector2(x, y + 7)]), accent, 2)


func _draw_item_button(button: Button, active: bool) -> void:
	var w := button.size.x
	var h := button.size.y
	if button.toggle_mode:
		if button.button_pressed:
			button.draw_rect(Rect2(0, h - 2, w, 2), MINT)
		if active:
			button.draw_rect(Rect2(0, 0, w, h), Color(MINT, 0.08))
		return
	if w < 120:
		if active:
			button.draw_rect(Rect2(0, 0, w, h), Color(MINT, 0.12))
		return
	button.draw_rect(Rect2(0, h - 1, w, 1), Color("6c998c44"))
	if active:
		button.draw_texture_rect(_highlight, Rect2(Vector2.ZERO, button.size), false)
		button.draw_rect(Rect2(0, 0, 3, h), MINT)
		var mid := h / 2
		button.draw_colored_polygon(PackedVector2Array([Vector2(12, mid - 6), Vector2(20, mid),
			Vector2(12, mid + 6)]), MINT)
		for x in [w - 36, w - 28, w - 20]:
			button.draw_line(Vector2(x, mid + 4), Vector2(x + 4, mid - 4), MINT, 2, true)


class MenuCaption extends Label:
	var target: Button
	var tint: Color
	var emphasis := 0.0

	func _init(button: Button, color: Color) -> void:
		target = button
		tint = color
		text = button.text
		mouse_filter = MOUSE_FILTER_IGNORE
		horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		resized.connect(_center_pivot)

	func _ready() -> void:
		add_theme_font_size_override("font_size", target.get_theme_font_size("font_size"))
		_center_pivot()

	func _center_pivot() -> void:
		pivot_offset = size / 2.0

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		var goal := 1.0 if target.has_focus() and not target.disabled else 0.0
		emphasis = lerpf(emphasis, goal, 1.0 - exp(-delta * 15.0))
		if absf(goal - emphasis) < 0.001:
			emphasis = goal
		scale = Vector2.ONE * (1.0 + 0.12 * emphasis)
		var color := Color("849598") if target.disabled else Color("cdd8db").lerp(tint, emphasis)
		if get_theme_color("font_color") != color:
			add_theme_color_override("font_color", color)
