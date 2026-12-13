extends RefCounted
## Plans input against the authored arena and live warning polygons.

const ROUTE := preload("res://scenes/enemies/cleaner/cleaner_pathfinder.gd")
const ACTIONS := [&"move_left", &"move_right", &"move_up", &"move_down"]
const SPRINT := &"b_sprint"
const PROBE_SPACING := [30.0, 53.0, 78.0, 105.0, 134.0, 167.0, 210.0, 260.0, 330.0]

var player: CharacterBody2D
var bounds: Rect2
var last_goal := Vector2.INF
var _route_goal := Vector2.INF
var _path := PackedVector2Array()
var _route_recheck := 0
var _escape := Vector2.INF
var _shot_goal := Vector2.INF
var _shot_target := Vector2.INF
var _shot_range := -1.0
var _shot_recheck := 0


func _init(actor: CharacterBody2D, arena: Rect2) -> void:
	player = actor
	bounds = arena.grow(-12.0)


func move(goal: Vector2, sprint: bool) -> bool:
	last_goal = goal
	var here := player.global_position
	if not goal.is_finite() or here.distance_to(goal) < 4.0:
		stop()
		return false
	var target := goal
	if not ROUTE.can_travel(player, here, goal):
		var probe := int(Engine.get_physics_frames())
		if _path.is_empty() or not _route_goal.is_finite() or goal.distance_to(_route_goal) > 32.0 or probe >= _route_recheck:
			_path = ROUTE.find_route(player, goal, 3.0)
			_route_goal = goal
			_route_recheck = probe + (9 if _path.is_empty() else 28)
		while not _path.is_empty() and _path[0].distance_to(here) < 9.0:
			_path.remove_at(0)
		if _path.is_empty():
			stop()
			return false
		target = _path[0]
	else:
		_path.clear()
	var delta := target - here
	var direction := delta.normalized() * clampf(delta.length() / 5.0, 0.0, 1.0)
	move_actions(direction, sprint)
	return true


func stop() -> void:
	move_actions(Vector2.ZERO, false)


func move_actions(direction: Vector2, sprint: bool) -> void:
	var strength := [-direction.x, direction.x, -direction.y, direction.y]
	for index in ACTIONS.size():
		if strength[index] > 0.001:
			Input.action_press(ACTIONS[index], strength[index])
		else:
			Input.action_release(ACTIONS[index])
	if sprint and not direction.is_zero_approx():
		Input.action_press(SPRINT)
	else:
		Input.action_release(SPRINT)


func avoid(regions: Array, goal: Vector2, margin: float) -> Vector2:
	var here := player.global_position
	var here_safe := safe_at(here, regions, margin)
	if here_safe:
		_escape = Vector2.INF
		if not goal.is_finite():
			return here
		var near := here.move_toward(goal, minf(55.0, here.distance_to(goal)))
		return goal if _segment_safe(here, near, regions, margin) else here
	if (_escape.is_finite() and here.distance_to(_escape) > 4.0 and safe_at(_escape, regions, margin)
			and ROUTE.can_travel(player, here, _escape)):
		return _escape
	var winner := Vector2.INF
	var score := INF
	for distance: float in PROBE_SPACING:
		if distance > score + 55.0:
			break
		for angle in 20:
			var point := here + Vector2.from_angle(float(angle) * TAU / 20.0) * distance
			if not bounds.has_point(point) or not safe_at(point, regions, margin) or not ROUTE.can_travel(player, here, point):
				continue
			var next_score := distance
			if goal.is_finite():
				next_score += (point.distance_to(goal) - here.distance_to(goal)) * 0.26
			if next_score < score:
				winner = point
				score = next_score
	_escape = winner
	return winner


func safe_at(point: Vector2, regions: Array, margin: float) -> bool:
	for polygon: PackedVector2Array in regions:
		if polygon.size() < 3:
			continue
		if Geometry2D.is_point_in_polygon(point, polygon):
			return false
		for index in polygon.size():
			var edge := Geometry2D.get_closest_point_to_segment(point, polygon[index], polygon[(index + 1) % polygon.size()])
			if edge.distance_squared_to(point) <= margin * margin:
				return false
	return true


func _segment_safe(from: Vector2, to: Vector2, regions: Array, margin: float) -> bool:
	for fraction: float in [0.25, 0.5, 0.75, 1.0]:
		if not safe_at(from.lerp(to, fraction), regions, margin):
			return false
	return true


func shot_position(aim: Vector2, distance: float, part: Node2D, danger: Array) -> Vector2:
	var here := player.global_position
	var gap := here.distance_to(aim)
	if gap >= 43.0 and gap <= distance + 25.0 and safe_at(here, danger, 12.0) and shot_clear(here, aim, part):
		return here
	var frame := Engine.get_physics_frames()
	if (frame < _shot_recheck and _shot_target.distance_to(aim) < 6.0 and _shot_range == distance
			and _shot_goal.is_finite() and safe_at(_shot_goal, danger, 15.0)):
		return _shot_goal
	var winner := Vector2.INF
	var score := INF
	var axis := aim.direction_to(here)
	if axis.is_zero_approx():
		axis = Vector2.DOWN
	for radius: float in [distance, distance - 22.0, distance + 17.0]:
		for offset: float in [0.0, 0.38, -0.38, 0.79, -0.79, 1.17, -1.17, 1.57, -1.57, 2.36, -2.36, PI]:
			var point := aim + axis.rotated(offset) * radius
			if not bounds.has_point(point) or not safe_at(point, danger, 15.0) or not shot_clear(point, aim, part):
				continue
			var accessible := ROUTE.can_travel(player, point, point + Vector2(0.1, 0.1))
			if not accessible:
				continue
			var next_score := here.distance_to(point) + absf(distance - radius) * 1.5
			if not ROUTE.can_travel(player, here, point):
				next_score += 52.0
			if next_score < score:
				score = next_score
				winner = point
	_shot_goal = winner if winner.is_finite() else aim + Vector2.DOWN * distance
	_shot_target = aim
	_shot_range = distance
	_shot_recheck = frame + 18
	return _shot_goal


func shot_clear(from: Vector2, aim: Vector2, part: Node2D) -> bool:
	var axis := from.direction_to(aim)
	if axis.is_zero_approx():
		return false
	var muzzle := from + axis * 23.0 + Vector2.UP * 12.0
	if not _ray(from, muzzle, 1).is_empty():
		return false
	var body_hit := _ray(muzzle, aim, 1)
	if not body_hit.is_empty():
		return false
	if not is_instance_valid(part):
		return true
	var hit := _ray(muzzle, aim, 5)
	if not hit.is_empty() and hit.collider != part:
		return false
	# A pulse has width. Its centerline can miss the neighboring seal while the wave clips it.
	var destination := aim.move_toward(muzzle, maxf(0.0, part_radius(part) - 5.0))
	for sibling in part.get_parent().get_children():
		if sibling == part or not sibling is Area2D or not (sibling.collision_layer & 4):
			continue
		var nearest := Geometry2D.get_closest_point_to_segment(sibling.global_position, muzzle, destination)
		if nearest.distance_to(sibling.global_position) < part_radius(sibling) + 18.0:
			return false
	return true


func part_radius(part: Node2D) -> float:
	for child in part.get_children():
		if child is CollisionShape2D and child.shape is CircleShape2D:
			return child.shape.radius
	return 0.0


func _ray(from: Vector2, to: Vector2, mask: int) -> Dictionary:
	var query := PhysicsRayQueryParameters2D.create(from, to, mask, [player.get_rid()])
	query.collide_with_areas = true
	query.hit_from_inside = true
	return player.get_world_2d().direct_space_state.intersect_ray(query)


func closest_danger(regions: Array) -> Vector2:
	var current := player.global_position
	var winner := Vector2.INF
	var shortest := INF
	for polygon: PackedVector2Array in regions:
		if polygon.size() < 3:
			continue
		if Geometry2D.is_point_in_polygon(current, polygon):
			return current
		var center := Vector2.ZERO
		for point in polygon:
			center += point
		center /= polygon.size()
		if bounds.has_point(center) and current.distance_squared_to(center) < shortest:
			winner = center
			shortest = current.distance_squared_to(center)
	return winner
