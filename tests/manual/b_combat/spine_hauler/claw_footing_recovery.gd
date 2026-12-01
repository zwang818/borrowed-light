extends RefCounted

const ART := preload("claw_stride_art.gd")
const HISTORY_LIMIT := 96
const LIFT_FRAMES := 8
const LIFT_HEIGHT := 56.0

var stride
var history: Array[Dictionary] = []
var failures := {}


func clear() -> void:
	history.clear()
	failures.clear()


func obstacle_layout() -> Array:
	var layout := []
	for cover: CollisionPolygon2D in stride.room.covers:
		layout.append([cover.get_instance_id(), cover.disabled, cover.global_transform,
			cover.get_parent().collision_layer])
	return layout


func attempted(action: String, same_pose := true) -> bool:
	var failure: Dictionary = failures.get(action, {})
	return (not failure.is_empty() and stride.direction == failure.heading
		and stride.origin.distance_squared_to(failure.root) <= 1.0
		and (not same_pose or stride.art.presented_pose == failure.pose)
		and stride.room.runner.feet.global_position.distance_squared_to(failure.target) <= 400.0
		and obstacle_layout() == failure.layout)


func failed(action: String, side: int, obstruction := {}, same_pose := true) -> void:
	if attempted(action, same_pose):
		return
	var record := obstruction.duplicate()
	var blocked_feet := []
	for hand in 2:
		var blocked: Dictionary = stride._blocked_foot(stride.art.visible_tips[hand], stride.origin)
		if not blocked.is_empty():
			var wall: Dictionary = stride.terrain.wall_sweep(blocked.point, blocked.point, blocked.radius)
			var contact: Dictionary = stride._obstacle(wall, ART.SIDES[hand] + "_plant", blocked.point)
			blocked_feet.append(contact)
			if record.is_empty() and (side == hand or side < 0):
				record = contact.duplicate()
	record.merge({"action": action, "side": side, "root": stride.origin, "heading": stride.direction,
		"pose": stride.art.presented_pose, "target": stride.room.runner.feet.global_position,
		"layout": obstacle_layout(), "blocked_feet": blocked_feet}, true)
	failures[action] = record
	stride.footing_blocked.emit(record)


func remember(cell: Dictionary, heading: int, support_checkpoint := true) -> void:
	var world: Transform2D = cell.world
	var pose: Dictionary = cell.pose
	var planted: bool = support_checkpoint and pose.left.get("planted", true) and pose.right.get("planted", true)
	if not history.is_empty():
		var previous: Dictionary = history[-1]
		if world.origin.distance_to(previous.cell.world.origin) > 20.0 * world.x.length():
			history.clear()
		elif previous.cell.pose == cell.pose and previous.cell.world == world:
			previous.planted = previous.planted or planted
			previous.heading = heading
			return
	if cell.material != null:
		cell.material = cell.material.duplicate()
	history.append({"cell": cell, "heading": heading, "planted": planted})
	if history.size() > HISTORY_LIMIT:
		history.pop_front()


func retreat(budget: Callable, current: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for i in range(history.size() - 1, -1, -1):
		if not await budget.call():
			return []
		var step: Dictionary = history[i]
		var cell: Dictionary = step.cell
		if cell.pose == current.pose and cell.world == current.world:
			continue
		if not can_retreat(current, cell):
			break
		result.append(step)
		current = cell
		if step.planted and stride.stance_fits(cell.pose, cell.world):
			if not cell.world.origin.is_equal_approx(stride.origin):
				return result
	return []


# Legacy or staged invalid poses can have no usable motion history. In that
# case, trace a short separating retreat instead of snapping to a new plant.
func extract(budget: Callable, current: Dictionary, release_planted: bool, destination: Callable) -> Array[Dictionary]:
	var world: Transform2D = current.world
	var start := world.origin
	var best: Array[Dictionary] = []
	var best_score := INF
	var angles := PackedInt32Array([0, 1, -1, 2, -2, 3, -3, 4, -4, 5, -5, 6, -6, 7, -7, 8])
	var backing := Vector2.from_angle(stride.direction * TAU / 8.0 + PI)
	if release_planted:
		return await _lifted_extraction(current, angles, backing, destination, budget)
	for angle in angles:
		var stride_step := backing.rotated(angle * TAU / 16.0) * 4.0
		var previous := current
		var route: Array[Dictionary] = []
		for i in 18:
			if not await budget.call():
				return []
			var next_world: Transform2D = previous.world
			next_world.origin += stride_step
			var cell := current.duplicate()
			cell.world = next_world
			if not can_retreat(previous, cell):
				break
			route.append({"cell": cell, "heading": stride.direction})
			previous = cell
			if start.distance_to(next_world.origin) < 16.0 or not stride.stance_fits(cell.pose, next_world):
				continue
			if stride.dash_departure(next_world.origin, stride.direction).is_empty():
				continue
			var inset: float = absf(stride.room.second.to_local(next_world.origin).y)
			var score := float(route.size()) + inset * 0.035
			if score < best_score:
				best_score = score
				best = route
			break
	if best.is_empty():
		return await _lifted_extraction(current, angles, backing, destination, budget)
	return best


func _lifted_extraction(current: Dictionary, angles: PackedInt32Array, backing: Vector2,
		destination: Callable, budget: Callable) -> Array[Dictionary]:
	var heading: int = stride.direction
	var raise: Array[Dictionary] = []
	var previous := current
	var rail_release: bool = not stride._hull_fits(stride._section_positions(), false)
	for i in range(1, LIFT_FRAMES + 1):
		if not await budget.call():
			return []
		var raised := current.duplicate()
		raised["lift"] = LIFT_HEIGHT * float(i) / LIFT_FRAMES
		raised["rail_release"] = rail_release
		if not can_retreat(previous, raised):
			return []
		raise.append({"cell": raised, "heading": heading})
		previous = raised
	var high := previous
	var best: Array[Dictionary] = []
	var best_score := INF
	for angle in angles:
		var stride_step := backing.rotated(angle * TAU / 16.0) * 4.0
		var route := raise.duplicate()
		previous = high
		for i in 18:
			if not await budget.call():
				return []
			var world: Transform2D = previous.world
			world.origin += stride_step
			var next := high.duplicate()
			next.world = world
			if not can_retreat(previous, next):
				break
			route.append({"cell": next, "heading": heading})
			previous = next
			if Vector2(current.world.origin).distance_to(world.origin) < 20.0:
				continue
			if not stride.stance_fits(next.pose, world):
				continue
			if destination.is_valid():
				if not destination.call(world, next.pose):
					continue
			elif stride.dash_departure(world.origin, heading).is_empty():
				continue
			var lowered := _lower_claws(next, heading)
			if lowered.is_empty():
				continue
			route.append_array(lowered)
			if not destination.is_valid():
				return route
			var inset: float = absf(stride.room.second.to_local(world.origin).y)
			var score := float(route.size()) + inset * 0.06
			if score < best_score:
				best_score = score
				best = route
			break
	return best


func _lower_claws(raised: Dictionary, heading: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var previous := raised
	for i in range(LIFT_FRAMES - 1, -1, -1):
		var cell := raised.duplicate()
		cell["lift"] = LIFT_HEIGHT * float(i) / LIFT_FRAMES
		if not can_retreat(previous, cell):
			return []
		result.append({"cell": cell, "heading": heading})
		previous = cell
	return result


func can_retreat(current: Dictionary, previous: Dictionary) -> bool:
	var a: Transform2D = current.world
	var b: Transform2D = previous.world
	if a.origin.distance_to(b.origin) > 20.0 * a.x.length():
		return false
	var from := a * ART.sections_from_pose(current.pose)
	var to := b * ART.sections_from_pose(previous.pose)
	if previous.get("rail_release", false):
		if not _leaves_rail_body(from, to):
			return false
	elif not stride._hull_fits(to, true) or not stride.terrain.first_body_wall(from, to).is_empty():
		return false
	for side: String in ART.SIDES:
		var old := _foot_probes(current.pose[side], a)
		var next := _foot_probes(previous.pose[side], b)
		var old_lift: float = current.get("lift", 0.0)
		var next_lift: float = previous.get("lift", 0.0)
		for i in old.size():
			var radius: float = stride.tip_radius if i < 3 else stride.palm_radius
			var weight := 1.0 - clampf(float(i - 4) * 0.25, 0.0, 1.0)
			var p: Vector3 = old[i] + Vector3(0.0, 0.0, old_lift * weight)
			var q: Vector3 = next[i] + Vector3(0.0, 0.0, next_lift * weight)
			if not stride.terrain.claw_wall(p, q, radius, 1.0, true, null, old_lift > 0.0 or next_lift > 0.0).is_empty():
				return false
	return true


func _leaves_rail_body(from: PackedVector2Array, to: PackedVector2Array) -> bool:
	var rail := stride.room.map.get_node_or_null("Boundaries/Perimeter00") as StaticBody2D
	if rail == null:
		return false
	var exclude: Array[RID] = [rail.get_rid()]
	for i in from.size():
		var radius: float = stride.room.boss.parts[i].radius
		if not _leaves_rail_section(from[i], to[i], radius, rail, exclude):
			return false
		if i > 0 and not _leaves_rail_section(from[i - 1].lerp(from[i], 0.5),
				to[i - 1].lerp(to[i], 0.5), 10.0 * stride.room.boss_size_ratio, rail, exclude):
			return false
	return true


func _leaves_rail_section(from: Vector2, to: Vector2, radius: float, rail: StaticBody2D,
		exclude: Array[RID]) -> bool:
	var wall: Dictionary = stride.terrain.wall_sweep(from, to, radius)
	if wall.is_empty():
		return stride.room.combat.body_fits(to, radius)
	if wall.fraction > 0.0 or wall.get("collider_id", 0) != rail.get_instance_id():
		return false
	# Only previously intersecting sections may leave the perimeter.
	# Across-deck clearance must improve independently for every section.
	var across_a: float = absf(stride.room.second.to_local(from).y)
	var across_b: float = absf(stride.room.second.to_local(to).y)
	if not from.is_equal_approx(to) and across_b >= across_a - 0.05:
		return false
	return stride.terrain.wall_sweep(from, to, radius, exclude).is_empty()


func _foot_probes(hand: Dictionary, world: Transform2D) -> PackedVector3Array:
	var tips := PackedVector3Array()
	var palm := Vector3.ZERO
	var visible: Array = hand.tips
	var floor: Array = hand.get("ground_tips", visible)
	for i in 3:
		var point := world * ART.socket(floor[i])
		var height := maxf(0.0, (float(floor[i][1]) - float(visible[i][1])) * world.x.length())
		var probe := Vector3(point.x, point.y, height)
		tips.append(probe)
		palm += probe / 3.0
	var heel := Vector2(palm.x, palm.y).direction_to(world.origin) * (9.0 * world.x.length())
	tips.append(palm + Vector3(heel.x, heel.y, 0.0))
	if hand.has("wrist") and hand.has("elbow"):
		var floor_y := palm.y + heel.y
		var wrist := _arm_probe(world * ART.socket(hand.wrist), floor_y)
		var elbow := _arm_probe(world * ART.socket(hand.elbow), floor_y)
		for i in 5:
			tips.append(wrist.lerp(elbow, i * 0.25))
	return tips


func _arm_probe(screen: Vector2, floor_y: float) -> Vector3:
	var height := maxf(0.0, floor_y - screen.y)
	return Vector3(screen.x, screen.y + height, height)
