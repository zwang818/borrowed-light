extends Node2D

const DECK := Rect2(-600, -240, 1200, 480)
const CROSSINGS := [Vector2(-390, 172), Vector2(0, 208), Vector2(390, 172)]
const PIPE_BUNDLES := [
	Rect2(-600, -32, 124, 64), Rect2(-304, -32, 200, 64),
	Rect2(104, -32, 200, 64), Rect2(476, -32, 124, 64),
]
const DARK := Color("#242126")
const RIM := Color("#493b3a")
const BRONZE := Color("#8d6247")
const STRIPE := Color("#b08e55")
const GRID := [
	Color("#514742"), Color("#524744"), Color("#594d46"), Color("#4f4642"),
	Color("#574945"), Color("#5a4c48"), Color("#544942")
]

@onready var cover: StaticBody2D = $Covers/Valve0/Body
var pipe_body := StaticBody2D.new()
var foreground: Node2D
var training := false


func _ready() -> void:
	set_meta("map_bounds", get_global_transform() * DECK.grow(58.0))
	pipe_body.name = "CenterPipeCollision"
	pipe_body.collision_mask = 0
	for box in PIPE_BUNDLES:
		var collider := CollisionShape2D.new()
		var rectangle := RectangleShape2D.new()
		rectangle.size = box.size
		collider.shape = rectangle
		collider.position = box.get_center()
		pipe_body.add_child(collider)
	add_child(pipe_body)
	foreground = Node2D.new()
	foreground.name = "DeckLip"
	foreground.z_index = 2
	foreground.draw.connect(_draw_lip.bind(foreground))
	add_child(foreground)


func is_walkable_point(at: Vector2) -> bool:
	return DECK.has_point(to_local(at))

func section_on_deck(at: Vector2, radius: float) -> bool:
	var center := to_local(at)
	if not DECK.grow(-radius).has_point(center):
		return false
	if not training:
		for box in PIPE_BUNDLES:
			var nearest := center.clamp(box.position, box.end)
			if center.distance_squared_to(nearest) < radius * radius:
				return false
	return true


func set_training_valve(value: bool) -> void:
	training = value
	pipe_body.set_deferred("collision_layer", 0 if value else 1)
	cover.set_deferred("collision_layer", 1 if value else 0)
	$Covers/Valve0.visible = value
	queue_redraw()
	foreground.queue_redraw()


func _draw() -> void:
	draw_rect(DECK.grow(950.0), Color("#18161b"))
	draw_rect(DECK.grow(52.0), Color("#141316"))
	_draw_outer_track()
	draw_rect(DECK.grow(15.0), DARK)
	draw_rect(DECK, Color("#3f3533"))
	_draw_plates()
	_draw_hatch(Vector2(-503, -197))
	_draw_hatch(Vector2(510, 189))
	_draw_panel($Markers/ExitTerminal.position, Color("#d1a471"))
	if $Covers/Valve0.visible:
		_draw_training_valve()


func _draw_outer_track() -> void:
	var reference := get_node("../Gate/LeftOuterRail") as Line2D
	for side in [-1.0, 1.0]:
		_draw_track_end(reference, side)


func _draw_track_end(reference: Line2D, side: float) -> void:
	var path := PackedVector2Array()
	var gate := reference.get_parent() as Node2D
	path.append(Vector2(-580 * side, 132))
	for point in reference.points:
		var offset := reference.transform * point
		path.append(to_local(gate.to_global(Vector2(offset.x * side, offset.y))))
	path.append(Vector2(-580 * side, -132))
	draw_polyline(path, Color("#211b1f"), 30.0)
	draw_polyline(path, Color("#4d3738"), 15.0)
	draw_polyline(path, Color("#876050"), 3.0)
	for i in range(1, path.size()):
		var start := path[i - 1]
		var axis := start.direction_to(path[i])
		var across := axis.orthogonal() * 9.0
		for offset in range(15, int(start.distance_to(path[i])) - 5, 21):
			var at := start + axis * offset
			draw_line(at - across, at + across, Color("#2e2529"), 4.0)


func _draw_plates() -> void:
	for row in range(8):
		for column in range(16):
			var point := DECK.position + Vector2(column * 75, row * 60)
			var plate := Rect2(point + Vector2(1, 1), Vector2(73, 58))
			draw_rect(plate, GRID[(column * 17 + row * 11) % GRID.size()])
			draw_line(plate.position, Vector2(plate.end.x, plate.position.y), BRONZE.darkened(0.3))
			draw_line(Vector2(plate.position.x, plate.end.y), plate.end, DARK, 2.0)
			for pin in [plate.position + Vector2(5, 5), plate.end - Vector2(5, 5)]:
				draw_circle(pin, 1.6, DARK)
				draw_rect(Rect2(pin - Vector2(1, 1), Vector2(1, 1)), Color("#806e5d"))


func _draw_lip(canvas: Node2D) -> void:
	_draw_rail(canvas, DECK.position.y)
	_draw_rail(canvas, DECK.end.y)
	for x in [DECK.position.x, DECK.end.x]:
		canvas.draw_line(Vector2(x, DECK.position.y), Vector2(x, DECK.end.y), RIM, 9.0)
		canvas.draw_line(Vector2(x, DECK.position.y), Vector2(x, DECK.end.y), BRONZE, 2.0)
		if not training:
			for y in [-132.0, 132.0]:
				_draw_portal(canvas, Vector2(x, y))
	if not training:
		for box in PIPE_BUNDLES:
			_draw_bundle(canvas, box)


func _draw_portal(canvas: Node2D, at: Vector2) -> void:
	for y in [-50, 48]:
		var post := Rect2(at + Vector2(-23, y - 9), Vector2(46, 18))
		canvas.draw_rect(post, DARK)
		canvas.draw_rect(post.grow(-3), Color("#654444"))
		canvas.draw_line(post.position + Vector2(3, 4), post.position + Vector2(43, 4), BRONZE, 2.0)
	canvas.draw_rect(Rect2(at - Vector2(12, 40), Vector2(24, 80)), Color(0.14, 0.08, 0.11, 0.39))


func _draw_bundle(canvas: Node2D, box: Rect2) -> void:
	canvas.draw_rect(box, Color("#312627"))
	for y in [14, 32, 50]:
		var a := box.position + Vector2(2, y)
		var b := a + Vector2(box.size.x - 4, 0)
		canvas.draw_line(a, b, Color("#321f24"), 18.0)
		canvas.draw_line(a + Vector2(0, -2), b + Vector2(0, -2), Color("#765044"), 12.0)
		canvas.draw_line(a + Vector2(0, -5), b + Vector2(0, -5), Color("#ae7755"), 2.0)
	for x in range(10, int(box.size.x) - 5, 45):
		var edge := Rect2(box.position + Vector2(x, 2), Vector2(9, box.size.y - 4))
		canvas.draw_rect(edge, Color("#3a3031"))
		canvas.draw_line(edge.position, edge.position + Vector2(0, edge.size.y), BRONZE, 2.0)


func _draw_rail(canvas: Node2D, y: float) -> void:
	var side := -1.0 if y < 0.0 else 1.0
	var pipe_y := y + side * 24.0
	var begin := Vector2(DECK.position.x - 28.0, pipe_y)
	var end := Vector2(DECK.end.x + 28.0, pipe_y)
	canvas.draw_line(begin, end, Color("#3f2b2b"), 24.0)
	canvas.draw_line(begin, end, BRONZE, 16.0)
	canvas.draw_line(begin + Vector2(0, -4), end + Vector2(0, -4), Color("#ad7a55"), 2.0)
	canvas.draw_line(Vector2(begin.x, y), Vector2(end.x, y), RIM, 9.0)
	canvas.draw_line(Vector2(begin.x, y - 3), Vector2(end.x, y - 3), BRONZE, 2.0)
	for x in range(-576, 577, 48):
		canvas.draw_line(Vector2(x, pipe_y - 10), Vector2(x, pipe_y + 10), DARK, 5.0)
		canvas.draw_line(Vector2(x + 4, y - side * 10), Vector2(x + 19, y - side * 10), STRIPE, 2.0)


func _draw_hatch(at: Vector2) -> void:
	draw_rect(Rect2(at - Vector2(23, 10), Vector2(46, 20)), Color("#3a3030"))
	draw_rect(Rect2(at - Vector2(19, 7), Vector2(38, 14)), Color("#262729"))
	for i in range(6):
		var rib := at + Vector2(-15 + i * 6, -6)
		draw_line(rib, rib + Vector2(0, 12), Color("#59504a"), 2.0)


func _draw_panel(at: Vector2, color: Color) -> void:
	var panel := Rect2(at - Vector2(15, 18), Vector2(30, 36))
	draw_rect(panel, Color("#292529"))
	draw_rect(panel.grow(-2.0), BRONZE, false, 2.0)
	draw_rect(Rect2(at - Vector2(10, 8), Vector2(20, 12)), color.darkened(0.25))
	draw_line(at + Vector2(-5, 10), at + Vector2(5, 10), color, 2.0)


func _draw_training_valve() -> void:
	var at: Vector2 = $Covers/Valve0.position
	var hull := Rect2(at - Vector2(32, 40), Vector2(64, 80))
	draw_rect(hull, DARK)
	draw_rect(hull.grow(-3.0), RIM)
	draw_rect(hull.grow(-7.0), BRONZE, false, 2.0)
	draw_circle(at, 24.0, DARK)
	draw_arc(at, 18.0, 0.0, TAU, 20, STRIPE, 3.0)
	draw_circle(at, 7.0, STRIPE)
	for i in range(3):
		var direction := Vector2.from_angle(TAU * i / 3.0)
		draw_line(at, at + direction * 18.0, STRIPE, 3.0)
