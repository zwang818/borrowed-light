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
	for x in range(-20,23,6):
		draw_line(Vector2(x,-4),Vector2(x-3,5),Color("22324b"),2)
		draw_line(Vector2(x+1,-4),Vector2(x-2,3),Color("405470"),1)
	for side in [-1,1]:
		for y in [-7,7]:
			var point := Vector2(side*26,y)
			draw_circle(point,2.3,Color("0c1423"))
			draw_circle(point,1.3,Color("cea36b"))
		for i in 3:
			var p := Vector2(side*(9+i*5),10)
			draw_line(p,p+Vector2(2,-3),Color("bf9053"),2)
	draw_line(Vector2(-21,-9),Vector2(19,-10),Color("8193ac"),1.5)
