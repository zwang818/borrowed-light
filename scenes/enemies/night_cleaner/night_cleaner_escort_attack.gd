extends RefCounted
## Authored attacks for the two optional escort roles.

const PROFILES := preload("art/escort_cleaner_frames.json")
const FLOOR_FRAMES := preload("art/floor_arc_frames.json")
const ART := "res://scenes/enemies/night_cleaner/art/"
const PURSUER := &"pursuer"
const BLOCKER := &"blocker"
const WALL_LAYER := 1
const GUARD_RANGE := 174.0
const HOLD_CLEAR_SECONDS := 1.60
const TRACK_LIMIT := 0.66
const TRACK_RATE := 3.2
const BAND_SAMPLE := 6.0
const BLOCKER_HALF_WIDTH := 21.0
const CONTACT_FLASH := 0.09
const EDGE := Color("70cbff")
const GROUND_SHADOW := Color(0.03, 0.10, 0.16, 0.76)

var actor: CharacterBody2D
var role: StringName
var enabled := true
var guard := Vector2.INF
var lane_start := Vector2.INF
var lane_end := Vector2.INF
var yield_at := Vector2.INF
var frame := 0
var locked := false
var arc_age := INF
var band: Dictionary
var arc_band: Dictionary

var _style: Dictionary
var _foot_anchor := Vector2.ZERO
var _frame_count := 0
var _floor_art: Texture2D
var _cues: Node2D
var _eyes := PackedVector2Array()
var _eye_alpha := 0.0
var _tip_world := Vector2.INF
var _tip_charge := 0.0
var _initial_aim := Vector2.LEFT
var _aim := Vector2.LEFT
var _lock_time := 0.0
var _windup_time := 0.0
var _contact_time := 0.0
var _strike_time := 0.0
var _recovery_time := 0.0
var _arc_time := 0.0
var _contact_cue := false
var _flash_left := 0.0
var _flash_floor := Vector2.INF
var _spent := false
var _dash_blocked := false
var _yield_left := 0.0
var _yield_travel_left := 0.0
var _yielding := false
var _preview_band: Dictionary
var _tip_trail := PackedVector2Array()


func configure(owner: CharacterBody2D, style: StringName, corner: Vector2,
		start: Vector2, end: Vector2, relief: Vector2) -> void:
	actor = owner
	role = style
	guard = corner
	lane_start = start
	lane_end = end
	yield_at = relief
	_style = PROFILES.data[String(style)]
	_foot_anchor = _vector(_style.foot_origin)
	_frame_count = int(_style.frames.size())
	_lock_time = _seconds(2) + (_seconds(1) if role == BLOCKER else 0.0)
	_windup_time = _lock_time + _seconds(3)
	_contact_time = _seconds(4)
	_strike_time = _contact_time + _seconds(5)
	_recovery_time = _seconds(6) + _seconds(7)
	_arc_time = float(FLOOR_FRAMES.data.duration_ms) / 1000.0


func install_art() -> void:
	var sprite: Sprite2D = actor._sprite
	sprite.texture = load(ART + String(_style.texture))
	sprite.use_parent_material = false
	sprite.hframes = 1
	sprite.vframes = 1
	sprite.region_enabled = true
	var previous := actor.get_node_or_null("EscortCues") as Node2D
	if previous != null:
		actor.remove_child(previous)
		previous.queue_free()
	_cues = Node2D.new()
	_cues.name = "EscortCues"
	_cues.z_index = 1
	_cues.use_parent_material = true
	actor.add_child(_cues)
	_cues.draw.connect(_draw_cues)
	if role == BLOCKER:
		_floor_art = load(ART + String(FLOOR_FRAMES.data.texture))


func advance_ambient(delta: float) -> void:
	_flash_left = maxf(0.0, _flash_left - delta)
	if arc_age >= _arc_time:
		return
	arc_age += delta
	if arc_age >= _arc_time:
		arc_band.clear()
	else:
		_test_lane_contact(arc_band, 1.0)


func advance_stalk(delta: float) -> void:
	if role == BLOCKER:
		if _yielding:
			if (_yield_travel_left > 0.0 and yield_at.is_finite()
					and actor.global_position.distance_squared_to(yield_at) > 9.0):
				_yield_travel_left -= delta
				actor._move_toward(yield_at, actor.stalk_speed, 0.0, delta)
				return
			actor.velocity = Vector2.ZERO
			_yield_left -= delta
			_yielding = _yield_left > 0.0
			return
		if guard.is_finite() and actor.global_position.distance_squared_to(guard) > 0.01:
			actor._move_toward(guard, actor.stalk_speed, 0.0, delta)
			return
		actor.velocity = Vector2.ZERO
		if lane_start.is_finite() and lane_end.is_finite():
			actor._orient_toward(lane_end.direction_to(lane_start))
			if actor._target_inside() and actor.global_position.distance_to(actor._target.global_position) <= GUARD_RANGE:
				_begin()
		return
	if not _can_pursue():
		_retreat_pursuer()
		return
	var target: Vector2 = actor._target.global_position
	if (actor.global_position.distance_to(target) <= actor.TRIGGER_DISTANCE
			and actor.PATHFINDER.has_clear_line(actor, actor.global_position, target)):
		_begin()
	else:
		actor._move_toward(target, actor.stalk_speed, actor.TRIGGER_DISTANCE - 18.0, delta)


func _begin() -> void:
	if not enabled or actor._zone_lit or arc_age < _arc_time:
		return
	_initial_aim = actor._facing
	if role == PURSUER:
		var toward: Vector2 = actor.global_position.direction_to(actor._target.global_position)
		if not toward.is_zero_approx():
			_initial_aim = toward
	_aim = _initial_aim
	actor._orient_toward(_aim)
	_spent = false
	_dash_blocked = false
	_contact_cue = false
	_flash_floor = Vector2.INF
	_tip_trail.clear()
	if role == BLOCKER:
		_preview_band = _build_blocker_band()
	actor._clear_route()
	actor._audio.stop()
	actor._transition(actor.WINDUP)


func advance_windup(delta: float) -> void:
	var elapsed: float = actor._state_time
	if not locked:
		if role == PURSUER:
			if not _can_pursue():
				_retreat_pursuer()
				return
			var desired: Vector2 = actor.global_position.direction_to(actor._target.global_position)
			if not desired.is_zero_approx():
				var clamped := _initial_aim.rotated(clampf(_initial_aim.angle_to(desired), -TRACK_LIMIT, TRACK_LIMIT))
				_aim = _aim.rotated(clampf(_aim.angle_to(clamped), -TRACK_RATE * delta, TRACK_RATE * delta))
				actor._orient_toward(_aim)
		if elapsed + 0.000001 >= _lock_time and not _try_lock():
			if actor._state == actor.WINDUP:
				actor._transition(actor.RECOVERY)
			return
	if elapsed + 0.000001 >= _windup_time:
		actor._transition(actor.STRIKE)


func _can_pursue() -> bool:
	return (actor._target_inside()
		and actor.global_position.distance_to(actor._target.global_position) <= actor.activation_distance)


func _retreat_pursuer() -> void:
	actor._audio.stop()
	actor._clear_route()
	cancel()
	actor._transition(actor.STALK)


func _try_lock() -> bool:
	var proposed := _build_pursuer_band() if role == PURSUER else _build_blocker_band()
	var area: PackedVector2Array = proposed.get("area", PackedVector2Array())
	if (area.is_empty() or not actor.request_escort_attack(area) or not enabled
			or actor._zone_lit or actor._state != actor.WINDUP):
		return false
	band = proposed
	locked = true
	actor._play_sound(actor.CHARGE_SOUND, -13.0, 1.32)
	actor.escort_attack_locked.emit(area)
	return true


func _build_blocker_band() -> Dictionary:
	return _build_band(lane_start, lane_start.direction_to(lane_end), lane_start.distance_to(lane_end),
		BLOCKER_HALF_WIDTH, 0.0)


func _build_pursuer_band() -> Dictionary:
	var origin: Vector2 = actor.global_position
	var dash_length := 0.0
	while dash_length < actor.DASH_DISTANCE:
		var next := minf(dash_length + 4.0, actor.DASH_DISTANCE)
		if not actor._can_travel(origin, origin + _aim * next):
			break
		dash_length = next
	var proposed := _build_band(origin, _aim, dash_length + actor.BATON_REACH,
		actor.SWEEP_HALF_WIDTH, actor.SWEEP_BACK_REACH)
	proposed["dash"] = minf(dash_length, float(proposed.get("length", 0.0)))
	return proposed


func advance_strike(delta: float) -> void:
	var elapsed: float = actor._state_time
	var progress := clampf(elapsed / _strike_time, 0.0, 1.0)
	if role == PURSUER:
		_advance_sweep(delta, progress)
	else:
		_test_lane_contact(band, clampf(elapsed / _contact_time, 0.0, 1.0))
	# A fatal hit can reset the encounter before the contact callback returns.
	if actor._state != actor.STRIKE:
		return
	if not _contact_cue and elapsed + 0.000001 >= _contact_time:
		_contact_cue = true
		_flash_left = CONTACT_FLASH
		actor._play_sound(actor.STRIKE_SOUND, -4.0)
		if role == BLOCKER:
			arc_band = band.duplicate()
			arc_age = 0.0
	if elapsed + 0.000001 >= _strike_time:
		_finish_attack()
		if actor._state == actor.STRIKE:
			actor._transition(actor.RECOVERY)


func _advance_sweep(delta: float, progress: float) -> void:
	var before: Vector2 = actor.global_position
	var origin: Vector2 = band.origin
	if not _dash_blocked:
		var distance: float = band.dash * progress * (2.0 - progress)
		_dash_blocked = actor._step(origin + _aim * distance - before, delta)
	var target := _target_in(band)
	if not target.is_finite():
		return
	var along := (target - origin).dot(_aim)
	var near_end := (before - origin).dot(_aim) - float(actor.SWEEP_BACK_REACH)
	var at: Vector2 = actor.global_position
	var far_end := (at - origin).dot(_aim) + float(actor.BATON_REACH)
	if along >= near_end and along <= far_end and _clear_line(at, target):
		_contact(target)


func _test_lane_contact(strip: Dictionary, progress: float) -> void:
	var target := _target_in(strip)
	if not target.is_finite():
		return
	var origin: Vector2 = strip.origin
	var axis: Vector2 = strip.axis
	if (target - origin).dot(axis) <= float(strip.length) * progress and _clear_line(origin, target):
		_contact(target)


func _target_in(strip: Dictionary) -> Vector2:
	if strip.is_empty() or actor._zone_lit or not enabled or _spent or not actor._target_inside():
		return Vector2.INF
	var target: Vector2 = actor._target.global_position
	return target if Geometry2D.is_point_in_polygon(target, strip.area) else Vector2.INF


func _contact(target: Vector2) -> void:
	_spent = true
	actor._contact_at = target
	actor._contact_arc_left = actor.CONTACT_ARC_TIME
	actor.attack_contact.emit(target)


func advance_recovery() -> void:
	if actor._state_time + 0.000001 < _recovery_time:
		return
	if role == BLOCKER and _contact_cue:
		_yield_left = HOLD_CLEAR_SECONDS
		_yield_travel_left = 1.0
		_yielding = true
	actor._transition(actor.STALK)


func _finish_attack() -> void:
	if not locked:
		return
	locked = false
	band.clear()
	actor.escort_attack_ended.emit()


func cancel() -> void:
	arc_age = INF
	arc_band.clear()
	_preview_band.clear()
	_tip_trail.clear()
	_flash_left = 0.0
	_flash_floor = Vector2.INF
	_contact_cue = false
	_yielding = false
	_finish_attack()


func holds_corner() -> bool:
	return (reserves_corner()
		and actor._state in [actor.STALK, actor.WINDUP, actor.STRIKE, actor.RECOVERY]
		and actor.global_position.distance_squared_to(guard) <= 16.0)


func reserves_corner() -> bool:
	return (role == BLOCKER and (actor.hunt == null or actor.hold_corner) and enabled and not actor._zone_lit and not _yielding
		and guard.is_finite() and actor._state not in [actor.RETREAT, actor.ENTERING_PIPE])


func threat_areas() -> Array[PackedVector2Array]:
	var areas: Array[PackedVector2Array] = []
	if locked:
		areas.append(band.area)
	if arc_age < _arc_time:
		areas.append(arc_band.area)
	return areas


func arc_remaining() -> float:
	return maxf(0.0, _arc_time - arc_age)


func _build_band(origin: Vector2, axis: Vector2, length: float, width: float, back: float) -> Dictionary:
	if not origin.is_finite() or not axis.is_finite() or axis.is_zero_approx() or not actor._can_stand_at(origin):
		return {}
	length = _visible_length(origin, axis, length)
	if length < 6.0:
		return {}
	var side := axis.orthogonal()
	var near := PackedVector2Array()
	var far := PackedVector2Array()
	var count := ceili(width * 2.0 / BAND_SAMPLE)
	for i in range(count + 1):
		var offset := lerpf(-width, width, float(i) / count)
		var toward := side if offset >= 0.0 else -side
		var row := origin + toward * _visible_length(origin, toward, absf(offset))
		_append_corner(near, row - axis * _visible_length(row, -axis, back))
		_append_corner(far, row + axis * _visible_length(row, axis, length))
	far.reverse()
	for point in far:
		_append_corner(near, point)
	if near.size() < 3 or Geometry2D.triangulate_polygon(near).is_empty():
		return {}
	return {"origin": origin, "axis": axis, "length": length, "width": width, "area": near}


func _append_corner(area: PackedVector2Array, point: Vector2) -> void:
	if area.is_empty() or area[-1].distance_squared_to(point) > 0.01:
		area.append(point)


func _visible_length(origin: Vector2, axis: Vector2, length: float) -> float:
	if length <= 0.0:
		return 0.0
	var hit := _wall(origin, origin + axis * length)
	if not hit.is_empty():
		length = maxf(0.0, origin.distance_to(hit.position) - 0.65)
	while length > 0.0 and not actor._can_stand_at(origin + axis * length):
		length = maxf(0.0, length - 2.0)
	return length


func _wall(from: Vector2, to: Vector2) -> Dictionary:
	var ray := PhysicsRayQueryParameters2D.create(from, to, WALL_LAYER)
	ray.hit_from_inside = true
	return actor.get_world_2d().direct_space_state.intersect_ray(ray)


func _clear_line(from: Vector2, to: Vector2) -> bool:
	return from.is_equal_approx(to) or _wall(from, to).is_empty()


func present(opacity: float) -> void:
	var sprite: Sprite2D = actor._sprite
	var elapsed: float = actor._state_time
	frame = 0
	match actor._state:
		&"windup":
			frame = 3 if locked else (1 if role == BLOCKER and elapsed < _seconds(1) else 2)
		&"strike":
			frame = 5 if elapsed + 0.000001 >= _contact_time else 4
		&"recovery":
			frame = 6 if elapsed < _seconds(6) else 7
		_:
			if (role == PURSUER or actor._state == actor.RETREAT or _yielding) and not actor.velocity.is_zero_approx():
				frame = int(actor._gait_time / _seconds(0)) % 2
	var clip: Dictionary = _style.frames[clampi(frame, 0, _frame_count - 1)]
	sprite.region_rect = _rect(clip.rect)
	if absf(actor._facing.x) > 0.12:
		sprite.flip_h = actor._facing.x > 0.0
	var anchor := _foot_anchor
	if sprite.flip_h:
		anchor.x = sprite.region_rect.size.x - anchor.x
	sprite.offset = -anchor
	sprite.position = Vector2(0.0, lerpf(10.0, 0.0, opacity)).round()
	sprite.self_modulate = Color.WHITE
	_present_cues(sprite, clip, opacity)
	if actor._state == actor.STRIKE:
		if role == BLOCKER and frame == 5 and _flash_left > 0.0 and not arc_band.is_empty():
			var strike_at: Vector2 = arc_band.origin
			var wall := _wall(_tip_world, strike_at)
			_flash_floor = wall.get("position", strike_at)
		_append_corner(_tip_trail, _tip_world)
		if _tip_trail.size() > 6:
			_tip_trail.remove_at(0)
	elif actor._state != actor.RECOVERY or elapsed >= 0.10:
		_tip_trail.clear()


func _present_cues(sprite: Sprite2D, clip: Dictionary, opacity: float) -> void:
	if not is_instance_valid(_cues):
		return
	_eyes.clear()
	var emerging: bool = actor._state == actor.EMERGING
	var fade := smoothstep(0.24, 0.72, actor._state_time) if emerging else 1.0
	_eye_alpha = opacity
	if emerging:
		_eye_alpha = smoothstep(0.02, 0.16, actor._state_time)
	for i in clip.eyes.size():
		var mark := _anchor_world(sprite, _vector(clip.eyes[i]))
		var pipe_eye: Vector2 = actor.to_global(Vector2(-3.0 if i == 0 else 3.0, -5.0))
		_eyes.append(pipe_eye.lerp(mark, fade))
	_tip_world = _anchor_world(sprite, _vector(clip.baton_tip))
	_tip_charge = 0.0
	if actor._state == actor.WINDUP and locked:
		_tip_charge = 0.36
	elif actor._state == actor.STRIKE:
		_tip_charge = 0.64
	_cues.visible = _eye_alpha > 0.0 or _tip_charge > 0.0
	_cues.queue_redraw()


func _anchor_world(sprite: Sprite2D, point: Vector2) -> Vector2:
	if sprite.flip_h:
		point.x = sprite.region_rect.size.x - point.x
	return sprite.to_global(sprite.offset + point)


func _draw_cues() -> void:
	for eye: Vector2 in _eyes:
		var local := _cues.to_local(eye)
		_cues.draw_circle(local, 2.1, Color(0.85, 0.10, 0.15, 0.22 * _eye_alpha))
		_cues.draw_circle(local, 1.02, Color(1.0, 0.27, 0.31, 0.94 * _eye_alpha))
	if _tip_charge > 0.0:
		var at := _cues.to_local(_tip_world)
		_cues.draw_circle(at, 3.5, Color(0.21, 0.59, 0.91, 0.48 * _tip_charge))
		_cues.draw_circle(at, 1.25, Color(0.78, 0.95, 1.0, _tip_charge))


func ground_visible() -> bool:
	return (actor._state == actor.WINDUP and (locked or not _preview_band.is_empty())) or arc_age < _arc_time


func draw_ground(canvas: Node2D) -> void:
	if arc_age < _arc_time:
		_draw_arc(canvas)
	if actor._state != actor.WINDUP:
		return
	var warning := band if locked else _preview_band
	if warning.is_empty():
		return
	var points := _local_polygon(canvas, warning.area)
	if locked:
		canvas.draw_colored_polygon(points, Color(0.16, 0.48, 0.70, 0.20))
	points.append(points[0])
	canvas.draw_polyline(points, GROUND_SHADOW, 4.0)
	canvas.draw_polyline(points, EDGE if locked else Color(0.27, 0.62, 0.83, 0.48), 1.5)


func _draw_arc(canvas: Node2D) -> void:
	var data: Dictionary = FLOOR_FRAMES.data
	var index := mini(floori(arc_age * float(data.fps)), data.frames.size() - 1)
	var cell := _rect(data.frames[index].rect)
	var anchor := _vector(data.origin)
	var points: PackedVector2Array = arc_band.area
	var origin: Vector2 = arc_band.origin
	var axis: Vector2 = arc_band.axis
	var side := axis.orthogonal()
	var uvs := PackedVector2Array()
	for point in points:
		var delta := point - origin
		var horizontal := delta.dot(axis) * float(data.reference_segment_length) / float(arc_band.length)
		var vertical := delta.dot(side) * 22.0 / float(arc_band.width)
		var uv := cell.position + anchor + Vector2(horizontal, vertical)
		uvs.append(uv / _floor_art.get_size())
	canvas.draw_polygon(_local_polygon(canvas, points), PackedColorArray([Color.WHITE]), uvs, _floor_art)


func draw_baton() -> void:
	if _tip_trail.is_empty():
		return
	var fade := 1.0 if actor._state == actor.STRIKE else 1.0 - smoothstep(0.0, 0.10, actor._state_time)
	for i in range(1, _tip_trail.size()):
		var from: Vector2 = actor.to_local(_tip_trail[i - 1])
		var to: Vector2 = actor.to_local(_tip_trail[i])
		actor.draw_line(from, to, Color(0.30, 0.62, 0.90, 0.48 * fade), 4.0)
		actor.draw_line(from, to, Color(0.77, 0.95, 1.0, 0.80 * fade), 1.4)
	if _flash_left > 0.0:
		var tip: Vector2 = actor.to_local(_tip_trail[-1])
		var strength := _flash_left / CONTACT_FLASH
		actor.draw_arc(tip, 5.0 + 4.0 * (1.0 - strength), 0.0, TAU, 12,
			Color(0.62, 0.90, 1.0, strength), 1.4)
		if _flash_floor.is_finite():
			var floor_point: Vector2 = actor.to_local(_flash_floor)
			var bend := tip.lerp(floor_point, 0.45) + Vector2(0.0, -3.0)
			actor.draw_polyline(PackedVector2Array([tip, bend, floor_point]),
				Color(0.55, 0.85, 1.0, 0.45 * strength), 1.2)


func _local_polygon(canvas: Node2D, polygon: PackedVector2Array) -> PackedVector2Array:
	return canvas.global_transform.affine_inverse() * polygon


func _seconds(index: int) -> float:
	return float(_style.frames[index].duration_ms) / 1000.0


static func _vector(row: Array) -> Vector2:
	return Vector2(row[0], row[1])


static func _rect(row: Array) -> Rect2:
	return Rect2(row[0], row[1], row[2], row[3])
