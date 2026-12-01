extends "res://tests/manual/b_combat/spine_hauler/hauler.gd"
## Shared heavy sweep for the independent deck and the checkpoint on the original Spine map.

const HEAVY_TAIL := preload("res://tests/manual/b_combat/spine_hauler/heavy_tail.gd")
const SCRAP_DROP_DELAY := 0.06
const HEAVY_DAMAGE := 2

signal heavy_scrap_landed(at: Vector2)

@export_category("重尾横扫")
@export_range(0.35, 1.5, 0.01) var sweep_warning := 0.62
@export_range(0.25, 0.9, 0.01) var sweep_seconds := 0.46
@export_range(85.0, 155.0, 1.0) var sweep_degrees := 128.0
@export_range(0.0, 70.0, 1.0) var sweep_extension := 51.0
@export_range(0.15, 2.0, 0.01) var sweep_hold := 0.75
@export_range(0.14, 0.75, 0.01) var sweep_retract := 0.24
@export_range(0.0, 6.0, 0.1) var sweep_scrap_lifetime := 3.0

var heavy := HEAVY_TAIL.new()
var sweep_pose := Vector2.ZERO
var sweep_tip := Vector2.INF
var dropped_scrap := false
var foot_radius := 0.0
var _sweep_shell := CircleShape2D.new()
var _sweep_query := PhysicsShapeQueryParameters2D.new()


func setup(active_arena: Node2D, map: Node2D, hero: CharacterBody2D,
		first_valve: StaticBody2D, gate: bool) -> void:
	heavy.clear()
	sweep_pose = Vector2.ZERO
	sweep_tip = Vector2.INF
	var feet: CollisionShape2D = hero.get_node("CollisionShape2D")
	foot_radius = (feet.shape as CircleShape2D).radius * hero.global_scale.x
	_sweep_query.shape = _sweep_shell
	_sweep_query.collision_mask = 1
	visual.clipped_tail = gate
	super.setup(active_arena, map, hero, first_valve, gate)


func _prepare_heavy_sweep(heading: Vector2, preferred_side: float) -> bool:
	tail_joint = parts[3].global_position
	tail_rest.clear()
	tail_axes.clear()
	var radii := PackedFloat32Array()
	for i in range(4, parts.size()):
		tail_rest.append(parts[i].global_position - tail_joint)
		tail_axes.append(axes[i])
		radii.append(parts[i].radius)
	var space := get_world_2d().direct_space_state
	if not heavy.plan(tail_joint, tail_rest, radii, heading, deg_to_rad(sweep_degrees),
			sweep_extension, preferred_side, space, _sweep_body_fits) or not _leaves_an_escape():
		heavy.clear()
		return false
	attack_is_tail = true
	attack_spent = false
	tail_angle = heavy.turn
	sweep_pose = Vector2.ZERO
	sweep_tip = Vector2.INF
	dropped_scrap = false
	_enter_phase(Phase.WINDUP, sweep_warning)
	return true


func _leaves_an_escape() -> bool:
	return true


func _advance_heavy_phase() -> bool:
	if not at_gate or not attack_is_tail:
		return false
	match phase:
		Phase.WINDUP:
			var brace := smoothstep(0.0, 1.0, 1.0 - phase_time / sweep_warning)
			_set_sweep_pose(heavy.poses[0] * brace)
			if phase_time <= 0.0:
				_enter_phase(Phase.TAIL, sweep_seconds)
		Phase.TAIL:
			_advance_sweep()
		Phase.TAIL_HOLD:
			if not dropped_scrap and phase_time <= sweep_hold - SCRAP_DROP_DELAY:
				dropped_scrap = true
				_add_scrap()
				if sweep_tip.is_finite():
					heavy_scrap_landed.emit(sweep_tip)
			if phase_time <= 0.0:
				_enter_phase(Phase.TAIL_RETRACT, sweep_retract)
		Phase.TAIL_RETRACT:
			# Retrace the cleared path with the teeth folded. No attack on return.
			var index := clampi(floori(HEAVY_TAIL.SAMPLES * phase_time / (sweep_retract * 0.75)), 0, HEAVY_TAIL.SAMPLES)
			var pose := heavy.poses[index]
			pose *= smoothstep(0.0, 1.0, phase_time / (sweep_retract * 0.25))
			_set_sweep_pose(pose)
			if phase_time <= 0.0:
				_place_sections(true)
				heavy.clear()
				_after_heavy_sweep()
		_:
			return false
	return true


func _after_heavy_sweep() -> void:
	_next_dock()


func _sweep_body_fits(at: Vector2, footprint: float) -> bool:
	if not _has_floor(at, footprint):
		return false
	_sweep_shell.radius = footprint
	_sweep_query.transform = Transform2D(0.0, at)
	return get_world_2d().direct_space_state.intersect_shape(_sweep_query, 1).is_empty()


func _set_sweep_pose(pose: Vector2) -> void:
	sweep_pose = pose
	for i in tail_rest.size():
		var part := parts[4 + i]
		part.global_position = heavy.bone_position(i, pose)
		axes[4 + i] = tail_axes[i].rotated(pose.x)
		part.set_solid(part.visible and _has_floor(part.global_position, part.radius))
	sweep_tip = Vector2.INF
	for polygon in heavy.clipped(heavy.blade(pose)):
		var at := heavy.contact(pose)
		if heavy.contains(polygon, at):
			sweep_tip = at
			break
		sweep_tip = polygon[0].lerp(polygon[1], 0.5)


func _advance_sweep() -> void:
	var fraction := clampf(1.0 - phase_time / sweep_seconds, 0.0, 1.0)
	var index := floori(fraction * HEAVY_TAIL.SAMPLES)
	for i in range(heavy.last_index, index):
		_set_sweep_pose(heavy.poses[i + 1])
		if not attack_spent and parts[-1].solid:
			_sweep_hit(heavy.slices[i])
	heavy.last_index = index
	if phase_time <= 0.0:
		if sweep_tip.is_finite():
			visual.heavy_tail_contact(sweep_tip)
		_enter_phase(Phase.TAIL_HOLD, sweep_hold)


func _sweep_hit(polygons: Array) -> void:
	var at := player.global_position
	if not _can_hit_from(heavy.pivot):
		return
	for polygon in polygons:
		if heavy.contains(polygon, at, foot_radius):
			attack_spent = true
			player.apply_damage(HEAVY_DAMAGE)
			return


func _can_hit_from(at: Vector2) -> bool:
	if not at_gate:
		return true
	if not _has_floor(at, 1.0):
		return false
	var ray := PhysicsRayQueryParameters2D.create(at, player.global_position, 1)
	return get_world_2d().direct_space_state.intersect_ray(ray).is_empty()


func _scrap_fits(point: Vector2, span: Vector2) -> bool:
	var bounds := Rect2(point - span * 0.5, span)
	for corner in [bounds.position, Vector2(bounds.end.x, bounds.position.y),
			bounds.end, Vector2(bounds.position.x, bounds.end.y)]:
		if not terrain.is_walkable_point(arena.to_global(corner)):
			return false
	if bounds.grow(foot_radius + 2.0).has_point(arena.to_local(player.global_position)):
		return false
	var shape := RectangleShape2D.new()
	shape.size = span
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(arena.global_rotation, arena.to_global(point))
	query.collision_mask = 1
	if not get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty():
		return false
	for part in parts:
		if bounds.grow(part.radius + 2.0).has_point(arena.to_local(part.global_position)):
			return false
	for index in range(0, heavy.poses.size(), 2):
		for i in tail_rest.size():
			if bounds.grow(parts[i + 4].radius + 2.0).has_point(arena.to_local(heavy.bone_position(i, heavy.poses[index]))):
				return false
	return true


func _place_scrap(point: Vector2, span: Vector2) -> void:
	_scrap_size = span
	_scrap_shape.shape.size = span
	_scrap.global_position = arena.to_global(point)
	_scrap.global_rotation = arena.global_rotation
	_scrap_left = sweep_scrap_lifetime
	_scrap_shape.set_deferred("disabled", false)


func brush_extended() -> bool:
	return phase in [Phase.TAIL, Phase.TAIL_HOLD] if at_gate else super.brush_extended()


func brush_contact() -> Vector2:
	return sweep_tip if at_gate and brush_extended() else super.brush_contact()


func brush_scraping() -> bool:
	return phase == Phase.TAIL if at_gate else super.brush_scraping()


func _draw_tail_warning() -> void:
	for polygon in heavy.outline:
		var edge := _local_polygon(polygon)
		draw_colored_polygon(edge, Color(0.80, 0.38, 0.16, 0.19))
		edge.append(edge[0])
		draw_polyline(edge, Color("d9a05c"), 1.5, true)


func _local_polygon(world: PackedVector2Array) -> PackedVector2Array:
	var local := PackedVector2Array()
	for point in world:
		local.append(to_local(point))
	return local


func _draw() -> void:
	super._draw()
	if not at_gate or not brush_extended():
		return
	var fade := 1.0 if phase == Phase.TAIL else clampf(1.0 - (sweep_hold - phase_time) / 0.15, 0.0, 1.0)
	if fade <= 0.0:
		return
	for i in range(maxi(0, heavy.last_index - 5), heavy.last_index):
		for polygon in heavy.slices[i]:
			draw_colored_polygon(_local_polygon(polygon), Color(0.92, 0.42, 0.17, fade * 0.12))
	for polygon in heavy.clipped(heavy.blade(sweep_pose)):
		draw_colored_polygon(_local_polygon(polygon), Color(1.0, 0.65, 0.32, fade * 0.34))
		var axis := heavy.pivot.direction_to(heavy.contact(sweep_pose))
		var edge := PackedVector2Array()
		for i in polygon.size():
			var a := polygon[i]
			var b := polygon[(i + 1) % polygon.size()]
			if (b - a).length_squared() > 1.0 and absf(a.direction_to(b).dot(axis)) < 0.40:
				edge.append(to_local(a))
				edge.append(to_local(b))
		if not edge.is_empty():
			draw_multiline(edge, Color(1.0, 0.77, 0.43, fade * 0.82), 2.0)


func _draw_scrap() -> void:
	if not at_gate:
		super._draw_scrap()
		return
	var corner := arena.to_local(_scrap.global_position) - _scrap_size * 0.5
	_draw_arena_shape(Rect2(corner, _scrap_size), Color("#4e3b36"), Color("#a48464"))
	for i in range(7, int(_scrap_size.x) - 5, 13):
		var chip := corner + Vector2(i, 5 + (i * 7) % 12)
		var a := to_local(arena.to_global(chip))
		var b := to_local(arena.to_global(chip + Vector2(6, 2.0 if i % 2 == 0 else -3.0)))
		draw_line(a, b, Color("#8a6855"), 3.0)
