extends Node2D
## The pads are floor dressing. Only the original cabinets own solid collision.

enum State { EQUIPMENT, BROKEN, RISING, READY }

const RISE_SECONDS := 1.3
const BREAK_SECONDS := 0.86
const SIGN := [-1.0, 1.0]
const STEEL := Color("435675")
const DARK := Color("10192a")
const BRASS := Color("d89e52")
const LIT := Color("ffd67c")
const FOOTPRINT := Vector2(144.0, 58.0)
const POLYGON_STEPS := 48

var state := State.EQUIPMENT
var highlighted := false
var captured := false

var _equipment: Sprite2D
var _collision: CollisionPolygon2D
var _occluder: LightOccluder2D
var _break_age := 0.0
var _rise_age := 0.0
var _jaw := 0.0
var _clock := 0.0
var _pieces: Array[Dictionary] = []
var _return_from := Vector2.ZERO
var _return_at := Vector2.ZERO
var _return_age := 0.0
var _return_seconds := 0.0
var _jaws := Node2D.new()
var _flow := Node2D.new()


func _ready() -> void:
	texture_filter = TEXTURE_FILTER_NEAREST
	_jaws.name = "Teeth"
	_jaws.z_index = 7
	add_child(_jaws)
	_jaws.draw.connect(_draw_jaws)
	_flow.name = "ReturnPulse"
	_flow.z_index = 8
	add_child(_flow)
	_flow.draw.connect(_draw_return)
	set_physics_process(false)


func configure(equipment: Sprite2D, shape: CollisionPolygon2D, shadow: LightOccluder2D) -> void:
	_equipment = equipment
	_collision = shape
	_occluder = shadow
	_pieces.clear()
	var sprite_rect := equipment.get_rect()
	var source_rect := Rect2(Vector2.ZERO, equipment.texture.get_size())
	if equipment.region_enabled:
		source_rect = equipment.region_rect
	var cell := source_rect.size / Vector2(5, 3)
	for row in 3:
		for column in 5:
			var seed := float(row * 5 + column + 1)
			var cell_origin := Vector2(column, row) * cell
			var region := Rect2(source_rect.position + cell_origin, cell)
			var origin := to_local(equipment.to_global(sprite_rect.position + cell_origin + cell * 0.5))
			var direction := origin.normalized().lerp(Vector2(float(column - 2), 0.7).normalized(), 0.48)
			_pieces.append({"region": region, "origin": origin, "size": cell * equipment.global_scale,
				"travel": direction * Vector2(1, 0.55) * (56.0 + fposmod(seed * 23.67, 69.0)), "lift": 30.0 + fposmod(seed * 31.52, 58.0),
				"spin": sin(seed * 61.8) * 3.0, "lag": fposmod(seed * 0.05, 0.085)})
	reset()


func reset() -> void:
	state = State.EQUIPMENT
	highlighted = false
	captured = false
	_jaw = 0.0
	_break_age = 0.0
	_rise_age = 0.0
	_return_age = 0.0
	_return_seconds = 0.0
	_clock = 0.0
	_show_equipment(true)
	_redraw()
	set_physics_process(false)


func break_equipment() -> void:
	if state != State.EQUIPMENT:
		return
	state = State.BROKEN
	_break_age = 0.0
	_show_equipment(false)
	_redraw()
	set_physics_process(true)


func deploy() -> void:
	if state == State.EQUIPMENT:
		break_equipment()
	if state != State.BROKEN:
		return
	state = State.RISING
	_rise_age = 0.0
	_redraw()
	set_physics_process(true)


func finish_deployed() -> void:
	_show_equipment(false)
	state = State.READY
	_break_age = maxf(_break_age, BREAK_SECONDS)
	_rise_age = RISE_SECONDS
	_redraw()
	set_physics_process(true)


func is_deployed() -> bool:
	return state == State.READY


func accepts(world_at: Vector2, radius := 0.0) -> bool:
	var radii := FOOTPRINT + Vector2.ONE * maxf(0.0, radius)
	return is_deployed() and (to_local(world_at) / radii).length_squared() <= 1.0


func set_highlight(active: bool) -> void:
	highlighted = active
	_redraw()
	if highlighted:
		set_physics_process(true)


func capture_wrist() -> void:
	captured = true
	highlighted = false
	_redraw()
	set_physics_process(true)


func release_wrist() -> void:
	captured = false
	_redraw()
	set_physics_process(true)


func show_return(source_world: Vector2, duration: float, impact_world := Vector2.INF) -> void:
	_return_from = to_local(impact_world) if impact_world.is_finite() else Vector2.ZERO
	_return_at = to_local(source_world)
	_return_seconds = maxf(duration, 0.001)
	_return_age = 0.0
	_redraw()
	set_physics_process(true)


func clear_return() -> void:
	_return_seconds = 0.0
	_return_age = 0.0
	_flow.queue_redraw()


func _show_equipment(present: bool) -> void:
	if not is_instance_valid(_equipment):
		return
	_equipment.visible = present
	_collision.set_deferred("disabled", not present)
	_occluder.visible = present


func _physics_process(delta: float) -> void:
	_clock += delta
	_break_age = minf(BREAK_SECONDS, _break_age + delta)
	if state == State.RISING:
		_rise_age = minf(RISE_SECONDS, _rise_age + delta)
		if is_equal_approx(_rise_age, RISE_SECONDS):
			state = State.READY
	var jaw_goal := 1.0 if captured else 0.0
	_jaw = move_toward(_jaw, jaw_goal, delta * 3.0)
	_return_age = minf(_return_seconds, _return_age + delta)
	_redraw()
	if state != State.RISING and _break_age >= BREAK_SECONDS and _jaw == jaw_goal and _return_age >= _return_seconds and not highlighted:
		set_physics_process(false)


func _redraw() -> void:
	queue_redraw()
	_jaws.queue_redraw()
	_flow.queue_redraw()


func _draw() -> void:
	if state == State.EQUIPMENT:
		return
	_draw_well()
	_draw_fragments()
	if state == State.BROKEN:
		return
	var rise := smoothstep(0.0, RISE_SECONDS, _rise_age)
	var lift := Vector2(0.0, lerpf(56.0, 0.0, rise) - sin(rise * PI) * 4.0)
	var scale_at_depth := lerpf(0.77, 1.0, rise)
	draw_set_transform(lift, 0.0, Vector2.ONE * scale_at_depth)
	_draw_pad(rise)
	draw_set_transform(Vector2.ZERO)


func _draw_well() -> void:
	var well := _chamfered(Vector2(153, 61), 19.0)
	draw_colored_polygon(well, Color("070e1b"))
	draw_polyline(_closed(well), Color("283855"), 3.0)
	for row in 7:
		var y := -44.0 + row * 14.0
		draw_line(Vector2(-131, y), Vector2(131, y), Color(0.23, 0.28, 0.36, 0.39), 2.0)
	if _break_age < BREAK_SECONDS:
		# Low, stepped puffs escape under the two edges of the collapsing casing.
		var t := _break_age / BREAK_SECONDS
		var alpha := 0.45 * (1.0 - smoothstep(0.10, 0.80, t))
		for side in SIGN:
			for i in 3:
				var x: float = side * (91.0 + i * 19.0 + (104.0 - i * 22.0) * (1.0 - pow(1.0 - t, 3)))
				var y := 27.0 - i * 21.0 - t * 26.0
				var at := Vector2(x,y).snapped(Vector2(3,3))
				var width := roundf(8.0 + t * 30.0 + (i % 2) * 9.0)
				draw_rect(Rect2(at - Vector2(width,6), Vector2(width * 2,13)), Color("4e6079",alpha))
				draw_rect(Rect2(at - Vector2(width * 0.6,13), Vector2(width * 1.2,9)), Color("8191a3",alpha * 0.7))


func _draw_fragments() -> void:
	if not is_instance_valid(_equipment):
		return
	for part in _pieces:
		var t := clampf((_break_age - float(part.lag)) / (BREAK_SECONDS - float(part.lag)), 0.0, 1.0)
		var at := Vector2(part.origin) + Vector2(part.travel) * (1.0 - (1.0 - t) * (1.0 - t))
		var arc := minf(1.0, t / 0.73)
		var bounce := maxf(0.0, (t - 0.73) / 0.27)
		var height := (4.0 * arc * (1.0 - arc) + 0.44 * bounce * (1.0 - bounce)) * float(part.lift)
		var size: Vector2 = part.size
		draw_set_transform(at, 0.0, Vector2(1.0, 0.34))
		draw_circle(Vector2.ZERO, maxf(size.x, size.y) * 0.36, Color(0.0, 0.0, 0.0, 0.42))
		draw_set_transform(at - Vector2(0, height), float(part.spin) * t, Vector2.ONE * lerpf(1.0, 0.63, t))
		var tint := Color(1.30,1.33,1.36).lerp(Color("7b8da8"), t)
		draw_texture_rect_region(_equipment.texture, Rect2(-size * 0.5, size), part.region, tint)
		draw_set_transform(Vector2.ZERO)
	if _break_age < 0.29:
		var t := _break_age / 0.29
		for side in SIGN:
			for i in 4:
				var axis := Vector2(side, -0.9 + 0.38 * i)
				var pt := Vector2(side * 94, 0) + axis * (24.0 + t * (76 + i * 15))
				pt.y += t * t * 29.0
				draw_line(pt.round(), (pt + axis * (14 - 11 * t)).round(), Color(BRASS, 1.0 - t), 3.0)
				draw_rect(Rect2(pt.round(), Vector2(4,4)), Color(LIT, 1.0 - t))


func _draw_pad(rise: float) -> void:
	var shell := _chamfered(FOOTPRINT, 18.0)
	draw_colored_polygon(shell, Color("202e46").darkened((1.0 - rise) * 0.55))
	draw_polyline(_closed(shell), STEEL, 5.0)
	draw_polyline(_closed(_chamfered(FOOTPRINT - Vector2(8, 8), 14.0)), Color("111c30"), 4.0)
	for side in SIGN:
		for y in [-41.0, 41.0]:
			draw_rect(Rect2(Vector2(115.0 * side - 7.0, y - 3.0), Vector2(14.0, 6.0)), Color("647798"))
		draw_rect(Rect2(Vector2(111.0 * side - 9.0, -19.0), Vector2(18.0, 38.0)), Color("121e34"))
		for i in 3:
			draw_rect(Rect2(Vector2(111.0 * side - 5.0, -13.0 + i * 11.0), Vector2(10.0, 5.0)), Color("a56f43"))
	var pulse := 0.60 + 0.28 * sin(_clock * 7.0)
	var live_color := Color("ffb951").lerp(Color("fff1ae"), pulse)
	var ring_color := live_color if highlighted else Color("886a48")
	var ring := _ellipse(Vector2(88, 38))
	draw_colored_polygon(ring, Color("101829"))
	draw_polyline(_closed(ring), ring_color, 7.0 if highlighted else 4.0)
	draw_polyline(_closed(_ellipse(Vector2(72, 31))), Color("4b4650"), 2.0)
	draw_colored_polygon(_ellipse(Vector2(22, 10)), Color("282838"))
	draw_polyline(_closed(_ellipse(Vector2(22, 10))), BRASS.darkened(0.25), 3.0)
	if highlighted:
		draw_polyline(_closed(_ellipse(Vector2(99 + pulse * 4.0, 44))), Color(1, 0.70, 0.20, pulse * 0.74), 4.0)


func _draw_jaws() -> void:
	if not is_deployed():
		return
	for i in 2:
		var side: float = SIGN[i]
		var closed := smoothstep(i * 0.24, 0.76 + i * 0.24, _jaw)
		var x := lerpf(117.0, 76.0, closed)
		var height := 11.0 + closed * 22.0
		for y in [-23.0, 23.0]:
			var at := Vector2(x * side, y - height)
			_jaws.draw_set_transform(at, 0.0, Vector2(-side, 1.0))
			var tooth := PackedVector2Array([Vector2(-10, -5), Vector2(11, -5), Vector2(18, 2),
				Vector2(18, 10), Vector2(5, 15), Vector2(-11, 15)])
			_jaws.draw_colored_polygon(tooth, DARK)
			_jaws.draw_polyline(_closed(tooth), STEEL, 2.0)
			_jaws.draw_line(Vector2(-7, -4), Vector2(13, 2), BRASS.lerp(LIT, closed), 3.0)
	_jaws.draw_set_transform(Vector2.ZERO)


func _draw_return() -> void:
	if is_zero_approx(_return_seconds) or _return_age >= _return_seconds:
		return
	var t := _return_age / _return_seconds
	var tip := _return_from.lerp(_return_at, t)
	var tail := _return_from.lerp(_return_at, maxf(0.0, t - 0.21))
	_flow.draw_line(tail, tip, Color(0.38, 0.90, 0.96, 0.42), 18.0)
	_flow.draw_line(tail, tip, Color("f5c567"), 8.0)
	_flow.draw_line(tail, tip, Color("fff9d2"), 2.5)
	_flow.draw_circle(tip, 9.0, Color("fff2c2"))
	_flow.draw_arc(_return_from, 26.0 + t * 37.0, 0, TAU, 32, Color(0.62, 0.94, 1.0, 0.77 * (1.0 - t)), 2.0)


func _chamfered(half: Vector2, cut: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(-half.x + cut, -half.y), Vector2(half.x - cut, -half.y),
		Vector2(half.x, -half.y + cut), Vector2(half.x, half.y - cut), Vector2(half.x - cut, half.y),
		Vector2(-half.x + cut, half.y), Vector2(-half.x, half.y - cut), Vector2(-half.x, -half.y + cut)])


func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var outline := points.duplicate()
	outline.append(outline[0])
	return outline


func _ellipse(radii: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for step in POLYGON_STEPS:
		points.append(Vector2.from_angle(TAU * step / POLYGON_STEPS) * radii)
	return points
