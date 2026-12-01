extends RefCounted

const ART := preload("claw_stride_art.gd")
const FIRST_HIT := 19
const LAST_HIT := 26
const LAST := 40
const HURT_HEIGHT := 27.0
const TOOTH_RADIUS := 2.4

var samples: Dictionary = {}


func authored(assets, heading: int, frame: int, side: int) -> PackedVector3Array:
	var id := Vector3i(side, heading, frame)
	if samples.has(id):
		return samples[id]
	var clip: String = assets.claw_clip(side)
	var pose: Dictionary = assets.sockets(clip, heading, frame)
	var opposite: Dictionary = assets.sockets(clip, posmod(heading + 4, 8), frame)
	var hand: Dictionary = pose[ART.SIDES[side]]
	var other: Dictionary = opposite[ART.SIDES[side]]
	# With opposite atlas views, horizontal projection cancels. A known
	# ground socket yields the floor origin and the remaining Y is height.
	var deck_y := (float(pose.head_ground[1]) + float(opposite.head_ground[1])) * 0.5
	var points := PackedVector3Array()
	for i in 3:
		var visible := ART.socket(hand.tips[i])
		var floor := ART.socket(hand.ground_tips[i])
		points.append(Vector3(floor.x, floor.y, floor.y - visible.y))
	var wrist := _project(hand.wrist, other.wrist, deck_y)
	var elbow := _project(hand.elbow, other.elbow, deck_y)
	for i in 3:
		var knuckle := _project(hand.knuckles[i], other.knuckles[i], deck_y)
		points.append(knuckle)
		points.append(knuckle.lerp(wrist, 0.44))
	points.append(wrist)
	for i in range(1, 9):
		points.append(wrist.lerp(elbow, i / 8.0))
	samples[id] = points
	return points


func _project(raw: Array, opposite: Array, deck_y: float) -> Vector3:
	var screen := ART.socket(raw)
	var height := deck_y - (screen.y + float(opposite[1])) * 0.5
	return Vector3(screen.x, screen.y + height, height)


func reaches(space, assets, heading: int, world: Transform2D, target: Vector2, side: int) -> bool:
	var scale := world.x.length()
	var previous := authored(assets, heading, FIRST_HIT - 1, side)
	for frame in range(FIRST_HIT, LAST_HIT + 1):
		var next := authored(assets, heading, frame, side)
		for toe in 3:
			if _tooth_contact(space, _world_point(previous[toe], world, scale),
					_world_point(next[toe], world, scale), scale, target) < INF:
				return true
		previous = next
	return false


func _tooth_contact(space, from: Vector3, to: Vector3, scale: float, target: Vector2,
		prior_target := Vector2.INF) -> float:
	var window: Vector2 = space.contact_height_window(from.z, to.z, HURT_HEIGHT)
	if window.x > window.y:
		return INF
	var prior := prior_target if prior_target.is_finite() else target
	var a := Vector2(from.x, from.y).lerp(Vector2(to.x, to.y), window.x) + (target - prior) * (1.0 - window.x)
	var b := Vector2(from.x, from.y).lerp(Vector2(to.x, to.y), window.y) + (target - prior) * (1.0 - window.y)
	var t: float = space.contact_fraction(a, b, TOOTH_RADIUS * scale, target)
	return lerpf(window.x, window.y, t) if t >= 0.0 else INF


func sweep(space, previous: PackedVector3Array, next: PackedVector3Array, world: Transform2D,
		start: float, finish: float, active_hit: bool, target := Vector2.INF, prior_target := Vector2.INF) -> Dictionary:
	var scale := world.x.length()
	var wall := {}
	var player_time := INF
	var point := Vector2.INF
	for i in previous.size():
		var from := _world_point(previous[i].lerp(next[i], start), world, scale)
		var to := _world_point(previous[i].lerp(next[i], finish), world, scale)
		var radius := (TOOTH_RADIUS if i < 3 else 4.1 if i < 10 else 4.5) * scale
		var thickness := (1.4 if i < 3 else 2.9) * scale
		var hit: Dictionary = space.claw_wall(from, to, radius, thickness)
		if not hit.is_empty() and (wall.is_empty() or hit.fraction < wall.fraction):
			hit.part = ["tooth", "palm", "wrist", "forearm"][_limb_part(i)]
			hit.height = lerpf(from.z, to.z, hit.fraction)
			wall = hit
		if active_hit and i < 3:
			var hit_time := _tooth_contact(space, from, to, scale, target, prior_target)
			if hit_time < player_time:
				player_time = hit_time
				var tooth := from.lerp(to, hit_time)
				point = Vector2(tooth.x, tooth.y - tooth.z)
	return {"wall": wall, "player": player_time, "point": point}


func flank_trace(space, assets, heading: int, world: Transform2D, target: Vector2,
		side: int, outline := false) -> Dictionary:
	var zone: Array[PackedVector2Array] = []
	var reaches_target := false
	for frame in range(2, LAST_HIT + 1):
		var a := authored(assets, heading, frame - 1, side)
		var b := authored(assets, heading, frame, side)
		var hit := sweep(space, a, b, world, 0.0, 1.0, frame >= FIRST_HIT and target.is_finite(), target)
		var limit: float = hit.wall.get("fraction", 1.0)
		reaches_target = reaches_target or hit.player < limit + (0.00001 if hit.wall.is_empty() else 0.0)
		if reaches_target and not outline:
			return {"contact": true}
		if outline and frame >= FIRST_HIT:
			blade_band(space, a, b, world, limit, zone)
		if not hit.wall.is_empty():
			break
	return {"contact": reaches_target, "zone": zone} if reaches_target or outline else {}


func blade_band(space, before: PackedVector3Array, after: PackedVector3Array, world: Transform2D,
		clear_until: float, zone: Array[PackedVector2Array]) -> void:
	var scale := world.x.length()
	for toe in 3:
		var first := _world_point(before[toe], world, scale)
		var last := _world_point(after[toe], world, scale)
		var time: Vector2 = space.contact_height_window(first.z, last.z, HURT_HEIGHT)
		time.y = minf(time.y, clear_until)
		if time.x > time.y:
			continue
		var from := Vector2(first.x, first.y).lerp(Vector2(last.x, last.y), time.x)
		var to := Vector2(first.x, first.y).lerp(Vector2(last.x, last.y), time.y)
		append_blade_band(zone, from, to, TOOTH_RADIUS * scale)


static func append_blade_band(zone: Array[PackedVector2Array], from: Vector2, to: Vector2, radius: float) -> void:
	var ring := PackedVector2Array()
	for i in 12:
		var offset := Vector2.from_angle(i * TAU / 12.0) * radius
		ring.append(from + offset)
		ring.append(to + offset)
	var polygon := Geometry2D.convex_hull(ring)
	polygon.remove_at(polygon.size() - 1)
	for i in range(zone.size() - 1, -1, -1):
		var merged := Geometry2D.merge_polygons(polygon, zone[i])
		if merged.size() == 1:
			polygon = merged[0]
			zone.remove_at(i)
	zone.append(polygon)


func _world_point(p: Vector3, world: Transform2D, scale: float) -> Vector3:
	var at := world * Vector2(p.x, p.y)
	return Vector3(at.x, at.y, p.z * scale)


func _limb_part(index: int) -> int:
	if index < 3:
		return 0
	if index < 9:
		return 1
	return 2 if index == 9 else 3
