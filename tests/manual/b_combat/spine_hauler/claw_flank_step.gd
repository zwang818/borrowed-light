extends RefCounted

const ART := preload("claw_stride_art.gd")
const STEP_LENGTH := 22.0
const STEP_FRAMES := 6
const STEP_TIME := 1.0 / 30.0
const LIFT := 30.0
const SEARCH_RADIUS := STEP_LENGTH * 7.0
const SEARCH_BUDGET_USEC := 2500

var stride


func chase_step(pose: Dictionary, target: Vector2, valid: Callable, release_side: int) -> Dictionary:
	var budget := {"until": Time.get_ticks_usec() + SEARCH_BUDGET_USEC, "valid": valid}
	if release_side >= 0:
		var baked := await _rim_step(pose, release_side, budget)
		if not baked.is_empty():
			return baked
	var start: Vector2 = stride.origin
	var head: Vector2 = stride._head()
	var forward := head.direction_to(target)
	if release_side < 0 and head.distance_to(target) < stride.PRESSURE_STOP_DISTANCE:
		forward = -forward
	var towards_center: Vector2 = stride.room.second.global_transform.y * -signf(stride.room.second.to_local(start).y)
	var preferred := 1.0 if forward.orthogonal().dot(towards_center) >= 0.0 else -1.0
	var angles := [0.0, PI / 4.0, -PI / 4.0, PI / 3.0, -PI / 3.0]
	if release_side >= 0:
		angles.append_array([PI / 2.0, -PI / 2.0, PI * 0.75, -PI * 0.75, PI])
	var lengths := [STEP_LENGTH, 14.0, 9.0]
	if release_side >= 0:
		lengths = [STEP_LENGTH]
	elif stride.held_footing:
		lengths.reverse()
	for length: float in lengths:
		for angle: float in angles:
			var end := start + forward.rotated(preferred * angle) * length
			if release_side < 0 and (end - start).dot(forward) < 4.0:
				continue
			if not await _budget_ready(budget):
				return {}
			var world: Transform2D = stride._world(end, 0.0)
			if not stride.stance_fits(pose, world):
				continue
			var cells := await _step(pose, start, end, int(angle * preferred < 0.0), budget, release_side)
			if not cells.is_empty():
				var landings := PackedVector2Array([end])
				if release_side < 0 and head.distance_to(target) > stride.PRESSURE_STOP_DISTANCE + 38.0:
					var delta := end - start
					var body := ART.sections_from_pose(pose)
					for pair in [2, 3]:
						var at: Vector2 = start + delta * pair
						var future: Transform2D = stride._world(at, 0.0)
						var previous: Transform2D = stride._world(landings[-1], 0.0)
						if not stride.stance_fits(pose, future) or not stride.terrain.first_body_wall(previous * body, future * body).is_empty():
							break
						landings.append(at)
				return {"cells": cells, "landings": landings, "leading": int(cells[0].lift[1] > 0.0),
					"chase": true, "release_side": release_side, "end": Vector4i(roundi(end.x / 5.0),
					roundi(end.y / 5.0), stride.direction, 0), "side": int(angle > 0.0)}
	return {}


func _rim_step(pose: Dictionary, side: int, budget: Dictionary) -> Dictionary:
	var heading: int = stride.direction
	var key: String = ART.DIRECTIONS[heading] + ("_L" if side == 0 else "_R")
	var frames: Array = ART.RIM.data.clips[key]
	var initial: Vector2 = stride.origin
	for hand in 2:
		var tips := ART.tips(pose, hand)
		var reference := ART.tips(frames[0], hand)
		for tooth in tips.size():
			if tips[tooth].distance_to(reference[tooth]) > 0.05:
				return {}
	var cells: Array[Dictionary] = []
	var previous := still(initial)
	for index in range(1, frames.size()):
		if not await _budget_ready(budget):
			return {}
		var frame: Dictionary = frames[index].duplicate()
		# Keep the existing head and tail collision sockets at the shared walk pose.
		for part: String in ["head", "head_ground", "rear_segments"]:
			frame[part] = pose[part]
		var cell := still(initial + ART.socket(frame.shift) * stride.pixel_scale)
		cell.pose = frame
		cell.clip = key
		cell.index = index
		for hand in 2:
			cell.lift[hand] = float(frame[ART.SIDES[hand]].lift_px) * stride.pixel_scale
		if not edge_clear(pose, previous, cell, side):
			return {}
		cells.append(cell)
		previous = cell
	var end: Vector2 = previous.at
	return {"cells": cells, "chase": true, "release_side": side, "clip": key, "side": side,
		"end": Vector4i(roundi(end.x / 5.0), roundi(end.y / 5.0), heading, 0)}


func find(cover: CollisionPolygon2D, target: Vector2, failed: Array[Vector4i], last_side := -1,
		pose := {}, valid := Callable(), validate_all := false) -> Dictionary:
	var budget := {"until": Time.get_ticks_usec() + SEARCH_BUDGET_USEC, "valid": valid}
	var origin: Vector2 = stride.origin
	var heading: int = stride.direction
	if pose.is_empty():
		pose = ART.data("idle", heading, 0)
	var center: Vector2 = stride.room._valve_center(cover) if cover != null else stride._head()
	var across := center.direction_to(target).orthogonal()
	var skills = stride.room.skills
	var head: Vector2 = stride._world(origin, 0.0) * ART.socket(pose.head_ground)
	var candidates: Array[Dictionary] = []
	for offset: Vector2 in _reachable_offsets(skills, heading, target - origin, pose):
		var at := origin + offset
		var key := Vector4i(roundi(at.x / 5.0), roundi(at.y / 5.0), heading, 0)
		if key in failed:
			continue
		var side := int(across.dot(head + offset - center) > 0.0)
		candidates.append({"at": at, "end": key, "side": side, "cost": offset.length_squared()})
	# Exhaust the alternate side first after an obstruction. On a fresh route
	# the first reachable landing in distance order is already the best one.
	candidates.sort_custom(func(a, b):
		if last_side >= 0 and a.side != b.side:
			return a.side != last_side
		return a.cost < b.cost)
	var spread: Array[Dictionary] = []
	var nearby: Array[Dictionary] = []
	var buckets := {}
	for cell in candidates:
		var at: Vector2 = cell.at - origin
		var bucket := Vector3i(floori(at.x / 12.0), floori(at.y / 12.0), cell.side)
		if buckets.has(bucket):
			nearby.append(cell)
		else:
			buckets[bucket] = true
			spread.append(cell)
	spread.append_array(nearby)
	var attempts := [0, 0]
	var sections := ART.sections_from_pose(pose)
	var left_toes := ART.tips(pose, 0)
	var right_toes := ART.tips(pose, 1)
	for cell: Dictionary in spread:
		if not await _budget_ready(budget):
			return {}
		if attempts[cell.side] >= 8:
			continue
		var world: Transform2D = stride._world(cell.at, 0.0)
		if not stride.stance_fits(pose, world):
			continue
		var body := world * sections
		var ordinary: Dictionary = skills._claw_plan(world, heading, body, target,
			world * left_toes, world * right_toes)
		if not await _budget_ready(budget):
			return {}
		if ordinary.is_empty():
			var crossing: CollisionPolygon2D = cover if cover != null else skills.valve_sweep.only_valve(skills.space, body[0], target)
			if crossing == null or not skills.cover_after_step(world, heading, pose, target, crossing):
				continue
		attempts[cell.side] += 1
		var path := await _route(pose, origin, cell.at, across, budget, validate_all)
		if not path.is_empty():
			cell.merge(path)
			return cell
	# At the rim the only reachable tooth arc can be on the far side of the
	# deck. Work around the corner to a clear facing lane before reselecting.
	if cover == null or stride.room.combat.cast_wall(head, target).is_empty():
		return {}
	var axis := Vector2.from_angle(heading * TAU / 8.0)
	var lanes: Array[Dictionary] = []
	for reach: float in [18.0, 36.0, 54.0, 72.0, 90.0, 108.0, 126.0]:
		for direction in 16:
			var offset := Vector2.from_angle(direction * TAU / 16.0) * reach
			var front := head + offset
			var distance := front.distance_to(target)
			if axis.dot(front.direction_to(target)) < 0.25 or distance > 285.0:
				continue
			if absf(across.dot(offset)) < 14.0 or distance > head.distance_to(target) + 12.0:
				continue
			var world: Transform2D = stride._world(origin + offset, 0.0)
			var key := Vector4i(roundi(world.origin.x / 5.0), roundi(world.origin.y / 5.0), heading, 0)
			if key in failed or not stride.room.combat.cast_wall(front, target).is_empty():
				continue
			if not stride.stance_fits(pose, world):
				continue
			var side := int(across.dot(front - center) > 0.0)
			var error := absf(axis.angle_to(front.direction_to(target)))
			lanes.append({"at": world.origin, "end": key, "side": side,
				"cost": reach + distance * 0.3 + 24.0 * error + (130.0 if side == last_side else 0.0), "opens_lane": true})
		if not await _budget_ready(budget):
			return {}
	lanes.sort_custom(func(a, b): return a.cost < b.cost)
	for lane: Dictionary in lanes:
		var path := await _route(pose, origin, lane.at, across, budget, validate_all)
		if not path.is_empty():
			lane.merge(path)
			return lane
		if not await _budget_ready(budget):
			return {}
	return {}


func _budget_ready(budget: Dictionary) -> bool:
	var valid: Callable = budget.valid
	if not valid.is_valid():
		return true
	if Time.get_ticks_usec() >= int(budget.until):
		await stride.get_tree().physics_frame
		budget.until = Time.get_ticks_usec() + int(budget.get("slice_usec", SEARCH_BUDGET_USEC))
	return valid.call()


# Only root offsets near an active tooth sweep can land a hit. Translate
# each low segment into root space once, then enumerate its nearby cells.
func _reachable_offsets(skills, heading: int, target: Vector2, pose: Dictionary) -> Array:
	const GRID := 6.0
	var half_span := floori(SEARCH_RADIUS / GRID)
	var cells := {}
	var world: Transform2D = stride._world(Vector2.ZERO, 0.0)
	var scale := world.x.length()
	for side in [0, 1, -1]:
		var over_valve: bool = side == -1
		var attack = skills.valve_sweep if over_valve else skills.claw_sweep
		var setup: Dictionary = {"world": world, "heading": heading} if over_valve else skills.claw_setup(world,
			heading, side, world * ART.tips(pose, 1 - side))
		if setup.is_empty():
			continue
		var strike: Transform2D = setup.world
		var view: int = setup.heading
		var hand: int = setup.get("side", side)
		var first: int = attack.FIRST_HIT
		var last: int = attack.LAST_HIT
		var radius: float = attack.TOOTH_RADIUS * scale + stride.room.combat.player_radius + 0.1
		var previous: PackedVector3Array = attack.right_arm(view, first - 1) if over_valve else attack.authored(skills.assets, view, first - 1, hand)
		for frame in range(first, last + 1):
			var next: PackedVector3Array = attack.right_arm(view, frame) if over_valve else attack.authored(skills.assets, view, frame, hand)
			for toe in 3:
				var a := previous[toe] * scale
				var b := next[toe] * scale
				var hit_window: Vector2 = skills.space.contact_height_window(a.z, b.z, attack.HURT_HEIGHT)
				if hit_window.x > hit_window.y:
					continue
				var start := target - strike * Vector2(previous[toe].x, previous[toe].y)
				var end := target - strike * Vector2(next[toe].x, next[toe].y)
				var region := Rect2(start.lerp(end, hit_window.x), Vector2.ZERO).expand(start.lerp(end, hit_window.y)).grow(radius)
				for x in range(maxi(-half_span, ceili(region.position.x / GRID)), mini(half_span, floori(region.end.x / GRID)) + 1):
					for y in range(maxi(-half_span, ceili(region.position.y / GRID)), mini(half_span, floori(region.end.y / GRID)) + 1):
						var offset := Vector2(x, y) * GRID
						if offset.length_squared() >= 81.0 and offset.length_squared() <= SEARCH_RADIUS * SEARCH_RADIUS:
							cells[offset] = true
			previous = next
	return cells.keys()


func _route(pose: Dictionary, at: Vector2, goal: Vector2, across: Vector2, budget: Dictionary,
		validate_all: bool) -> Dictionary:
	for bend: float in [0.0, 12.0, -12.0, 24.0, -24.0]:
		var waypoints := PackedVector2Array([goal])
		if bend != 0.0:
			waypoints.insert(0, at.lerp(goal, 0.45) + across * bend)
		var landings := PackedVector2Array()
		var from := at
		var shape := ART.sections_from_pose(pose)
		for to in waypoints:
			var first: Transform2D = stride._world(from, 0.0)
			var last: Transform2D = stride._world(to, 0.0)
			if not stride.terrain.first_body_wall(first * shape, last * shape).is_empty():
				landings.clear()
				break
			var segments := maxi(1, ceili(from.distance_to(to) / STEP_LENGTH))
			var start := from
			for i in range(1, segments + 1):
				var finish := start.lerp(to, float(i) / segments)
				if not await _budget_ready(budget):
					return {}
				if not stride.stance_fits(pose, stride._world(finish, 0.0)):
					landings.clear()
					break
				landings.append(finish)
				from = finish
			if landings.is_empty():
				break
		if landings.is_empty():
			continue
		var step := await _step(pose, at, landings[0], 0, budget)
		if step.is_empty():
			continue
		var leading := int(step[0].lift[1] > 0.0)
		if not validate_all:
			return {"cells": step, "landings": landings, "leading": leading}
		for i in range(1, landings.size()):
			var segment := await _step(pose, landings[i - 1], landings[i], leading, budget)
			if segment.is_empty():
				step.clear()
				break
			leading = int(segment[0].lift[1] > 0.0)
			step.append_array(segment)
		if not step.is_empty():
			return {"cells": step}
	return {}


func continue_route(pose: Dictionary, landings: PackedVector2Array, leading: int, valid: Callable,
		accept: Callable, lift_scale := 1.0) -> bool:
	await stride.get_tree().physics_frame
	var budget := {"until": Time.get_ticks_usec() + SEARCH_BUDGET_USEC, "valid": valid}
	for i in range(1, landings.size()):
		var cells := await _step(pose, landings[i - 1], landings[i], leading, budget, -1, false, lift_scale)
		if cells.is_empty() or not valid.call():
			return false
		accept.call(cells)
		leading = int(cells[0].lift[1] > 0.0)
		# The next step is ready. Give physics an update before preparing another.
		await stride.get_tree().physics_frame
		budget.until = Time.get_ticks_usec() + SEARCH_BUDGET_USEC
	return valid.call()


func _step(pose: Dictionary, from: Vector2, to: Vector2, leading: int, budget: Dictionary,
		release_side := -1, lead_only := false, lift_scale := 1.0) -> Array[Dictionary]:
	for side: int in ([release_side] if release_side >= 0 else [leading, 1 - leading]):
		var cells := await step_half(pose, from, to, side, 0, still(from), budget, release_side, lift_scale)
		if cells.is_empty():
			continue
		if lead_only:
			return cells
		var landing := await step_half(pose, from, to, side, 1, cells[-1], budget, release_side, lift_scale)
		if not landing.is_empty():
			cells.append_array(landing)
			return cells
	return []


func step_half(pose: Dictionary, from: Vector2, to: Vector2, side: int, phase: int,
		previous: Dictionary, budget: Dictionary, release_side := -1, lift_scale := 1.0) -> Array[Dictionary]:
	var lift := LIFT if release_side >= 0 else minf(LIFT, from.distance_to(to) * 0.58 + 11.0) * lift_scale
	var cells: Array[Dictionary] = []
	for i in range(1, STEP_FRAMES + 1):
		if not await _budget_ready(budget):
			return []
		var progress := float(i) / STEP_FRAMES
		var eased := smoothstep(0.0, 1.0, progress)
		var root := from.lerp(to, (phase + progress) * 0.5)
		if release_side >= 0:
			root = from if phase == 0 else from.lerp(to, eased)
		var next := still(root)
		var airborne := side if phase == 0 else 1 - side
		next.offsets[side] = (from.lerp(to, eased) if phase == 0 else to) - root
		next.offsets[1 - side] = (from if phase == 0 else from.lerp(to, eased)) - root
		if i < STEP_FRAMES:
			next.lift[airborne] = sin(progress * PI) * lift
		if phase == 0 and release_side >= 0:
			# Lift clear at the old contact before moving the claw inward.
			next.offsets[side] = (to - from) * smoothstep(0.33, 0.78, progress)
			next.lift[side] = 40.0 * minf(smoothstep(0.0, 0.33, progress), 1.0 - smoothstep(0.78, 1.0, progress))
		if release_side < 0:
			next.pose = pose if phase == 1 and i == STEP_FRAMES else _step_pose(pose, next)
			if next.pose.is_empty():
				return []
		if not edge_clear(pose, previous, next, release_side):
			return []
		cells.append(next)
		previous = next
	return cells


func _step_pose(base: Dictionary, cell: Dictionary) -> Dictionary:
	var pose := base.duplicate()
	for side in 2:
		var name: String = ART.SIDES[side]
		var hand: Dictionary = base[name].duplicate()
		var floor_offset: Vector2 = cell.offsets[side] / stride.pixel_scale
		var offset: Vector2 = floor_offset + Vector2.UP * (float(cell.lift[side]) / stride.pixel_scale)
		var shoulder := ART.socket(hand.shoulder)
		var elbow := ART.socket(hand.elbow)
		var wrist := ART.socket(hand.wrist)
		var goal := wrist + offset
		var upper := shoulder.distance_to(elbow)
		var fore := elbow.distance_to(wrist)
		var along := shoulder.distance_to(goal)
		if along < absf(upper - fore) or along > upper + fore or along < 0.001:
			return {}
		var axis := shoulder.direction_to(goal)
		var projection := (upper * upper - fore * fore + along * along) / (2.0 * along)
		var height := sqrt(maxf(0.0, upper * upper - projection * projection))
		var bend := 1.0 if (wrist - shoulder).cross(elbow - shoulder) >= 0.0 else -1.0
		var joint := shoulder + axis * projection + Vector2(-axis.y, axis.x) * (height * bend)
		hand.elbow = [joint.x, joint.y]
		hand.wrist = [goal.x, goal.y]
		hand.tips = _shift_sockets(base[name].tips, offset)
		hand.knuckles = _shift_sockets(base[name].knuckles, offset)
		hand.ground_tips = _shift_sockets(base[name].get("ground_tips", base[name].tips), floor_offset)
		hand.planted = cell.lift[side] <= 0.0
		pose[name] = hand
	return pose


func _shift_sockets(sockets: Array, offset: Vector2) -> Array:
	var result := []
	for socket in sockets:
		var at := ART.socket(socket) + offset
		result.append([at.x, at.y])
	return result


func still(at: Vector2) -> Dictionary:
	return {"at": at, "offsets": [Vector2.ZERO, Vector2.ZERO], "lift": [0.0, 0.0]}


func edge_clear(pose: Dictionary, previous: Dictionary, next: Dictionary, release_side := -1) -> bool:
	var start: Transform2D = stride._world(previous.at, 0.0)
	var finish: Transform2D = stride._world(next.at, 0.0)
	var floor = stride.terrain
	var before: Dictionary = previous.get("pose", pose)
	var after: Dictionary = next.get("pose", pose)
	var front := PackedVector3Array() if next.has("clip") else _front_volume(pose, finish.x.length())
	if not start.origin.is_equal_approx(finish.origin):
		var body := finish * ART.sections_from_pose(after)
		if not stride._hull_fits(body, true) or not floor.first_body_wall(start * ART.sections_from_pose(before), body).is_empty():
			return false
	for side in 2:
		if next.lift[side] == 0.0:
			var planted := finish
			if not next.has("pose"):
				planted.origin += Vector2(next.offsets[side])
			if not stride._feet_fit(planted * ART.tips(after, side), finish.origin):
				return false
		var name: String = ART.SIDES[side]
		var a: PackedVector3Array = stride.footing_recovery._foot_probes(before[name], start)
		var b: PackedVector3Array = stride.footing_recovery._foot_probes(after[name], finish)
		for i in a.size():
			var weight := 1.0 - clampf(float(i - 4) * 0.25, 0.0, 1.0)
			var old := Vector3(previous.offsets[side].x, previous.offsets[side].y, previous.lift[side]) * weight
			var shift := Vector3(next.offsets[side].x, next.offsets[side].y, next.lift[side]) * weight
			var p := a[i] if previous.has("pose") else a[i] + old
			var q := b[i] if next.has("pose") else b[i] + shift
			var radius: float = stride.tip_radius if i < 3 else stride.palm_radius
			if not front.is_empty() and i <= 6:
				var from := p - Vector3(start.origin.x, start.origin.y, 0.0)
				var to := q - Vector3(finish.origin.x, finish.origin.y, 0.0)
				if not _front_clear(from, to, front, radius + 5.0 * finish.x.length()):
					return false
			if p.is_equal_approx(q):
				continue
			var withdrawing: bool = side == release_side and next.lift[side] > previous.lift[side]
			if not floor.claw_wall(p, q, radius, 1.0, withdrawing, null, true, true).is_empty():
				return false
	return true


func _front_volume(pose: Dictionary, scale: float) -> PackedVector3Array:
	var face := ART.face_anchors(pose)
	var head_floor := ART.socket(pose.head_ground)
	var head_z := head_floor.y - face[1].y
	var mouth_z := head_z + ART.MOUTH_RISE
	return PackedVector3Array([Vector3(head_floor.x, head_floor.y, head_z) * scale,
		Vector3(face[2].x, face[2].y + mouth_z, mouth_z) * scale])


func _front_clear(from: Vector3, to: Vector3, front: PackedVector3Array, radius: float) -> bool:
	if from.is_equal_approx(to):
		return true
	# These are deck X/Y and height, not screen points. The far claw can
	# safely pass behind the head on screen. Let an existing contact retreat.
	var initial := from.distance_to(Geometry3D.get_closest_point_to_segment(from, front[0], front[1]))
	var closest := Geometry3D.get_closest_points_between_segments(from, to, front[0], front[1])
	return closest[0].distance_to(closest[1]) + 0.1 >= minf(radius, initial)
