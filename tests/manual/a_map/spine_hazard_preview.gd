extends Node2D
## Repeatable A preview of the entry devices. Geometry and positions come from the map.
signal actor_hit(device: String)

const METRICS = preload("res://scenes/levels/graybox/graybox_metrics.gd")
const FITTED_VISUALS := preload("res://scenes/gameplay/spine_defense_visuals.gd")
const ORB_SPEED := 294.0
const ORB_RADIUS := 6.0
const ORB_RANGE := 392.0
const MUZZLE_REACH := 34.0
const ORB_PERIOD := 3.7
const ORB_WARNING := 0.62
const ORB_PHASE_STEP := 0.43
const RING_PERIOD := 4.6
const RING_WARNING := 0.86
const RING_SWEEP := 0.82
const RING_WIDTH := 10.0
const RING_PHASE_STEP := 0.51

class Orb:
	var position: Vector2
	var direction: Vector2
	var travel_left := ORB_RANGE

var actor: CharacterBody2D
var cycle_speed := 1.0
var elapsed := 0.0
var emitters: Array[Marker2D] = []
var electrodes: Array[Marker2D] = []
var orbs: Array[Orb] = []
var ring_hit_cycle: Array[int] = []
var arena: PackedVector2Array
var visuals: FITTED_VISUALS

func configure(map: Node2D, target: CharacterBody2D) -> void:
	actor = target
	var shape: Polygon2D = map.get_node("Reservations/DefenseArena")
	for point in shape.polygon:
		arena.append(shape.to_global(point))
	for marker in map.get_node("Markers").get_children():
		match marker.get_meta("role", ""):
			"wall_emitter":
				emitters.append(marker)
			"recessed_electrode":
				electrodes.append(marker)
				ring_hit_cycle.append(-1)
	z_index = 4
	visuals = FITTED_VISUALS.new()
	visuals.name = "FittedDefenseVisuals"
	visuals.hazard = self
	visuals.use_bright_art = uses_bright_art()
	add_child(visuals)
	visuals.mount_devices(map)
	visuals.sync.call_deferred()

func uses_bright_art() -> bool:
	return false

func reset_motion() -> void:
	elapsed = 0.0
	ring_hit_cycle.fill(-1)
	clear_ordnance()

func clear_ordnance() -> void:
	orbs.clear()
	visuals.clear()
	visuals.sync()

func muzzle_at(marker: Marker2D) -> Vector2:
	return marker.global_position + Vector2.from_angle(marker.global_rotation) * MUZZLE_REACH

# Phase uses the saved clock. Animation ages and projectile travel use physical seconds.
func cannon_period() -> float:
	return ORB_PERIOD / cycle_speed

func cannon_age(index: int) -> float:
	return fposmod(elapsed + index * ORB_PHASE_STEP, ORB_PERIOD) / cycle_speed

func electrode_age(index: int) -> float:
	return fposmod(elapsed + index * RING_PHASE_STEP, RING_PERIOD) / cycle_speed

func _physics_process(delta: float) -> void:
	var previous := elapsed
	elapsed += delta * cycle_speed
	var space := get_world_2d().direct_space_state
	var ray := PhysicsRayQueryParameters2D.create(Vector2.ZERO, Vector2.ZERO, 1)
	var new_shot_times: Dictionary[Orb, float] = {}
	for index in range(emitters.size()):
		var phase := index * ORB_PHASE_STEP
		var age := cannon_age(index)
		if age < fposmod(previous + phase, ORB_PERIOD) / cycle_speed:
			var marker := emitters[index]
			var orb := Orb.new()
			orb.direction = Vector2.from_angle(marker.global_rotation)
			orb.position = muzzle_at(marker)
			orbs.append(orb)
			new_shot_times[orb] = age
			visuals.fire(orb.position, orb.direction, marker)

	var in_arena := Geometry2D.is_point_in_polygon(actor.global_position, arena)
	for index in range(orbs.size() - 1, -1, -1):
		var orb := orbs[index]
		# Existing rounds get a full step. A new round starts at the phase crossing.
		var flight_time: float = new_shot_times.get(orb, delta)
		var distance := minf(orb.travel_left, ORB_SPEED * flight_time)
		ray.from = orb.position
		ray.to = orb.position + orb.direction * distance
		var wall := space.intersect_ray(ray)
		var end := ray.to if wall.is_empty() else Vector2(wall.position)
		var closest := Geometry2D.get_closest_point_to_segment(actor.global_position, ray.from, end)
		var before_wall := wall.is_empty() or (actor.global_position - end).dot(wall.normal) >= 0.0
		if in_arena and before_wall and actor.global_position.distance_to(closest) <= ORB_RADIUS + METRICS.BODY_RADIUS:
			visuals.expire(closest, true)
			actor_hit.emit("激光球")
			orbs.remove_at(index)
		elif not wall.is_empty() or orb.travel_left <= distance:
			if not wall.is_empty():
				visuals.hit_wall(end, wall.normal)
			else:
				visuals.expire(end)
			orbs.remove_at(index)
		else:
			orb.position = end
			orb.travel_left -= distance

	for index in range(electrodes.size()):
		var marker := electrodes[index]
		var age := electrode_age(index)
		var cycle_time := elapsed + index * RING_PHASE_STEP
		var cycle := floori(cycle_time / RING_PERIOD)
		var previous_cycle_time := previous + index * RING_PHASE_STEP
		var discharge_phase := RING_WARNING * cycle_speed
		if floori((cycle_time - discharge_phase) / RING_PERIOD) > floori((previous_cycle_time - discharge_phase) / RING_PERIOD):
			visuals.discharge(marker)
		if not in_arena or age < RING_WARNING or age >= RING_WARNING + RING_SWEEP or ring_hit_cycle[index] == cycle:
			continue
		var radius := _wave_radius(marker, age)
		if absf(marker.global_position.distance_to(actor.global_position) - radius) <= METRICS.BODY_RADIUS + RING_WIDTH * 0.5:
			ray.from = marker.global_position
			ray.to = actor.global_position
			if space.intersect_ray(ray).is_empty():
				ring_hit_cycle[index] = cycle
				actor_hit.emit("扩散电圈")
	visuals.sync()

func _wave_radius(marker: Marker2D, age: float) -> float:
	return lerpf(10.0, float(marker.get_meta("pulse_radius")), (age - RING_WARNING) / RING_SWEEP)
