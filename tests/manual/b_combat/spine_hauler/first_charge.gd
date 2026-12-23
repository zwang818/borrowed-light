extends RefCounted
## Armored phase on the original deck. Damage is resolved from the first live
## frontal impact on Valve0 or an eligible perimeter wall.

const REPOSITION_SPEED := 265.0
const WINDUP_SECONDS := 0.74
const AIM_SECONDS := 0.16
const DASH_TOP_SPEED := 540.0
const DASH_START_RATIO := 0.70
const DASH_ACCEL_SECONDS := 0.10
const RETRY_SECONDS := 0.16
const MIN_RUN := 18.0
const FRONTAL_DOT := 0.75
const PROBE_OFFSET := 0.22
const FACE_FLASH_SECONDS := 0.19
const FLANK_CLEARANCE := 25.0
const REQUIRED_ARMOR_HITS := 3
const REQUIRED_VALVE_HITS := REQUIRED_ARMOR_HITS
const ARMOR_STOP_SECONDS := 0.50
const BACKUP_DISTANCE := 75.0
const IMPACT_SECONDS := 0.32

var boss
var fight
var locked := false
var shift_goal := -1.0
var axis := Vector2.ZERO
var finish_point := Vector2.ZERO
var warning_fill := PackedVector2Array()
var forecast_obstacle := false
var forecast_face := {}
var face_flash_left := 0.0
var face_flash_points := PackedVector2Array()
var pad := Rect2()
var last_terminal: StringName = &""
var armor_hits := 0
var valve_hits: int:
	get: return armor_hits
	set(value): armor_hits = value
var impact_point := Vector2.ZERO
var impact_left := 0.0
var heavy_impact := false
var dash_age := 0.0
var arena_walls: Node


func setup(owner, controller) -> void:
	boss = owner
	fight = controller
	locked = false
	shift_goal = -1.0
	last_terminal = &""
	armor_hits = 0
	arena_walls = boss.terrain.get_node_or_null("Boundaries")
	impact_left = 0.0
	forecast_face.clear()
	face_flash_left = 0.0
	face_flash_points.clear()
	warning_fill.clear()
	var shape: CollisionPolygon2D = boss.valve_body.get_node("Collision")
	var first := boss.arena.to_local(shape.to_global(shape.polygon[0])) as Vector2
	pad = Rect2(first, Vector2.ZERO)
	for vertex in shape.polygon:
		pad = pad.expand(boss.arena.to_local(shape.to_global(vertex)))


func armor_remaining() -> int:
	return maxi(0, REQUIRED_ARMOR_HITS - armor_hits)


func advance(dt: float) -> void:
	face_flash_left = maxf(0.0, face_flash_left - dt)
	match boss.phase:
		boss.Phase.WATCH:
			if shift_goal >= 0.0 and not boss._move(shift_goal, REPOSITION_SPEED, dt):
				return
			shift_goal = -1.0
			if boss.phase_time <= 0.0:
				_seek()
		boss.Phase.WINDUP:
			if not locked:
				if not _forecast():
					_retry(0.0)
					return
				if boss.phase_time <= WINDUP_SECONDS - AIM_SECONDS:
					locked = true
					boss.axes[0] = axis
					fight.play_audio(&"armor/charge_lock", boss.dash_start)
					if not forecast_face.is_empty():
						_flash_impact_face()
			if boss.phase_time <= 0.0:
				_seed_route()
				boss.route.add_point(boss.dash_end)
				dash_age = 0.0
				boss._enter_phase(boss.Phase.DASH)
				fight.play_audio(&"armor/charge_release", boss.dash_start)
		boss.Phase.DASH:
			_charge(dt)
		boss.Phase.RECOVER:
			if boss.phase_time <= 0.0:
				_retry(0.0)
				shift_goal = maxf(0.0, boss.progress - BACKUP_DISTANCE)
				fight.play_audio(&"armor/recoil", boss.parts[0].global_position)


func _seek() -> void:
	boss.attack_spent = false
	boss.attack_is_tail = false
	boss.first_valve_hit = false
	boss.dash_start = boss.parts[0].global_position
	if _forecast():
		locked = false
		boss._enter_phase(boss.Phase.WINDUP, WINDUP_SECONDS)
		fight.play_audio(&"armor/charge_windup", boss.dash_start)
		return
	var trail := route_around(boss.dash_start, boss.player.global_position)
	if trail.is_empty():
		_retry(RETRY_SECONDS)
		return
	_seed_route()
	for point in trail:
		boss.route.add_point(point)
	shift_goal = boss.route.get_baked_length()


func _forecast() -> bool:
	forecast_face.clear()
	var at: Vector2 = boss.dash_start
	var target: Vector2 = boss.player.global_position
	if at.distance_to(target) < MIN_RUN or not fight.can_hurt_from(at):
		return false
	axis = at.direction_to(target)
	var reach: float = minf(boss.dash_reach, at.distance_to(target) + boss.parts[0].radius + 18.0)
	var stop := _sweep(at, axis * reach)
	forecast_obstacle = not stop.contact.is_empty()
	boss.dash_end = stop.end
	if at.distance_to(boss.dash_end) < MIN_RUN:
		return false
	forecast_face = _frontal_probe(stop)
	boss.axes[0] = axis
	_build_warning()
	return true


func _charge(dt: float) -> void:
	var at: Vector2 = boss.parts[0].global_position
	var remaining: float = at.distance_to(boss.dash_end)
	var ramp := minf(dash_age / DASH_ACCEL_SECONDS, 1.0)
	var speed := DASH_TOP_SPEED * lerpf(DASH_START_RATIO, 1.0, ramp)
	dash_age += dt
	var travel := speed * dt
	var motion := axis * minf(remaining, travel)
	# Probe past the planned safe center on the last step to read the real contact.
	var final_step := remaining <= travel
	var sweep := _sweep(at, motion + (axis * 1.2 if final_step and forecast_obstacle else Vector2.ZERO))
	var stop: Vector2 = sweep.end
	var distance := minf(motion.length(), at.distance_to(stop))
	boss._move(boss.progress + distance, speed, dt)
	var after: Vector2 = boss.parts[0].global_position
	var closest := Geometry2D.get_closest_point_to_segment(boss.player.global_position, at, after)
	if not boss.attack_spent and closest.distance_to(boss.player.global_position) <= boss.parts[0].radius + 9.0 			and fight.can_hurt_from(closest):
		boss.attack_spent = true
		fight.hit_player_with_body(2)
	var contact: Dictionary = sweep.contact
	if contact.is_empty() and not final_step:
		return
	var face := _frontal_probe(sweep) if locked else {}
	var impact_kind: StringName = face.get("kind", &"")
	boss.first_valve_hit = impact_kind == &"valve_front"
	if not contact.is_empty():
		impact_point = contact.point
		impact_left = IMPACT_SECONDS
		heavy_impact = not impact_kind.is_empty()
		if not heavy_impact:
			boss.report_armored_contact(impact_point, axis, false)
	else:
		fight.play_audio(&"armor/miss_release", after)
	if not impact_kind.is_empty():
		last_terminal = impact_kind
		armor_hits += 1
		# A confirmed plate loss owns the impact sound and camera kick.
		boss.report_armored_contact(impact_point, axis, true)
		fight.play_audio(&"armor/impact_valve" if boss.first_valve_hit else &"armor/impact_wall", impact_point)
		locked = false
		if armor_hits == REQUIRED_ARMOR_HITS:
			fight.start_break(impact_point)
		else:
			boss._enter_phase(boss.Phase.RECOVER, ARMOR_STOP_SECONDS)
		return
	last_terminal = &"miss"
	if not contact.is_empty():
		last_terminal = &"glance" if not armor_surface(contact).is_empty() else &"obstacle"
	_retry(RETRY_SECONDS)


func _frontal_probe(sweep: Dictionary) -> Dictionary:
	var contact: Dictionary = sweep.contact
	var impact_kind := armor_surface(contact)
	if impact_kind.is_empty() or axis.dot(-Vector2(contact.normal)) < FRONTAL_DOT:
		return {}
	var radius: float = boss.parts[0].radius
	var safe_center: Vector2 = sweep.end
	var reach := axis * (radius + 4.0)
	var side := axis.orthogonal() * (radius * PROBE_OFFSET)
	# Confirm the same body's face near the swept hull's first contact.
	for offset: Vector2 in [Vector2.ZERO, -side, side]:
		var face: Dictionary = fight.cast_wall(safe_center - reach + offset, safe_center + reach + offset)
		if face.get("rid") == contact.rid and axis.dot(-Vector2(face.normal)) >= FRONTAL_DOT \
				and Vector2(face.position).distance_to(contact.point) <= radius * 0.68:
			face.kind = impact_kind
			return face
	return {}


func armor_surface(contact: Dictionary) -> StringName:
	var rid: RID = contact.get("rid", RID())
	if rid == boss.valve_body.get_rid():
		return &"valve_front"
	if not fight.armor_break_on_arena_walls or not rid.is_valid() or not is_instance_valid(arena_walls):
		return &""
	var body := contact.get("collider") as StaticBody2D
	if not is_instance_valid(body):
		var instance_id: int = contact.get("collider_id", 0)
		body = instance_from_id(instance_id) as StaticBody2D if instance_id else null
	# The terrain's perimeter branch owns structural walls. Encounter seals,
	# other valves, and unrelated props live outside it.
	return &"wall_front" if is_instance_valid(body) and body.get_rid() == rid and arena_walls.is_ancestor_of(body) else &""


func _flash_impact_face() -> void:
	var normal: Vector2 = forecast_face.normal
	var side := normal.orthogonal()
	var at: Vector2 = forecast_face.position
	face_flash_points.clear()
	for i in range(-3, 4):
		var sample := at + side * (i * 3.0)
		var surface: Dictionary = fight.cast_wall(sample + normal * 4.0, sample - normal * 4.0)
		if surface.get("rid") == forecast_face.rid and normal.dot(surface.normal) >= 0.95:
			face_flash_points.append(Vector2(surface.position) + normal * 1.6)
	face_flash_left = FACE_FLASH_SECONDS


func _sweep(from: Vector2, motion: Vector2) -> Dictionary:
	var query: PhysicsShapeQueryParameters2D = boss._head_query
	var space: PhysicsDirectSpaceState2D = boss.get_world_2d().direct_space_state
	query.transform = Transform2D(0.0, from)
	query.motion = motion
	var fractions := space.cast_motion(query)
	var end := from + motion * fractions[0]
	var contact := {}
	query.motion = Vector2.ZERO
	if fractions[0] < 1.0:
		query.transform.origin = from + motion * fractions[1]
		contact = space.get_rest_info(query)
		if contact.is_empty():
			query.transform.origin += motion.normalized() * 0.7
			contact = space.get_rest_info(query)
	return {"end": end, "contact": contact}


func _build_warning() -> void:
	var side := axis.orthogonal()
	var radius: float = boss.parts[0].radius
	warning_fill = PackedVector2Array([boss.dash_start - side * radius])
	for i in range(9):
		var width := lerpf(-1.0, 1.0, i / 8.0)
		var from: Vector2 = boss.dash_start + side * (width * radius)
		var to: Vector2 = boss.dash_end + side * (width * radius) + axis * (sqrt(1.0 - width * width) * radius)
		var hit: Dictionary = fight.cast_wall(from, to)
		var edge: Vector2 = hit.get("position", to)
		warning_fill.append(edge)
		if i == 4:
			finish_point = edge
	warning_fill.append(boss.dash_start + side * radius)


func _retry(delay: float) -> void:
	if boss.phase == boss.Phase.WINDUP and fight.audio != null:
		fight.audio.stop_cue(&"armor/charge_windup")
	locked = false
	shift_goal = -1.0
	boss._enter_phase(boss.Phase.WATCH, delay)


func _seed_route() -> void:
	var source: Curve2D = boss.route
	var past: float = boss.progress
	var oldest := maxf(0.0, past - boss.section_spacing * (boss.parts.size() - 1) - 122.0)
	var samples := maxi(1, ceili((past - oldest) / 3.0))
	var route := Curve2D.new()
	route.bake_interval = 2.0
	for i in range(samples + 1):
		route.add_point(source.sample_baked(lerpf(oldest, past, i / float(samples))))
	boss.route = route
	boss.progress = route.get_baked_length()


func route_around(origin: Vector2, target: Vector2, require_exact := false) -> PackedVector2Array:
	var margin: float = boss.parts[0].radius + FLANK_CLEARANCE
	var x_left := pad.position.x - margin
	var x_right := pad.end.x + margin
	var side_y := pad.end.y + margin
	var nodes := PackedVector2Array([origin, boss.arena.to_global(Vector2(x_left, pad.get_center().y)),
		boss.arena.to_global(Vector2(x_right, pad.get_center().y)),
		boss.arena.to_global(Vector2(x_left, side_y)), boss.arena.to_global(Vector2(x_right, side_y)),
		boss.arena.to_global(Vector2(pad.get_center().x, side_y))])
	if require_exact:
		nodes.append(target)
	var search := AStar2D.new()
	for i in nodes.size():
		if i == 0 or fight.body_fits(nodes[i], boss.parts[0].radius - 0.5):
			search.add_point(i, nodes[i])
			for j in range(i):
				if search.has_point(j) and _clear_span(nodes[j], nodes[i]):
					search.connect_points(j, i)
	var shortest := INF
	var route := PackedVector2Array()
	for i in range(1, nodes.size()):
		if not search.has_point(i):
			continue
		if require_exact:
			if i != nodes.size() - 1:
				continue
		elif nodes[i].distance_to(target) < boss.parts[0].radius + 23.0 				or not fight.cast_wall(nodes[i], target).is_empty():
			continue
		var path := search.get_point_path(0, i)
		if path.size() < 2:
			continue
		var length := 0.0
		for j in range(1, path.size()):
			length += path[j - 1].distance_to(path[j])
		if not require_exact:
			var lead := target - nodes[i]
			var run: Vector2 = _sweep(nodes[i], lead).end - nodes[i]
			if run.length() < lead.length() - boss.parts[0].radius:
				length += 250.0
		if length < shortest:
			shortest = length
			route = path.slice(1)
	return route


func _clear_span(from: Vector2, to: Vector2) -> bool:
	var samples := maxi(1, ceili(from.distance_to(to) / 9.0))
	for i in range(1, samples + 1):
		if not fight.body_fits(from.lerp(to, i / float(samples)), boss.parts[0].radius - 0.5):
			return false
	return true
