extends Node2D
## The original maintenance animation uses 1200×900 pixels. Keep its joints local
## to the gate, but take tool contacts and controller centres from the live fight.

const BOOK := preload("atlas/catalog.json")
const FPS := 24.0
const SHUTTER := 0.40
const RING := Vector2(0, 83)
const SHEAR_AT := 1.20
const TRIP_AT := 2.0
const RING_IMPACT := 2.60
const OFFLINE_AT := 2.85
const TOOLS := [["clamp", "welder"], ["magnet", "cutter"]]
const AXLES := [Vector2(246, 12), Vector2(155, -8)]
const INK := Color("080e1c")
const STEEL := Color("374767")
const GOLD := Color("ffb95e")
const ICE := Color("9dfff5")
const HOT := Color("ff6538")
const WHITE := Color("fff5cf")

var _front := Node2D.new()
var _pages: Dictionary = {}
var _pending: Dictionary = {}
var _prefetched := false
var _sides: Array = []
var _bursts: Array[Dictionary] = []
var _time := 0.0
var _off := -1.0
var _atlas: String


func setup(boss: Node2D) -> void:
	name = "MaintenanceRig"
	global_transform = Transform2D(0.0, Vector2(2, 2), 0.0, boss.rig.anchor(&"gate_top"))
	_atlas = get_script().resource_path.get_base_dir().path_join("atlas")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unlit
	# The giant is at 1, his old wrists at 4. Telegraphs and the player are at 9 and 10.
	z_index = 0
	_front.name = "ToolsAndControllers"
	_front.z_index = 5
	_front.use_parent_material = true
	add_child(_front)
	_front.draw.connect(_draw_tools)
	reset()


func reset() -> void:
	hide()
	_bursts.clear()
	_sides = []
	_time = 0.0
	_off = -1.0


func present(deploy_time: float, shutdown_time: float, sides: Array) -> void:
	_time = deploy_time
	_off = shutdown_time
	_sides = sides
	visible = _off < OFFLINE_AT and _sides.size() == 2
	if not visible:
		_bursts.clear()
		return
	# Decode the large lossless relay pages during the blackout, before their first draw.
	if not _prefetched:
		_prefetched = true
		if DisplayServer.get_name() != "headless":
			for clip: Dictionary in BOOK.data.values():
				for page in clip.images:
					var path := _atlas.path_join(page[0])
					if not _pending.has(path) and ResourceLoader.load_threaded_request(path) == OK:
						_pending[path] = true
	for i in range(_bursts.size() - 1, -1, -1):
		var event: Dictionary = _bursts[i]
		if _time - event.start >= float(BOOK.data[event.clip].count) / FPS:
			_bursts.remove_at(i)
	queue_redraw()
	_front.queue_redraw()


func _exit_tree() -> void:
	for path in _pending:
		ResourceLoader.load_threaded_get(path)
	_pending.clear()


func burst(id: String, at: Vector2, magnification: float = 1.0) -> void:
	var clip := "fx/" + id
	if BOOK.data.has(clip):
		_bursts.append({"clip": clip, "at": to_local(at), "scale": magnification, "start": _time})
		_front.queue_redraw()


func _stamp(canvas: Node2D, id: String, index: int, point: Vector2, angle := 0.0, size := Vector2.ONE, alpha := 1.0) -> void:
	if alpha < 0.01:
		return
	var clip: Dictionary = BOOK.data[id]
	var count := int(clip.count)
	var n := int(clip.start) + (posmod(index, count) if clip.loop else clampi(index, 0, count - 1))
	var cap := int(clip.cap)
	var page: Array = clip.images[floori(float(n) / cap)]
	var file: String = page[0]
	if not _pages.has(file):
		var path := _atlas.path_join(file)
		_pages[file] = ResourceLoader.load_threaded_get(path) if _pending.erase(path) else load(path)
	var local := n % cap
	var columns := int(page[1])
	var cell := Vector2(page[2], page[3])
	var pos := Vector2(local % columns, floori(float(local) / columns)) * cell
	canvas.draw_set_transform(point.round(), angle, size)
	canvas.draw_texture_rect_region(_pages[file], Rect2(-Vector2(page[4], page[5]), cell),
		Rect2(pos, cell), Color(1, 1, 1, alpha))
	canvas.draw_set_transform(Vector2.ZERO)


func _deploy_frame() -> int:
	var frame := remap(_time, 2.3, 3.2, 0, 20) if _time < 3.2 else remap(_time, 3.2, 4, 20, 47)
	return clampi(roundi(frame), 0, 47)


func lamp_world(i: int, lamp: int = 2) -> Vector2:
	# Match the three sliding sockets in the 48-frame segment, including frame quantization.
	var travel := smoothstep(0, 1, _deploy_frame() / 47.0)
	var travel_lamp := smoothstep(lamp * 0.25, lamp * 0.25 + 0.45, travel)
	var angle := lerpf(1.367, 1.32 - lamp * 0.481, travel_lamp) * (-1 if i == 0 else 1)
	return to_global(RING + Vector2(sin(angle) * 363, -cos(angle) * 327))


func _draw() -> void:
	if _time < 2.3 or _sides.size() != 2:
		return
	# One rail gives out before the other. The arch drops behind the giant.
	var lean := smoothstep(TRIP_AT + 0.12, RING_IMPACT, _off)
	var drop := clampf((_off - TRIP_AT - 0.29) / (RING_IMPACT - TRIP_AT - 0.29), 0.0, 1.0)
	var bounce := sin(PI * smoothstep(RING_IMPACT, RING_IMPACT + 0.17, _off))
	var angle := lean * 0.15 - bounce * 0.025
	var at := RING + Vector2(-14.0 * lean, 215.0 * drop * drop - 13.0 * bounce)
	var alpha := smoothstep(2.3, 2.49, _time) * (1.0 - smoothstep(2.44, 2.67, _off))
	if _time < 4.0:
		_stamp(self, "relay/deploy", _deploy_frame(), at, 0, Vector2.ONE, alpha)
	elif _off < 0.0:
		_stamp(self, "relay/cycle", floori((_time - 4.0) * FPS), at)
	else:
		_stamp(self, "relay/offline", floori((_off - TRIP_AT) * FPS), at, angle, Vector2.ONE, alpha)
	for i in 2:
		var side: Dictionary = _sides[i]
		var sign_x := -1 if i == 0 else 1
		if side.state == "broken":
			# This opaque, half-width plate blanks the three running lights underneath.
			_stamp(self, "relay/trip_left", floori(side.age * FPS), at, angle, Vector2(-sign_x, 1), alpha)
		elif _time >= 3.2 and _time < 4.2:
			for lamp in 3:
				var age := _time - 3.2 - (2 * lamp + i) * 0.134
				if age < 0 or age >= 0.25:
					continue
				var spot := to_local(lamp_world(i, lamp))
				var pulse := 1.0 - age * 4.0
				draw_arc(spot, 11 + 19 * (1.0 - pulse), 0, TAU, 18, Color(ICE if i == 0 else GOLD, pulse), 3)
				draw_circle(spot, 6, Color(WHITE, pulse))
		if _off >= TRIP_AT - 0.08:
			for lamp in 3:
				var fuse_age := _off - TRIP_AT - float(lamp * 2 + i) * 0.061
				if fuse_age < -0.08 or fuse_age > 0.50:
					continue
				# The dead bank briefly discharges its residual current, socket by socket.
				var socket := to_local(lamp_world(i, lamp)) - RING
				if fuse_age < 0.10:
					var pulse := 1.0 - smoothstep(0.0, 0.10, absf(fuse_age))
					var lit_at := at + socket.rotated(angle)
					draw_circle(lit_at, 24, Color(HOT, pulse * 0.35))
					draw_circle(lit_at, 13, Color(WHITE, pulse))
					draw_arc(lit_at, 19, 0.0, TAU, 24, Color(GOLD, pulse), 3.0)
				# Debris leaves from the socket's location at the instant it trips.
				var tilt := smoothstep(TRIP_AT + 0.12, RING_IMPACT, _off - fuse_age)
				var flash := RING + socket.rotated(tilt * 0.15) + Vector2.LEFT * 14.0 * tilt
				_break_sparks(self, flash, fuse_age, sign_x, 0.65)


func _break_sparks(canvas: Node2D, origin: Vector2, age: float, side: int, size: float) -> void:
	if age < 0.0 or age > 0.50:
		return
	var t := age / 0.50
	var frame := floori(age * FPS * 2.0)
	_stamp(canvas, "fx/arc", frame, origin, 0, Vector2.ONE * size, 1.0 - t)
	_stamp(canvas, "fx/impact", frame, origin, 0, Vector2.ONE * size, 1.0 - t)
	for i in 10:
		var velocity := Vector2.from_angle(-2.92 + 0.30 * i) * (66.0 + (i * 47) % 69)
		velocity.x *= side
		var offset := velocity * t + Vector2.DOWN * (132.0 * t * t)
		var point := (origin + offset * size).round()
		var chip := Vector2.from_angle(i * 0.71 + t * side * (7.0 + i)) * (6.0 if i % 2 else 10.0)
		canvas.draw_line(point, point + chip, Color(INK, 1.0 - t), 5.0)
		canvas.draw_line(point, point + chip, Color(GOLD if i % 3 == 0 else STEEL.lightened(0.36), 1.0 - t), 3.0)


func _draw_tools() -> void:
	if _sides.size() != 2:
		return
	var tick := floori(_time * FPS)
	var fade := 1.0 - smoothstep(1.97, 2.16, _off)
	if _time > 3.18 and fade > 0.0:
		for i in 2:
			if _off >= 0.5:
				_hatch(to_local(_sides[i].controller))
			_cable(_sides[i], -1 if i == 0 else 1, 1.0 - smoothstep(0.85, 1.12, _off))
		for i in 2:
			var lane: Dictionary = _sides[i]
			var sign_x := -1 if i == 0 else 1
			for tool in 2:
				var start := 3.18 + tool * 0.12 + i * 0.07
				var rise := smoothstep(start, start + 0.72, _time)
				_arm(lane, sign_x, tool, TOOLS[i][tool], rise, tick, fade)
		for i in 2:
			_panel(_sides[i], -1 if i == 0 else 1, tick, 1.0 - smoothstep(1.06, 1.26, _off))
	for event in _bursts:
		var index := floori((_time - event.start) * FPS)
		_stamp(_front, event.clip, index, event.at, 0, Vector2.ONE * event.scale)


func _hatch(center: Vector2) -> void:
	var open := smoothstep(0.5, 0.88, _off) * (1.0 - smoothstep(1.91, 2.13, _off))
	if open <= 0.01:
		return
	var half := Vector2(76.0, 41.0 * open)
	_front.draw_rect(Rect2(center - half, half * 2.0), Color("040712"))
	for sign_y: int in [-1, 1]:
		var edge := center + Vector2.DOWN * half.y * sign_y
		_front.draw_line(edge + Vector2.LEFT * 78, edge + Vector2.RIGHT * 78, INK, 9.0)
		_front.draw_line(edge + Vector2.LEFT * 75, edge + Vector2.RIGHT * 75, STEEL, 4.0)
		for x in [-68, -55, 55, 68]:
			var mark := edge + Vector2(x, 0)
			_front.draw_line(mark, mark + Vector2(6, 0), GOLD.darkened(0.34), 3.0)


func _link(a: Vector2, b: Vector2, lit: bool, width: float, alpha: float) -> void:
	var reach := a.distance_to(b)
	if reach > 4:
		_stamp(_front, "relay/arm_link", int(lit), a, (b - a).angle(), Vector2(reach / 210.0, width), alpha)


func _arm(lane: Dictionary, side: int, tool: int, kind: String, rise: float, tick: int, fade: float) -> void:
	if rise < 0.01:
		return
	var root: Vector2 = AXLES[tool] * Vector2(side, 1)
	var dead: bool = lane.state == "broken"
	var fall := smoothstep(0.0, 0.82, lane.age) if dead else 0.0
	var power := clampf(lane.power[tool], 0, 1)
	var point := to_local(lane.tips[tool])
	# The endpoint stays exactly on the hit cue; the two sleeves telescope at the elbow.
	var tip := (root + Vector2(side * 54, 8)).lerp(point, rise)
	var facing := clampf((tip - root).angle(), 0.48, PI - 0.48)
	facing = lerp_angle(facing, PI * 0.5 + side * (0.23 if tool else -0.34), fall)
	var wrist := tip - Vector2.from_angle(facing) * 80
	var span := wrist - root
	var bow := minf(112.0, sqrt(maxf(576, 204 * 204 - span.length_squared() * 0.25)))
	var bend := float(side if tool == 0 else -side)
	var elbow := root.lerp(wrist, 0.48) + span.orthogonal().normalized() * bend * bow * rise
	elbow.x = clampf(elbow.x, -546, 546)
	# Keep the outer boom below the three diagnostic lamps on its own rail.
	elbow.y = maxf(116 * rise if tool == 0 else -92.0, elbow.y)
	var shear := _off - SHEAR_AT - float(tool * 2 + int(side > 0)) * 0.078
	if shear >= 0.0:
		_shear_arm(root, elbow, wrist, tip, facing, to_local(lane.controller), side, kind, shear)
		return
	var alpha := fade * smoothstep(0.0, 0.25, rise)
	var slack := root.lerp(elbow, 0.5) + Vector2(side * 14, 32)
	var cable := PackedVector2Array([root, slack, elbow, wrist])
	_front.draw_polyline(cable, Color(INK, alpha), 9)
	_front.draw_polyline(cable, Color("916437", alpha), 4)
	_link(root, elbow, not dead, 1.06, alpha)
	_link(elbow, wrist, not dead, 0.88, alpha)
	var lit := roundi(23 * (1.0 - fall))
	_stamp(_front, "tools/joint", lit, root, 0, Vector2.ONE, alpha)
	_stamp(_front, "tools/joint", lit, elbow, facing, Vector2(0.78, 0.78), alpha)
	var frame := roundi(power * 23)
	if dead:
		kind += "_broken"
		frame = roundi(19 * fall)
	elif kind == "cutter" and power > 0.05:
		frame = tick
	_stamp(_front, "tools/" + kind, frame, tip, facing, Vector2.ONE, alpha)
	_stamp(_front, "tools/joint", lit, wrist, facing, Vector2(0.62, 0.62), alpha)
	if not dead and rise >= 0.99 and power > 0.65:
		var spark := alpha * smoothstep(0.65, 1.0, power)
		match kind:
			"welder": _stamp(_front, "fx/weld", tick, tip, 0, Vector2(0.84, 0.84), spark)
			"magnet": _stamp(_front, "fx/suction", tick, tip, 0, Vector2.ONE, spark)
			"cutter": _stamp(_front, "fx/cut", tick, tip, 0, Vector2(-0.92, 0.92), spark)


func _shear_arm(root: Vector2, elbow: Vector2, wrist: Vector2, tip: Vector2, angle: float,
		hatch: Vector2, side: int, kind: String, age: float) -> void:
	# The sleeve is spring-loaded. Its lower section shears at the elbow,
	# folds under the tool's weight and drops into the vacated controller well.
	var retract := smoothstep(0.0, 0.41, age)
	var stump := root + (elbow - root).rotated(side * 0.61 * retract) * (1.0 - retract)
	var alpha := 1.0 - smoothstep(0.29, 0.49, age)
	_link(root, stump, false, 1.06, alpha)
	_stamp(_front, "tools/joint", 0, root, 0, Vector2.ONE, alpha)
	_break_sparks(_front, elbow, age, side, 0.78)
	var fall := clampf(age / 0.44, 0.0, 1.0)
	var sink := smoothstep(0.44, 0.61, age)
	var at := Vector2(lerpf(tip.x, hatch.x, fall), lerpf(tip.y, hatch.y, fall * fall))
	at.y += -44.0 * fall * (1.0 - fall) + sink * 32.0
	var roll := side * fall * 1.85
	var joint := at + (wrist - tip).rotated(roll) * (1.0 - sink)
	var hinge := joint + (elbow - wrist).rotated(roll * 0.75) * (1.0 - fall)
	_link(hinge, joint, false, 0.88, 1.0 - sink)
	_stamp(_front, "tools/joint", 0, hinge, roll, Vector2.ONE * 0.78, 1.0 - sink)
	_stamp(_front, "tools/" + kind + "_broken", 19, at, angle + roll,
		Vector2.ONE * (1.0 - 0.42 * sink), 1.0 - sink)
	_break_sparks(_front, hatch, age - 0.44, -side, 0.51)


func _panel_position(lane: Dictionary, side: int, rise: float) -> Vector2:
	var sink := smoothstep(0.65, 1.26, _off)
	return Vector2(side * 177, 76).lerp(to_local(lane.controller), rise) + Vector2.DOWN * sink * 31.0


func _cable(lane: Dictionary, side: int, fade: float) -> void:
	var rise := smoothstep(3.47, 4.34, _time) * (1.0 - smoothstep(0.53, 1.19, _off))
	if rise < 0.01 or fade < 0.01:
		return
	var root := Vector2(side * 160, 0)
	var at := _panel_position(lane, side, rise) - Vector2(0, 30)
	var bend := Vector2(side * 63, 0)
	var p := root + (at - root) * 0.24 + bend
	var q := root + (at - root) * 0.81 + bend * 0.72
	var line := PackedVector2Array()
	for j in 17:
		line.append(root.bezier_interpolate(p, q, at, j / 16.0))
	var alpha := fade * smoothstep(0.0, 0.35, rise)
	var tint := HOT if lane.state == "revived" else ICE if lane.state == "open" else GOLD
	_front.draw_polyline(line, Color(INK, alpha), 12)
	_front.draw_polyline(line, Color(STEEL, alpha), 8)
	if lane.state in ["repair", "open", "revived"]:
		_front.draw_polyline(line, Color(tint, alpha * 0.56), 3)
		var n := posmod(floori(_time * 24), 15)
		_front.draw_line(line[n], line[n + 1], Color(WHITE, alpha), 3)
	for j in range(2, 15, 2):
		var normal := line[j].direction_to(line[j + 1]).orthogonal() * 5
		_front.draw_line(line[j] - normal, line[j] + normal, Color(INK, alpha), 3)


func _panel(lane: Dictionary, side: int, tick: int, fade: float) -> void:
	var rise := smoothstep(3.47, 4.34, _time)
	if rise < 0.01 or fade < 0.01:
		return
	var at := _panel_position(lane, side, rise)
	var alpha := fade * smoothstep(0.0, 0.35, rise)
	var clip := "sealed"
	var age: float = lane.age
	var frame := tick
	match lane.state:
		"repair":
			clip = "ready"
		"open":
			clip = "open" if age < SHUTTER else "live"
			frame = floori(age * 12 / SHUTTER) if age < SHUTTER else tick
		"broken":
			clip = "break"
			frame = floori(age * FPS)
		"revived":
			_stamp(_front, "fx/arc", tick, at, 0, Vector2(0.72, 0.72), alpha * 0.74)
	var tilt := side * smoothstep(0.0, 0.62, age) * 0.17 if lane.state == "broken" else 0.0
	var sink := smoothstep(0.65, 1.26, _off)
	_stamp(_front, "relay/relay_" + clip, frame, at, tilt, Vector2(0.90, 0.90 - sink * 0.70), alpha)
	if lane.state in ["guard", "broken"] or rise < 0.97:
		return
	if lane.state == "open" and age < SHUTTER:
		return
	if lane.state == "revived":
		# This unit is feeding a giant hand. Its shutter is sealed until the volley ends.
		var bright := Color(HOT, alpha * (0.86 + 0.14 * cos(_time * 10)))
		_front.draw_arc(at, 29, 0, TAU, 32, bright, 3)
		_front.draw_arc(at + Vector2.UP * 4, 8, PI, TAU, 10, Color(INK, alpha), 7)
		_front.draw_arc(at + Vector2.UP * 4, 8, PI, TAU, 10, bright, 4)
		_front.draw_rect(Rect2(at - Vector2(14, 7), Vector2(28, 20)), Color(INK, alpha))
		_front.draw_rect(Rect2(at - Vector2(11, 4), Vector2(22, 14)), bright)
		_front.draw_rect(Rect2(at - Vector2(2, 1), Vector2(4, 7)), Color(INK, alpha))
		return
	var meter := at - Vector2(52, 66)
	_front.draw_rect(Rect2(meter - Vector2(3, 3), Vector2(110, 14)), Color(INK, alpha))
	if lane.state == "repair":
		_front.draw_rect(Rect2(meter, Vector2(104, 8)), Color(STEEL, alpha))
		_front.draw_rect(Rect2(meter, Vector2(104 * clampf(lane.progress, 0, 1), 8)), Color(GOLD, alpha))
		for i in 2:
			var bolt := at + Vector2(-31 if i == 0 else 31, 0)
			_front.draw_rect(Rect2(bolt - Vector2(8, 13), Vector2(16, 26)), Color(INK, alpha))
			if i < int(lane.get("seal", 2)):
				_front.draw_rect(Rect2(bolt - Vector2(6, 11), Vector2(12, 22)), Color(GOLD, alpha))
				_front.draw_rect(Rect2(bolt - Vector2(3, 8), Vector2(6, 16)), Color(WHITE, alpha))
			else:
				_front.draw_rect(Rect2(bolt - Vector2(5, 2), Vector2(10, 4)), Color(STEEL, alpha))
	else:
		for i in 4:
			var cell := Rect2(meter + Vector2(i * 27, 0), Vector2(23, 8))
			_front.draw_rect(cell, Color(ICE if i < lane.hp else STEEL, alpha))
		var pulse := 0.78 + 0.22 * cos(_time * 11.0)
		for i in 4:
			var a := PI * 0.5 * i
			_front.draw_arc(at, 31, a + 0.2, a + 1.37, 8, Color(ICE, alpha * pulse), 2.0)
