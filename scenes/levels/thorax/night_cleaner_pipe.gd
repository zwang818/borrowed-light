extends Node2D
## The visible pipe mouth shares its origin with the cleaner's spawn and retreat.

const MOUTH: Array[Vector2] = [
	Vector2(-35, -11), Vector2(25, -14), Vector2(35, -8), Vector2(35, 7),
	Vector2(24, 12), Vector2(-28, 15), Vector2(-36, 8),
]
const FLANGE: Array[Vector2] = [
	Vector2(-29, -10), Vector2(23, -12), Vector2(29, -7), Vector2(28, 6),
	Vector2(20, 9), Vector2(-25, 11), Vector2(-31, 6),
]

var warning := false


func set_warning(active: bool) -> void:
	if warning == active:
		return
	warning = active
	queue_redraw()


func _draw() -> void:
	draw_colored_polygon(PackedVector2Array(MOUTH), Color("131e2b"))
	draw_colored_polygon(PackedVector2Array(FLANGE), Color("364452"))
	draw_rect(Rect2(-25, -6, 48, 14), Color("080e18"))
	draw_line(Vector2(-25, -6), Vector2(22, -6), Color("576370"), 2.0)
	draw_line(Vector2(-24, 8), Vector2(22, 8), Color("202832"), 2.0)
	var indicator := Color("f3ac75") if warning else Color("6c574e")
	draw_rect(Rect2(-30, -3, 3, 5), indicator)
	draw_rect(Rect2(25, -3, 3, 5), indicator)
