extends "res://scenes/levels/thorax/gantry/gantry_puzzle.gd"
## Runtime crane. Inputs request motion; the mechanical timeline alone changes
## attachments. All draw, sound and collision consumers read the same hook().
signal cue(name: String)

const COLLISION := preload("res://scenes/levels/thorax/gantry/gantry_collision.gd")
const FPS := 24.0
const TOP := 92.0
const TOLERANCE := 12.0
const ASSIST_RADIUS := 22.0
const DROP_TOLERANCE := 18.0
const LIMIT := {
	"gantry_boot": 36, "claw_grab": 16, "claw_miss": 12, "load_lift": 20,
	"overload_fail": 36, "swivel_rotate": 12, "pressure_activate": 24,
	"circuit_connect": 30, "heavy_mode_transform": 48, "heavy_lift": 36,
	"heavy_land": 24, "switch_row": 18, "land": 16, "reject": 16, "heavy_mode_fold": 24
}

var actor_blocked: Callable
var x := 2116.0
var y := 481.0
var z := TOP
var vx := 0.0
var vz := 0.0
var angle := 0.0
var turn := 0.0
var held := ""
var airborne := false
var action := ""
var frame := 1
var candidate := ""
var landing := ""
var contact := Vector3.ZERO
var reason := ""

var _omega := 0.0
var _elapsed := 0.0
var _from := Vector3.ZERO
var _next_row := 481.0
var _turn_from := 0.0
var _turn_by := 0
var _aim := Vector3.ZERO
var _blocked_left := 0.0
var _preview := false
var _overloaded := false
var _automatic := false


func reset() -> void:
	restore({})


func restore(data: Dictionary) -> void:
	_restore_layout(data)
	x = PADS.drop.x if done else PADS.origin.x
	y = PADS.origin.y
	z = TOP
	vx = 0.0
	vz = 0.0
	angle = 0.0
	_omega = 0.0
	turn = 0.0
	held = ""
	airborne = false
	action = ""
	frame = 1
	candidate = ""
	landing = ""
	contact = Vector3.ZERO
	reason = ""
	_elapsed = 0.0
	_blocked_left = 0.0
	_preview = false
	_overloaded = false
	_automatic = false


func boot() -> void:
	if action == "" and held == "" and not done:
		_begin("gantry_boot")


func transform_preview() -> void:
	# Showcase never changes the remembered solution or opens the cabinet.
	if action == "" and held == "" and not done:
		_preview = true
		_begin("heavy_mode_transform")


func cable_length() -> float:
	return 126.0 + (y - 481.0) - z


func hook() -> Vector3:
	var length := cable_length()
	return Vector3(x + length * sin(angle), y, z + length * (1.0 - cos(angle)))


func pose(id: String) -> Vector3:
	if id == held and airborne:
		return hook() - Vector3(0, 0, HEIGHT[id])
	var pad: String = pads[id]
	var spot: Vector2 = PADS[pad]
	var base := support(id, pad)
	if id == held and action == "overload_fail":
		base += maxf(0.0, z - float(HEIGHT[id]))
	return Vector3(spot.x, spot.y, base)


func rotation_of(id: String) -> float:
	return (turn if id == held else float(turns[id])) * PI * 0.5


func _near(radius: float) -> String:
	var anchor := hook()
	for pad in PADS:
		var spot: Vector2 = PADS[pad]
		if absf(spot.x - anchor.x) <= radius and is_equal_approx(spot.y, anchor.y):
			return pad
	return ""


func target() -> String:
	if held != "" or action != "" or done:
		return ""
	var id := top_item(pads, _near(TOLERANCE))
	if id != "" and absf(hook().z - pose(id).z - float(HEIGHT[id])) <= 10.0:
		return id
	return ""


func _eye(id: String) -> Vector3:
	return pose(id) + Vector3(0, 0, HEIGHT[id])


# Resolve the uppermost eye on the current rail, then test the two actual
# strokes separately. Never fall back to a different load or switch rails.
func pickup_candidate() -> String:
	if action != "" or held != "" or done:
		return ""
	var id := top_item(pads, _near(ASSIST_RADIUS))
	if id == "":
		return ""
	var start := hook()
	var eye := _eye(id)
	if start.z < eye.z - 0.001:
		return ""
	var guide := Vector3(eye.x, eye.y, minf(TOP, start.z))
	var yaw := turn * PI * 0.5
	if _sweep(start, guide, yaw, yaw, false) and _sweep(guide, eye, yaw, yaw, false):
		return id
	return ""


func _buried_under_hook() -> bool:
	for id: String in pads:
		var pad: String = pads[id]
		if pad == "" or top_item(pads, pad) == id:
			continue
		if COLLISION.resting_rect(id, PADS[pad], turns[id]).has_point(Vector2(hook().x, y)):
			return true
	return false


func auto_grab() -> bool:
	if done or action != "":
		return false
	if held != "":
		_automatic = grab()
		return _automatic
	candidate = pickup_candidate()
	if candidate == "":
		contact = hook()
		if _buried_under_hook() or top_item(pads, _near(ASSIST_RADIUS)) != "":
			_notify_block("covered", contact)
		else:
			_begin("claw_miss")
		return false
	_aim = _eye(candidate)
	_automatic = true
	_begin("auto_lower")
	return true


# Sway is damped over the small alignment stroke. Use the winch's own
# swept motion for both vertical strokes, including rejected attachments.
func _auto_travel(delta: float) -> void:
	_elapsed += delta
	if action == "auto_lower":
		var guide := Vector3(_aim.x, _aim.y, minf(TOP, _from.z))
		var t := smoothstep(0.0, 0.14, _elapsed)
		if _elapsed < 0.14:
			_move_anchor(_from.lerp(guide, t), t)
			return
		if _elapsed - delta < 0.14:
			_move_anchor(guide, 1.0)
		var remaining := maxf(0, z - _aim.z)
		if remaining > 0.001:
			_winch(minf(delta, remaining / 110.0), -1.0)
		if z <= _aim.z + 0.001:
			action = ""
			if target() != candidate or not grab():
				_automatic = false
				_notify_block("covered", hook())
			return
	else:
		_winch(delta, 1.0)
		if is_equal_approx(z, TOP):
			z = TOP
			vz = 0.0
			action = ""
			_automatic = false
			return
	if is_zero_approx(vz):
		action = ""
		_automatic = false
		_notify_block("height", hook())


func destination() -> String:
	return _near(DROP_TOLERANCE)


func _occupied(id: String, pad: String, quarter: int) -> bool:
	return actor_blocked.is_valid() and actor_blocked.call(COLLISION.resting_rect(id, PADS[pad], quarter))


func can_release() -> bool:
	if held == "" or action != "":
		return false
	return not airborne or _landing_problem(destination(), posmod(roundi(turn), 4)) == ""


# HUD and hoist inspect the very same local footprint. A reversed connector
# can touch the terminals and rebound, but cannot latch or count as a landing.
func _landing_problem(dest: String, q: int) -> String:
	if dest == "":
		return "align"
	if held == "C" and dest != "origin" and not (pressure and power and heavy):
		return "heavy"
	var empty := top_item(pads, dest) == ""
	var backwards := held == "B" and dest == "socket" and q == 0 and empty
	if not backwards and not fits(pads, held, dest, q):
		return "size" if empty else "occupied"
	if _occupied(held, dest, q):
		return "actor"
	if not _safe_approach(dest, q):
		return "height"
	return "direction" if backwards else ""


func _safe_approach(dest: String, quarter: int) -> bool:
	var end: Vector2 = PADS[dest]
	var base := support(held, dest)
	var height := base + float(HEIGHT[held])
	if hook().z + 0.001 < height:
		return false
	var aligned := Vector3(end.x, end.y, hook().z)
	var yaw := quarter * PI * 0.5
	return (_sweep(hook(), aligned, yaw, yaw, false)
		and _sweep(aligned, Vector3(end.x, end.y, height), yaw, yaw, false))


func _notify_block(why: String, pos: Vector3) -> void:
	contact = pos
	if reason != why or _blocked_left <= 0.0:
		reason = why
		_blocked_left = 0.35
		cue.emit("blocked")


func _collision(at: Vector3, yaw: float, notify: bool, expand := 0.0) -> bool:
	var center := Vector2(at.x, at.y)
	var size: Vector2 = COLLISION.shape(held) if airborne else COLLISION.GUIDE
	size += Vector2.ONE * expand
	var base := at.z - (float(HEIGHT[held]) if airborne else 0.0)
	var why := ""
	var edge := center
	if not COLLISION.on_deck(center, size, yaw):
		why = "edge"
		var bounds := COLLISION.bounds(center, size, yaw)
		edge.x = bounds.position.x if center.x < 2116 else bounds.end.x
	elif base < -0.0001:
		why = "height"
	if not pressure and base < 78.0 and why == "":
		for bar: Rect2 in COLLISION.STOPPERS:
			if COLLISION.overlap(bar, center, size, yaw):
				why = "stopper"
				edge = center.clamp(bar.position, bar.end)
				break
	if why == "":
		for id in SIZE:
			if id == held or pads[id] == "":
				continue
			var other := pose(id)
			if base >= other.z + float(HEIGHT[id]) - 0.0001:
				continue
			var rect := COLLISION.resting_rect(id, Vector2(other.x, other.y), turns[id])
			if COLLISION.overlap(rect, center, size, yaw):
				why = "occupied"
				edge = center.clamp(rect.position, rect.end)
				break
	if why != "" and notify:
		_notify_block(why, Vector3(edge.x, edge.y, base))
	return why != ""


func _sweep(start: Vector3, end: Vector3, yaw: float, final_yaw: float, notify: bool) -> bool:
	# Each corner travels at most one pixel per sample. For rotation we add
	# a half-pixel guard on each edge between the two exact endpoint poses.
	var radius := COLLISION.shape(held).length() * 0.5 if airborne else COLLISION.GUIDE.length() * 0.5
	var arc := absf(final_yaw - yaw) * radius
	var count := maxi(1, ceili((start.distance_to(end) + arc) / COLLISION.MAX_STEP))
	for i in range(1, count + 1):
		var t := float(i) / count
		if _collision(start.lerp(end, t), lerpf(yaw, final_yaw, t), notify, 1.0 if arc > 0.0 and i < count else 0.0):
			return false
	return true


func _try_position(next_x: float, next_z: float, next_angle: float, notify: bool) -> bool:
	var length := 126.0 + (y - 481.0) - next_z
	var at := Vector3(next_x + length * sin(next_angle), y, next_z + length * (1.0 - cos(next_angle)))
	var yaw := turn * PI * 0.5
	if not _sweep(hook(), at, yaw, yaw, notify):
		return false
	x = next_x
	z = next_z
	angle = next_angle
	return true


func grab() -> bool:
	if action != "" or done:
		return false
	if held == "":
		candidate = target()
		contact = hook()
		if candidate == "":
			_begin("claw_miss")
			return false
		_aim = _eye(candidate)
		_turn_from = turn
		_turn_by = posmod(int(turns[candidate]) - roundi(turn) + 2, 4) - 2
		_begin("claw_grab")
		return true
	candidate = held
	landing = destination() if airborne else pads[held]
	var issue := _landing_problem(landing, posmod(roundi(turn), 4)) if airborne else ""
	if issue != "" and issue != "direction":
		_notify_block(issue, hook())
		return false
	var spot: Vector2 = PADS[landing]
	_aim = Vector3(spot.x, spot.y, support(held, landing) + float(HEIGHT[held]))
	if issue == "direction":
		_begin("reject")
	elif held == "A" and landing == "pressure":
		_begin("pressure_activate")
	elif held == "B" and landing == "socket":
		_begin("circuit_connect")
	elif held == "C" and landing == "drop":
		_begin("heavy_land")
	else:
		_begin("land")
	return true


func can_rotate(dir: int) -> bool:
	if done or action != "" or abs(dir) != 1 or held == "C" or (held != "" and not airborne):
		return false
	var yaw := turn * PI * 0.5
	return hook().z >= (float(HEIGHT.get(held, 0.0)) + 8.0) and _sweep(hook(), hook(), yaw, yaw + dir * PI * 0.5, false)


func rotate_step(dir: int) -> bool:
	if action != "" or done:
		return false
	if not can_rotate(dir):
		_notify_block("rotation", hook())
		return false
	_turn_from = turn
	_turn_by = dir
	_begin("swivel_rotate")
	return true


func switch_row() -> bool:
	if action != "" or done:
		return false
	if (held != "" and not airborne) or held == "C":
		_notify_block("heavy", hook())
		return false
	_next_row = PADS.store.y if y == PADS.origin.y else PADS.origin.y
	var end := hook()
	end.y = _next_row
	var yaw := turn * PI * 0.5
	if not _sweep(hook(), end, yaw, yaw, true):
		return false
	_begin("switch_row")
	return true


func _start_lift() -> void:
	candidate = held
	var capacity := 5.0 if heavy and pressure and power else 2.0
	if MASS[held] > capacity:
		_begin("overload_fail")
	elif held == "C":
		_begin("heavy_lift")
	else:
		_begin("load_lift")


func _begin(name: String) -> void:
	_from = hook()
	vx = 0.0
	vz = 0.0
	frame = 1
	_elapsed = 0.0
	action = name
	reason = ""
	cue.emit(name)


func _move_anchor(at: Vector3, t: float) -> void:
	# Brake sway at the guide as the pins take up slack. Keep the jaws on
	# the actual eye throughout, even on a grab requested under momentum.
	angle *= 1.0 - t
	_omega = 0.0
	y = at.y
	var length := (126.0 + (y - 481.0) - at.z) / cos(angle)
	x = at.x - length * sin(angle)
	z = 126.0 + (y - 481.0) - length


func _detach() -> void:
	var removed: String = pads[held]
	pads[held] = ""
	airborne = true
	contact = hook() - Vector3(0, 0, HEIGHT[held])
	if removed == "pressure":
		pressure = false
		cue.emit("pressure_off")
	if held == "B" and removed == "socket":
		power = false
		cue.emit("power_off")
	if heavy and not (power and pressure):
		heavy = false
		cue.emit("heavy_off")
	cue.emit("lift")


func _seat() -> void:
	var q := posmod(roundi(turn), 4)
	var stalled := held == "C" and landing != "origin" and not (pressure and power and heavy)
	if airborne and (stalled or _occupied(held, landing, q)):
		# The caller normally freezes all actors. Abort safely if the
		# footprint changes during the approach (e.g. a scripted mover).
		action = ""
		_notify_block("heavy" if stalled else "actor", hook())
		if _automatic:
			_begin("auto_raise")
		return
	_move_anchor(_aim, 1.0)
	pads[held] = landing
	turns[held] = q
	airborne = false
	contact = pose(held)
	held = ""
	cue.emit("landed")
	if action == "pressure_activate" and not pressure:
		pressure = true
		cue.emit("pressure_on")
	if action == "circuit_connect" and not power:
		power = true
		cue.emit("power_on")


func _place_frame() -> int:
	match action:
		"pressure_activate": return 16
		"circuit_connect", "heavy_land": return 13
		_: return 9


func _event() -> void:
	match action:
		"claw_grab":
			if frame == 12:
				held = candidate
				turn = turns[held]
				contact = hook()
				cue.emit("lock")
		"claw_miss":
			if frame == 5:
				contact = hook()
				cue.emit("miss")
		"load_lift", "heavy_lift":
			if frame == (10 if action == "load_lift" else 18):
				_detach()
		"overload_fail":
			if frame == 20:
				contact = hook()
				cue.emit("steam")
			if frame == 25:
				z = _from.z
				contact = pose(held)
				cue.emit("impact")
			if frame == 31:
				held = ""
		"swivel_rotate":
			if frame == 11:
				cue.emit("pin")
		"land", "pressure_activate", "circuit_connect", "heavy_land":
			if frame == _place_frame():
				_seat()
		"reject":
			if frame == 10:
				reason = "direction"
				contact = _aim - Vector3(0, 0, HEIGHT[held])
				cue.emit("wrong_way")
		"heavy_mode_transform":
			if frame == 44 and (pressure and power or _preview):
				heavy = true
				contact = hook()
				cue.emit("heavy_on")


func _animate(f: float) -> void:
	match action:
		"gantry_boot":
			var test := 10.0 * sin(PI * clampf((f - 22.0) / 9.0, 0.0, 1.0))
			x = _from.x + test
			z = _from.z - 6.0 * (1.0 - smoothstep(15.0, 22.0, f))
		"claw_grab":
			var t := smoothstep(1.0, 5.0, f)
			# Orient the open jaws before the jaws close, never on latch.
			turn = fposmod(_turn_from + _turn_by * t, 4.0)
			_move_anchor(_from.lerp(_aim, t), t)
		"switch_row":
			var t := smoothstep(1.0, 19.0, f)
			_move_anchor(Vector3(_from.x, lerpf(_from.y, _next_row, t), _from.z), t)
		"swivel_rotate":
			turn = _turn_from + _turn_by * smoothstep(3.0, 10.0, f)
		"overload_fail":
			z = _from.z + 4.0 * smoothstep(15.0, 19.0, f) * (1.0 - smoothstep(22.0, 25.0, f))
		"load_lift", "heavy_lift":
			if airborne:
				var start := 10.0 if action == "load_lift" else 18.0
				var h := 16.0 if action == "load_lift" else 23.0
				z = _from.z + lerpf(0.6, h, smoothstep(start, float(LIMIT[action]), f))
		"land", "pressure_activate", "circuit_connect", "heavy_land", "reject":
			var stop := 10.0 if action == "reject" else float(_place_frame())
			if f < stop:
				var guide := smoothstep(1.0, 3.0, f)
				var next := _from.lerp(_aim, guide)
				next.z = lerpf(_from.z, _aim.z, smoothstep(3.0, stop, f))
				_move_anchor(next, guide)
			elif action == "reject":
				_move_anchor(_aim + Vector3(0, 0, 10.0 * smoothstep(stop, 16.0, f)), 1.0)
			elif held == "":
				z = _aim.z + 12.0 * smoothstep(stop + 2.0, float(LIMIT[action]) + 1.0, f)


func _finish() -> void:
	var previous := action
	action = ""
	frame = 1
	match previous:
		"claw_grab":
			if _automatic:
				_start_lift()
		"swivel_rotate":
			turn = float(posmod(roundi(_turn_from) + _turn_by, 4))
		"switch_row":
			y = _next_row
		"overload_fail":
			_overloaded = true
			held = ""
			z = _from.z + 4.0
		"load_lift":
			if _stable.heavy and not heavy and (_stable.pressure != pressure or _stable.power != power):
				_begin("heavy_mode_fold")
		"land", "circuit_connect", "pressure_activate", "heavy_land", "heavy_mode_transform":
			if _preview:
				_preview = false
				return
			if pressure and power and not heavy:
				_begin("heavy_mode_transform")
				return
			done = pads.C == "drop"
			_remember()
			cue.emit("settled")
			if done:
				cue.emit("completed")
	if done:
		_automatic = false
	elif _automatic and action == "":
		_begin("auto_raise")


func _play(delta: float) -> void:
	var playing := action
	_elapsed += delta
	if action == "overload_fail" and _overloaded:
		_elapsed += delta
	var count: int = LIMIT[action]
	var next := mini(count, 1 + floori(_elapsed * FPS + 0.000001))
	while frame < next and action == playing:
		frame += 1
		_event()
	if action != playing:
		return
	var f := 1.0 + _elapsed * FPS
	_animate(minf(f, count + 1.0))
	if f + 0.000001 >= count + 1.0:
		_finish()


func _speed() -> float:
	match held:
		"A": return 120.0
		"B", "D": return 95.0
		"C": return 65.0
		_: return 145.0


func _drive(delta: float, axis: float) -> void:
	var speed := _speed()
	var next_v := move_toward(vx, axis * speed, delta * speed / (0.26 if is_zero_approx(axis) else 0.22))
	var next_x := clampf(x + next_v * delta, PADS.store.x, PADS.drop.x)
	var stopped := (next_x == PADS.store.x and next_v < 0.0) or (next_x == PADS.drop.x and next_v > 0.0)
	if stopped:
		if not is_zero_approx(vx):
			_notify_block("edge", hook())
		next_v = 0.0
	var acceleration := (next_v - vx) / delta
	var length := maxf(32.0, cable_length())
	var gravity := 4900.0 if held == "" else (3200.0 if held == "C" else 4100.0)
	var damping := 1.42 * sqrt(gravity / length)
	var alpha := -(gravity * sin(angle) + acceleration * cos(angle)) / length - damping * _omega
	var cap := deg_to_rad(8.0 if held == "" else (3.5 if held == "C" else 6.0))
	_omega += alpha * delta
	var predicted := clampf(angle + _omega * delta, -cap, cap)
	if absf(predicted) >= cap:
		_omega = 0.0
	if absf(predicted) < 0.00008 and absf(_omega) < 0.001:
		predicted = 0.0
		_omega = 0.0
	if not _try_position(next_x, z, predicted, true):
		# Contact arrests both the trolley and its pendulum. Preserve the
		# last valid hook rather than snapping it through a blocked corner.
		vx = 0.0
		_omega = 0.0
		if axis != 0.0:
			_try_position(next_x, z, angle, false)
	else:
		vx = next_v


func _winch(delta: float, axis: float) -> void:
	var speed := 110.0 if held == "" else (55.0 if held == "C" else 80.0)
	vz = axis * speed
	if is_zero_approx(vz):
		return
	var next_z := clampf(z + vz * delta, 0.0, TOP)
	if not _try_position(x, next_z, angle, false):
		# Winding in a deflected cable also moves the hook sideways.
		# A vertical contact constrains that component: let the guide
		# roll by the corresponding subpixel distance along its rail.
		var along := clampf(x + (next_z - z) * sin(angle), PADS.store.x, PADS.drop.x)
		if _try_position(along, next_z, angle, false):
			return
		# Seat at the nearest surface instead of burying the guide, even
		# when a single tick crosses the last fraction of a pixel.
		var remain := next_z - z
		for i in 9:
			remain *= 0.5
			_try_position(x, z + remain, angle, false)
		vz = 0.0
	elif is_zero_approx(z) or is_equal_approx(z, TOP):
		vz = 0.0


func step(delta: float, x_axis: float, lift_axis: float) -> void:
	if delta <= 0.0 or done:
		return
	_blocked_left = maxf(0.0, _blocked_left - delta)
	if action in ["auto_lower", "auto_raise"]:
		_auto_travel(delta)
		return
	if action != "":
		_play(delta)
		return
	if held != "" and not airborne:
		if lift_axis > 0.0:
			_start_lift()
		elif x_axis != 0.0:
			_notify_block("height", hook())
		return
	if held == "C" and (not pressure or not power or not heavy):
		# The reserve brake can retrace the single heavy rail toward the
		# cabinet at creep speed. It cannot advance or unload at the exit.
		var home_delta := float(PADS.origin.x) - hook().x
		if lift_axis < 0.0 and destination() == "origin":
			_winch(delta, maxf(-0.35, lift_axis))
		elif x_axis * home_delta > 0.0:
			var dx := clampf(home_delta, -20.0 * delta, 20.0 * delta)
			_try_position(x + dx, z, angle, true)
		else:
			_notify_block("heavy", hook())
		return
	var count := maxi(1, ceili(delta * 120.0))
	var dt := delta / count
	for i in count:
		_drive(dt, clampf(x_axis, -1.0, 1.0))
		_winch(dt, clampf(lift_axis, -1.0, 1.0))
