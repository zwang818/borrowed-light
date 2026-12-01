extends RefCounted

const DECK_RIM_HEIGHT := 8.0

var room
var probe := CircleShape2D.new()
var query := PhysicsShapeQueryParameters2D.new()
var cover_motion_frame := -1
var cover_motion := {}
var claw_boundary: StaticBody2D
var claw_perimeter: Array[Dictionary] = []


func _init() -> void:
	query.shape = probe
	query.collision_mask = 1


func invalidate_cover(cover: CollisionPolygon2D) -> void:
	cover_motion.erase(cover.get_instance_id())


func wall_sweep(from: Vector2, to: Vector2, radius: float, exclude: Array[RID] = []) -> Dictionary:
	var space: PhysicsDirectSpaceState2D = room.get_world_2d().direct_space_state
	query.exclude = exclude
	probe.radius = radius
	query.margin = 0.0
	query.transform = Transform2D(0.0, from)
	query.motion = Vector2.ZERO
	var contact := space.get_rest_info(query)
	if not contact.is_empty():
		contact.fraction = 0.0
		return contact
	query.motion = to - from
	var fractions := space.cast_motion(query)
	query.motion = Vector2.ZERO
	if fractions[0] >= 1.0:
		return {}
	query.transform.origin = from.lerp(to, fractions[1]) + from.direction_to(to) * 0.2
	query.margin = 0.3
	contact = space.get_rest_info(query)
	contact.fraction = fractions[0]
	if not contact.has("point"):
		var center := from.lerp(to, fractions[0])
		contact.point = center + from.direction_to(to) * radius
		contact.normal = to.direction_to(from)
	return contact


func claw_wall(from: Vector3, to: Vector3, radius: float, thickness: float,
		withdrawing := false, crossing: CollisionPolygon2D = null, over_rail := false, valve_profile := false) -> Dictionary:
	var exclude: Array[RID] = []
	var a := Vector2(from.x, from.y)
	var b := Vector2(to.x, to.y)
	var first := {}
	var frame := Engine.get_physics_frames()
	if cover_motion_frame != frame:
		cover_motion_frame = frame
		cover_motion.clear()
	var trace := Rect2(a.min(b), (b - a).abs()).grow(radius)
	for valve in room.covers:
		if not room.cover_is_live(valve):
			continue
		exclude.append(valve.get_parent().get_rid())
		var layers := _crossing_valve_layers(valve) if valve == crossing or valve_profile else [_claw_cover_geometry(valve)]
		for geometry: Dictionary in layers:
			if not trace.intersects(geometry.bounds, true):
				continue
			var floor: PackedVector2Array = geometry.floor
			var height: float = geometry.height
			var window := contact_height_window(from.z - thickness, to.z - thickness, height)
			if window.x > window.y:
				continue
			var hit := _sweep_polygon(a.lerp(b, window.x), a.lerp(b, window.y), radius, floor)
			if hit.is_empty():
				continue
			if withdrawing and window.x == 0.0 and hit.fraction == 0.0 and _withdraws_from_valve(
					from, to, floor, radius, height + thickness):
				continue
			hit.fraction = lerpf(window.x, window.y, hit.fraction)
			hit.collider = valve.get_parent()
			hit.point -= Vector2.DOWN * clampf(lerpf(from.z, to.z, hit.fraction) - thickness, 0.0, height)
			if first.is_empty() or hit.fraction < first.fraction:
				first = hit
	var wall: Dictionary
	if crossing != null:
		wall = _valve_sweep_wall(from, to, radius, thickness, exclude)
	elif over_rail:
		wall = _raised_claw_wall(from, to, radius, thickness, exclude)
	else:
		wall = wall_sweep(a, b, radius, exclude)
	if withdrawing and not wall.is_empty() and wall.fraction == 0.0 and _leaves_wall(a, b, radius, exclude, wall):
		wall = {}
	if not wall.is_empty() and (first.is_empty() or wall.fraction < first.fraction):
		return wall
	return first


func _valve_sweep_wall(from: Vector3, to: Vector3, radius: float, thickness: float,
		exclude: Array[RID]) -> Dictionary:
	var a := Vector2(from.x, from.y)
	var b := Vector2(to.x, to.y)
	var hit := wall_sweep(a, b, radius, exclude)
	if hit.is_empty():
		return hit
	if claw_boundary == null:
		claw_boundary = room.map.get_node("Boundaries/Perimeter00")
	if hit.get("collider_id", 0) != claw_boundary.get_instance_id():
		hit.point -= Vector2.DOWN * lerpf(from.z, to.z, hit.fraction)
		return hit
	if claw_perimeter.is_empty():
		var perimeter := claw_boundary.get_node("Collision") as CollisionPolygon2D
		var outline := perimeter.global_transform * perimeter.polygon
		for i in outline.size():
			var start := outline[i]
			var finish := outline[(i + 1) % outline.size()]
			var along_deck: Vector2 = room.second.to_local(finish) - room.second.to_local(start)
			# The long sides of the upper deck are rolled steel lips. The
			# closing edges and separately placed bodies still block the arm.
			var open := absf(along_deck.x) > 512.0 and absf(along_deck.y) < absf(along_deck.x) * 0.05
			var width := start.direction_to(finish).orthogonal() * 0.05
			claw_perimeter.append({"open": open, "bounds": Rect2(start.min(finish), (finish - start).abs()).grow(0.05),
				"edge": PackedVector2Array([start - width, finish - width, finish + width, start + width])})
	var without_boundary := exclude.duplicate()
	without_boundary.append(claw_boundary.get_rid())
	var first := wall_sweep(a, b, radius, without_boundary)
	if not first.is_empty():
		first.point -= Vector2.DOWN * lerpf(from.z, to.z, first.fraction)
	var bounds := Rect2(a.min(b), (b - a).abs()).grow(radius)
	var low := contact_height_window(from.z - thickness, to.z - thickness, DECK_RIM_HEIGHT)
	for edge in claw_perimeter:
		if not bounds.intersects(edge.bounds, true) or (edge.open and low.x > low.y):
			continue
		var window := low if edge.open else Vector2(0.0, 1.0)
		var contact := _sweep_polygon(a.lerp(b, window.x), a.lerp(b, window.y), radius, edge.edge)
		if contact.is_empty():
			continue
		contact.fraction = lerpf(window.x, window.y, contact.fraction)
		if first.is_empty() or contact.fraction < first.fraction:
			contact.collider = claw_boundary
			contact.point -= Vector2.DOWN * lerpf(from.z, to.z, contact.fraction)
			first = contact
	return first


func _raised_claw_wall(from: Vector3, to: Vector3, radius: float, thickness: float, exclude: Array[RID]) -> Dictionary:
	const RAIL_HEIGHT := 30.0
	var rail := room.map.get_node_or_null("Boundaries/Perimeter00") as StaticBody2D
	var a := Vector2(from.x, from.y)
	var b := Vector2(to.x, to.y)
	if rail == null:
		return wall_sweep(a, b, radius, exclude)
	var without_rail: Array[RID] = exclude.duplicate()
	without_rail.append(rail.get_rid())
	var other := wall_sweep(a, b, radius, without_rail)
	if not other.is_empty():
		return other
	var low := contact_height_window(from.z - thickness, to.z - thickness, RAIL_HEIGHT)
	if low.x > low.y:
		return {}
	var wall := wall_sweep(a.lerp(b, low.x), a.lerp(b, low.y), radius, exclude)
	if wall.get("collider_id", 0) == rail.get_instance_id() and a.is_equal_approx(b) and to.z > from.z:
		return {}
	return wall


func _leaves_wall(from: Vector2, to: Vector2, radius: float, exclude: Array[RID], contact: Dictionary) -> bool:
	var motion := to - from
	var collider: int = contact.get("collider_id", 0)
	var normal: Vector2 = contact.get("normal", Vector2.ZERO)
	if collider == 0 or motion.dot(normal) <= 0.02:
		return false
	# A clipped pose may already intersect an edge. Only let it leave
	# that contact, and keep the rest of the swept corridor collidable.
	var without_edge: Array[RID] = exclude.duplicate()
	without_edge.append(contact.rid)
	if not wall_sweep(from, to, radius, without_edge).is_empty():
		return false
	var clear := false
	for fraction: float in [0.25, 0.5, 0.75, 1.0]:
		var point := from.lerp(to, fraction)
		var overlap := wall_sweep(point, point, radius, exclude)
		if overlap.is_empty():
			clear = true
		elif clear or overlap.get("collider_id", 0) != collider or motion.dot(overlap.normal) <= 0.0:
			return false
	return true


func _claw_cover_geometry(valve: CollisionPolygon2D) -> Dictionary:
	var id := valve.get_instance_id()
	if not cover_motion.has(id):
		var floor := _valve_floor(valve)
		var top: PackedVector2Array = valve.global_transform * valve.polygon
		var bounds := Rect2(floor[0], Vector2.ZERO)
		for vertex in floor:
			bounds = bounds.expand(vertex)
		cover_motion[id] = {"floor": floor, "height": maxf(0.0, _mean(floor).y - _mean(top).y),
			"bounds": bounds}
	return cover_motion[id]


func _crossing_valve_layers(valve: CollisionPolygon2D) -> Array:
	var geometry := _claw_cover_geometry(valve)
	if not geometry.has("crossing"):
		# Match the visible low mounting plate and raised handwheel. The
		# older 2D obstacle remains available to the player and other attacks.
		var top := valve.global_transform * valve.polygon
		var center := _mean(top)
		var axis := top[0].direction_to(top[1])
		var across := top[1].direction_to(top[2])
		var half := Vector2(top[0].distance_to(top[1]), top[1].distance_to(top[2])) * 0.5
		var low := PackedVector2Array()
		var min_at := -half + Vector2(2, 2)
		var max_at := half - Vector2(3, 11)
		for corner: Vector2 in [min_at + Vector2(7, 0), Vector2(max_at.x - 7, min_at.y),
				Vector2(max_at.x, min_at.y + 7), max_at - Vector2(0, 7),
				max_at - Vector2(7, 0), Vector2(min_at.x + 7, max_at.y),
				Vector2(min_at.x, max_at.y - 7), min_at + Vector2(0, 7)]:
			low.append(center + axis * corner.x + across * corner.y + Vector2.DOWN * 9.0)
		var hub := PackedVector2Array()
		for i in 16:
			hub.append(center - across * 2.0 + Vector2.DOWN * float(geometry.height)
				+ Vector2.from_angle(i * TAU / 16.0) * 20.0)
		geometry["crossing"] = [_height_layer(low, 9.0), _height_layer(hub, geometry.height)]
	return geometry.crossing


func _height_layer(floor: PackedVector2Array, height: float) -> Dictionary:
	var bounds := Rect2(floor[0], Vector2.ZERO)
	for point in floor:
		bounds = bounds.expand(point)
	return {"floor": floor, "height": height, "bounds": bounds}


func _withdraws_from_valve(from: Vector3, to: Vector3, polygon: PackedVector2Array,
		radius: float, ceiling: float) -> bool:
	var previous := _claw_clearance(from, polygon, radius, ceiling)
	if previous > 0.0:
		return false
	# Only release an existing contact that gets shallower throughout the
	# step. A different valve or a fresh contact still uses the normal sweep.
	for fraction: float in [0.02, 0.25, 0.5, 0.75, 1.0]:
		var clearance := _claw_clearance(from.lerp(to, fraction), polygon, radius, ceiling)
		if clearance < previous - 0.0001:
			return false
		previous = clearance
	return true


func _claw_clearance(probe_at: Vector3, polygon: PackedVector2Array, radius: float, ceiling: float) -> float:
	var at := Vector2(probe_at.x, probe_at.y)
	var edge_gap := INF
	for i in polygon.size():
		var edge := Geometry2D.get_closest_point_to_segment(at, polygon[i], polygon[(i + 1) % polygon.size()])
		edge_gap = minf(edge_gap, at.distance_squared_to(edge))
	var distance := sqrt(edge_gap)
	if Geometry2D.is_point_in_polygon(at, polygon):
		distance = -distance
	return maxf(distance - radius, probe_at.z - ceiling)


func contact_height_window(from: float, to: float, limit: float) -> Vector2:
	if from <= limit and to <= limit:
		return Vector2(0.0, 1.0)
	if from > limit and to > limit:
		return Vector2(1.0, 0.0)
	var crossing := clampf(inverse_lerp(from, to, limit), 0.0, 1.0)
	return Vector2(crossing, 1.0) if from > limit else Vector2(0.0, crossing)


func _sweep_polygon(from: Vector2, to: Vector2, radius: float, polygon: PackedVector2Array) -> Dictionary:
	var first := {}
	var center := _mean(polygon)
	var inside := Geometry2D.is_point_in_polygon(from, polygon)
	var start_gap := INF
	var start_hit := {}
	var motion := to - from
	for i in polygon.size():
		var a := polygon[i]
		var b := polygon[(i + 1) % polygon.size()]
		var edge := b - a
		var normal := edge.normalized().orthogonal()
		if normal.dot(center - a) > 0.0:
			normal = -normal
		var nearest := Geometry2D.get_closest_point_to_segment(from, a, b)
		var gap := from.distance_squared_to(nearest)
		if gap < start_gap:
			start_gap = gap
			start_hit = {"fraction": 0.0, "point": nearest, "normal": normal}
		var slope := motion.dot(normal)
		if slope < -0.0001:
			var t := (radius - (from - a).dot(normal)) / slope
			if t >= 0.0 and t <= 1.0 and (first.is_empty() or t < first.fraction):
				var point := from.lerp(to, t) - normal * radius
				var along := (point - a).dot(edge)
				if along >= 0.0 and along <= edge.length_squared():
					first = {"fraction": t, "point": point, "normal": normal}
		if not from.is_equal_approx(to):
			var t := Geometry2D.segment_intersects_circle(from, to, a, radius)
			if t >= 0.0 and (first.is_empty() or t < first.fraction):
				first = {"fraction": t, "point": a, "normal": a.direction_to(from.lerp(to, t))}
	if inside or start_gap <= radius * radius:
		return start_hit
	return first


func _mean(polygon: PackedVector2Array) -> Vector2:
	var total := Vector2.ZERO
	for point in polygon:
		total += point
	return total / polygon.size()


func first_body_wall(previous: PackedVector2Array, next: PackedVector2Array) -> Dictionary:
	var first := {}
	for i in previous.size():
		var hit := wall_sweep(previous[i], next[i], room.boss.parts[i].radius)
		if not hit.is_empty() and (first.is_empty() or hit.fraction < first.fraction):
			first = hit
			first["section"] = i
		if i == 0:
			continue
		hit = wall_sweep(previous[i - 1].lerp(previous[i], 0.5), next[i - 1].lerp(next[i], 0.5), 10.0 * room.boss_size_ratio)
		if not hit.is_empty() and (first.is_empty() or hit.fraction < first.fraction):
			first = hit
			first["coupling"] = Vector2i(i - 1, i)
	return first


func fit_fraction(from: PackedVector2Array, to: PackedVector2Array) -> float:
	var clear := 0.0
	var blocked := 1.0
	for i in 8:
		var middle := (clear + blocked) * 0.5
		if room.stride._hull_fits(room.stride._blend_hull(from, to, middle), false):
			clear = middle
		else:
			blocked = middle
	return clear


func body_travel_fraction(from: PackedVector2Array, to: PackedVector2Array, offset: Vector2) -> float:
	var finish := to.duplicate()
	for i in finish.size():
		finish[i] += offset
	var wall := first_body_wall(from, finish)
	var limit := float(wall.get("fraction", 1.0))
	return limit if room.stride._hull_fits(finish, false) else minf(limit, fit_fraction(from, finish))


func tail_zone(assets, heading: int, world: Transform2D, tail_base := Vector2.INF) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	var radius: float = room.boss.parts[-1].radius
	var previous := world * Vector2(assets.sockets("tail", heading, 11).tail_ground[0],
		assets.sockets("tail", heading, 11).tail_ground[1])
	var center: Vector2 = tail_base if tail_base.is_finite() else room.stride._section_positions()[4]
	for frame in range(12, 21):
		var ground: Array = assets.sockets("tail", heading, frame).tail_ground
		var next := world * Vector2(ground[0], ground[1])
		var tangent := previous.direction_to(next)
		if tangent.is_zero_approx():
			continue
		var edge := tangent.orthogonal() * radius
		var polygon := PackedVector2Array([previous - edge, next - edge, next + edge, previous + edge])
		for i in polygon.size():
			polygon[i] = _ray_end(center, polygon[i])
		if absf((polygon[1] - polygon[0]).cross(polygon[2] - polygon[0])) > 0.1:
			result.append(polygon)
		previous = next
	return result


func contact_fraction(from: Vector2, to: Vector2, radius: float, target := Vector2.INF) -> float:
	var player: Vector2 = target if target.is_finite() else room.runner.feet.global_position
	var combined: float = radius + room.combat.player_radius
	if from.distance_squared_to(player) <= combined * combined:
		return 0.0
	if from.is_equal_approx(to):
		return -1.0
	return Geometry2D.segment_intersects_circle(from, to, player, combined)


func sectors(at: Vector2, axis: Vector2, half_angle: float, reach: float) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	var arc := PackedVector2Array([at])
	for i in range(33):
		var offset := lerpf(-half_angle, half_angle, float(i) / 32.0)
		var point := _ray_end(at, at + axis.rotated(offset) * reach)
		if point.distance_squared_to(at) < 0.01:
			if arc.size() >= 3:
				result.append(arc)
			arc = PackedVector2Array([at])
		elif point.distance_squared_to(arc[-1]) >= 0.01:
			arc.append(point)
	if arc.size() >= 3:
		result.append(arc)
	return result


func breath_floor(at: Vector2, axis: Vector2, half_angle: float, reach: float) -> Array[PackedVector2Array]:
	var angles := PackedFloat32Array()
	for i in 65:
		angles.append(lerpf(-half_angle, half_angle, float(i) / 64.0))
	var valve_floors: Array[PackedVector2Array] = []
	for valve in room.covers:
		if not room.cover_is_live(valve):
			continue
		for floor in [_valve_floor(valve), valve.global_transform * valve.polygon]:
			valve_floors.append(floor)
			for corner: Vector2 in floor:
				var angle := axis.angle_to(corner - at)
				if absf(angle) < half_angle:
					for offset: float in [-0.001, 0.001]:
						angles.append(clampf(angle + offset, -half_angle, half_angle))
	angles.sort()
	var fan := PackedVector2Array([at])
	for angle in angles:
		var tip := _ray_end(at, at + axis.rotated(angle) * reach)
		for valve in valve_floors:
			for edge in valve.size():
				var contact = Geometry2D.segment_intersects_segment(at, tip, valve[edge],
					valve[(edge + 1) % valve.size()])
				if contact != null:
					tip = Vector2(contact).move_toward(at, 0.5)
		if tip.distance_squared_to(fan[-1]) > 0.00001:
			fan.append(tip)
	var result: Array[PackedVector2Array] = []
	if fan.size() < 3:
		return result
	var combat = room.combat
	var x0: float = combat.near_line.position.x
	var x1: float = combat.far_line.position.x
	var deck: Transform2D = combat.global_transform
	var bounds := deck * PackedVector2Array([Vector2(x0, -2000), Vector2(x1, -2000),
		Vector2(x1, 2000), Vector2(x0, 2000)])
	for polygon in Geometry2D.intersect_polygons(fan, bounds):
		for surface in room.map.get_walk_surfaces():
			if surface.is_visible_in_tree():
				result.append_array(Geometry2D.intersect_polygons(polygon, surface.global_transform * surface.polygon))
	return result


func _valve_floor(valve: CollisionPolygon2D) -> PackedVector2Array:
	var side := valve.get_parent().get_parent().get_node_or_null("Volume/Side") as Polygon2D
	return side.global_transform * side.polygon if side != null else valve.global_transform * valve.polygon


func visible_point(from: Vector2, to: Vector2) -> Vector2:
	return _ray_end(from, to)


func first_cover(from: Vector2, to: Vector2) -> CollisionPolygon2D:
	var hit: Dictionary = room.combat.cast_wall(from, to)
	for cover: CollisionPolygon2D in room.covers:
		var body := cover.get_parent() as StaticBody2D
		if room.cover_is_live(cover) and (body == hit.get("collider") or body.get_rid() == hit.get("rid", RID())):
			return cover
	return null


func shot_trace(from: Vector2, to: Vector2, target: Vector2, radius: float) -> Dictionary:
	var wall: Dictionary = room.combat.cast_wall(from, to)
	var end: Vector2 = wall.get("position", to)
	var contact := Geometry2D.segment_intersects_circle(from, to, target, radius)
	if from.distance_squared_to(target) <= radius * radius:
		contact = 0.0
	var hit_player := contact >= 0.0 and (wall.is_empty() or from.distance_to(to) * contact < from.distance_to(end) - 0.01)
	if hit_player:
		end = from.lerp(to, contact)
		wall = {}
	return {"from": from, "at": end, "player": hit_player, "wall": wall}


func _ray_end(from: Vector2, to: Vector2) -> Vector2:
	var hit: Dictionary = room.combat.cast_wall(from, to)
	return to if hit.is_empty() else Vector2(hit.position) + Vector2(hit.normal) * 0.4


func shelter_route(mouth: Vector2, budget: float) -> PackedVector2Array:
	var player: Vector2 = room.runner.feet.global_position
	if room._cover_blocks(mouth, player):
		return PackedVector2Array([player])
	var radius: float = room.combat.player_radius
	var best := PackedVector2Array()
	for cover in room.covers:
		if not room.cover_is_live(cover):
			continue
		var center: Vector2 = room._valve_center(cover)
		if center.distance_to(player) > budget + 70.0:
			continue
		var downwind := mouth.direction_to(center)
		var depth := 0.0
		var corners := PackedVector2Array()
		for vertex in cover.polygon:
			var world: Vector2 = cover.to_global(vertex)
			depth = maxf(depth, (world - center).dot(downwind))
			corners.append(world + center.direction_to(world) * (radius + 19.0))
		for offset: float in [0.0, -22.0, 22.0]:
			var at := center + downwind * (depth + radius + 19.0) + downwind.orthogonal() * offset
			if not room._cover_blocks(mouth, at) or player.distance_to(at) > budget or not _open_for_player(at):
				continue
			if _walkable_segment(player, at):
				best = PackedVector2Array([at])
				budget = player.distance_to(at)
				continue
			for corner in corners:
				var distance := player.distance_to(corner) + corner.distance_to(at)
				if distance < budget and _walkable_segment(player, corner) and _walkable_segment(corner, at):
					best = PackedVector2Array([corner, at])
					budget = distance
	return best


func _walkable_segment(from: Vector2, to: Vector2) -> bool:
	if not wall_sweep(from, to, room.combat.player_radius).is_empty():
		return false
	var samples := maxi(1, ceili(from.distance_to(to) / 15.0))
	for i in range(1, samples + 1):
		if not _open_for_player(from.lerp(to, float(i) / samples)):
			return false
	return true


func _open_for_player(at: Vector2) -> bool:
	if not room.combat.body_fits(at, room.combat.player_radius):
		return false
	for part in room.boss.parts:
		if part.solid and at.distance_to(part.global_position) < part.radius + room.combat.player_radius:
			return false
	return true
