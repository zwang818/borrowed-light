extends RefCounted

const BLADE := preload("second_claw_sweep.gd")

const ART := preload("claw_stride_art.gd")
const PACK := preload("art/second_encounter/skills/valve_sweep/frames.json")
const ROOT := "res://tests/manual/b_combat/spine_hauler/art/second_encounter/skills/valve_sweep/"
const FIRST_HIT := 24
const LAST_HIT := 32
const LAST := 48
const FRAME_TIME := 1.0 / 24.0
const TOOTH_RADIUS := 2.4
const HURT_HEIGHT := 34.0
const LOW_VALVE_HEIGHT := 24.0
# The atlas camera projects one Blender unit of lift to 10.63 vertical
# source pixels. Opposite views recover the height of unlabelled joints.
const LIFT_PIXELS := 10.63
const RAW_FLOOR_Y := 192.55

var textures := {}
var poses := {}
var probes := {}


func pivot() -> Vector2:
	return ART.socket(PACK.data.pivot)


func cell(frame: int) -> Rect2:
	var size := ART.socket(PACK.data.cell)
	var index := frame - 1
	var columns := int(PACK.data.columns)
	return Rect2(Vector2(index % columns, floori(float(index) / columns)) * size, size)


func sheet(heading: int) -> Texture2D:
	if not textures.has(heading):
		textures[heading] = load(ROOT + ART.DIRECTIONS[heading] + ".png")
	return textures[heading]


func _raw(heading: int, frame: int) -> Dictionary:
	return PACK.data.clips[ART.DIRECTIONS[heading]].frames[frame - 1]


func _local(point: Array) -> Vector2:
	return ART.socket(point) - ART.socket(PACK.data.crop_origin) - pivot()


func _pair(point: Vector2) -> Array:
	return [point.x, point.y]


func pose(heading: int, frame: int) -> Dictionary:
	var key := Vector2i(heading, frame)
	if poses.has(key):
		return poses[key]
	# The supplied F1/F48 and idle have the same pelvis, head and rear
	# sections. The new pack animates the arm sockets around that chassis.
	var result := ART.data("idle", heading, 0).duplicate()
	var source := _raw(heading, frame)
	for side: String in ART.SIDES:
		var hand: Dictionary = result[side].duplicate()
		var raw: Dictionary = source.support if side == "left" else source.sweep
		hand.wrist = _pair(_local(raw.wrist))
		hand.elbow = _pair(_local(raw.elbow))
		hand.tips = []
		hand.knuckles = []
		for point: Array in raw.tips:
			var tip := _local(point)
			hand.tips.append(_pair(tip))
			hand.knuckles.append(_pair(tip.lerp(_local(raw.palm), 0.56)))
		hand.planted = side == "left" or frame in [1, LAST]
		result[side] = hand
	poses[key] = result
	return result


func _raised(screen: Vector2, height: float) -> Vector3:
	return Vector3(screen.x, screen.y + height, height)


func _joint(hand: Dictionary, opposite: Dictionary, name: String) -> Vector3:
	var point: Array = hand[name]
	var height := maxf(0.0, RAW_FLOOR_Y - (float(point[1]) + float(opposite[name][1])) * 0.5)
	return _raised(_local(point), height)


func right_arm(heading: int, frame: int) -> PackedVector3Array:
	var key := Vector2i(heading, frame)
	if probes.has(key):
		return probes[key]
	var hand: Dictionary = _raw(heading, frame).sweep
	var opposite: Dictionary = _raw(posmod(heading + 4, 8), frame).sweep
	var result := PackedVector3Array()
	for i in 3:
		result.append(_raised(_local(hand.tips[i]), float(hand.tip_z[i]) * LIFT_PIXELS))
	var palm := _joint(hand, opposite, "palm")
	var wrist := _joint(hand, opposite, "wrist")
	var elbow := _joint(hand, opposite, "elbow")
	for i in 3:
		result.append(result[i].lerp(palm, 0.54))
	result.append(palm)
	result.append(palm.lerp(wrist, 0.5))
	result.append(wrist)
	for i in range(1, 9):
		result.append(wrist.lerp(elbow, i / 8.0))
	probes[key] = result
	return result


func world_probe(point: Vector3, world: Transform2D) -> Vector3:
	var at := world * Vector2(point.x, point.y)
	return Vector3(at.x, at.y, point.z * world.x.length())


func _radius(index: int, scale: float) -> float:
	return (TOOTH_RADIUS if index < 3 else 3.8 if index < 9 else 4.2) * scale


func _thickness(index: int, scale: float) -> float:
	return (1.35 if index < 3 else 2.7) * scale


func _foot(point: Vector3) -> Vector2:
	return Vector2(point.x, point.y)


func _contact(space, a: Vector3, b: Vector3, radius: float, feet: Vector2, prior_feet: Vector2) -> float:
	var window: Vector2 = space.contact_height_window(a.z, b.z, HURT_HEIGHT)
	if window.x > window.y:
		return INF
	var from := _foot(a) + feet - prior_feet
	var fraction: float = space.contact_fraction(from.lerp(_foot(b), window.x),
		from.lerp(_foot(b), window.y), radius, feet)
	return lerpf(window.x, window.y, fraction) if fraction >= 0.0 else INF


func sweep(space, heading: int, next: int, world: Transform2D, feet := Vector2.INF,
		prior_feet := Vector2.INF, valve: CollisionPolygon2D = null) -> Dictionary:
	var previous := right_arm(heading, next - 1)
	var current := right_arm(heading, next)
	var scale := world.x.length()
	var wall := {}
	var hit_time := INF
	var point := Vector2.INF
	for i in previous.size():
		var a := world_probe(previous[i], world)
		var b := world_probe(current[i], world)
		var radius := _radius(i, scale)
		var hit: Dictionary = space.claw_wall(a, b, radius, _thickness(i, scale), false, valve)
		if not hit.is_empty() and (wall.is_empty() or hit.fraction < wall.fraction):
			wall = hit
			wall.part = "tooth" if i < 3 else "palm" if i < 8 else "wrist" if i == 8 else "forearm"
			wall.height = lerpf(a.z, b.z, hit.fraction)
		if i < 3 and feet.is_finite() and next >= FIRST_HIT and next <= LAST_HIT:
			var t := _contact(space, a, b, radius, feet, prior_feet if prior_feet.is_finite() else feet)
			if t < hit_time:
				hit_time = t
				var tooth := a.lerp(b, t)
				point = Vector2(tooth.x, tooth.y - tooth.z)
	return {"wall": wall, "player": hit_time, "point": point}


func reaches(space, heading: int, world: Transform2D, feet: Vector2) -> bool:
	for next in range(FIRST_HIT, LAST_HIT + 1):
		for i in 3:
			var a := world_probe(right_arm(heading, next - 1)[i], world)
			var b := world_probe(right_arm(heading, next)[i], world)
			if _contact(space, a, b, _radius(i, world.x.length()), feet, feet) < INF:
				return true
	return false


func low_valve_on_line(space, head: Vector2, feet: Vector2) -> CollisionPolygon2D:
	var cover: CollisionPolygon2D = space.first_cover(head, feet)
	return cover if cover != null and space._claw_cover_geometry(cover).height <= LOW_VALVE_HEIGHT else null


func only_valve(space, head: Vector2, feet: Vector2) -> CollisionPolygon2D:
	var cover := low_valve_on_line(space, head, feet)
	if cover == null:
		return null
	var excluded: Array[RID] = [cover.get_parent().get_rid()]
	var ray := PhysicsRayQueryParameters2D.create(head, feet, 1, excluded)
	ray.hit_from_inside = true
	var state: PhysicsDirectSpaceState2D = space.room.get_world_2d().direct_space_state
	return cover if state.intersect_ray(ray).is_empty() else null


func plan(space, heading: int, world: Transform2D, body: PackedVector2Array,
		feet: Vector2, pins: PackedVector2Array = PackedVector2Array(), rejection: Dictionary = {},
		right_pins: PackedVector2Array = PackedVector2Array()) -> Dictionary:
	var stride = space.room.stride
	var valve := only_valve(space, body[0], feet)
	if valve == null:
		var cover: CollisionPolygon2D = space.first_cover(body[0], feet)
		if cover == null:
			return _reject(rejection, "cover_line")
		if space._claw_cover_geometry(cover).height > LOW_VALVE_HEIGHT:
			return _reject(rejection, "high_cover")
		return _reject(rejection, "second_obstacle")
	var first := pose(heading, 1)
	var brace := world * ART.tips(first, 0)
	var entry := world.origin
	if not pins.is_empty():
		world.origin += pins[1] - brace[1]
		brace = world * ART.tips(first, 0)
		for i in 3:
			if brace[i].distance_to(pins[i]) > world.x.length():
				return _reject(rejection, "support_anchor", {"frame": 1, "part": "left_tooth"})
	if world.origin.distance_to(entry) > 5.0:
		return _reject(rejection, "handoff_offset", {"frame": 1, "part": "left_plant", "height": 0.0,
			"offset": world.origin - entry})
	if not reaches(space, heading, world, feet):
		return _reject(rejection, "tip_reach")
	var hull := world * ART.sections_from_pose(first)
	if not right_pins.is_empty():
		var right := world * ART.tips(first, 1)
		for i in 3:
			if right[i].distance_to(right_pins[i]) > 2.0 * world.x.length():
				return _reject(rejection, "right_anchor", {"frame": 1, "part": "right_tooth"})
	for side in 2:
		var plant := _hand_blockage(space, heading, 1, world, side)
		if not plant.is_empty():
			return _reject(rejection, "support_floor" if side == 0 else "start_right_plant", plant)
	if not stride._hull_fits(hull, true):
		return _reject(rejection, "start_body", {"frame": 1, "part": "body"})
	var start_wall: Dictionary = space.first_body_wall(body, hull)
	if not start_wall.is_empty():
		return _reject(rejection, "start_body_sweep", {"frame": 1, "part": "body",
			"wall": stride._obstacle(start_wall, "body", world.origin).obstacle})
	for next in range(2, LAST + 1):
		var collision: Dictionary = sweep(space, heading, next, world, Vector2.INF, Vector2.INF, valve).wall
		if not collision.is_empty():
			var collider: Object = collision.get("collider", instance_from_id(collision.get("collider_id", 0)))
			return _reject(rejection, "arm_contact", {"frame": next, "part": collision.part,
				"height": collision.height, "point": collision.point,
				"collider": String(collider.name) if collider is Node else "",
				"wall": stride._obstacle(collision, collision.part, world.origin).obstacle})
	for side in 2:
		var plant := _hand_blockage(space, heading, LAST, world, side)
		if not plant.is_empty():
			return _reject(rejection, "recovery_pose", plant)
	return {"origin": world.origin, "valve": valve}


func _hand_blockage(space, heading: int, frame: int, world: Transform2D, side: int) -> Dictionary:
	var stride = space.room.stride
	var blocked: Dictionary = stride._blocked_foot(world * ART.tips(pose(heading, frame), side), world.origin)
	var hand := "support" if side == 0 else "sweep"
	var palm := _joint(_raw(heading, frame)[hand], _raw(posmod(heading + 4, 8), frame)[hand], "palm")
	var ground := world_probe(palm, world)
	if blocked.is_empty() and not space.room.combat.body_fits(_foot(ground), stride.palm_radius):
		blocked = {"point": _foot(ground), "radius": stride.palm_radius}
	if blocked.is_empty():
		return {}
	var at: Vector2 = blocked.point
	var hit: Dictionary = space.wall_sweep(at, at, blocked.radius)
	return {"frame": frame, "part": ART.SIDES[side] + "_plant", "point": at, "height": 0.0,
		"wall": stride._obstacle(hit, "plant", at).obstacle}


func _reject(rejection: Dictionary, reason: String, details := {}) -> Dictionary:
	rejection["reason"] = reason
	rejection.merge(details, true)
	return {}


func warning_zone(space, heading: int, world: Transform2D, valve: CollisionPolygon2D) -> Array[PackedVector2Array]:
	var outlines: Array[PackedVector2Array] = []
	var radius := TOOTH_RADIUS * world.x.length()
	for next in range(FIRST_HIT, LAST_HIT + 1):
		var wall: Dictionary = sweep(space, heading, next, world, Vector2.INF, Vector2.INF, valve).wall
		for i in 3:
			var a := world_probe(right_arm(heading, next - 1)[i], world)
			var b := world_probe(right_arm(heading, next)[i], world)
			var visible: Vector2 = space.contact_height_window(a.z, b.z, HURT_HEIGHT)
			visible.y = minf(visible.y, wall.get("fraction", 1.0))
			if visible.x > visible.y:
				continue
			var from := _foot(a).lerp(_foot(b), visible.x)
			var to := _foot(a).lerp(_foot(b), visible.y)
			BLADE.append_blade_band(outlines, from, to, radius)
		if not wall.is_empty():
			break
	return outlines
