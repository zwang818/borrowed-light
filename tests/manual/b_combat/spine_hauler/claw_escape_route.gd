extends RefCounted

const ART := preload("claw_stride_art.gd")
const HALF := 16
const RETREAT_STEPS := 3
const PURSUIT_STEPS := 4
const DETOUR_DEPTH := 8
const DETOUR_WIDTH := 6
const COVER_STEPS := 4
const COVER_WIDTH := 5
const TURN_APPROACH_DISTANCE := 96.0

var stride


func departure(at: Vector2, heading: int, phase: int, target: Vector2) -> Dictionary:
	var best := {}
	var score := INF
	for move: String in ["forward", "left", "right", "back"]:
		var next := next_move(at, heading, phase, move)
		if next.is_empty():
			continue
		if not stride._stop_fits(next.dir, next.phase, next.at):
			continue
		var world: Transform2D = stride._world(next.at, 0.0)
		var head := world * ART.socket(ART.data("idle", next.dir, 0).head_ground)
		var offset := head.direction_to(target)
		var error := absf(Vector2.from_angle(next.dir * TAU / 8.0).angle_to(offset))
		var cost := head.distance_to(target) + 18.0 * error
		if cost < score:
			score = cost
			best = {"move": move, "dir": heading, "phase": phase}
	return best


# Check the current lane and both adjacent ones. For each, retreat only
# enough to expose a clear return turn and a run of real forward steps.
func escape(budget: Callable, at: Vector2, heading: int, phase: int, target: Vector2) -> Array[Dictionary]:
	var moves := await find(at, heading, phase, target, budget)
	if moves.is_empty() and await budget.call():
		moves = await detour(at, heading, phase, target, budget)
	return moves


func find(at: Vector2, heading: int, phase: int, target: Vector2, budget: Callable) -> Array[Dictionary]:
	var distance := at.distance_to(target)
	var required := clampf(distance - 80.0, 40.0, 76.0)
	var minimum := 30.0
	var best: Array[Dictionary] = []
	var checked := {}
	var initial := {"at": at, "dir": heading, "phase": phase, "moves": []}
	for entry: String in ["", "left", "right"]:
		if not await budget.call():
			return []
		var lane := initial if entry.is_empty() else await _append(initial, entry, false, checked, budget)
		if lane.is_empty():
			continue
		for retreat in RETREAT_STEPS + 1:
			if retreat > 0:
				lane = await _append(lane, "back", false, checked, budget)
				if lane.is_empty():
					break
			for exit: String in ["", "left", "right"]:
				if not await budget.call():
					return []
				var approach := lane if exit.is_empty() else await _append(lane, exit, false, checked, budget)
				if approach.is_empty():
					continue
				var candidate := await _pursue(approach, target, distance - required, checked, budget)
				var point: Vector2 = candidate.at
				var gain := distance - point.distance_to(target)
				if gain >= required:
					best.assign(candidate.moves)
					return best
				if gain <= minimum:
					continue
				minimum = gain
				best.assign(candidate.moves)
	return best


func detour(at: Vector2, heading: int, phase: int, target: Vector2, budget: Callable) -> Array[Dictionary]:
	var initial := {"at": at, "dir": heading, "phase": phase, "moves": []}
	var start := _progress(initial, target)
	var frontier := [initial]
	var seen := {_node_key(initial): true}
	var checked := {}
	for depth in DETOUR_DEPTH:
		var candidates := []
		for node: Dictionary in frontier:
			for move: String in ["forward", "left", "right", "back", "settle"]:
				if not await budget.call():
					return []
				var next := await _append(node, move, false, checked, budget)
				if next.is_empty():
					continue
				var key := _node_key(next)
				if seen.has(key):
					continue
				seen[key] = true
				var progress := _progress(next, target)
				var closing: float = start.distance - progress.distance
				var motion: float = at.distance_to(next.at)
				var opens_attack: bool = progress.clear and progress.angle < 0.48 and progress.distance < 555.0
				if closing >= 38.0 or (opens_attack and start.angle - progress.angle >= 0.50 and motion >= 18.0):
					var result: Array[Dictionary] = []
					result.assign(next.moves)
					return result
				var inset: float = absf(stride.room.second.to_local(next.at).y)
				next["score"] = progress.distance + progress.angle * 30.0 + inset * 0.42
				candidates.append(next)
		if candidates.is_empty():
			break
		candidates.sort_custom(func(a, b): return a.score < b.score)
		frontier = candidates.slice(0, DETOUR_WIDTH)
	return []


func cover_flank(budget: Callable, at: Vector2, heading: int, phase: int, target: Vector2,
		cover: CollisionPolygon2D, try_inset: bool, try_clear_lane: bool,
		visited: Array[Vector4i], pressure: bool) -> Dictionary:
	var first := {"at": at, "dir": heading, "phase": phase, "moves": [], "distance": 0.0}
	var frontier := [first]
	var seen := {_node_key(first): 0.0}
	var checked := {}
	var nearest := INF
	var result: Array[Dictionary] = []
	var destination := Vector4i.ZERO
	var inset := {}
	var clear_lane := {}
	var start_y: float = absf(stride.room.second.to_local(at).y)
	var center: Vector2 = stride.room._valve_center(cover)
	var flank_axis := center.direction_to(target).orthogonal()
	var head_at: Vector2 = stride._world(at, 0.0) * ART.socket(ART.data("idle", heading, 0).head_ground)
	var start_flank := absf(flank_axis.dot(head_at - center))
	var start_range := head_at.distance_to(target)
	for i in COVER_STEPS + int(try_clear_lane) + int(pressure):
		var left: Array[Dictionary] = []
		var right: Array[Dictionary] = []
		for node: Dictionary in frontier:
			for move: String in ["left", "right", "back", "forward", "settle"]:
				if not await budget.call() or not is_instance_valid(cover) or cover.disabled:
					return {}
				var next := await _append(node, move, true, checked, budget)
				if next.is_empty():
					continue
				for contact: Dictionary in next.get("touchdowns", []):
					if not await budget.call():
						return {}
					var cost: float = node.distance + Vector2(node.at).distance_to(contact.at)
					var contact_key := _node_key({"at": contact.at, "dir": node.dir, "phase": node.phase})
					if cost < nearest and contact_key not in visited and _cover_strike(contact.at,
							node.dir, contact.pose, target, cover, pressure):
						nearest = cost
						result.assign(next.moves)
						destination = contact_key
				var distance: float = node.distance + Vector2(node.at).distance_to(next.at)
				var key := _node_key(next)
				if distance >= nearest or distance >= seen.get(key, INF):
					continue
				seen[key] = distance
				var world: Transform2D = stride._world(next.at, 0.0)
				var pose_at := ART.motion_pose(ART.motion_key("walk", next.dir), next.phase)
				if not await budget.call():
					return {}
				var side_distance: float = absf(stride.room.second.to_local(next.at).y)
				if try_inset and key not in visited and start_y - side_distance >= 14.0 and distance < inset.get("distance", INF):
					if stride._stop_fits(next.dir, next.phase, next.at):
						inset = {"moves": next.moves, "distance": distance, "attack": false, "end": key}
				if key not in visited and _cover_strike(next.at, next.dir, pose_at, target, cover, pressure):
					nearest = distance
					result.assign(next.moves)
					destination = key
					continue
				if not await budget.call():
					return {}
				var stop := covered_stop(next, target, cover, pressure) if key not in visited else {}
				if not stop.is_empty() and distance + float(stop.distance) < nearest:
					nearest = distance + float(stop.distance)
					result.assign(next.moves)
					result.append({"move": "brace", "dir": next.dir, "phase": next.phase})
					destination = key
				next["distance"] = distance
				var progress := _progress(next, target)
				var head := world * ART.socket(pose_at.head_ground)
				var lateral := absf(flank_axis.dot(head - center))
				if try_clear_lane and distance >= 12.0:
					var clear: bool = stride.room.combat.cast_wall(head, target).is_empty() and head.distance_to(target) < 245.0
					if clear and stride.room.skills.melee_after_step(world, next.dir, pose_at, (i + 1) * 0.65):
						nearest = distance
						result.assign(next.moves)
						destination = key
						continue
					var advancing: bool = not pressure and lateral - start_flank >= 22.0 and progress.distance < start_range + 32.0
					var route_cost: float = distance + 25.0 * progress.angle + (0.0 if clear else 100.0)
					if (clear or advancing) and key not in visited and route_cost < clear_lane.get("cost", INF):
						if stride._stop_fits(next.dir, next.phase, next.at):
							clear_lane = {"moves": next.moves, "distance": distance, "cost": route_cost, "attack": false, "end": key}
				next["score"] = progress.distance + 28.0 * progress.angle + 0.25 * distance
				if try_clear_lane:
					next.score -= 0.6 * lateral
				var flank := left if (target - center).cross(head - center) < 0.0 else right
				flank.append(next)
		frontier = []
		for flank in [left, right]:
			flank.sort_custom(func(a, b): return a.score < b.score)
			frontier.append_array(flank.slice(0, COVER_WIDTH))
		if frontier.is_empty():
			break
	if not result.is_empty():
		return {"moves": result, "distance": nearest, "attack": true, "end": destination}
	return clear_lane if inset.is_empty() else inset


func _cover_strike(at: Vector2, heading: int, pose: Dictionary, target: Vector2,
		cover: CollisionPolygon2D, pressure: bool) -> bool:
	var world: Transform2D = stride._world(at, 0.0)
	var skills = stride.room.skills
	if skills.cover_after_step(world, heading, pose, target, cover):
		return true
	return pressure and not skills.flank_claw(world, heading, world * ART.sections_from_pose(pose), target).is_empty()


func covered_stop(node: Dictionary, target: Vector2, cover: CollisionPolygon2D, pressure := false) -> Dictionary:
	var stop := ART.motion_key("stop", node.dir, stride._phase_suffix(node.phase))
	var last := ART.motion_count(stop) - 1
	var at: Vector2 = node.at
	for i in last:
		at += ART.motion_delta(stop, i) * stride.pixel_scale
	var pose_at := ART.motion_pose(stop, last)
	if not _cover_strike(at, node.dir, pose_at, target, cover, pressure):
		return {}
	if not stride._preflight(stop, 0, last, node.at):
		return {}
	return {"clip": stop, "distance": at.distance_to(node.at)}


func _node_key(node: Dictionary) -> Vector4i:
	var at: Vector2 = node.at
	return Vector4i(roundi(at.x / 5.0), roundi(at.y / 5.0), node.dir, node.phase)


func turn_approach(budget: Callable, at: Vector2, heading: int, phase: int, target: Vector2, tried: Array) -> Dictionary:
	var initial := {"at": at, "dir": heading, "phase": phase, "moves": [], "cost": 0.0}
	var frontier := [initial]
	var seen := {_node_key(initial): true}
	var checked := {}
	for depth in 5:
		var next_level: Array[Dictionary] = []
		for node: Dictionary in frontier:
			for move: String in ["forward", "left", "right", "back", "settle"]:
				if not await budget.call():
					return {}
				var next := await _append(node, move, false, checked, budget)
				if next.is_empty():
					continue
				var end_key := _node_key(next)
				if seen.has(end_key):
					continue
				seen[end_key] = true
				var world: Transform2D = stride._world(next.at, 0.0)
				var pose_at := ART.motion_pose(ART.motion_key("walk", next.dir), next.phase)
				var head := world * ART.socket(pose_at.head_ground)
				var desired: int = stride._sector(target - head)
				var inset: float = absf(stride.room.second.to_local(next.at).y)
				next.cost = float(node.cost) + Vector2(node.at).distance_to(next.at)
				if next.cost > TURN_APPROACH_DISTANCE:
					continue
				var compare: float = next.cost + inset * 0.4
				if not await budget.call():
					return {}
				var aim := absf(Vector2.from_angle(next.dir * TAU / 8.0).angle_to(head.direction_to(target)))
				if end_key not in tried:
					if next.dir != heading and aim <= TAU / 16.0:
						return {"moves": next.moves, "end": end_key}
					if stride.room.skills.melee_after_step(world, next.dir, pose_at, (depth + 1) * 0.55):
						return {"moves": next.moves, "end": end_key}
					if next.phase == 0 and await _compact_fits(next.at, next.dir, desired, budget):
						return {"moves": next.moves, "end": end_key}
				next.score = compare + head.distance_to(target) * 0.35 + aim * 10.0
				next_level.append(next)
		next_level.sort_custom(func(a, b): return a.score < b.score)
		frontier = next_level.slice(0, 8)
		if frontier.is_empty():
			break
	return {}


func _compact_fits(at: Vector2, heading: int, wanted: int, budget: Callable) -> bool:
	for clip: String in ART.compact_choices(heading, wanted):
		if stride._known_turn_blocked(clip, at):
			continue
		var last := ART.motion_pose(clip, ART.motion_count(clip) - 1)
		if not stride.stance_fits(last, stride._world(at, 0.0)):
			continue
		var clear := true
		for frame in range(1, ART.motion_count(clip)):
			if not await budget.call():
				return false
			if not stride._edge_clear(clip, frame - 1, frame, at, at):
				clear = false
				break
		if clear:
			return true
	return false


func _progress(node: Dictionary, target: Vector2) -> Dictionary:
	var head: Vector2 = stride._world(node.at, 0.0) * ART.socket(ART.data("idle", node.dir, 0).head_ground)
	var forward := Vector2.from_angle(float(node.dir) * TAU / 8.0)
	return {"distance": head.distance_to(target), "angle": absf(forward.angle_to(head.direction_to(target))),
		"clear": stride.room.combat.cast_wall(head, target).is_empty()}


func _pursue(state: Dictionary, target: Vector2, goal_distance: float, checked: Dictionary, budget: Callable) -> Dictionary:
	var best := state
	var distance: float = Vector2(state.at).distance_to(target)
	for i in PURSUIT_STEPS:
		if not await budget.call():
			return best
		var next := await _append(state, "forward", false, checked, budget)
		if next.is_empty():
			break
		state = next
		var closer: float = Vector2(state.at).distance_to(target)
		if closer < distance:
			best = state
			distance = closer
			if distance <= goal_distance:
				break
	return best


func _append(state: Dictionary, move: String, trace_footing: bool, checked: Dictionary, budget: Callable) -> Dictionary:
	var key := [state.at, state.dir, state.phase, move]
	if not checked.has(key):
		var definition := _move_path(state.at, state.dir, state.phase, move, trace_footing)
		var result := {}
		if not definition.is_empty():
			result = definition.result
			for cell: Array in definition.edges:
				if not await budget.call():
					return {}
				if not stride._edge_clear(cell[0], cell[1], cell[2], cell[3], cell[4]):
					result = {}
					break
		checked[key] = result
	var next: Dictionary = checked[key].duplicate()
	if not next.is_empty():
		next.moves = state.moves.duplicate()
		next.moves.append({"move": move, "dir": state.dir, "phase": state.phase})
	return next


func next_move(at: Vector2, heading: int, phase: int, move: String, trace_footing := false) -> Dictionary:
	var definition := _move_path(at, heading, phase, move, trace_footing)
	if definition.is_empty():
		return {}
	for cell: Array in definition.edges:
		if not stride._edge_clear(cell[0], cell[1], cell[2], cell[3], cell[4]):
			return {}
	return definition.result


func _move_path(at: Vector2, heading: int, phase: int, move: String, trace_footing: bool) -> Dictionary:
	var edges: Array[Array] = []
	if move == "settle":
		if phase == 0 or not stride.stance_fits(ART.data("idle", heading, 0), stride._world(at, 0.0)):
			return {}
		var stop := ART.motion_key("stop", heading, "_17")
		var start := ART.motion_key("start", heading, "_01")
		_append_clip(edges, stop, at)
		_append_clip(edges, start, at)
		return {"edges": edges, "result": {"at": at, "dir": heading, "phase": 0, "clip": stop, "start": start}}
	if move in ["back", "forward"]:
		var key := ART.motion_key("walk", heading)
		var sign_of_step := -1 if move == "back" else 1
		var touchdowns: Array[Dictionary] = []
		var planted := true
		for i in HALF:
			var before := posmod(phase + i * sign_of_step, 32)
			var after := posmod(before + sign_of_step, 32)
			var offset := ART.motion_delta(key, after if move == "back" else before) * float(sign_of_step)
			var goal: Vector2 = at + offset * stride.pixel_scale
			edges.append([key, before, after, at, goal])
			at = goal
			if trace_footing and i < HALF - 1:
				var pose_at := ART.motion_pose(key, after)
				var settled: bool = pose_at.left.planted and pose_at.right.planted
				if settled and not planted:
					touchdowns.append({"at": at, "pose": pose_at})
				planted = settled
		return {"edges": edges, "result": {"at": at, "dir": heading,
			"phase": HALF - phase, "clip": key, "touchdowns": touchdowns}}
	if phase != 0:
		return {}
	var side := -1 if move == "left" else 1
	var next := posmod(heading + side, 8)
	var key := ART.motion_key("turn", heading, "_" + ART.DIRECTIONS[next])
	var last := ART.motion_count(key) - 1
	if stride._known_turn_blocked(key, at):
		return {}
	_append_clip(edges, key, at)
	at += ART.socket(ART.motion_pose(key, last).root_offset) * stride.pixel_scale
	return {"edges": edges, "result": {"at": at, "dir": next, "phase": 0, "clip": key, "side": side}}


func _append_clip(edges: Array[Array], clip: String, at: Vector2) -> void:
	for frame in range(ART.motion_count(clip) - 1):
		var goal: Vector2 = at + ART.motion_delta(clip, frame) * stride.pixel_scale
		edges.append([clip, frame, frame + 1, at, goal])
		at = goal
