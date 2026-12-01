extends Node2D

signal resolved(kind: StringName, at: Vector2, normal: Vector2, hit_actor: Node2D, damage: int)

const TRACE := preload("res://scenes/weapons/laser_trace.gd")
const FLIGHT_VISUAL := preload("res://bracket_pulse_fx/wave.gd")
const MUZZLE_VISUAL := preload("res://bracket_pulse_fx/burst.gd")
const SPEED := 750.0
const REACH := 220.0
const HEAVY_DISTANCE := 100.0
const HEAVY_CHARGE := 0.60
const EPSILON := 0.0001
const CONTACT_MARGIN := 0.015
const WALL_LAYER := 1
const ENEMY_LAYER := 4

# +X is the leading edge. Preserve the tested 30-unit sweep profile.
const OUTLINE := [Vector2(-8, -15), Vector2(-4, -11), Vector2(-1, -6), Vector2(0, -2),
	Vector2(0, 2), Vector2(-1, 6), Vector2(-4, 11), Vector2(-8, 15), Vector2(-10, 11), Vector2(-10, -11)]

var shooter: Node2D
var visual: FLIGHT_VISUAL
var muzzle_flash: MUZZLE_VISUAL
var distance := 0.0
var query := PhysicsShapeQueryParameters2D.new()
var floor_limit := REACH
var shot_reach := REACH
var charge_seconds := 0.0
var axis := Vector2.RIGHT
var enemy_mask := ENEMY_LAYER
var _spent := false


func _ready() -> void:
	var hull := ConvexPolygonShape2D.new()
	hull.points = PackedVector2Array(OUTLINE)
	query.shape = hull
	query.collide_with_areas = true
	query.collide_with_bodies = true
	z_index = 9
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func launch(at: Vector2, direction: Vector2, bounds: Rect2, reach := REACH) -> void:
	global_position = at
	global_rotation = direction.angle()
	axis = direction
	shot_reach = reach
	floor_limit = minf(shot_reach, TRACE.distance_to_boundary(at, axis, bounds))
	update_flight_visual(0.0)


func _physics_process(delta: float) -> void:
	advance_wave(delta)


func advance_wave(delta: float) -> void:
	if _spent:
		return
	var step := minf(delta * SPEED, floor_limit - distance)
	var space := get_world_2d().direct_space_state
	var wall := first_contact(space, axis * step, WALL_LAYER)
	var enemy := first_contact(space, axis * step, enemy_mask)
	var hits_enemy: bool = not enemy.is_empty() and (wall.is_empty() or enemy.fraction + EPSILON < wall.fraction)
	var first := enemy if hits_enemy else wall
	if not first.is_empty():
		distance += step * first.fraction
		global_position += axis * step * first.fraction
		update_flight_visual(delta * first.fraction)
		var actor := TRACE.damage_receiver(instance_from_id(first.collider_id)) as Node2D if hits_enemy else null
		finish(first.point, first.normal, actor, &"hit" if hits_enemy else &"wall")
		return
	distance += step
	global_position += axis * step
	update_flight_visual(delta)
	if distance >= floor_limit - EPSILON:
		finish(global_position, -axis, null, &"end")


func update_flight_visual(delta: float) -> void:
	if is_instance_valid(visual):
		visual.set_flight(global_position, distance, shot_reach, delta)


func first_contact(space: PhysicsDirectSpaceState2D, motion: Vector2, mask: int) -> Dictionary:
	query.collision_mask = mask
	query.transform = global_transform
	query.motion = Vector2.ZERO
	query.margin = 0.0
	var initial := space.get_rest_info(query)
	if not initial.is_empty():
		initial.fraction = 0.0
		return initial
	if motion.is_zero_approx():
		return {}
	query.motion = motion
	var fraction := space.cast_motion(query)
	query.motion = Vector2.ZERO
	query.margin = CONTACT_MARGIN
	var safe := fraction[0]
	var unsafe := fraction[1]
	query.transform.origin = global_position + motion * unsafe
	var contact := space.get_rest_info(query)
	if contact.is_empty():
		return {}
	# Refine the contact inside the sweep interval, including large physics steps
	# that might otherwise round a hit past the 100-unit damage boundary.
	for i in range(5):
		if (unsafe - safe) * motion.length() <= CONTACT_MARGIN:
			break
		var middle := (safe + unsafe) * 0.5
		query.transform.origin = global_position + motion * middle
		var sample := space.get_rest_info(query)
		if sample.is_empty():
			safe = middle
		else:
			unsafe = middle
			contact = sample
	contact.fraction = unsafe
	return contact


static func is_heavy_charge(held: float) -> bool:
	return held + 0.000001 >= HEAVY_CHARGE


func is_heavy_contact() -> bool:
	return is_heavy_charge(charge_seconds) and distance <= HEAVY_DISTANCE + CONTACT_MARGIN


func finish(at: Vector2, normal: Vector2, actor: Node2D, kind: StringName) -> void:
	if _spent:
		return
	_spent = true
	var damage := 0
	var amount := 2 if is_heavy_contact() else 1
	if is_instance_valid(actor) and actor.has_method("take_directional_pulse_contact"):
		damage = actor.take_directional_pulse_contact(amount, shooter, at, normal)
	elif is_instance_valid(actor) and actor.has_method("apply_damage"):
		var before: int = actor.health if "health" in actor else 0
		if actor.has_method("take_weapon_contact"):
			actor.take_weapon_contact(amount, at, shooter)
		elif actor.has_method("take_pulse_hit"):
			actor.take_pulse_hit(amount, shooter)
		else:
			actor.apply_damage(amount)
		if is_instance_valid(actor) and "health" in actor:
			damage = maxi(0, before - int(actor.health))
	set_physics_process(false)
	if kind == &"wall":
		var outward := normal if not normal.is_zero_approx() else -axis
		if is_instance_valid(muzzle_flash):
			muzzle_flash.clip_to_wall(at, outward)
		if is_instance_valid(visual):
			visual.clip_to_wall(at, outward)
	if is_instance_valid(visual):
		visual.finish(kind != &"end")
	resolved.emit(kind, at, normal, actor, damage)
	queue_free()
