extends Node2D
## Persistent sentry pieces move from their settled deck positions into the real entry mouth.

signal piece_entered(entity_id: StringName, piece_id: StringName, at: Vector2, inbound: Vector2, mass: float)

const PARTS := preload("sentry_wreck_parts.gd")
const COLLAPSE := preload("res://scenes/enemies/sentry/sentry_collapse.gd")
const SKILL_SPACE := preload("second_skill_space.gd")
const FIRST_ENTRY := 1.73
const LAST_ENTRY := 4.80
const ENTRY_GAP := 0.076
const CLIP_TIME := 0.095
const PLANNING_SLICE_US := 6000
const DUST_TINT := Color("#a38b76")
const CONTACT_SHADOW := Color("#332922")

var _room: Node2D
var _deck: Node2D
var _intake := Vector2.ZERO
var _mouth := Vector2.ZERO
var _inbound := Vector2.DOWN
var _rim_y := 0.0
var _rim_side := 1.0
var _time := 0.0
var _started := false
var _entered_count := 0
var _wreck_ids: Dictionary[StringName, bool] = {}
var _blocked: Array[Rect2] = []
var _floor: Array[Dictionary] = []
var _floor_right := Vector2.RIGHT
var _floor_down := Vector2.DOWN
var _arena_x := Vector2.ZERO
var _space := SKILL_SPACE.new()
var _pieces: Array[Dictionary] = []
var _route_queue: Array[Dictionary] = []
var _contact_order: Array[Dictionary] = []
var _collapses: Dictionary[StringName, Dictionary] = {}
var _clip_material: ShaderMaterial
var _routing_fallbacks := 0


func _ready() -> void:
	z_as_relative = false
	z_index = 6
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	y_sort_enabled = true
	_room = get_parent() as Node2D
	if is_instance_valid(_room):
		_deck = _room.get_node_or_null("Second") as Node2D
	set_physics_process(false)


func add_wreck(snapshot: Dictionary, animate_collapse := false) -> void:
	var entity_id := StringName(snapshot.get("entity_id", &""))
	if entity_id.is_empty() or _wreck_ids.has(entity_id):
		return
	var ordinal := _wreck_ids.size()
	_wreck_ids[entity_id] = true
	if is_instance_valid(_deck) and _floor.is_empty():
		_prepare_routes(_room, _room._reference_to_world(_room.INTAKE_ON_REFERENCE))
	var definitions: Array[Dictionary] = PARTS.create_pieces(snapshot)
	var group: Array[Dictionary] = []
	for part_index in definitions.size():
		group.append(_add_piece(definitions[part_index], snapshot, entity_id, ordinal, part_index))
	if animate_collapse and not group.is_empty():
		_begin_collapse(entity_id, snapshot, group)
	set_physics_process(not _route_queue.is_empty())
	queue_redraw()


func _begin_collapse(entity_id: StringName, snapshot: Dictionary, group: Array[Dictionary]) -> void:
	var base_angle := float(snapshot.get("angle", 0.0)) - global_rotation
	var head_angle := float(snapshot.get("head_angle", float(snapshot.get("angle", 0.0)))) - global_rotation
	var entries: Array[Dictionary] = []
	for piece in group:
		piece["collapsing"] = true
		(piece.pivot as Node2D).hide()
		entries.append({
			"id": String(piece.part),
			"texture": piece.sprite.texture,
			"size": piece.size,
			"mass": piece.mass,
			"target_pos": to_local(piece.start),
			"target_angle": float(piece.start_angle) - global_rotation,
			"head_angle": head_angle,
		})
	var fx := COLLAPSE.new()
	fx.name = "Collapse_%s" % String(entity_id)
	fx.impact_audio_enabled = true
	add_child(fx)
	fx.setup_handoff(to_local(snapshot.at), base_angle, entries, false)
	fx.finished.connect(_finish_collapse.bind(entity_id))
	_collapses[entity_id] = {"fx": fx, "pieces": group}


func _finish_collapse(entity_id: StringName) -> void:
	if not _collapses.has(entity_id):
		return
	var record: Dictionary = _collapses[entity_id]
	_collapses.erase(entity_id)
	for piece: Dictionary in record.pieces:
		piece["collapsing"] = false
		var pivot: Node2D = piece.pivot
		if is_instance_valid(pivot):
			pivot.show()
	var fx: Node2D = record.fx
	if is_instance_valid(fx):
		fx.queue_free()
	queue_redraw()


func begin(room: Node2D, intake: Vector2) -> void:
	if _started:
		return
	_started = true
	var refresh := _floor.is_empty() or not intake.is_equal_approx(_intake)
	if refresh:
		_prepare_routes(room, intake)
		_route_queue.clear()
		for piece in _pieces:
			piece.path = PackedVector2Array()
			_route_queue.append(piece)
	_clip_material = _mouth_material()
	var closest := INF
	var farthest := 0.0
	for piece in _pieces:
		var distance := _deck.to_local(piece.origin).distance_to(_mouth)
		closest = minf(closest, distance)
		farthest = maxf(farthest, distance)
	for piece in _pieces:
		var distance_ratio := inverse_lerp(closest, maxf(closest + 1.0, farthest),
			_deck.to_local(piece.origin).distance_to(_mouth))
		var mass: float = piece.mass
		var phase: float = piece.phase
		piece.release = 0.35 + 1.10 * mass - 0.10 * distance_ratio + fmod(phase, 9.0) * 0.011
		piece.order = mass + 0.025 * distance_ratio + 0.0002 * phase
	_contact_order = _pieces.duplicate()
	_schedule_contacts(_contact_order)
	_route_queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.release < b.release)
	set_physics_process(not _route_queue.is_empty())
	sample(0.0)


func _physics_process(_delta: float) -> void:
	var deadline := Time.get_ticks_usec() + PLANNING_SLICE_US
	while not _route_queue.is_empty():
		var piece: Dictionary = _route_queue.pop_front()
		_plan_piece(piece)
		if piece.path.is_empty():
			_routing_fallbacks += 1
			push_warning("Sentry piece %s/%s has no walkable route to the intake lip." % [piece.entity, piece.part])
		elif _started and _time > float(piece.release):
			piece.release = minf(_time, float(piece.lift_at) - 0.01)
		if Time.get_ticks_usec() >= deadline:
			break
	set_physics_process(not _route_queue.is_empty())


func sample(seconds: float) -> void:
	if not _started:
		return
	_time = maxf(_time, seconds)
	for piece in _contact_order:
		if piece.path.is_empty():
			continue
		if piece.get("collapsing", false) and _time >= float(piece.release):
			_finish_collapse(piece.entity)
		var enter: float = piece.enter
		if not piece.entered and _time + 0.000001 >= enter:
			piece.entered = true
			_entered_count += 1
			piece_entered.emit(piece.entity, piece.part, _intake, _inbound, piece.mass)
		_present_piece(piece, _time)
	queue_redraw()


func reset() -> void:
	COLLAPSE.stop_collapse_sounds(self)
	_started = false
	_entered_count = 0
	_time = 0.0
	_routing_fallbacks = 0
	_wreck_ids.clear()
	_blocked.clear()
	_floor.clear()
	_route_queue.clear()
	_contact_order.clear()
	for record: Dictionary in _collapses.values():
		var fx: Node2D = record.fx
		if is_instance_valid(fx):
			fx.queue_free()
	_collapses.clear()
	set_physics_process(false)
	_clip_material = null
	for piece in _pieces:
		var pivot: Node2D = piece.pivot
		if is_instance_valid(pivot):
			pivot.hide()
			pivot.queue_free()
	_pieces.clear()
	queue_redraw()


func remaining_count() -> int:
	return _pieces.size() - _entered_count


func framing_points() -> PackedVector2Array:
	var points := PackedVector2Array()
	for piece in _pieces:
		if not piece.entered:
			points.append(piece.sprite.global_position)
	return points


func contact_schedule() -> Array[Dictionary]:
	var schedule: Array[Dictionary] = []
	for piece in _contact_order:
		if is_finite(float(piece.enter)):
			schedule.append({"entity_id": piece.entity, "piece_id": piece.part, "time": piece.enter, "mass": piece.mass})
	return schedule


func _prepare_routes(room: Node2D, intake: Vector2) -> void:
	_room = room
	_deck = room.second
	_space.room = room
	_intake = intake
	var transform_to_deck := _deck.global_transform.affine_inverse()
	_mouth = transform_to_deck * intake
	var lip: Marker2D = room.lip
	_rim_y = (transform_to_deck * lip.global_position).y
	_rim_side = signf(_mouth.y - _rim_y)
	_inbound = _deck.global_transform.basis_xform(Vector2.DOWN * _rim_side).normalized()
	_floor_right = transform_to_deck.basis_xform(Vector2.RIGHT)
	_floor_down = transform_to_deck.basis_xform(Vector2.DOWN)
	_arena_x = Vector2(room.combat.near_line.position.x, room.combat.far_line.position.x)
	_floor.clear()
	var yard := Rect2(_arena_x.x, -380.0, _arena_x.y - _arena_x.x, 760.0)
	for surface: Polygon2D in room.map.get_walk_surfaces():
		var polygon := (transform_to_deck * surface.global_transform) * surface.polygon
		if polygon.is_empty():
			continue
		var bounds := Rect2(polygon[0], Vector2.ZERO)
		for vertex in polygon:
			bounds = bounds.expand(vertex)
		if yard.intersects(bounds):
			_floor.append({"bounds": bounds, "polygon": polygon})
	_blocked.clear()
	for cover: CollisionPolygon2D in room.covers:
		if not is_instance_valid(cover) or not room.cover_is_live(cover) or cover.polygon.is_empty():
			continue
		var first := _deck.to_local(cover.to_global(cover.polygon[0]))
		var bounds := Rect2(first, Vector2.ZERO)
		for vertex: Vector2 in cover.polygon:
			bounds = bounds.expand(_deck.to_local(cover.to_global(vertex)))
		_blocked.append(bounds)


func _add_piece(definition: Dictionary, wreck: Dictionary, entity_id: StringName,
		ordinal: int, part_index: int) -> Dictionary:
	var texture: Texture2D = definition.texture
	var size: Vector2 = definition.size
	var offset: Vector2 = definition.offset
	var radius := maxf(size.x, size.y) * 0.5 + 3.0
	var origin: Vector2 = wreck.at
	var start := origin + offset.rotated(float(wreck.get("angle", 0.0)))
	if is_instance_valid(_deck):
		start = _deck.to_global(_settle_point(_deck.to_local(origin) + offset, radius))
	var angle := float(wreck.get("angle", 0.0)) + float(definition.angle)
	if definition.id == "sensor_head" and wreck.has("head_angle"):
		angle = float(wreck.head_angle)
	var pivot := Node2D.new()
	add_child(pivot)
	pivot.position = to_local(start).round()
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.scale = size / texture.get_size()
	sprite.rotation = angle - global_rotation
	sprite.position.y = -size.y * 0.34
	pivot.add_child(sprite)
	var phase := float((ordinal * 19 + part_index * 31) % 61)
	var piece := {
		"entity": entity_id, "pile": ordinal, "part": StringName(definition.id), "part_index": part_index,
		"mass": float(definition.mass), "pivot": pivot, "sprite": sprite, "start": start,
		"origin": origin, "offset": offset, "pos": Vector2.ZERO, "lift": 0.0,
		"size": size, "base_scale": sprite.scale, "radius": radius, "start_angle": angle,
		"path": PackedVector2Array(), "phase": phase, "enter": INF, "lift_at": INF, "entered": false,
		"collapsing": false,
	}
	_pieces.append(piece)
	_route_queue.append(piece)
	return piece


func _plan_piece(piece: Dictionary) -> void:
	piece.path = PackedVector2Array()
	var start := _deck.to_local(piece.start)
	var radius: float = piece.radius
	var end := _rim_point(_deck.to_local(piece.origin), piece.offset, piece.pile, piece.part_index, radius)
	for shift: float in [0.0, -24.0, 24.0, -52.0, 52.0, 84.0, -84.0]:
		var path := _find_deck_path(start, end + Vector2(shift, 0.0), radius)
		if path.is_empty():
			continue
		piece.path = path
		piece.edge = path[-1]
		var lengths := PackedFloat32Array([0.0])
		for index in range(1, path.size()):
			lengths.append(lengths[-1] + path[index - 1].distance_to(path[index]))
		piece.lengths = lengths
		return


func _settle_point(at: Vector2, radius: float) -> Vector2:
	if _fits(at, radius):
		return at
	for distance: float in [6.0, 12.0, 20.0, 30.0, 44.0, 60.0]:
		for spoke in 12:
			var candidate := at + Vector2.from_angle(float(spoke) * TAU / 12.0) * distance
			if _fits(candidate, radius):
				return candidate
	return at


func _rim_point(origin: Vector2, offset: Vector2, ordinal: int, part_index: int, radius: float) -> Vector2:
	var steer := clampf((origin.x - _mouth.x) * 0.31, -140.0, 140.0)
	var spacing := float((ordinal * 3 + part_index * 7) % 11) - 5.0
	return Vector2(_mouth.x + steer + offset.x * 0.58 + spacing * 1.3,
		_rim_y - _rim_side * (radius + 3.0 + absf(spacing) * 0.35))


func _schedule_contacts(route: Array[Dictionary]) -> void:
	if route.is_empty():
		return
	route.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.order < b.order)
	var min_order: float = route[0].order
	var max_order: float = maxf(min_order + 0.001, route[-1].order)
	var gap := minf(ENTRY_GAP, (LAST_ENTRY - FIRST_ENTRY) / maxf(1.0, route.size() - 1.0))
	var previous := FIRST_ENTRY - gap
	for index in route.size():
		var piece := route[index]
		var target := lerpf(FIRST_ENTRY, LAST_ENTRY, inverse_lerp(min_order, max_order, piece.order))
		var latest := LAST_ENTRY - float(route.size() - 1 - index) * gap
		var enter := clampf(target, previous + gap, maxf(previous + gap, latest))
		piece.enter = enter
		piece.lift_at = enter - lerpf(0.57, 0.44, piece.mass)
		piece.release = minf(piece.release, piece.lift_at - 0.25)
		previous = enter


func _fits(at: Vector2, radius: float) -> bool:
	if not is_instance_valid(_room):
		return true
	return _floor_fits(at, radius) and _space.wall_sweep(_deck.to_global(at), _deck.to_global(at), radius).is_empty()


func _floor_fits(at: Vector2, radius: float) -> bool:
	if at.x < _arena_x.x + radius or at.x > _arena_x.y - radius:
		return false
	return _on_floor(at) and _on_floor(at + _floor_right * radius) and _on_floor(at - _floor_right * radius) \
		and _on_floor(at + _floor_down * radius) and _on_floor(at - _floor_down * radius)


func _on_floor(at: Vector2) -> bool:
	for patch in _floor:
		if Rect2(patch.bounds).has_point(at) and Geometry2D.is_point_in_polygon(at, patch.polygon):
			return true
	return false


func _find_deck_path(start: Vector2, finish: Vector2, radius: float, sample_floor := false) -> PackedVector2Array:
	if not _fits(start, radius) or not _fits(finish, radius):
		return PackedVector2Array()
	var obstacles: Array[Rect2] = []
	for bounds in _blocked:
		obstacles.append(bounds.grow(radius + 2.0))
	if _edge_clear(start, finish, radius, obstacles):
		return PackedVector2Array([start, finish])
	var points := PackedVector2Array([start, finish])
	for area in obstacles:
		for corner in _rect_corners(area.grow(9.0)):
			if _fits(corner, radius):
				points.append(corner)
	var known := PackedFloat32Array()
	var previous := PackedInt32Array()
	var visited := PackedByteArray()
	known.resize(points.size())
	known.fill(INF)
	previous.resize(points.size())
	previous.fill(-1)
	visited.resize(points.size())
	known[0] = 0.0
	for _step in points.size():
		var best := -1
		var distance := INF
		for index in points.size():
			if not visited[index] and known[index] < distance:
				best = index
				distance = known[index]
		if best < 0 or best == 1:
			break
		visited[best] = 1
		for index in range(1, points.size()):
			if visited[index]:
				continue
			var cost := distance + points[best].distance_to(points[index])
			if cost < known[index] and _edge_clear(points[best], points[index], radius, obstacles, sample_floor):
				known[index] = cost
				previous[index] = best
	if previous[1] < 0:
		return PackedVector2Array()
	var route := PackedVector2Array([finish])
	var cursor := 1
	while previous[cursor] >= 0:
		cursor = previous[cursor]
		route.append(points[cursor])
	route.reverse()
	for roundoff: float in [20.0, 8.0]:
		var rounded := _round_corners(route, roundoff)
		if _path_clear(rounded, radius, obstacles):
			return rounded
	if _path_clear(route, radius, obstacles):
		return route
	if not sample_floor:
		return _find_deck_path(start, finish, radius, true)
	return PackedVector2Array()


func _path_clear(path: PackedVector2Array, radius: float, obstacles: Array[Rect2]) -> bool:
	for index in range(1, path.size()):
		if not _edge_clear(path[index - 1], path[index], radius, obstacles):
			return false
	return true


func _edge_clear(start: Vector2, finish: Vector2, radius: float, obstacles: Array[Rect2], sample_floor := true) -> bool:
	var segment_bounds := Rect2(start.min(finish), (finish - start).abs()).grow(0.01)
	for area in obstacles:
		# Endpoints sharing the padded rectangle can still be outside its rounded corners.
		if not segment_bounds.intersects(area) or area.has_point(start) or area.has_point(finish):
			continue
		var corners := _rect_corners(area)
		for index in corners.size():
			if Geometry2D.segment_intersects_segment(start, finish, corners[index], corners[(index + 1) % corners.size()]) != null:
				return false
	if not _space.wall_sweep(_deck.to_global(start), _deck.to_global(finish), radius).is_empty():
		return false
	if not sample_floor:
		return true
	var steps := maxi(1, ceili(start.distance_to(finish) / 9.0))
	for index in range(steps + 1):
		if not _floor_fits(start.lerp(finish, float(index) / steps), radius):
			return false
	return true


func _rect_corners(area: Rect2) -> PackedVector2Array:
	return PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)])


func _round_corners(route: PackedVector2Array, distance: float) -> PackedVector2Array:
	var rounded := PackedVector2Array([route[0]])
	for index in range(1, route.size() - 1):
		var corner := route[index]
		var before := corner.move_toward(route[index - 1], minf(distance, corner.distance_to(route[index - 1]) * 0.34))
		var after := corner.move_toward(route[index + 1], minf(distance, corner.distance_to(route[index + 1]) * 0.34))
		for step in range(7):
			var unit := float(step) / 6.0
			rounded.append(before.lerp(corner, unit).lerp(corner.lerp(after, unit), unit))
	rounded.append(route[-1])
	return rounded


func _ground_point(piece: Dictionary, seconds: float) -> Vector2:
	var progress := clampf(inverse_lerp(piece.release, piece.lift_at, seconds), 0.0, 1.0)
	var pull := progress * (0.27 + 0.73 * progress)
	var path: PackedVector2Array = piece.path
	var lengths: PackedFloat32Array = piece.lengths
	var distance := lengths[-1] * pull
	for section in range(1, lengths.size()):
		if distance <= lengths[section]:
			var travel := inverse_lerp(lengths[section - 1], lengths[section], distance)
			return path[section - 1].lerp(path[section], travel)
	return path[-1]


func _present_piece(piece: Dictionary, seconds: float) -> void:
	var pivot: Node2D = piece.pivot
	if not is_instance_valid(pivot):
		return
	var sprite: Sprite2D = piece.sprite
	var enter: float = piece.enter
	var mass: float = piece.mass
	if seconds >= enter + CLIP_TIME:
		pivot.hide()
		pivot.queue_free()
		piece.pivot = null
		piece.sprite = null
		return
	pivot.show()
	var airborne := seconds >= float(piece.lift_at)
	pivot.z_index = 3 if airborne else 0
	sprite.material = _clip_material if airborne else null
	var ground := _ground_point(piece, seconds)
	var size: Vector2 = piece.size
	var resting_height := size.y * 0.34
	var fall := 0.0
	var spin := 0.0
	var lift := 0.0
	var amplitude := lerpf(1.85, 0.48, mass)
	var phase: float = piece.phase
	if seconds < float(piece.lift_at):
		var travel := clampf(inverse_lerp(piece.release, piece.lift_at, seconds), 0.0, 1.0)
		var start_rattle := smoothstep(piece.release - 0.19, piece.release - 0.09, seconds)
		var roll := sin(TAU * seconds * lerpf(5.0, 2.6, mass) + phase)
		var settle := 1.0 - smoothstep(0.79, 1.0, travel)
		lift = amplitude * absf(roll) * start_rattle * settle
		spin = start_rattle * (roll * lerpf(0.16, 0.055, mass) * settle
			+ travel * lerpf(0.80, 0.37, mass) * cos(phase))
	else:
		var progress := clampf(inverse_lerp(piece.lift_at, enter, seconds), 0.0, 1.0)
		var edge: Vector2 = piece.edge
		var run := _mouth.y - edge.y
		var knee := edge + Vector2((_mouth.x - edge.x) * 0.15, run * 0.34)
		var neck := _mouth - Vector2(0.0, run * 0.24)
		ground = edge.bezier_interpolate(knee, neck, _mouth, progress * (0.62 + 0.38 * progress))
		fall = smoothstep(0.31, 0.94, progress)
		lift = lerpf(23.0, 12.0, mass) * sin(progress * PI)
		spin = (1.0 + 1.81 * progress) * lerpf(0.80, 0.37, mass) * cos(phase)
		if seconds >= enter:
			var through := (seconds - enter) / CLIP_TIME
			ground += Vector2.DOWN * (26.0 * through * _rim_side)
			lift = 0.0
			spin += 0.08 * through
	piece.pos = ground
	piece.lift = lift
	pivot.position = to_local(_deck.to_global(ground)).round()
	var raise := resting_height * (1.0 - fall) + lift
	sprite.position = Vector2.UP * raise
	sprite.rotation = float(piece.start_angle) - global_rotation + spin
	sprite.scale = Vector2(piece.base_scale) * lerpf(1.0, 0.75, fall)


func _draw() -> void:
	for piece in _pieces:
		if _time >= float(piece.lift_at) or piece.get("collapsing", false):
			continue
		var mass: float = piece.mass
		var size: Vector2 = piece.size
		var at: Vector2 = piece.pivot.global_position
		var contact := to_local(at).round()
		var span := maxf(2.5, 0.30 * size.x)
		var height := maxf(1.25, 0.085 * size.y)
		var shade := lerpf(0.24, 0.43, mass)
		var shadow := PackedVector2Array([
			contact + Vector2(-span, 0.0), contact + Vector2(-span * 0.61, -height),
			contact + Vector2(span * 0.62, -height), contact + Vector2(span, 0.0),
			contact + Vector2(span * 0.57, height), contact + Vector2(-span * 0.66, height),
		])
		draw_colored_polygon(shadow, Color(CONTACT_SHADOW, shade))
		if _started and mass > 0.52 and not piece.path.is_empty() and _time > float(piece.release) + 0.12:
			_draw_scrape(piece)


func _draw_scrape(piece: Dictionary) -> void:
	var phase: float = piece.phase
	var interval := 0.215 + fmod(phase, 5.0) * 0.008
	var born := float(piece.release) + 0.12 + floorf((_time - piece.release - 0.12) / interval) * interval
	var age := _time - born
	var fade := 1.0 - age / 0.19
	if fade <= 0.0:
		return
	var point := _ground_point(piece, born)
	var back := _ground_point(piece, born - 0.045)
	var trace := _deck.to_global(point).direction_to(_deck.to_global(back))
	var contact := to_local(_deck.to_global(point)) + trace * (5.0 + 24.0 * age)
	for index in 3:
		var drift := trace.orthogonal() * float(index - 1) * (1.0 + age * 10.0)
		var dust := (contact + drift + Vector2.UP * (2.0 + 24.0 * age) + trace * float(index * 4)).round()
		draw_rect(Rect2(dust, Vector2(2 + index % 2, 2)), Color(DUST_TINT, 0.46 * fade))


func _mouth_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
uniform vec2 mouth;
uniform vec2 inward;
varying vec2 pixel_world;
void vertex() {
	pixel_world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}
void fragment() {
	if (dot(pixel_world - mouth, inward) > 0.0) {
		discard;
	}
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("mouth", _intake + _inbound * 1.0)
	material.set_shader_parameter("inward", _inbound)
	return material
