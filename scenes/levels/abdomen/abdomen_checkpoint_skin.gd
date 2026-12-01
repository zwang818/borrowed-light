extends Node2D
## Low-profile save unit clad in the abdomen's worn steel.

const ATLAS := preload("res://assets/sprites/environment/abdomen/terrain_atlas.png")
var outline := PackedVector2Array([
	Vector2(-24, -9), Vector2(-19, -14), Vector2(19, -14), Vector2(24, -9),
	Vector2(24, 10), Vector2(19, 16), Vector2(-19, 16), Vector2(-24, 10),
])

var active := false

func _ready() -> void:
	z_index = 1
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func set_active(value: bool) -> void:
	active = value
	queue_redraw()

func _draw() -> void:
	draw_colored_polygon(Transform2D(0.0, Vector2(2, 3)) * outline, Color("07101294"))
	draw_colored_polygon(outline, Color("172329"))
	var cell := ATLAS.get_size() / 4.0
	var source := Rect2(Vector2(2.02, 2.05) * cell, Vector2(0.96, 0.42) * cell)
	draw_texture_rect_region(ATLAS, Rect2(-22, -11, 44, 22), source, Color("d4d9cb"))
	draw_line(Vector2(-19, -13), Vector2(19, -13), Color("82918b"), 1.0)
	draw_line(Vector2(-19, 13), Vector2(19, 13), Color("7e6646"), 2.0)
	for x in [-18.0, 18.0]:
		draw_rect(Rect2(x - 2, -5, 4, 9), Color("172329"))
		draw_rect(Rect2(x - 1, -5, 2, 7), Color("887455"))
		draw_rect(Rect2(x - 1, -4, 2, 2), Color("b4aa89"))

	# A recessed indicator is visible from either approach to the grate.
	draw_rect(Rect2(-12, -8, 24, 14), Color("233039"))
	draw_rect(Rect2(-11, -7, 22, 11), Color("0d181d"))
	draw_rect(Rect2(-11, 4, 22, 1), Color("758480"))
	var light := Color("91ead0") if active else Color("d4794f")
	draw_rect(Rect2(-7, -5, 14, 5), Color(light, 0.23))
	draw_rect(Rect2(-7, -4, 14, 2), light)
	for x in [-6.0, -1.0, 4.0]:
		draw_rect(Rect2(x, 0, 2, 2), light.darkened(0.31))
