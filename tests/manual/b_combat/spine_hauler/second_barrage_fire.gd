extends Node2D
## Head attacks use the docked mouth, deck-clipped warning shapes and runner feet.

signal fireball_impact(at: Vector2)
signal fireball_wall_impact(wall: Dictionary, at: Vector2)

const SPACE := preload("second_skill_space.gd")
const ART_TO_WORLD := 1.0 / 0.9
const FIREBALL_REACH := 700.0
const FIREBALL_SPEED := 690.0
const FIREBALL_RADIUS := 21.0
const POOL_SECONDS := 3.3
const SALVAGE_POOL_SECONDS := 0.90
const SALVAGE_FIREBALL_SCALE := 1.25
const BLAST_RADII := Vector2(86.0, 54.0)
const POOL_RADII := Vector2(106.0, 58.3) * ART_TO_WORLD
const GROWTH_SECONDS := 0.13
const BREATH_REACH := 640.0 * ART_TO_WORLD
const BREATH_HALF_WIDTH := 118.0 * ART_TO_WORLD
const BREATH_STREAM_SECONDS := 1.27
const BREATH_BURN_SECONDS := 2.62
const AIM_TURN_RATE := 7.0
const FLANK_RECHECK_SECONDS := 0.15
const CLOSE_REACTION_SECONDS := 0.12
const CLOSE_ESCAPE_MARGIN := 4.0
const CLOSE_ESCAPE_INPUTS: Array[Vector2] = [
	Vector2.LEFT, Vector2.UP, Vector2.DOWN, Vector2.RIGHT,
	Vector2(-1, -1), Vector2(-1, 1), Vector2(1, -1), Vector2(1, 1),
]
const BREATH_FRONT_KEYS: Array[Vector2] = [
	Vector2(0.0, 18.0), Vector2(0.07, 57.0), Vector2(0.20, 164.0),
	Vector2(0.38, 387.0), Vector2(0.58, 568.0), Vector2(0.69, 640.0),
]
const BREATH_TAIL_KEYS: Array[Vector2] = [
	Vector2(0.87, -20.0), Vector2(1.0, 150.0), Vector2(1.14, 379.0), Vector2(1.27, 640.0),
]
const BREATH_GROUND_KEYS: Array[Vector2] = [
	Vector2(0.0, 0.0), Vector2(0.15, 57.0), Vector2(0.29, 183.0),
	Vector2(0.50, 414.0), Vector2(0.78, 640.0),
]
const POOL_GROWTH_KEYS: Array[Vector2] = [
	Vector2(0.0, 10.0), Vector2(0.16, 78.0), Vector2(0.32, 106.0),
]

class GroundFire:
	var origin: Vector2
	var line_origin: Vector2
	var age := 0.0
	var seconds := POOL_SECONDS
	var scale := 1.0
	var visual: Node2D
	var floor: Array[PackedVector2Array]

var kind: StringName = &""
var last_impact := Vector2.INF
var flame_front := 0.0
var aim_axis := Vector2.LEFT
var fireball_overcharged := false

var _room
var _space := SPACE.new()
var _spawn_fx: Callable
var _visuals: Array[Node2D] = []
var _warning: Array[PackedVector2Array] = []
var _warning_age := 0.0
var _tracking_attack: StringName = &""
var _tracking_muzzle := Vector2.ZERO
var _tracking_tip := Vector2.ZERO
var _tracking_range := 0.0
var _tracking_age := 0.0
var _flank_target := Vector2.ZERO
var _flank_refresh := 0.0
var _muzzle := Vector2.ZERO
var _axis := Vector2.LEFT
var _terminal := Vector2.ZERO
var _terminal_normal := Vector2.ZERO
var _terminal_wall: Dictionary = {}
var _projectile: Node2D
var _position := Vector2.ZERO
var _remaining := 0.0
var _flight_age := 0.0
var _ground_fire: Array[GroundFire] = []
var _breath_floor: Array[PackedVector2Array] = []
var _breath_origin := Vector2.ZERO
var _breath_axis := Vector2.LEFT
var _breath_age := -1.0
var _breath_hit := false
var _burn_cooldown := 0.0


func setup(encounter, spawn_fx: Callable) -> void:
	cancel()
	_room = encounter
	_space.room = encounter
	_spawn_fx = spawn_fx


func warning_polygons() -> Array[PackedVector2Array]:
	return _warning.duplicate()


func has_active_ground_fire() -> bool:
	return not _ground_fire.is_empty() or (_breath_age >= 0.15 and not _breath_floor.is_empty())


func track(attack: StringName, muzzle: Vector2, target: Vector2, dt: float, pressure := false) -> void:
	if not muzzle.is_finite() or not target.is_finite():
		clear_tracking()
		return
	var first := _tracking_attack != attack
	if first:
		clear_tracking()
		_tracking_attack = attack
	_tracking_age += dt
	_tracking_muzzle = muzzle
	if pressure:
		_flank_refresh -= dt
		if _flank_refresh <= 0.0:
			_flank_target = _cover_flank(muzzle, target)
			_flank_refresh = FLANK_RECHECK_SECONDS
		target = _flank_target
	else:
		_flank_refresh = 0.0
	var direction := muzzle.direction_to(target)
	if not direction.is_zero_approx():
		if first:
			aim_axis = direction
		else:
			var turn := AIM_TURN_RATE * dt
			aim_axis = aim_axis.rotated(clampf(aim_axis.angle_to(direction), -turn, turn))
	var reach := FIREBALL_REACH if attack == &"fireball" else BREATH_REACH
	_tracking_range = clampf(muzzle.distance_to(target), 16.0, reach)
	var tip := muzzle + aim_axis * _tracking_range
	var wall: Dictionary = _room.combat.cast_wall(muzzle, tip)
	_tracking_tip = wall.get("position", tip)
	queue_redraw()


func lock_target(close_warning_seconds := 0.0) -> bool:
	if _tracking_attack.is_empty():
		return false
	return _prepare_warning(_tracking_attack, _tracking_muzzle, aim_axis, _tracking_range,
		true, close_warning_seconds)


func clear_tracking() -> void:
	_tracking_attack = &""
	_tracking_age = 0.0
	_flank_refresh = 0.0
	_warning.clear()
	_warning_age = 0.0
	queue_redraw()


func _cover_flank(muzzle: Vector2, target: Vector2) -> Vector2:
	var combat = _room.combat
	if combat.cast_wall(muzzle, target).is_empty():
		return target
	var lateral: Vector2 = combat.global_transform.y.normalized()
	# Pressure threatens one usable exit and leaves the opposite side available.
	for offset: float in [95.0, -95.0, 130.0, -130.0, 165.0, -165.0]:
		var flank := target + lateral * offset
		var escape := target - lateral * 65.0 * signf(offset)
		if (muzzle.distance_to(flank) <= FIREBALL_REACH and combat.body_fits(flank, combat.player_radius)
				and combat.body_fits(escape, combat.player_radius) and combat.cast_wall(muzzle, flank).is_empty()
				and combat.cast_wall(target, flank).is_empty() and combat.cast_wall(target, escape).is_empty()):
			return flank
	return target


func prepare(attack: StringName, muzzle: Vector2, axis: Vector2) -> bool:
	return _prepare_warning(attack, muzzle, axis, FIREBALL_REACH)

func prepare_demolition(muzzle: Vector2, at: Vector2) -> bool:
	return _prepare_warning(&"fireball", muzzle, muzzle.direction_to(at), FIREBALL_REACH, false)


func close_attack_can_start(attack: StringName, muzzle: Vector2, foot: Vector2, warning_seconds: float,
		overcharged := false) -> bool:
	if not foot.is_finite() or warning_seconds <= 0.0:
		return false
	var radius_scale := SALVAGE_FIREBALL_SCALE if overcharged else 1.0
	var range_to_foot := clampf(muzzle.distance_to(foot), 16.0, FIREBALL_REACH)
	var plan := _warning_plan(attack, muzzle, muzzle.direction_to(foot), range_to_foot, radius_scale, true)
	return not plan.is_empty() and _close_escape_available(plan, foot, warning_seconds)


func _prepare_warning(attack: StringName, muzzle: Vector2, axis: Vector2, fireball_range: float,
		check_clearance := true, close_warning_seconds := 0.0) -> bool:
	clear_tracking()
	var close := close_warning_seconds > 0.0
	var plan := _warning_plan(attack, muzzle, axis, fireball_range, _fireball_scale(), close)
	if plan.is_empty():
		return false
	var footprint: Array[PackedVector2Array] = plan.footprint
	var bearing: Vector2 = plan.axis
	if check_clearance:
		var foot: Vector2 = _room.runner.feet.global_position
		if close and not _close_escape_available(plan, foot, close_warning_seconds):
			return false
		if not close and not _can_clear_warning(bearing, footprint):
			return false
	_warning = footprint
	if attack == &"fireball":
		_terminal_wall = plan.wall
		_terminal = plan.terminal
		_terminal_normal = plan.normal
	kind = attack
	_muzzle = muzzle
	_axis = bearing
	aim_axis = bearing
	queue_redraw()
	return true


func _warning_plan(attack: StringName, muzzle: Vector2, axis: Vector2, fireball_range: float,
		radius_scale: float, close: bool) -> Dictionary:
	if axis.is_zero_approx() or not axis.is_finite() or not muzzle.is_finite():
		return {}
	var bearing := axis.normalized()
	var plan := {"attack": attack, "muzzle": muzzle, "axis": bearing}
	var footprint: Array[PackedVector2Array] = []
	match attack:
		&"fireball":
			if _remaining > 0.0:
				return {}
			var tip := muzzle + bearing * fireball_range
			var wall: Dictionary = _room.combat.cast_wall(muzzle, tip)
			var terminal: Vector2 = wall.get("position", tip)
			if muzzle.distance_squared_to(terminal) < 16.0:
				return {}
			var normal: Vector2 = wall.get("normal", Vector2.ZERO)
			var pool := _pool_floor(terminal, normal, radius_scale)
			if close:
				footprint = _close_fireball_lane(muzzle, terminal)
			else:
				var wing := bearing.orthogonal() * FIREBALL_RADIUS
				footprint = _clip_to_deck(PackedVector2Array([muzzle - wing, terminal - wing,
					terminal + wing, muzzle + wing]))
			footprint.append_array(pool)
			plan.merge({"wall": wall, "terminal": terminal, "normal": normal, "pool": pool,
				"scale": radius_scale, "flight": muzzle.distance_to(terminal) / FIREBALL_SPEED})
		&"breath":
			if _breath_age >= 0.0:
				return {}
			footprint = _breath_wedge(muzzle, bearing)
		_:
			return {}
	plan.footprint = footprint
	return {} if footprint.is_empty() else plan


func launch() -> float:
	if _warning.is_empty():
		return 0.0
	var occupancy := 0.0
	if kind == &"fireball":
		last_impact = Vector2.INF
		_position = _muzzle
		_remaining = _muzzle.distance_to(_terminal)
		_flight_age = 0.0
		_projectile = _make_visual("head_fireball", _muzzle, _axis)
		occupancy = _remaining / FIREBALL_SPEED
	elif kind == &"breath":
		_breath_floor = _warning.duplicate()
		_breath_origin = _muzzle
		_breath_axis = _axis
		_breath_age = 0.0
		_breath_hit = false
		flame_front = 0.0
		_clip_visual(_make_visual("head_breath", _muzzle, _axis), _breath_floor)
		occupancy = BREATH_STREAM_SECONDS
	_warning.clear()
	queue_redraw()
	return occupancy


func hazard_seconds_left() -> float:
	var remaining := BREATH_BURN_SECONDS - _breath_age if _breath_age >= 0.0 else 0.0
	for patch in _ground_fire:
		remaining = maxf(remaining, patch.seconds - patch.age)
	return maxf(0.0, remaining)


func advance(dt: float) -> void:
	if not is_instance_valid(_room) or _room.hero.is_dead:
		return
	if not _warning.is_empty():
		_warning_age += dt
		queue_redraw()
	_burn_cooldown = maxf(0.0, _burn_cooldown - dt)
	for i in range(_visuals.size() - 1, -1, -1):
		if not is_instance_valid(_visuals[i]):
			_visuals.remove_at(i)
	if _remaining > 0.0:
		_advance_projectile(dt)
	if _room.hero.is_dead:
		return
	var foot: Vector2 = _room.runner.feet.global_position
	if _breath_age >= 0.0:
		_advance_breath(dt, foot)
	if not _room.hero.is_dead:
		_advance_ground_fire(dt, foot)


func cancel() -> void:
	clear_tracking()
	_remaining = 0.0
	_projectile = null
	_breath_age = -1.0
	_breath_floor.clear()
	_ground_fire.clear()
	_burn_cooldown = 0.0
	flame_front = 0.0
	last_impact = Vector2.INF
	fireball_overcharged = false
	kind = &""
	aim_axis = Vector2.LEFT
	for effect in _visuals:
		if is_instance_valid(effect):
			effect.hide()
			effect.queue_free()
	_visuals.clear()


func _advance_projectile(dt: float) -> void:
	var from := _position
	var step := minf(_remaining, dt * FIREBALL_SPEED)
	var to := from + _axis * step
	_flight_age += dt
	var wall: Dictionary = _room.combat.cast_wall(from, to)
	var limit: Vector2 = wall.get("position", to)
	var foot: Vector2 = _room.runner.feet.global_position
	var contact := _space.contact_fraction(from, limit, _projectile_radius(_flight_age), foot)
	if contact >= 0.0 and (wall.is_empty() or contact < 0.999) and _room.combat._inside(foot):
		var point := from.lerp(limit, contact)
		if _room.combat.cast_wall(point, foot).is_empty():
			_detonate(point, Vector2.ZERO, true)
			return
	if not wall.is_empty():
		_detonate(limit, wall.normal, false, wall)
		return
	_remaining = maxf(0.0, _remaining - step)
	_position = limit
	if is_instance_valid(_projectile):
		_projectile.global_position = _position
	if _remaining <= 0.001:
		var terminal_wall: Dictionary = _room.combat.cast_wall(from, _terminal + _axis * 0.4) if not _terminal_wall.is_empty() else {}
		_detonate(terminal_wall.get("position", _terminal), terminal_wall.get("normal", _terminal_normal), false, terminal_wall)


func _detonate(at: Vector2, normal: Vector2, direct: bool, wall: Dictionary = {}) -> void:
	var projectile_id := 0
	if is_instance_valid(_projectile):
		projectile_id = _projectile.get_instance_id()
		_projectile.global_position = at
		_projectile.call(&"finish")
	_projectile = null
	_remaining = 0.0
	last_impact = at
	var patch := GroundFire.new()
	patch.origin = at
	patch.line_origin = at + normal * 1.0
	patch.scale = _fireball_scale()
	patch.seconds = SALVAGE_POOL_SECONDS if fireball_overcharged else POOL_SECONDS
	patch.floor = _pool_floor(at, normal, patch.scale)
	if not patch.floor.is_empty():
		_ground_fire.append(patch)
	patch.visual = _make_visual("head_fire_impact", at, Vector2.RIGHT)
	if is_instance_valid(patch.visual):
		patch.visual.global_scale *= patch.scale
		var animation := patch.visual.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if animation != null and fireball_overcharged:
			animation.speed_scale = POOL_SECONDS / SALVAGE_POOL_SECONDS
	_clip_visual(patch.visual, patch.floor)
	fireball_impact.emit(at)
	var foot: Vector2 = _room.runner.feet.global_position
	var blast_offset := (foot - at) / (BLAST_RADII * patch.scale)
	var blast: bool = blast_offset.length_squared() <= 1.0 and _room.combat._inside(foot) \
		and _room.combat.cast_wall(patch.line_origin, foot).is_empty()
	if direct or blast:
		_burn_cooldown = float(_room.combat.burn_interval)
		_room.apply_melee_hit(_room.combat.blast_damage)
	if not wall.is_empty():
		var impact_wall := wall.duplicate()
		impact_wall["projectile_id"] = projectile_id
		impact_wall["projectile_kind"] = &"fireball"
		fireball_wall_impact.emit(impact_wall, at)


func _advance_breath(dt: float, foot: Vector2) -> void:
	_breath_age += dt
	if _breath_age >= BREATH_BURN_SECONDS:
		_breath_floor.clear()
		_breath_age = -1.0
		flame_front = 0.0
		return
	flame_front = _distance_at(BREATH_FRONT_KEYS, _breath_age)
	if not _room.combat._inside(foot) or not _contains(_breath_floor, foot) \
			or not _room.combat.cast_wall(_breath_origin, foot).is_empty():
		return
	var from_mouth := foot - _breath_origin
	var distance := from_mouth.dot(_breath_axis)
	if not _breath_hit and _breath_stream_reaches(distance, flame_front, _breath_age):
		_breath_hit = true
		_burn_cooldown = float(_room.combat.burn_interval)
		_room.apply_melee_hit(_room.combat.burn_damage)
	elif distance <= _distance_at(BREATH_GROUND_KEYS, _breath_age):
		_burn_player()


func _advance_ground_fire(dt: float, foot: Vector2) -> void:
	var inside: bool = _room.combat._inside(foot)
	for i in range(_ground_fire.size() - 1, -1, -1):
		var patch := _ground_fire[i]
		patch.age += dt
		if patch.age >= patch.seconds:
			if is_instance_valid(patch.visual):
				patch.visual.hide()
				patch.visual.queue_free()
			_ground_fire.remove_at(i)
			continue
		if patch.seconds < POOL_SECONDS and is_instance_valid(patch.visual):
			patch.visual.modulate.a = 1.0 - smoothstep(patch.seconds - 0.20, patch.seconds, patch.age)
		var fraction := _distance_at(POOL_GROWTH_KEYS, patch.age) / POOL_RADII.x
		var offset := (foot - patch.origin) / (POOL_RADII * patch.scale)
		if (inside and offset.length_squared() <= fraction * fraction and _contains(patch.floor, foot)
				and _room.combat.cast_wall(patch.line_origin, foot).is_empty()):
			_burn_player()
			if _room.hero.is_dead:
				return


func _burn_player() -> void:
	if _burn_cooldown <= 0.0:
		_burn_cooldown = float(_room.combat.burn_interval)
		_room.apply_melee_hit(_room.combat.burn_damage)


func _distance_at(keys: Array[Vector2], seconds: float) -> float:
	for index in range(1, keys.size()):
		if seconds <= keys[index].x:
			var start := keys[index - 1]
			var end := keys[index]
			return lerpf(start.y, end.y, clampf(inverse_lerp(start.x, end.x, seconds), 0.0, 1.0)) * ART_TO_WORLD
	return keys[-1].y * ART_TO_WORLD


func _make_visual(id: String, at: Vector2, bearing: Vector2) -> Node2D:
	var effect := _spawn_fx.call(id, at, bearing) as Node2D
	if is_instance_valid(effect):
		effect.global_scale = Vector2.ONE * ART_TO_WORLD
		_visuals.append(effect)
	return effect


func _clip_visual(effect: Node2D, floor: Array[PackedVector2Array]) -> void:
	if not is_instance_valid(effect) or floor.is_empty():
		return
	var mask := Polygon2D.new()
	mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	mask.z_index = effect.z_index
	mask.z_as_relative = effect.z_as_relative
	effect.get_parent().add_child(mask)
	mask.global_position = effect.global_position
	var vertices := PackedVector2Array()
	var faces: Array[PackedInt32Array] = []
	for piece in floor:
		var face := PackedInt32Array()
		for point in piece:
			face.append(vertices.size())
			vertices.append(mask.to_local(point))
		faces.append(face)
	mask.polygon = vertices
	mask.polygons = faces
	effect.reparent(mask, true)
	# Compatibility draws a clip on one canvas depth. Keep the authored order
	# among the particle sheets while placing all of them on the mask's depth.
	var layers := effect.get_children().filter(func(layer: Node) -> bool: return layer is CanvasItem)
	layers.sort_custom(func(a: CanvasItem, b: CanvasItem) -> bool:
		return a.z_index < b.z_index or (a.z_index == b.z_index and a.get_index() < b.get_index()))
	for i in layers.size():
		effect.move_child(layers[i], i)
		layers[i].z_index = 0
		layers[i].z_as_relative = true
		layers[i].show_behind_parent = false
	effect.z_index = 0
	effect.z_as_relative = true
	effect.tree_exited.connect(mask.queue_free, CONNECT_ONE_SHOT)


func _breath_wedge(muzzle: Vector2, axis: Vector2) -> Array[PackedVector2Array]:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in 17:
		var fraction := float(i) / 16.0
		var width := lerpf(5.0 * ART_TO_WORLD, BREATH_HALF_WIDTH, pow(fraction, 0.86))
		var point := muzzle + axis * (BREATH_REACH * fraction)
		left.append(point - axis.orthogonal() * width)
		right.append(point + axis.orthogonal() * width)
	right.reverse()
	left.append_array(right)
	var clearance := atan2(BREATH_HALF_WIDTH, BREATH_REACH) + 0.17
	var result: Array[PackedVector2Array] = []
	for shape in _space.breath_floor(muzzle, axis, clearance, BREATH_REACH + 21.0):
		_append_valid(result, Geometry2D.intersect_polygons(left, shape))
	return result


func _close_fireball_lane(muzzle: Vector2, terminal: Vector2) -> Array[PackedVector2Array]:
	# Enclose the same growing collision discs that check the player's feet in flight.
	var flight := muzzle.distance_to(terminal) / FIREBALL_SPEED
	var grow_until := minf(flight, GROWTH_SECONDS)
	var tick := 1.0 / Engine.physics_ticks_per_second
	var dots := PackedVector2Array()
	for index in range(9):
		var age := grow_until * float(index) / 8.0 if index < 8 else flight
		var center := muzzle.lerp(terminal, age / flight)
		var radius: float = _projectile_radius(minf(age + tick, flight)) + _room.combat.player_radius
		for spoke in range(12):
			dots.append(center + Vector2.from_angle(TAU * float(spoke) / 12.0) * radius / cos(PI / 12.0))
	var hull := Geometry2D.convex_hull(dots)
	if hull.size() > 1 and hull[0] == hull[-1]:
		hull.resize(hull.size() - 1)
	return _clip_to_deck(hull)


func _projectile_radius(age: float) -> float:
	return FIREBALL_RADIUS * lerpf(0.16, 1.0, smoothstep(0.0, GROWTH_SECONDS, age))


func _breath_stream_reaches(distance: float, front: float, age: float) -> bool:
	return age < BREATH_STREAM_SECONDS and distance <= maxf(0.0, front - 18.0 * ART_TO_WORLD) \
		and distance >= _distance_at(BREATH_TAIL_KEYS, age) - 18.0


func _fireball_scale() -> float:
	return SALVAGE_FIREBALL_SCALE if fireball_overcharged else 1.0


func _pool_floor(center: Vector2, normal: Vector2, radius_scale := 1.0) -> Array[PackedVector2Array]:
	var source := center + normal * 1.0
	var outline := PackedVector2Array()
	for i in 56:
		var tip := center + Vector2.from_angle(TAU * float(i) / 56.0) * POOL_RADII * radius_scale
		outline.append(_space.visible_point(source, tip))
	return _clip_to_deck(outline)


func _clip_to_deck(shape: PackedVector2Array) -> Array[PackedVector2Array]:
	var parts: Array[PackedVector2Array] = []
	for surface: Polygon2D in _room.map.get_walk_surfaces():
		if surface.is_visible_in_tree():
			_append_valid(parts, Geometry2D.intersect_polygons(shape, surface.global_transform * surface.polygon))
	return parts


func _append_valid(destination: Array[PackedVector2Array], pieces: Array[PackedVector2Array]) -> void:
	for piece in pieces:
		if piece.size() >= 3 and not Geometry2D.triangulate_polygon(piece).is_empty():
			destination.append(piece)


func _contains(shapes: Array[PackedVector2Array], at: Vector2) -> bool:
	for shape in shapes:
		if Geometry2D.is_point_in_polygon(at, shape):
			return true
	return false


func _can_clear_warning(axis: Vector2, footprint: Array[PackedVector2Array]) -> bool:
	var foot: Vector2 = _room.runner.feet.global_position
	if not _contains(footprint, foot):
		return true
	var side := axis.orthogonal()
	for direction in [side, -side, axis, -axis]:
		for distance in [64.0, 103.0, 145.0]:
			var escape: Vector2 = foot + direction * distance
			if _contains(footprint, escape) or not _room.combat.body_fits(escape, _room.combat.player_radius):
				continue
			if _room.barrage_chase_enabled and _room.runner.test_move(_room.runner.global_transform, escape - foot):
				continue
			if _room.combat.cast_wall(foot, escape).is_empty():
				return true
	return false


func _close_escape_available(plan: Dictionary, foot: Vector2, warning_seconds: float) -> bool:
	var runner: CharacterBody2D = _room.runner
	if not _room.runner.controls_enabled or not _room.combat._inside(foot) or _remaining > 0.0:
		return false
	var tick := 1.0 / Engine.physics_ticks_per_second
	var reaction_ticks := ceili(CLOSE_REACTION_SECONDS / tick)
	var collision := KinematicCollision2D.new()
	var body_at_reaction := runner.global_transform
	body_at_reaction.origin += foot - _room.runner.feet.global_position
	if (runner.test_move(body_at_reaction, Vector2.ZERO, collision, runner.safe_margin, true)
			and collision.get_travel().length_squared() > CLOSE_ESCAPE_MARGIN * CLOSE_ESCAPE_MARGIN):
		return false
	var drift := runner.get_real_velocity() * tick
	var reaction := foot
	for index in range(reaction_ticks):
		var travel := _escape_travel(body_at_reaction, drift, collision)
		var time := (index + 1) * tick
		var next := reaction + travel
		if (not _room.combat._inside(next) or _residual_fire_at(next, time)
				or _close_attack_hits(plan, reaction, next, time - warning_seconds, tick)):
			return false
		body_at_reaction.origin += travel
		reaction = next

	var footprint: Array[PackedVector2Array] = plan.footprint
	if _clear_of_close_warning(footprint, reaction):
		return true
	var speed: float = _room.runner.move_speed * _room.runner.web_movement_factor()
	if _room.runner.sprint_window_focused:
		speed *= _room.runner.sprint_multiplier
	var pull: Vector2 = _room.runner.encounter_velocity
	var time_after_fire: float = (float(plan.flight) + POOL_GROWTH_KEYS[-1].x if plan.attack == &"fireball"
		else BREATH_FRONT_KEYS[-1].x)
	var ticks := ceili((warning_seconds + time_after_fire) / tick)
	for action in CLOSE_ESCAPE_INPUTS:
		var steering: Vector2 = _room.runner.map_movement_direction(action.normalized()) \
			- pull / maxf(1.0, _room.runner.move_speed)
		var motion := (steering * speed + pull) * tick
		var position := reaction
		var body := body_at_reaction
		for index in range(reaction_ticks + 1, ticks + 1):
			var travel := _escape_travel(body, motion, collision)
			if travel.is_zero_approx():
				break
			var next := position + travel
			var time := index * tick
			if (not _room.combat._inside(next) or _residual_fire_at(next, time)
					or _close_attack_hits(plan, position, next, time - warning_seconds, tick)):
				break
			if _clear_of_close_warning(footprint, next):
				return true
			body.origin += travel
			position = next
	return false


func _escape_travel(body: Transform2D, motion: Vector2, contact: KinematicCollision2D) -> Vector2:
	var runner: CharacterBody2D = _room.runner
	if motion.is_zero_approx() or not runner.test_move(body, motion, contact, runner.safe_margin):
		return motion
	var travel := contact.get_travel()
	var slide := contact.get_remainder().slide(contact.get_normal())
	body.origin += travel
	if not slide.is_zero_approx() and runner.test_move(body, slide, contact, runner.safe_margin):
		slide = contact.get_travel()
	return travel + slide


func _clear_of_close_warning(footprint: Array[PackedVector2Array], at: Vector2) -> bool:
	if _contains(footprint, at):
		return false
	for shape in footprint:
		for index in shape.size():
			var nearest := Geometry2D.get_closest_point_to_segment(at, shape[index], shape[(index + 1) % shape.size()])
			if at.distance_squared_to(nearest) <= CLOSE_ESCAPE_MARGIN * CLOSE_ESCAPE_MARGIN:
				return false
	return true


func _residual_fire_at(at: Vector2, seconds: float) -> bool:
	for patch in _ground_fire:
		if (patch.age + seconds < patch.seconds and _contains(patch.floor, at)
				and _room.combat.cast_wall(patch.line_origin, at).is_empty()):
			return true
	return (_breath_age >= 0.0 and _breath_age + seconds < BREATH_BURN_SECONDS
		and _contains(_breath_floor, at) and _room.combat.cast_wall(_breath_origin, at).is_empty())


func _close_attack_hits(plan: Dictionary, from: Vector2, to: Vector2, age: float, tick: float) -> bool:
	if age < 0.0:
		return false
	var muzzle: Vector2 = plan.muzzle
	var axis: Vector2 = plan.axis
	if plan.attack == &"breath":
		if not _contains(plan.footprint, to) or not _room.combat.cast_wall(muzzle, to).is_empty():
			return false
		var reach := (to - muzzle).dot(axis)
		return (_breath_stream_reaches(reach, _distance_at(BREATH_FRONT_KEYS, age), age)
			or reach <= _distance_at(BREATH_GROUND_KEYS, age))

	var flight: float = plan.flight
	if age - tick <= flight:
		var tail := muzzle + axis * (maxf(0.0, age - tick) * FIREBALL_SPEED)
		var head := muzzle + axis * (minf(age, flight) * FIREBALL_SPEED)
		var contact := _space.contact_fraction(tail - from, head - to, _projectile_radius(age), Vector2.ZERO)
		if contact >= 0.0 and _room.combat.cast_wall(tail.lerp(head, contact), from.lerp(to, contact)).is_empty():
			return true
	if age < flight:
		return false
	var terminal: Vector2 = plan.terminal
	var offset := to - terminal
	var scale: float = plan.scale
	var blast := (age - tick <= flight and (offset / (BLAST_RADII * scale)).length_squared() <= 1.0)
	var growth := _distance_at(POOL_GROWTH_KEYS, age - flight) / POOL_RADII.x
	var burn := (offset / (POOL_RADII * scale)).length_squared() <= growth * growth
	var line_origin: Vector2 = terminal + plan.normal
	return (blast or (burn and _contains(plan.pool, to))) and _room.combat.cast_wall(line_origin, to).is_empty()


func _draw() -> void:
	if not _tracking_attack.is_empty():
		var tint := Color(1.0, 0.48, 0.24, 0.78 + 0.16 * sin(_tracking_age * 18.0))
		var shadow := Color(0.27, 0.09, 0.07, 0.80)
		var from := to_local(_tracking_muzzle)
		var tip := to_local(_tracking_tip)
		draw_dashed_line(from, tip, shadow, 3.5, 11.0, false)
		draw_dashed_line(from, tip, tint, 1.5, 11.0, false)
		draw_arc(tip, 15.0, 0.0, TAU, 20, shadow, 3.5)
		draw_arc(tip, 15.0, 0.0, TAU, 20, tint, 1.5)
		draw_line(from, from + from.direction_to(tip) * 9.0, Color(1.0, 0.65, 0.23), 3.0)
		return
	if _warning.is_empty():
		return
	var pulse := 0.75 + 0.21 * sin(_warning_age * 22.0)
	var inverse := global_transform.affine_inverse()
	for area in _warning:
		var outline := inverse * area
		draw_colored_polygon(outline, Color(0.79, 0.15, 0.09, 0.28 * pulse))
		outline.append(outline[0])
		draw_polyline(outline, Color(1.0, 0.41, 0.22, pulse), 1.8)
	var mouth := to_local(_muzzle).round()
	draw_rect(Rect2(mouth - Vector2(4.0, 2.0), Vector2(8.0, 4.0)), Color(1.0, 0.43, 0.11, pulse))
	draw_rect(Rect2(mouth - Vector2(2.0, 1.0), Vector2(4.0, 2.0)), Color(1.0, 0.79, 0.36, pulse))
