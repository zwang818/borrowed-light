extends Node2D
## The two live baton tips feed a shared field. Only its ground outline deals damage.
const DATA := preload("atlas/link/link.json")
const ATLAS := preload("atlas/link/link.png")
const INK := Color("071426")
const EDGE := Color("ff6342")
const BLUE := Color("54a8fb")
const CYAN := Color("66e7fc")
const WHITE := Color("edffff")
var _link
var _boss
var _time := 0.0
var _bursts: Array[Dictionary] = []
var _light: GradientTexture2D
var _laser_was_on := false


func setup(link: Node2D, boss: Node2D) -> void:
	name = "LiveCircuit"
	_link = link
	_boss = boss
	z_index = 8
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unlit
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.26, 0.58, 1.0])
	gradient.colors = PackedColorArray([Color.WHITE, Color(1,1,1,0.57), Color(1,1,1,0.16), Color.TRANSPARENT])
	_light = GradientTexture2D.new()
	_light.gradient = gradient
	_light.fill = GradientTexture2D.FILL_RADIAL
	_light.fill_from = Vector2(0.5,0.5)
	_light.fill_to = Vector2(1,0.5)
	_light.width = 64
	_light.height = 64


func reset() -> void:
	_time = 0.0
	_laser_was_on = false
	_bursts.clear()
	queue_redraw()


func advance(delta: float) -> void:
	_time += delta
	var redraw := not _bursts.is_empty()
	var laser = _boss.service.laser
	if laser.firing and not _laser_was_on:
		_emit("iris", laser.source, 1.75)
	_laser_was_on = laser.firing
	for i in range(_bursts.size() - 1, -1, -1):
		if _time >= _bursts[i].end:
			_bursts.remove_at(i)
	if redraw:
		queue_redraw()


func _emit(id: String, at: Vector2, magnification: float, delay := 0.0) -> void:
	var clip: Dictionary = DATA.data.clips[id]
	_bursts.append({"id":id, "at":at, "size":magnification,
		"start":_time + delay, "end":_time + delay + float(clip.count) / clip.fps})
	queue_redraw()


func _poles() -> PackedVector2Array:
	var deck: Rect2 = _boss.room.arena_bounds.grow(-12)
	var reach: Vector2 = Vector2.RIGHT * _link.RADIUS.x * 0.76
	return PackedVector2Array([Vector2(_link.target - reach).clamp(deck.position, deck.end),
		Vector2(_link.target + reach).clamp(deck.position, deck.end)])


func break_arc() -> void:
	for tip in _link.tips:
		_emit("snap", tip, 1.10)
	for p in _poles():
		_emit("snap", p, 1.28, 0.04)


func flash_floor() -> void:
	var poles := _poles()
	for i in 7:
		var pos := poles[0].lerp(poles[1], i / 6.0)
		_emit("surge", pos, 1.30 if i % 2 == 0 else 1.04, 0.024 * mini(i, 6-i))


func paralyze() -> void:
	_emit("stun", _boss.player.global_position + Vector2.UP * 28, 1.1)


func _stamp(id: String, at: Vector2, elapsed: float, size: float) -> void:
	var clip: Dictionary = DATA.data.clips[id]
	var frame := floori(elapsed * clip.fps)
	if frame < 0 or (not clip.loop and frame >= clip.count):
		return
	var data: Dictionary = DATA.data
	var index := int(clip.start) + frame % int(clip.count)
	var cell := Vector2(data.cell[0], data.cell[1])
	var uv := Vector2(index % int(data.columns), floori(float(index)/data.columns)) * cell
	var pivot := Vector2(data.pivot[0], data.pivot[1])
	draw_texture_rect_region(ATLAS, Rect2((at - pivot * size).round(), cell * size), Rect2(uv, cell))


func _glow(at: Vector2, radius: Vector2, amount: float) -> void:
	draw_texture_rect(_light, Rect2(at-radius, radius*2), false, Color(BLUE, amount))


func _draw() -> void:
	if _link.is_displaying():
		_draw_circuit()
	for b in _bursts:
		var pos: Vector2 = b.at
		if b.id == "stun":
			pos = _boss.player.global_position + Vector2.UP * 28
		_stamp(b.id, pos, _time - b.start, b.size)


func _draw_circuit() -> void:
	var center: Vector2 = _link.target
	var radius: Vector2 = _link.RADIUS
	var live: bool = _link.firing
	var lock_progress := clampf((_link.age - _link.LIFT) / _link.WARNING, 0.0, 1.0)
	var lit := clampf(_link.age / _link.LIFT, 0, 1)
	var points: PackedVector2Array = _link.outline.duplicate()
	draw_colored_polygon(points, Color(0.12,0.54,0.92,0.23) if live else Color(EDGE, 0.06 + 0.06 * lock_progress))
	points.append(points[0])
	draw_polyline(points, Color(INK,0.87), 10.0)
	draw_polyline(points, EDGE if _link.locked else Color(EDGE,0.71), 4.0)
	# A cold line charges inward from each pole. The red rim stays stationary.
	var mid := floori((_time * 22.0))
	var deck: Rect2 = _boss.room.arena_bounds
	for n in 48:
		var angle := TAU * n / 48.0
		var arm := Vector2.from_angle(angle) * radius
		var at := center + arm
		if not deck.has_point(at):
			continue
		var line := (arm / (radius * radius)).normalized()
		var tension := absf(sin(angle))
		var bright := live or (lit >= 1.0 and tension < lock_progress)
		var ink := WHITE if live else CYAN if bright else Color(EDGE,0.64)
		draw_line(at - line * (15.0 if n % 4 == 0 else 8.0), at - line * 4, ink, 3)
		if bright and n % 3 == 0:
			_glow(at,Vector2(29,19),0.58)
	var poles := _poles()
	var link_a: Vector2 = _link.tips[0]
	var link_b: Vector2 = _link.tips[1]
	if link_a.x > link_b.x:
		poles.reverse()
	for i in 2:
		var tip: Vector2 = _link.tips[i]
		var pole := poles[i]
		var power := 1.0 if live else 0.6 * lit
		_glow(tip, Vector2.ONE * 63.0, 0.75)
		_stamp("coil", tip, _time + 0.28 * i, 0.67 + 0.26 * power)
		if lit > 0.25:
			_arc(tip, pole, mid + 19*i, power, live)
			var q := fposmod(_time*1.7 + 0.5 * i,1)
			var spark := tip.lerp(pole,q)
			draw_rect(Rect2(spark-Vector2(4,4),Vector2(8,8)),WHITE)
		_glow(pole, Vector2(58,39), 0.70)
		draw_arc(pole,15.0,0,TAU,12, CYAN, 3.0)
		draw_circle(pole,5.0,WHITE)
	if live:
		_glow(center, radius * 1.02, 0.44)
		_arc(poles[0], poles[1], mid, 1.0, true)
		for n in 12:
			var a := TAU * (n + 0.15 * sin(n*12.4+mid)) / 12.0
			var end := center + Vector2.from_angle(a) * radius * 0.91
			if deck.has_point(end):
				var start := center.lerp(poles[0 if end.x < center.x else 1], absf(cos(a)) * 0.86)
				_arc(start, end, mid+n*13, 0.64, true)
	else:
		# One visible link forms before the pair fans out toward the floor.
		if lit > 0.4:
			_arc(link_a, link_b, mid, 0.41, false)
		for sign_x: int in [-1,1]:
			var at := center + Vector2(0, sign_x * (radius.y - 32.0))
			if deck.grow(-16).has_point(at):
				draw_polyline(PackedVector2Array([at+Vector2(-16,-13*sign_x), at, at+Vector2(16,-13*sign_x)]), WHITE, 4)
		for i in 2:
			var p := poles[i].lerp(center, lock_progress)
			draw_dashed_line(poles[i], p, Color(CYAN,0.93), 3.0, 13)
			_glow(p, Vector2(30,20),0.6)


func _arc(a: Vector2, b: Vector2, phase: int, strength: float, hot: bool) -> void:
	var span := a.distance_to(b)
	if span < 4.0:
		return
	var segments := clampi(ceili(span / 23.0), 3, 32)
	var points := PackedVector2Array()
	var normal := a.direction_to(b).orthogonal()
	for i in segments+1:
		var t := float(i)/segments
		var noise := sin(phase * 1.89 + i * 21.67) + 0.64 * sin(i * i * 1.17 - phase * 0.707)
		var h := strength * minf(21.0, span*0.085) * sin(t*PI) * noise
		points.append((a.lerp(b,t) + normal*h).round())
	draw_polyline(points, Color(0.08,0.41,0.98,strength*0.52), 14.0 * strength)
	draw_polyline(points, Color(CYAN, minf(1.0,strength + 0.24)), 6.5 * strength)
	if hot or strength > 0.45:
		draw_polyline(points, WHITE, 2.4)
