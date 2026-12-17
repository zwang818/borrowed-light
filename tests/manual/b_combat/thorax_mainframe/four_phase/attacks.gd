extends Node2D
## A shared world-space plan supplies the tell, presentation and swept contacts.
signal heavy_landed(at: Vector2)

const B := preload("balance.gd")
const INK := Color("161423")
const RED := Color("fa6451")
const HOT := Color("ffb551")
const WHITE := Color("fff0bf")
const SAFE := Color("8de3df")
const SCAN_SWEEPS := [&"rows", &"columns", &"bands", &"blackout"]

var deck: Rect2
var scan_rendered := false
var palm_rendered := false
var service_palette := false
var safe_lane: Rect2
var slices: Array[Dictionary] = []
var finger_points := PackedVector2Array()
var volley_speed := B.FAN_SPEED
var name_id: StringName
var target: Vector2
var source: Vector2
var second_source: Vector2
var length := 0.0
var flight_time := 0.0
var landed := false
var locked := false
var firing := false
var time := 0.0
var warm := 0.0
var _plan: Array[PackedVector2Array] = []
var _live: Array[PackedVector2Array] = []
var _lines: Array[Vector2] = []
var _ends: Array[Vector2] = []
var _centres: Array[Vector2] = []
var _head_directions: Array[Vector2] = []
var _steering: Array[bool] = []
var _deck_polygon := PackedVector2Array()
var hand_side := -1
var sweep_from := 0.0
var sweep_to := 0.0
var cover_points: Array[Vector2] = []
var _quick_columns := false


func setup(bounds: Rect2) -> void:
	deck = bounds
	_deck_polygon = _box(bounds)
	# A point-blank lock can sit entirely over the closed shutters (z=7).
	# Keep all projected danger visible above the mechanism and below Xiaoyi.
	z_index = 9
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = ink


func clear() -> void:
	_plan.clear()
	_live.clear()
	slices.clear()
	_lines.clear()
	_ends.clear()
	_centres.clear()
	_head_directions.clear()
	_steering.clear()
	finger_points.clear()
	cover_points.clear()
	safe_lane = Rect2()
	name_id = &""
	flight_time = 0.0
	time = 0.0
	length = 0.0
	warm = 0.0
	locked = false
	firing = false
	landed = false
	queue_redraw()


func prepare(kind: StringName, at: Vector2, emitter: Vector2, other: Vector2, variant: int, side := 0) -> void:
	clear()
	name_id = kind
	hand_side = side if side != 0 else (-1 if at.x <= deck.get_center().x else 1)
	target = at
	source = emitter
	second_source = other
	match kind:
		&"slam", &"hammer", &"bait", &"cannon", &"heavy":
			length = 0.24
			if kind == &"heavy":
				flight_time = maxf(0.32, source.distance_to(at) / B.HEAVY_SPEED)
				length += flight_time
			elif kind == &"cannon":
				length = 0.47
			_schedule(_disk(at, B.IMPACT_RADII[kind]), flight_time, length)
		&"sweep", &"clamp":
			length = 0.64 if kind == &"sweep" else 0.55
			var mid := deck.get_center().x
			if kind == &"clamp":
				target.x = mid
				_append_clipped(_plan, _box(Rect2(mid - 415.0, at.y - B.CLAMP_HALF, 830.0, B.CLAMP_HALF * 2.0)))
			else:
				var lo := deck.position.x + 48 if hand_side < 0 else mid + 38
				var hi := mid - 38 if hand_side < 0 else deck.end.x - 48
				sweep_from = clampf(at.x + hand_side * 380.0, lo, hi)
				sweep_to = clampf(at.x - hand_side * 380.0, lo, hi)
				var left := minf(sweep_from,sweep_to) - 56.0
				_append_clipped(_plan, _box(Rect2(left,at.y-B.SWEEP_HALF,absf(sweep_from-sweep_to)+112.0,B.SWEEP_HALF*2)))
		&"cage", &"snatch":
			length = B.CAPTURE_CUE + 0.24
			for i in 5:
				# Leave the largest gap pointing into the deck, even along the rim.
				var escape := at.direction_to(deck.get_center())
				if escape.is_zero_approx():
					escape = Vector2.DOWN
				var point := at + escape.rotated(deg_to_rad(66.0 + i * 57.0)) * 106.0
				point.x = clampf(point.x,deck.position.x+6,deck.end.x-6)
				point.y = clampf(point.y,deck.position.y+6,deck.end.y-6)
				finger_points.append(point)
				_schedule(_disk(point, B.FINGER_RADIUS), B.FINGER_INTERVAL * i, B.FINGER_INTERVAL * i + B.FINGER_LIFE, i)
			# The centre becomes lethal only when the fifth finger closes.
			_schedule(_disk(at,B.CRUSH_RADIUS),B.CAPTURE_CUE,B.CAPTURE_CUE+0.05,-2)
		&"search":
			_ray(source, source.direction_to(at), B.SEARCH_HALF_WIDTH)
			length = 1.13
		&"service_laser":
			_ray(source, source.direction_to(at), B.SERVICE_HALF_WIDTH)
			length = B.SERVICE_BEAM_TIME
		&"inhale":
			length = 1.48
			_schedule(_disk(source,105.0),0.42,length)
		&"exhale":
			length = 1.18
			for x:float in [deck.position.x,deck.end.x-80.0]:
				_schedule(_box(Rect2(x,deck.position.y,80,deck.size.y)),0.48,length)
			_schedule(_box(Rect2(deck.position.x,deck.end.y-74,deck.size.x,74)),0.48,length)
		&"steam":
			# Floor leaves rise at the two cold openings before the hot pipes vent.
			var width := deck.size.x/7.0
			for i in 7:
				var x := deck.position.x + i*width
				if i in [2,4]:
					cover_points.append(Vector2(x+width*.5,deck.position.y+102))
				else:
					for j in 5:
						var h := deck.size.y/5
						var t := 0.13*j
						_schedule(_box(Rect2(x,deck.position.y+j*h,width,h)),t,t+.51)
			length = 1.06
		&"shock":
			# Three fronts expand away from the gate. Each sector leaves a continuous gap.
			var away := clampf(source.direction_to(at).angle(),0.47,PI-.47)
			for i in 9:
				var r0 := i*103.0+40.0
				var gap := .32 + .22 * (1.0 - i/8.0)
				for limits:Vector2 in [Vector2(-.33,away-gap),Vector2(away+gap,PI+.33)]:
					if limits.y <= limits.x:continue
					var shape := PackedVector2Array()
					for j in 13:shape.append(source + Vector2.from_angle(lerpf(limits.x,limits.y,j/12.0))*(r0+104.0))
					for j in range(12,-1,-1):shape.append(source + Vector2.from_angle(lerpf(limits.x,limits.y,j/12.0))*r0)
					var t := i*.13
					_schedule(shape,t,t+.19)
			length = 1.25
		&"head_fan":
			# Spawn all five at the forehead, even when an outer lane is
			# initially off the deck. It can turn into view before arriving.
			for i in 5:
				var direction := source.direction_to(_lane_at(at, i))
				_centres.append(source)
				_head_directions.append(direction)
				_steering.append(true)
				_lines.append(source)
				_ends.append(_project_lane(source, direction))
			# The initial rays can be shorter than the eventual curved paths.
			var far_x := maxf(absf(source.x - deck.position.x), absf(source.x - deck.end.x))
			length = (Vector2(far_x, deck.end.y - source.y).length() + 3.0 * B.FAN_WIDTH) / volley_speed
		&"fan":
			var axis := source.direction_to(at)
			if axis.is_zero_approx():
				axis = Vector2.DOWN
			for i in 5:
				var angle := deg_to_rad((15.5 if variant == 0 else 16.0) * (i - 2) / 2.0)
				var direction := axis.rotated(angle)
				_ray(source, direction, B.FAN_WIDTH)
			length = maxf(0.4, length)
		&"eyes":
			# Overlap the two footprints at the lock point, even on the centreline.
			_ray(source, source.direction_to(at + Vector2.LEFT * B.EYE_AIM_OFFSET), B.EYE_WIDTH)
			_ray(other, other.direction_to(at + Vector2.RIGHT * B.EYE_AIM_OFFSET), B.EYE_WIDTH)
			length = 0.40
		&"bands":
			var first := clampf(target.x, deck.position.x + 105.0, deck.end.x - 105.0)
			var second := first + (425.0 if first < deck.get_center().x else -425.0)
			var height := deck.size.y / 6.0
			for i in 6:
				for x: float in [first, second]:
					var rect := Rect2(x - 105.0, deck.position.y + i * height, 210.0, height)
					_schedule(_box(rect), 0.21 + i * 0.20, 0.43 + i * 0.20)
			length = 1.43
		&"blackout":
			var mid := deck.get_center().x + 245.0
			safe_lane = Rect2(mid-144,deck.position.y,288,deck.size.y)
			for i in 10:
				var start := float(i)*0.18
				for edge in [-1,1]:
					var a := deck.position.x if edge < 0 else deck.end.x
					var b := safe_lane.position.x if edge < 0 else safe_lane.end.x
					var width := absf(a-b)/10.0
					var x := lerpf(a,b,float(i)/10.0) - (width if edge==1 else 0.0)
					_schedule(_box(Rect2(x,deck.position.y,width,deck.size.y)),start, start+0.27)
			length = 1.92
		&"columns":
			_quick_columns = variant > 0
			var count := 8 if _quick_columns else 9
			var travel := 0.65 if _quick_columns else 1.38
			var width := (deck.size.x - B.COLUMN_GAP) * 0.5 / count
			safe_lane = Rect2(deck.get_center().x - B.COLUMN_GAP / 2.0, deck.position.y, B.COLUMN_GAP, deck.size.y)
			for i in count:
				var start := i * travel / (count - 1)
				for x: float in [deck.position.x + i * width, deck.end.x - (i + 1) * width]:
					_schedule(_box(Rect2(x, deck.position.y, width, deck.size.y)), start, start + B.COLUMN_LIFE)
			length = travel + B.COLUMN_LIFE
		&"rows":
			var height := deck.size.y / 3.0
			for i in 3:
				var top := deck.position.y + i * height
				_schedule(_box(Rect2(deck.position.x, top, deck.size.x, height)), i * B.ROW_INTERVAL, i * B.ROW_INTERVAL + 0.32)
			length = 2.0 * B.ROW_INTERVAL + 0.32
	queue_redraw()


func warn(fixed: bool, fraction: float) -> void:
	locked = fixed
	warm = clampf(fraction, 0.0, 1.0)
	queue_redraw()


func strike(previous: float, now: float, player_at := Vector2.INF) -> void:
	firing = true
	time = minf(now, length)
	_live.clear()
	if name_id == &"head_fan":
		_guide_fan(time - previous, player_at if player_at.is_finite() else target)
		queue_redraw()
		return
	_centres.clear()
	match name_id:
		&"sweep", &"clamp":
			for side: int in ([hand_side] if name_id == &"sweep" else [-1, 1]):
				var a := moving_hand(side, previous)
				var b := moving_hand(side, time)
				var half := B.SWEEP_HALF if name_id == &"sweep" else B.CLAMP_HALF
				var left := minf(a.x,b.x) - 56.0
				_append_clipped(_live, _box(Rect2(left, target.y - half, absf(b.x - a.x) + 112.0, half * 2.0)))
		&"fan":
			for i in _ends.size():
				var start := _lines[i]
				var travel := start.distance_to(_ends[i])
				if previous * volley_speed > travel + B.FAN_WIDTH:
					continue
				var direction := start.direction_to(_ends[i])
				var a := start + direction * (previous * volley_speed - B.FAN_WIDTH)
				var b := start + direction * (time * volley_speed + B.FAN_WIDTH)
				_append_clipped(_live, _band(a, b, B.FAN_WIDTH))
				_centres.append(start + direction * time * volley_speed)
		&"eyes", &"search", &"service_laser":
			_live.assign(_plan)
		_:
			for slice in slices:
				if time >= slice.start and previous < slice.end:
					_live.append(slice.polygon)
			if name_id == &"heavy" and not landed and time >= flight_time:
				landed = true
				heavy_landed.emit(target)
	queue_redraw()


func _lane_at(foot: Vector2, index: int) -> Vector2:
	return foot + Vector2.RIGHT * ((2 - index) * B.HEAD_FAN_GAP)


func _project_lane(at: Vector2, direction: Vector2) -> Vector2:
	var reach := (deck.end.y + B.FAN_WIDTH - at.y) / maxf(0.01, direction.y)
	if absf(direction.x) > 0.0001:
		var edge := deck.end.x + B.FAN_WIDTH if direction.x > 0.0 else deck.position.x - B.FAN_WIDTH
		reach = minf(reach, (edge - at.x) / direction.x)
	var end := at + direction * maxf(0.0, reach)
	_append_clipped(_plan, _band(at - direction * B.FAN_WIDTH, end, B.FAN_WIDTH))
	return end


func _guide_fan(delta: float, foot: Vector2) -> void:
	_plan.clear()
	var bounds := deck.grow(B.FAN_WIDTH)
	for i in _centres.size():
		var from := _centres[i]
		var dir := _head_directions[i]
		if dir == Vector2.ZERO:
			continue
		if _steering[i]:
			var to_goal := _lane_at(foot, i) - from
			# Once released, even a reversal or a retreat cannot re-arm it.
			if to_goal.y <= 0.0 or to_goal.length() <= volley_speed * B.HEAD_FAN_RELEASE:
				_steering[i] = false
			else:
				var turn := B.HEAD_FAN_TURN * delta
				dir = dir.rotated(clampf(dir.angle_to(to_goal), -turn, turn)).normalized()
		var pos := from + dir * (volley_speed * delta)
		_centres[i] = pos
		if pos.y >= bounds.position.y:
			_append_clipped(_live, _band(from - dir * B.FAN_WIDTH, pos + dir * B.FAN_WIDTH, B.FAN_WIDTH))
		if pos.y >= bounds.end.y or pos.x <= bounds.position.x or pos.x >= bounds.end.x:
			_head_directions[i] = Vector2.ZERO
			_steering[i] = false
			continue
		_head_directions[i] = dir
		_ends[i] = _project_lane(pos, dir)


func pulse_direction(index: int) -> Vector2:
	if name_id == &"head_fan":
		return _head_directions[index]
	return source.direction_to(_centres[index])


func moving_hand(side: int, at_time: float) -> Vector2:
	# The first windup pose is sampled before prepare() sets the duration.
	var p := clampf(at_time / length, 0.0, 1.0) if length > 0.0 else 0.0
	if name_id == &"sweep":
		return Vector2(lerpf(sweep_from,sweep_to,p),target.y)
	return Vector2(deck.get_center().x + side * lerpf(359.0,53.0,p),target.y)


func warning_regions() -> Array[PackedVector2Array]:
	return _plan.duplicate(true)


func active_regions() -> Array[PackedVector2Array]:
	return _live.duplicate(true)


func hits(point: Vector2) -> bool:
	return _contains(point, point)


func crosses(start: Vector2, end: Vector2) -> bool:
	return _contains(start, end)


func is_displaying() -> bool:
	return not _plan.is_empty()


func _contains(start: Vector2, end: Vector2) -> bool:
	for region in _live:
		if Geometry2D.is_point_in_polygon(end, region) or Geometry2D.is_point_in_polygon(start, region):
			return true
		if not start.is_equal_approx(end):
			for i in region.size():
				if Geometry2D.segment_intersects_segment(start, end, region[i], region[(i + 1) % region.size()]) != null:
					return true
	return false


func _ray(origin: Vector2, direction: Vector2, width: float) -> void:
	var limit := origin + direction * (deck.size.length() + origin.distance_to(deck.get_center()) + 200.0)
	var farthest := 0.0
	for i in 4:
		var cross: Variant = Geometry2D.segment_intersects_segment(origin, limit, _deck_polygon[i], _deck_polygon[(i + 1) % 4])
		if cross is Vector2:
			farthest = maxf(farthest, origin.distance_to(cross))
	if farthest <= 0.0:
		return
	limit = origin + direction * (farthest + width)
	_lines.append(origin)
	_ends.append(limit)
	_append_clipped(_plan, _band(origin, limit, width))
	length = maxf(length, (farthest + width * 2.0) / volley_speed)


func _schedule(area: PackedVector2Array, starts: float, ends: float, finger := -1) -> void:
	var clipped := Geometry2D.intersect_polygons(area, _deck_polygon)
	for polygon in clipped:
		if polygon.size() >= 3:
			slices.append({"polygon": polygon, "start": starts, "end": ends, "finger": finger})
			_plan.append(polygon)


func _append_clipped(list: Array[PackedVector2Array], polygon: PackedVector2Array) -> void:
	for region in Geometry2D.intersect_polygons(polygon, _deck_polygon):
		# A lateral pellet can clip just one corner of the deck. Discard
		# degenerate slivers for both drawing and collision.
		if region.size() >= 3 and not Geometry2D.triangulate_polygon(region).is_empty():
			list.append(region)


static func _box(box: Rect2) -> PackedVector2Array:
	return PackedVector2Array([box.position, Vector2(box.end.x,box.position.y), box.end, Vector2(box.position.x,box.end.y)])


static func _band(a: Vector2, b: Vector2, half: float) -> PackedVector2Array:
	var side := a.direction_to(b).orthogonal() * half
	return PackedVector2Array([a - side, b - side, b + side, a + side])


static func _disk(at: Vector2, radius: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i in 36:
		result.append(at + Vector2.from_angle(i * TAU / 36.0) * radius)
	return result


func _draw() -> void:
	if name_id == &"":
		return
	# The dedicated pass draws the complete floor warning and the beam on
	# top of it. Keep the original geometric fallback for standalone plans.
	if scan_rendered and (name_id in SCAN_SWEEPS or (firing and name_id in [&"eyes", &"search", &"service_laser"])):
		return
	# The atlas includes the hot centre and the tail. Keep the deck warning
	# and blast footprint, but never paint a geometric bullet on top of it.
	if firing and name_id == &"head_fan":
		# These thin guides show the current tangent, never a second hitbox.
		for i in _centres.size():
			var dir := _head_directions[i]
			if dir == Vector2.ZERO:
				continue
			var tone := RED if _steering[i] else HOT
			draw_dashed_line(_centres[i], _ends[i], Color(tone, 0.86), 3.0 if _steering[i] else 5.0, 14.0)
	if palm_rendered and firing and name_id in [&"fan", &"head_fan"]:
		return
	var floor_pattern := name_id in [&"rows", &"bands", &"columns", &"blackout", &"steam", &"shock", &"inhale", &"exhale"]
	if not firing or floor_pattern or name_id in [&"cage",&"snatch"] or (name_id == &"heavy" and not landed):
		for i in _plan.size():
			var polygon := _plan[i]
			if firing and not slices.is_empty() and slices[i].end < time:
				continue
			var color := HOT if locked and warm > 0.83 and name_id != &"head_fan" else RED
			var alpha := 0.12 + warm * 0.18 if locked else 0.12
			_paint(polygon, color, alpha)
			if floor_pattern and name_id not in [&"shock",&"inhale"]:
				_draw_grid(polygon, color)
			elif name_id in [&"cage",&"snatch"]:
				if slices[i].finger == -2:
					for j in 4:
						var axis := Vector2.from_angle(PI*.5*j+.785)
						draw_line(target+axis*54,target+axis*28,WHITE,4)
					continue
				# Rim clipping can remove the earlier digits entirely.
				var tip := finger_points[slices[i].finger]
				if deck.has_point(tip):
					draw_arc(tip, 10.0, 0, TAU, 16, WHITE, 2.5)
	if safe_lane.has_area():
		for x in [safe_lane.position.x, safe_lane.end.x]:
			draw_dashed_line(Vector2(x, deck.position.y), Vector2(x, deck.end.y), SAFE, 3.0, 16.0)
	if not firing and name_id in [&"sweep", &"clamp"]:
		for i in range(-4, 5):
			var p := target + Vector2(88.0 * i, 0)
			if not deck.has_point(p) or not Geometry2D.is_point_in_polygon(p,_plan[0]):
				continue
			var sign_x := float(hand_side) if name_id == &"sweep" else (1.0 if i>0 else -1.0)
			draw_polyline(PackedVector2Array([p + Vector2(sign_x * 16,-22), p, p + Vector2(sign_x * 16,22)]), RED if service_palette else HOT, 5.0)
	if name_id in [&"eyes", &"fan", &"head_fan",&"search", &"service_laser"]:
		for i in _ends.size():
			if not firing:
				draw_dashed_line(_lines[i], _ends[i], Color(RED, 0.8), 3.0, 16.0)
			elif name_id == &"search" and time < B.SEARCH_BEAM_TIME:
				_beam(_lines[i], _ends[i], B.SEARCH_HALF_WIDTH * 2.0)
			elif name_id == &"service_laser":
				_beam(_lines[i], _ends[i], B.SERVICE_HALF_WIDTH * 2.0)
			elif name_id == &"eyes":
				_beam(_lines[i], _ends[i], B.EYE_WIDTH * 2.0)
	if name_id in [&"cannon", &"heavy"]:
		if not firing:
			draw_dashed_line(source, target, Color(RED, 0.91), 4.0, 14.0)
		elif name_id == &"cannon":
			_beam(source, target, 42.0)
		elif not landed and not palm_rendered:
			var t := clampf(time / flight_time, 0.0, 1.0)
			var orb := source.lerp(target, t)
			_beam(orb.move_toward(source, 96.0), orb, 24.0)
			draw_circle(orb, 30.0, HOT)
			draw_circle(orb, 18.0, WHITE)
	# A full-width beam already shows the live strip. Avoid drawing the clipped
	# deck polygon over it. The hot floor remains visible once the beam expires.
	# During contact the animated hand covers this area. Keep the actual swept
	# polygons for damage and F2, without painting a yellow disk over the fist.
	if firing and palm_rendered and not service_palette and (name_id in B.PALM_DROPS or name_id in [&"sweep", &"clamp", &"cage"]):
		return
	var beam_visible := name_id in [&"eyes", &"service_laser"] or (name_id == &"search" and time < B.SEARCH_BEAM_TIME)
	if not beam_visible:
		for region in _live:
			_paint(region, HOT, 0.58)
	for i in _centres.size():
		var p := _centres[i]
		if deck.grow(20).has_point(p) or p.y < deck.position.y:
			var axis := pulse_direction(i)
			if axis == Vector2.ZERO:
				continue
			draw_line(p - axis * 36.0, p, RED, 15.0)
			draw_line(p - axis * 29.0, p, HOT, 9.0)
			draw_circle(p, 12.0, WHITE)


func _paint(polygon: PackedVector2Array, color: Color, alpha: float) -> void:
	if polygon.size() < 3:
		return
	# Reserve gold for the active repair. Keep a clear view of the deck when
	# a hand warning overlaps a second attack. Contact polygons are unchanged.
	if service_palette and name_id not in [&"fan", &"heavy"]:
		color = Color("ff927c") if firing or (locked and warm > 0.83) else RED
		alpha = 0.36 if firing else minf(0.15, alpha * 0.72)
	var loop := polygon.duplicate()
	loop.append(loop[0])
	draw_colored_polygon(polygon, Color(color, alpha))
	draw_polyline(loop, Color(INK, 0.88), 8.0)
	draw_polyline(loop, color, 4.0 if locked else 3.0)


func _draw_grid(polygon: PackedVector2Array, color: Color) -> void:
	var rect := Rect2(polygon[0], Vector2.ZERO)
	for point in polygon:
		rect = rect.expand(point)
	var shift := 32.0
	while shift < rect.size.x:
		draw_line(rect.position + Vector2(shift, 0), Vector2(rect.position.x + shift, rect.end.y), Color(color, 0.4), 1.5)
		shift += 32.0
	shift = 32.0
	while shift < rect.size.y:
		draw_line(rect.position + Vector2(0, shift), Vector2(rect.end.x, rect.position.y + shift), Color(color, 0.4), 1.5)
		shift += 32.0


func _beam(from: Vector2, to: Vector2, width: float) -> void:
	draw_line(from, to, Color(RED, 0.55), width)
	draw_line(from, to, HOT, width * 0.5)
	draw_line(from, to, WHITE, width * 0.22)
