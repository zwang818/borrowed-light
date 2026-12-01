extends Control
## The cut-corner instrument housing and header shared by health and ammo.

var title_label: Label
var value_label: Label

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func _setup_header(title: String) -> void:
	title_label = _label(title, Vector2(16, 10), 12, Color("b5c3b8"))
	title_label.size = Vector2(110, 20)
	value_label = _label("", Vector2(158, 10), 12, Color("c6d2c6"))
	value_label.size = Vector2(78, 20)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

func _label(text: String, position_in_panel: Vector2, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.position = position_in_panel
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label

func _draw() -> void:
	var w := size.x
	var h := size.y
	var outline := PackedVector2Array([
		Vector2(6, 0), Vector2(w - 6, 0), Vector2(w, 6), Vector2(w, h - 6),
		Vector2(w - 6, h), Vector2(6, h), Vector2(0, h - 6), Vector2(0, 6),
	])
	draw_colored_polygon(outline, Color(0.035, 0.07, 0.08, 0.95))
	draw_line(Vector2(7, 1), Vector2(w - 7, 1), Color("6e817b"), 1)
	draw_line(Vector2(7, h - 2), Vector2(w - 7, h - 2), Color("273e43"), 2)
	draw_line(Vector2(1, 7), Vector2(1, h - 7), Color("465e60"), 1)
	draw_line(Vector2(w - 2, 7), Vector2(w - 2, h - 7), Color("2d464c"), 2)
	for x in [7, w - 10]:
		for y in [7, h - 10]:
			draw_rect(Rect2(x, y, 3, 3), Color("8f8265"))
