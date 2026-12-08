extends Node2D

const STYLE := preload("res://scenes/levels/spine/spine_interaction_fixture.gd")
var charge := 0.0
var front: Node2D

func _ready() -> void:
	front = Node2D.new()
	front.z_index = 3
	add_child(front)
	front.draw.connect(_draw_front)

func set_charge(level: float) -> void:
	charge = level
	queue_redraw()
	front.queue_redraw()

func _draw() -> void:
	var foundation := PackedVector2Array([
		Vector2(-43,-17), Vector2(-35,-25), Vector2(29,-25), Vector2(43,-14),
		Vector2(43,20), Vector2(33,27), Vector2(-36,27), Vector2(-43,19),
	])
	draw_colored_polygon(Transform2D(0,Vector2(2,5)) * foundation, STYLE.INK)
	draw_colored_polygon(foundation, STYLE.SIDE)
	_plate(Rect2(-41,-24,81,46), STYLE.RED, 6)
	_plate(Rect2(-34,-19,66,37), STYLE.INK, 4)
	_plate(Rect2(-42,-14,47,28), STYLE.GLASS, 3)
	draw_line(Vector2(-42,0),Vector2(29,0),STYLE.TEAL.darkened(.45),1.5,true)
	_plate(Rect2(-33,-23,65,8), STYLE.STEEL, 2)
	_plate(Rect2(23,-20,15,35), STYLE.RED, 3)
	for at in [Vector2(-36,-19),Vector2(-12,-19),Vector2(29,-16),Vector2(32,7)]:
		_bolt(at)
	for x in [-20,-10,0,10,20]:
		draw_line(Vector2(x,-15),Vector2(x + 3,-18),STYLE.COPPER,1.6,true)

func _draw_front() -> void:
	var lip := PackedVector2Array([
		Vector2(-41,14),Vector2(-28,14),Vector2(-21,10),Vector2(29,10),
		Vector2(41,15),Vector2(41,21),Vector2(33,24),Vector2(-39,24),
	])
	front.draw_colored_polygon(lip, STYLE.RUST)
	front.draw_line(Vector2(-39,23),Vector2(34,23),STYLE.INK,3,true)
	front.draw_polyline(PackedVector2Array([Vector2(-39,15),Vector2(-28,15),Vector2(-21,11),Vector2(29,11),Vector2(38,15)]),STYLE.BRASS,1.3,true)
	for x in [-35,-24,25,34]:
		front.draw_circle(Vector2(x,18),2,STYLE.INK)
		front.draw_circle(Vector2(x-.4,17.5),1.2,STYLE.BRASS)
	var trace := STYLE.GLASS.lerp(STYLE.TEAL,charge)
	for x in [-17,-8,1,10,19]:
		front.draw_line(Vector2(x,13),Vector2(x+3,17),trace,1.5,true)

func _plate(rect: Rect2, tint: Color, corner: float) -> void:
	var a := rect.position
	var b := rect.end
	var points := PackedVector2Array([
		a+Vector2(corner,0),Vector2(b.x-corner,a.y),Vector2(b.x,a.y+corner),
		b-Vector2(0,corner),b-Vector2(corner,0),Vector2(a.x+corner,b.y),
		Vector2(a.x,b.y-corner),a+Vector2(0,corner),
	])
	draw_colored_polygon(points,tint)
	points.append(points[0])
	draw_polyline(points,STYLE.INK,1.5,true)

func _bolt(at: Vector2) -> void:
	draw_circle(at+Vector2(.5,.7),2.4,STYLE.INK)
	draw_circle(at,1.5,STYLE.BRASS)
	draw_line(at+Vector2(-.8,.3),at+Vector2(.8,-.3),STYLE.SIDE,1,true)
