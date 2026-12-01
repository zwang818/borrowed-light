extends RefCounted
## A locked, sampled sweep. Warning, contact, and the floor streak use the
## same clipped brush footprints, including the short deployment at the start.
const SAMPLES := 64
const BRACE_PULL := 12.0
const TOOTH_BAND := 25.0
const TOOTH_OFFSET := 10.0
const TOOTH_DEPTH := 5.0

var pivot := Vector2.ZERO
var rests := PackedVector2Array()
var radii := PackedFloat32Array()
var start_angle := 0.0
var turn := 0.0
var extension := 0.0
var brace_pull := BRACE_PULL
var poses: Array[Vector2] = []
var slices: Array[Array] = []
var outline: Array[PackedVector2Array] = []
var visible_floor := PackedVector2Array()
var last_index := 0


func clear() -> void:
	poses.clear()
	slices.clear()
	outline.clear()
	visible_floor.clear()
	last_index = 0
	turn = 0.0


func plan(origin: Vector2, rear: PackedVector2Array, footprints: PackedFloat32Array,
		heading: Vector2, desired_turn: float, reach: float, preferred_side: float,
		space: PhysicsDirectSpaceState2D, fits: Callable, minimum_turn := -1.0, sweep_body := false,
		keep_spacing := false) -> bool:
	clear()
	pivot = origin
	rests = rear.duplicate()
	radii = footprints
	start_angle = rests[-1].angle_to(heading)
	extension = 0.0 if keep_spacing else reach
	brace_pull = 0.0 if keep_spacing else BRACE_PULL
	var preferred := _legal_turn(desired_turn * preferred_side, fits)
	turn = preferred
	if minimum_turn < 0.0:
		var other := _legal_turn(-desired_turn * preferred_side, fits)
		turn = preferred if absf(preferred) >= absf(other) - deg_to_rad(6.0) else other
		minimum_turn = desired_turn * 0.79
	# A shallow swing reads as a failed windup. Let the driver try the next berth.
	if absf(turn) < minimum_turn:
		return false

	visible_floor = _visibility(space)
	for i in range(SAMPLES + 1):
		var u := i / float(SAMPLES)
		var angle := start_angle + turn * smoothstep(0.13, 1.0, u)
		var stretch := lerpf(-brace_pull, extension, smoothstep(0.0, 0.16, u))
		poses.append(Vector2(angle, stretch))
		if i == 0:
			continue
		var bounds := _contact_points(poses[i - 1], sweep_body)
		bounds.append_array(_contact_points(poses[i], sweep_body))
		var hull := Geometry2D.convex_hull(bounds)
		hull.remove_at(hull.size() - 1) # Geometry2D closes the hull by repeating the first point.
		var slice := clipped(hull)
		slices.append(slice)
		for polygon in slice:
			_add_outline(polygon)
	return not outline.is_empty()


func _contact_points(pose: Vector2, sweep_body: bool) -> PackedVector2Array:
	var points := blade(pose)
	if sweep_body:
		for i in rests.size():
			var center := bone_position(i, pose)
			var along := pivot.direction_to(center) * radii[i]
			var across := along.orthogonal()
			points.append_array(PackedVector2Array([center + along, center - along, center + across, center - across]))
	return points


func _legal_turn(wanted: float, fits: Callable) -> float:
	var legal := 0.0
	for i in range(5):
		var u := i / 4.0
		if not _fits(Vector2(start_angle * u, -brace_pull * u), fits):
			return legal
	for i in range(SAMPLES + 1):
		var angle := wanted * i / SAMPLES
		if not _fits(Vector2(start_angle + angle, extension), fits):
			break
		legal = angle
	return legal


func _fits(pose: Vector2, fits: Callable) -> bool:
	for i in rests.size():
		if not fits.call(bone_position(i, pose), radii[i]):
			return false
	return true


func bone_position(index: int, pose: Vector2) -> Vector2:
	var rotated := rests[index].rotated(pose.x)
	var share := (index + 1.0) / rests.size()
	return pivot + rotated + rotated.normalized() * pose.y * share


func blade(pose: Vector2) -> PackedVector2Array:
	var tip := bone_position(rests.size() - 1, pose)
	var radial := pivot.direction_to(tip)
	var axis := radial.orthogonal()
	var center := tip + radial * TOOTH_OFFSET
	return PackedVector2Array([
		center + radial * TOOTH_DEPTH + axis * TOOTH_BAND,
		center - radial * TOOTH_DEPTH + axis * TOOTH_BAND,
		center - radial * TOOTH_DEPTH - axis * TOOTH_BAND,
		center + radial * TOOTH_DEPTH - axis * TOOTH_BAND,
	])


func _visibility(space: PhysicsDirectSpaceState2D) -> PackedVector2Array:
	var polygon := PackedVector2Array()
	var reach := rests[-1].length() + extension + TOOTH_OFFSET + TOOTH_DEPTH + TOOTH_BAND + 10.0
	var ray := PhysicsRayQueryParameters2D.create(pivot, pivot, 1)
	for i in range(360):
		ray.to = pivot + Vector2.from_angle(deg_to_rad(i)) * reach
		var obstruction := space.intersect_ray(ray)
		polygon.append(ray.to if obstruction.is_empty() else Vector2(obstruction.position))
	return polygon


func clipped(polygon: PackedVector2Array) -> Array[PackedVector2Array]:
	return Geometry2D.intersect_polygons(polygon, visible_floor)


func _add_outline(polygon: PackedVector2Array) -> void:
	for index in range(outline.size() - 1, -1, -1):
		var joined := Geometry2D.merge_polygons(polygon, outline[index])
		if joined.size() == 1:
			outline.remove_at(index)
			polygon = joined[0]
	outline.append(polygon)


func contains(polygon: PackedVector2Array, point: Vector2, radius := 0.0) -> bool:
	if Geometry2D.is_point_in_polygon(point, polygon):
		return true
	for i in polygon.size():
		var nearest := Geometry2D.get_closest_point_to_segment(point, polygon[i], polygon[(i + 1) % polygon.size()])
		if nearest.distance_squared_to(point) < radius * radius:
			return true
	return false


func contact(pose: Vector2) -> Vector2:
	return pivot + pivot.direction_to(bone_position(rests.size() - 1, pose)) * (
		rests[-1].length() + pose.y + TOOTH_OFFSET)
