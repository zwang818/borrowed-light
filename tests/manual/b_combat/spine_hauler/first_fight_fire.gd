extends RefCounted
## One traveling fireball, with independent point-anchored blast and ground patches.

const FX := preload("first_fight_fx.gd")
const NATIVE_FIRE := preload("art/first_fight/hauler_fire/fireball.tscn")
const FIRE_VISUAL := preload("art/first_fight/hauler_fire/fireball.gd")
const GROWTH_SECONDS := 0.13
const MOUTH_SCALE := 0.16

var fight
var shot: FIRE_VISUAL
var direction := Vector2.ZERO
var remaining := 0.0
var flight_age := 0.0
var turn_used := 0.0
var tracking_locked := false
var grows_from_mouth := false
var patches: Array[Dictionary] = []
var last_impact := Vector2.INF
var last_terminal: StringName = &""


func launch(at: Vector2, axis: Vector2, mouth_launch := false, inner: Vector2 = Vector2.INF) -> void:
	if is_instance_valid(shot):
		return
	shot = NATIVE_FIRE.instantiate() as FIRE_VISUAL
	fight.fx.add_child(shot)
	direction = axis.normalized() if not axis.is_zero_approx() else Vector2.RIGHT
	grows_from_mouth = mouth_launch
	var wall: Dictionary = fight.cast_wall(inner, at) if inner.is_finite() else {}
	var start: Vector2 = wall.get("position", at)
	shot.launch(start, direction, _flight_scale(0.0), not mouth_launch)
	fight.play_audio(&"fireball/launch", at)
	if fight.audio != null and wall.is_empty():
		fight.audio.start_flight(start)
	remaining = fight.fireball_range
	flight_age = 0.0
	turn_used = 0.0
	tracking_locked = not _can_track(start, fight.boss.player.global_position)
	last_impact = Vector2.INF
	last_terminal = &""
	if not wall.is_empty():
		_impact(start, wall.normal, &"boundary" if wall.collider in fight.barriers else &"wall")


func advance(dt: float) -> void:
	if is_instance_valid(shot):
		_advance_shot(dt)
	for i in range(patches.size() - 1, -1, -1):
		var patch := patches[i]
		patch.age += dt
		if patch.age >= fight.burn_seconds:
			patches.remove_at(i)
		elif patch.age >= patch.next_tick:
			patch.next_tick += fight.burn_interval
			if fight.in_area(patch.origin, patch.burn_radius):
				fight.boss.player.apply_damage(fight.burn_damage)


func _advance_shot(dt: float) -> void:
	var from := shot.global_position
	var hero_at: Vector2 = fight.boss.player.global_position
	_update_heading(from, hero_at, dt)
	var step := minf(remaining, fight.fireball_speed * dt)
	var finish := from + direction * step
	var hit: Dictionary = fight.cast_wall(from, finish)
	var limit: Vector2 = hit.get("position", finish)
	var radius: float = fight.fireball_contact_radius * _flight_scale(flight_age) + fight.player_radius
	var contact := 0.0 if from.distance_squared_to(hero_at) <= radius * radius else \
		Geometry2D.segment_intersects_circle(from, limit, hero_at, radius)
	if contact >= 0.0 and (hit.is_empty() or contact < 1.0):
		var at := from.lerp(limit, contact)
		if fight.can_hurt_from(at):
			_impact(at, Vector2.ZERO, &"player")
			return
	if not hit.is_empty():
		var terminal: StringName = &"boundary" if hit.collider in fight.barriers else &"wall"
		_impact(hit.position, hit.normal, terminal)
		return
	shot.set_flight(finish, direction, _flight_scale(flight_age))
	if fight.audio != null:
		fight.audio.move_flight(finish)
	remaining = maxf(0.0, remaining - step)
	if finish.distance_squared_to(hero_at) < fight.fireball_lock_distance * fight.fireball_lock_distance:
		tracking_locked = true
	if remaining <= 0.001:
		_impact(finish, Vector2.ZERO, &"range")


func _can_track(from: Vector2, target: Vector2) -> bool:
	var to_player := target - from
	return to_player.length_squared() >= fight.fireball_lock_distance * fight.fireball_lock_distance \
		and absf(direction.angle_to(to_player)) <= deg_to_rad(fight.fireball_tracking_half_degrees) \
		and fight.cast_wall(from, target).is_empty()


func _flight_scale(age: float) -> float:
	return lerpf(MOUTH_SCALE, 1.0, smoothstep(0.0, GROWTH_SECONDS, age)) if grows_from_mouth else 1.0


func _update_heading(from: Vector2, target: Vector2, dt: float) -> void:
	var before := flight_age
	flight_age += dt
	if tracking_locked:
		return
	if not _can_track(from, target):
		tracking_locked = true
		return
	var start: float = fight.fireball_straight_seconds
	var end: float = start + fight.fireball_tracking_seconds
	var tracking_dt := minf(flight_age, end) - maxf(before, start)
	var budget := deg_to_rad(fight.fireball_max_turn_degrees)
	if tracking_dt > 0.0:
		var limit := minf(deg_to_rad(fight.fireball_turn_rate_degrees) * tracking_dt, maxf(0.0, budget - turn_used))
		var turn := clampf(direction.angle_to(target - from), -limit, limit)
		direction = direction.rotated(turn).normalized()
		turn_used += absf(turn)
	if flight_age >= end or turn_used >= budget - 0.000001:
		tracking_locked = true


func _impact(at: Vector2, normal: Vector2, terminal: StringName) -> void:
	remaining = maxf(0.0, remaining - shot.global_position.distance_to(at))
	shot.set_flight(at, direction, _flight_scale(flight_age))
	shot.detonate(at, normal)
	shot = null
	last_impact = at
	last_terminal = terminal
	# Start LOS on the legal side of the contact; keep all sprites on the exact hit pixel.
	var origin := at + normal * 1.0
	var blast: float = fight.blast_radius
	var burn: float = fight.burn_radius
	var burn_floor: PackedVector2Array = fight.area_polygon(origin, burn)
	if fight.audio != null:
		fight.audio.stop_flight()
		fight.play_audio(&"fireball/detonate", at)
		if burn_floor.size() >= 3:
			fight.play_audio(&"fireball/ground_fire", at)
	if fight.in_area(origin, blast):
		fight.boss.player.apply_damage(fight.blast_damage)
	patches.append({"at": at, "origin": origin, "age": 0.0, "next_tick": fight.burn_interval,
		"burn_radius": burn,
		"burn_floor": burn_floor})


func draw_effects(canvas: Node2D) -> void:
	for patch in patches:
		var at: Vector2 = patch.at
		if patch.burn_floor.size() >= 3:
			var ground := Transform2D(0.0, Vector2.ONE * (patch.burn_radius / 65.0), 0.0, at)
			var fade := clampf((fight.burn_seconds - patch.age) * 2.8, 0.0, 1.0)
			canvas.draw_colored_polygon(canvas.to_local_poly(patch.burn_floor), Color(0.79, 0.28, 0.13, 0.22 * fade))
			FX.clipped(canvas, FX.FIRE, patch.age, ground, [patch.burn_floor], Color(1.0, 1.0, 1.0, fade))


func reset() -> void:
	if is_instance_valid(shot):
		shot.hide()
		shot.queue_free()
	shot = null
	patches.clear()
	direction = Vector2.ZERO
	remaining = 0.0
	flight_age = 0.0
	turn_used = 0.0
	tracking_locked = false
	grows_from_mouth = false
	last_impact = Vector2.INF
	last_terminal = &""
