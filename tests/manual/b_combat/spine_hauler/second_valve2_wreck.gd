extends Node2D
## Flat wreckage on the original deck anchor. No collision or cover volume.

const STEEL := Color("#30363a")
const EDGE := Color("#151b20")
const COPPER := Color("#a15c34")
const COPPER_EDGE := Color("#d99658")

var pieces: Array[Dictionary] = []
var elapsed := 0.0


func _ready() -> void:
	hide()
	set_process(false)


func scatter(away: Vector2) -> void:
	pieces.clear()
	elapsed = 0.0
	var heading := to_local(global_position + away).angle()
	var random := RandomNumberGenerator.new()
	random.seed = 2047
	for i in 12:
		var angle := heading + random.randf_range(-1.65, 1.65)
		var distance := random.randf_range(13.0, 39.0)
		pieces.append({
			"at": Vector2.from_angle(angle) * distance,
			"size": random.randf_range(1.1, 4.5),
			"angle": random.randf_range(0.0, TAU),
			"color": COPPER_EDGE if i % 3 == 0 else STEEL,
		})
	show()
	set_process(true)
	queue_redraw()


func reset() -> void:
	hide()
	set_process(false)
	pieces.clear()


func _process(dt: float) -> void:
	elapsed = minf(elapsed + dt, 0.32)
	if elapsed >= 0.32:
		set_process(false)
	queue_redraw()


func _draw() -> void:
	var plate := PackedVector2Array([Vector2(-26, -17), Vector2(-17, -23), Vector2(8, -22),
		Vector2(19, -15), Vector2(15, -10), Vector2(23, -7), Vector2(19, 12), Vector2(8, 21),
		Vector2(-16, 19), Vector2(-25, 8)])
	draw_colored_polygon(plate, STEEL)
	plate.append(plate[0])
	draw_polyline(plate, EDGE, 2.0)
	draw_polyline(PackedVector2Array([Vector2(-20, 14), Vector2(-8, 7), Vector2(-3, -3),
		Vector2(4, -1), Vector2(9, -12), Vector2(18, -16)]), EDGE, 3.0)
	draw_arc(Vector2(-4, -2), 14.0, 0.45, 2.85, 12, EDGE, 7.0)
	draw_arc(Vector2(-4, -2), 14.0, 0.45, 2.85, 12, COPPER, 4.0)
	draw_arc(Vector2(5, -6), 13.0, 3.5, 5.54, 12, EDGE, 6.0)
	draw_arc(Vector2(5, -6), 13.0, 3.5, 5.54, 12, COPPER_EDGE, 2.4)
	for at: Vector2 in [Vector2(-17, -15), Vector2(8, 14), Vector2(15, -9)]:
		draw_rect(Rect2(at, Vector2(2.6, 2.6)), COPPER_EDGE)
	var phase := minf(elapsed / 0.32, 1.0)
	var slide := 1.0 - pow(1.0 - phase, 3.0)
	for fragment in pieces:
		var at := Vector2(fragment.at) * slide - Vector2.DOWN * (sin(phase * PI) * float(fragment.size) * 2.8)
		var radius: float = fragment.size
		var angle := float(fragment.angle) + (1.0 - phase) * 3.0
		var polygon := PackedVector2Array([at + Vector2.from_angle(angle) * radius,
			at + Vector2.from_angle(angle + 1.93) * radius * 0.75,
			at + Vector2.from_angle(angle + 3.91) * radius])
		draw_colored_polygon(polygon, fragment.color)
