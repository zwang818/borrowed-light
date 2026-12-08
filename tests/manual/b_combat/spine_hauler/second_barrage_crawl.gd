extends RefCounted
## Deck-local path and planted claw contacts for the folded, moving crawler.

const MOTION := preload("art/long_claw_turret/crawl_motion.json")
const SAMPLE_INTERVAL := 2.0

var axis := PackedVector2Array()
var dock := PackedVector2Array()
var head_column := 0
var gait_row := 0
var half_step := 0
var support_side := "left"
var planted := Vector2.ZERO
var _route := Curve2D.new()
var _seed_length := 0.0
var _travel := 0.0
var _cycles := PackedFloat32Array()
var _cycle_count := 0
var _grips := PackedVector2Array()
var _min_y := 0.0
var _max_y := 0.0
var _deck_rotation := 0.0
var _cycle := 0.0
var _head_station := 0.0
var _columns := PackedInt32Array()
var _arm_columns: Dictionary = {}
var _targets: Dictionary = {}


func prepare(landing: PackedVector2Array, destination: PackedVector2Array, deck_rotation: float,
		min_y: float, max_y: float) -> void:
	assert(landing.size() == 2 and destination.size() >= 2)
	dock = destination
	_deck_rotation = deck_rotation
	_min_y = min_y
	_max_y = max_y
	_route.clear_points()
	_route.bake_interval = SAMPLE_INTERVAL
	var nose := landing[0]
	var rear := landing[1]
	var approach := rear.direction_to(nose)
	_seed_length = nose.distance_to(rear)
	_route.add_point(rear)
	# Turn inside the landing lane, then ease across to the rear docking slots.
	# The old outward hook left the long load-bearing forearms against the gate.
	_route.add_point(nose, Vector2.ZERO, approach * 13.0)
	var inner := Vector2(nose.x + 18.0, nose.y - 24.0)
	_route.add_point(inner, Vector2.DOWN * 13.0, Vector2.UP * 32.0)
	var lane := Vector2(dock[0].x, dock[0].y + 84.0)
	_route.add_point(lane, Vector2.DOWN * 50.0, Vector2.UP * 28.0)
	_route.add_point(dock[0], Vector2.DOWN * 23.0)
	_travel = _route.get_baked_length() - _seed_length
	_cycles.resize(ceili(_travel / SAMPLE_INTERVAL) + 1)
	_cycles[0] = 0.0
	var previous_yaw := _forward(_seed_length).angle()
	for i in range(1, _cycles.size()):
		var fraction := (float(i) - 0.5) / float(_cycles.size() - 1)
		var bearing := _forward(_seed_length + _travel * fraction)
		var col := heading_column(-bearing)
		var yaw := bearing.angle()
		# Shorten pulls around a tight bend before spreading the next foot.
		var turn_steps := 0.75 * absf(angle_difference(previous_yaw, yaw))
		previous_yaw = yaw
		var stride: float = MOTION.data.stride_pixels[col]
		_cycles[i] = _cycles[i - 1] + _travel / (float(_cycles.size() - 1) * stride) + turn_steps
	_cycle_count = maxi(1, roundi(_cycles[-1]))
	_columns.resize(_cycle_count * 2 + 1)
	for k in _columns.size():
		var sample := k * 0.5 + (0.22 if k > 0 and k < _columns.size() - 1 else 0.0)
		_columns[k] = _head_heading(_station_at_cycle(sample))
	_grips.resize(_cycle_count * 2 + 1)
	for k in _grips.size():
		_grips[k] = _plan_grip(k)
	advance(0.0)


func advance(progress: float) -> void:
	# The final few frames are a planted rest before weapon assembly.
	var gait_time := clampf(progress / 0.96, 0.0, 1.0) * _cycle_count
	half_step = floori(gait_time * 2.0)
	var half_age := fposmod(gait_time * 2.0, 1.0)
	_cycle = (half_step + lerpf(half_age, smoothstep(0.0, 1.0, half_age), 0.30)) * 0.5
	_head_station = _station_at_cycle(_cycle)
	head_column = _columns[half_step]
	gait_row = posmod(roundi(_cycle * 8.0), 8)
	support_side = "left" if half_step % 2 == 0 else "right"
	planted = _grips[half_step]
	var traveled := _head_station - _seed_length
	var fraction := clampf(traveled / _travel, 0.0, 1.0)
	var span := dock[-1].y - dock[0].y
	var pitch_ratio := lerpf(_seed_length / span, 1.0, fraction)
	axis.resize(dock.size())
	for i in axis.size():
		var lag := (dock[i].y - dock[0].y) * pitch_ratio
		var history_point := _route.sample_baked(maxf(0.0, _head_station - lag))
		axis[i] = history_point
	# The path supplies each joint's delay and heading. Correct the shorter
	# inner chord on a curve to the physical coupler pitch, working rearwards.
	var raw := axis.duplicate()
	for i in range(1, axis.size()):
		var link := raw[i] - raw[i - 1]
		var align := smoothstep(0.78, 1.0, fraction)
		var toward := link.normalized().slerp(Vector2.DOWN, align)
		var gap := (dock[i].y - dock[i - 1].y) * pitch_ratio
		axis[i] = axis[i - 1] + toward * gap

	_choose_arm_pose("left")
	_choose_arm_pose("right")


func _choose_arm_pose(side: String) -> void:
	var desired := _step_target(side)
	var col := head_column
	if side != support_side and half_step < _cycle_count * 2:
		# A free wrist can swing ahead of the nose while the other side pulls.
		# Select the view that actually reaches this point from the moving shoulder.
		var shoulder := axis[0] + socket_offset(sockets(side).shoulder)
		var best := INF
		for i in MOTION.data.headings.size():
			var bones: Dictionary = MOTION.data.headings[i].phases[gait_row][side]
			var palm := shoulder + socket_offset(bones.toe) - socket_offset(bones.shoulder)
			var cost := desired.distance_to(palm) + 4.0 * absi(head_column - i)
			if cost < best:
				best = cost
				col = i
	_arm_columns[side] = col
	_targets[side] = _confine_teeth(desired, arm_sockets(side)) if side != support_side else desired


func arm_column(side: String) -> int:
	return _arm_columns[side]


func arm_sockets(side: String) -> Dictionary:
	return MOTION.data.headings[arm_column(side)].phases[gait_row][side]


func arm_origin(side: String) -> Vector2:
	return axis[0] + socket_offset(sockets(side).shoulder) - socket_offset(arm_sockets(side).shoulder)


func toe_target(side: String) -> Vector2:
	return _targets[side]


func heading_column(rearward: Vector2) -> int:
	var angle := clampf(rad_to_deg(Vector2.DOWN.angle_to(rearward)), 0.0, 150.0)
	return clampi(roundi((150.0 - angle) / 15.0), 0, 10)


func sockets(side: String) -> Dictionary:
	return MOTION.data.headings[head_column].phases[gait_row][side]


func socket_offset(pair: Array) -> Vector2:
	return Vector2(pair[0], pair[1]).rotated(-_deck_rotation)


func _step_target(side: String) -> Vector2:
	if side == support_side:
		return planted
	var start := half_step * 0.5
	if half_step >= _cycle_count * 2:
		return axis[0] + socket_offset(sockets(side).toe)
	var t := clampf((_cycle - start) * 2.0, 0.0, 1.0)
	var pose: Array = MOTION.data.headings[head_column].phases
	var row := 0 if half_step % 2 == 0 else 4
	var raw_start := _route.sample_baked(_station_at_cycle(start)) + socket_offset(pose[row][side].toe)
	var raw_end := _route.sample_baked(_station_at_cycle(start + 0.5)) + socket_offset(pose[(row + 4) % 8][side].toe)
	var release := _grips[half_step - 1] if half_step > 0 else raw_start
	var next_grip := _grips[half_step + 1] if half_step + 1 < _grips.size() else raw_end
	var raw := axis[0] + socket_offset(sockets(side).toe)
	# Match the two neighboring planted poses while preserving the baked swing arc.
	var correction := (release - raw_start).lerp(next_grip - raw_end, smoothstep(0, 1, t))
	return _confine_teeth(raw + correction, sockets(side))


func _confine_teeth(contact: Vector2, bones: Dictionary) -> Vector2:
	# Keep all three teeth within the deck and the reach of the rear docking lane.
	var result := contact
	var center := socket_offset(bones.toe)
	for tip: Array in bones.tips:
		var delta := socket_offset(tip) - center
		result.x = minf(result.x, dock[0].x + 51.0 - delta.x)
		result.y = clampf(result.y, _min_y - 8.0 - delta.y, _max_y + 8.0 - delta.y)
	return result


func _station_at_cycle(cycle: float) -> float:
	var stride := clampf(cycle / _cycle_count, 0.0, 1.0) * _cycles[-1]
	var next := clampi(_cycles.bsearch(stride), 1, _cycles.size() - 1)
	var within := inverse_lerp(_cycles[next - 1], _cycles[next], stride)
	return _seed_length + _travel * (next - 1 + within) / float(_cycles.size() - 1)


func _head_heading(station: float) -> int:
	return heading_column(-_forward(station))


func _forward(station: float) -> Vector2:
	var rear := _route.sample_baked(maxf(0.0, station - 1.0))
	var fore := _route.sample_baked(minf(station + 1.0, _seed_length + _travel))
	return fore - rear


func _plan_grip(step: int) -> Vector2:
	var side := "left" if step % 2 == 0 else "right"
	var start := step * 0.5
	var pose: Array = MOTION.data.headings[_columns[step]].phases
	if step == _cycle_count * 2 or step == 0:
		return _confine_teeth(_route.sample_baked(_station_at_cycle(start)) + socket_offset(pose[0][side].toe), pose[0][side])
	# Sample the uncorrected tip over the pull and center its world-space contact
	# between those positions. The skew of the three steel fingers is preserved.
	var contact := Vector2.ZERO
	for i in 9:
		var cycle := start + i / 16.0
		var row := posmod(roundi(cycle * 8.0), 8)
		contact += _route.sample_baked(_station_at_cycle(cycle)) + socket_offset(pose[row][side].toe)
	var row := 0 if step % 2 == 0 else 4
	return _confine_teeth(contact / 9.0, pose[row][side])
