extends Node2D
## Twin lung housings, pump valves and torn shoulder plates. All timing comes from the fight.
const DATA_DIR := "res://tests/manual/b_combat/thorax_mainframe/four_phase/bellows/"
const STEEL := Color("354562")
const GOLD := Color("ffc86f")
const FAULT := Color("ff692d")
const INK := Color("090f1c")
const DARK := Color("19243a")
const EDGE := Color("6f819f")
# The left console's collider ends at y=710. Leave approach room below both covers.
const PUMP_OFFSET := Vector2(347, 187)
const FPS := 24.0

class BellowsLayer extends Node2D:
	var paint: Callable
	func _draw() -> void:
		paint.call(self)

var _host
var _carriage: CanvasItem
var _carriage_alpha := 1.0
var _poses: Dictionary
var _sheets: Dictionary
var _clock := 0.0
var _shoulder_only := false
var _deploy := 0.0
var _pressure := 0.0
var _pressed := 0
var _exposed := 0
var _broken := 0
var _collapse := 0.0
var _off := 0.0
var _open := [0.0, 0.0]
var _destroyed := [-1.0, -1.0]
var _vents := [-1.0, -1.0]
var _pump_nodes: BellowsLayer
var _shell_nodes: BellowsLayer
var _originals: Array[Sprite2D] = []
var _shoulders := [Vector2.ZERO, Vector2.ZERO]
var _pumps := [Vector2.ZERO, Vector2.ZERO]


func setup(boss: Node2D) -> void:
	_host = boss
	_carriage = boss.core
	_carriage_alpha = _carriage.modulate.a
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unlit
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for arm in [boss.rig._left, boss.rig._right]:
		for plate in arm._pauldrons:
			_originals.append(plate)
	_shell_nodes = _skin("ShoulderPlates", 2, _paint_shoulders)
	_pump_nodes = _skin("PumpCovers", 3, _paint_pumps)
	var data := load(DATA_DIR + "bellows.json") as JSON
	_poses = data.data
	for sheet in _poses.sheets:
		_sheets[sheet] = load(DATA_DIR + _poses.sheets[sheet].file)
	reset()


func _skin(label: String, z: int, paint: Callable) -> BellowsLayer:
	var layer := BellowsLayer.new()
	layer.name = label
	layer.z_index = z
	layer.paint = paint
	layer.use_parent_material = true
	add_child(layer)
	return layer


func reset() -> void:
	hide()
	if is_instance_valid(_carriage):
		_carriage.modulate.a = _carriage_alpha
	_clock = 0.0
	_exposed = 0
	_broken = 0
	_open.fill(0.0)
	_destroyed.fill(-1.0)
	_vents.fill(-1.0)
	for plate in _originals:
		if is_instance_valid(plate):
			plate.modulate.a = 1.0


func present(state: Dictionary) -> void:
	var form := int(state.get("form", 0))
	if form < 3:
		if visible:
			reset()
		return
	show()
	# Only the torn shoulder plates carry into the final directive. The old
	# pump props would pop back up through the destroyed service controllers.
	_shoulder_only = form == 4
	_pump_nodes.visible = not _shoulder_only
	# Keep the moving core's position and visibility available to hit tests.
	# Its own shutter is replaced visually by the side valve only in form III.
	if form == 3:
		_carriage.modulate.a = 0.0
	var now := float(state.get("t", 0.0))
	var dt := clampf(now - _clock, 0.0, 0.1)
	_clock = now
	_deploy = clampf(float(state.get("deploy", 1.0)), 0.0, 1.0) if form == 3 else 1.0
	_pressure = clampf(float(state.get("pressure", 0.0)), 0.0, 1.0)
	_pressed = int(state.get("pressed", 0))
	_exposed = int(state.get("exposed", 0))
	_broken = int(state.get("broken", 0))
	_collapse = clampf(float(state.get("collapse", 0.0)), 0.0, 1.0)
	_off = clampf(float(state.get("shutdown", 0.0)), 0.0, 1.0)
	for plate in _originals:
		plate.modulate.a = 1.0 if _shoulder_only else 0.0
	for i in 2:
		var side := i * 2 - 1
		var broken := bool(_broken & (1 << i))
		_shoulders[i] = to_local(_host.rig.anchor(&"left_shoulder" if i == 0 else &"right_shoulder"))
		_pumps[i] = to_local(_host.room.core_marker.global_position + PUMP_OFFSET * Vector2(side, 1))
		if broken and _destroyed[i] < 0.0:
			_destroyed[i] = now
		elif not broken:
			_destroyed[i] = -1.0
		if _exposed == side and _open[i] <= 0.0:
			_vents[i] = now
		_open[i] = move_toward(_open[i], 1.0 if _exposed == side or broken else 0.0, dt * 5.5)
	modulate = Color.WHITE.lerp(Color("656075"), _off)
	queue_redraw()
	_shell_nodes.queue_redraw()
	_pump_nodes.queue_redraw()


func _stamp(canvas: Node2D, clip: String, pos: Vector2, side: int, t: float, alpha := 1.0) -> void:
	var rec: Dictionary = _poses.clips[clip]
	var sheet: Dictionary = _poses.sheets[rec.sheet]
	var last := int(rec.count) - 1
	var local := posmod(floori(t * FPS), last + 1) if rec.loop else roundi(clampf(t, 0, 1) * last)
	var index := int(rec.start) + local
	var cols := int(sheet.columns)
	var size := Vector2(sheet.cell[0], sheet.cell[1])
	var source := Rect2(Vector2(index % cols, floori(float(index) / cols)) * size, size)
	var offset := Vector2(sheet.pivot[0], sheet.pivot[1])
	canvas.draw_set_transform(pos, 0.0, Vector2(2 * side, 2))
	canvas.draw_texture_rect_region(_sheets[rec.sheet], Rect2(-offset, size), source, Color(1, 1, 1, alpha))
	canvas.draw_set_transform(Vector2.ZERO)


func _paint_shoulders(canvas: Node2D) -> void:
	for i in 2:
		var side := i * 2 - 1
		var where: Vector2 = _shoulders[i]
		var offset := _clock + 0.43 * i
		if _shoulder_only:
			# The old steel plates are animated on the actual arm pivots.
			# Under them only the exposed frame and wiring remain.
			var reveal := smoothstep(0.0, 0.45, _collapse)
			_stamp(canvas, "shear", where, side, 1.0, reveal)
			_stamp(canvas, "wire", where, side, offset, smoothstep(0.18, 0.86, _collapse))
		elif _collapse > 0.0:
			_stamp(canvas, "shear", where, side, _collapse)
			if _collapse > 0.84:
				_stamp(canvas, "wire", where, side, offset, smoothstep(0.84, 1.0, _collapse))
		elif _deploy < 1.0:
			_stamp(canvas, "unfold", where, side, _deploy)
		else:
			var cycle := 0.5 - 0.5 * cos(offset * TAU * 1.33)
			var squeeze := lerpf(0.22 * cycle, 0.57 + 0.43 * cycle, _pressure)
			if _pressed == side:
				squeeze = 1.0
			if _destroyed[i] >= 0.0:
				squeeze = 0.0
			_stamp(canvas, "compress", where, side, squeeze)
			if _destroyed[i] < 0 and (_pressure > 0.28 or _pressed == side):
				_stamp(canvas, "vent", where + Vector2(side * 169, -70), side, offset, maxf(0.5, _pressure))


func _paint_pumps(canvas: Node2D) -> void:
	var opacity := smoothstep(0.04, 0.35, _deploy)
	if opacity <= 0.0:
		return
	for i in 2:
		var side := i * 2 - 1
		var where: Vector2 = _pumps[i] + Vector2.DOWN * 55.0 * (1.0 - opacity)
		if _destroyed[i] >= 0.0:
			_stamp(canvas, "rupture", where, side, (_clock - _destroyed[i]) / 0.8, opacity)
		elif _open[i] >= 0.999:
			_stamp(canvas, "exposed", where, side, _clock, opacity)
		else:
			_stamp(canvas, "unseal", where, side, _open[i], opacity)
		var age: float = _clock - _vents[i]
		if _vents[i] >= 0.0 and age >= 0.0 and age < 0.8:
			_stamp(canvas, "vent", where + Vector2(106 * side, -18), side, age, opacity * (1.0 - age / 0.8))


func _draw() -> void:
	if _shoulder_only or not visible or _deploy <= 0.0:
		return
	for i in 2:
		var side := i * 2 - 1
		var start: Vector2 = _shoulders[i]
		var end: Vector2 = _pumps[i]
		var hot := _exposed == side or _pressed == -side
		var light := FAULT if hot else GOLD
		var broken: bool = _destroyed[i] >= 0 or _collapse > 0.0
		var alpha := smoothstep(0.0, 0.32, _deploy)
		var rail := end.x + 85.0 * side + 4.0 * sin(_clock * 34 + i) * _pressure
		var path := PackedVector2Array([start, Vector2(rail, start.y + 116.0),
			Vector2(rail, end.y - 162.0), end + Vector2(0, -79), end])
		for entry in [[49.0, INK], [40.0, EDGE], [35.0, STEEL], [23.0, DARK], [12.0, INK]]:
			draw_polyline(path, Color(entry[1], alpha), float(entry[0]))
		for j in range(1, 11):
			var point := path[1].lerp(path[2], j / 11.0)
			draw_rect(Rect2(point - Vector2(29, 10), Vector2(58, 20)), Color(INK, alpha))
			draw_rect(Rect2(point - Vector2(26, 8), Vector2(52, 16)), Color(STEEL, alpha))
			draw_rect(Rect2(point - Vector2(24, 8), Vector2(48, 3)), Color(EDGE, alpha))
			var lit: bool = not broken and fposmod(_clock * (24 if hot else 14) - j, 11.0) < 4.0
			draw_rect(Rect2(point - Vector2(7, 3), Vector2(14, 6)), Color(light if lit else INK, alpha))
