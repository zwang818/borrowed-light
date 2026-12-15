extends Node2D

signal attack_contact(at: Vector2)
signal escort_attack_locked(actor: Node2D)
signal escort_attack_released(actor: Node2D)

const CLEANER := preload("res://scenes/enemies/night_cleaner/night_cleaner.tscn")
const TIMED_LIGHTING := preload("res://scenes/levels/thorax/timed_lighting.gd")
const LIGHT_WARNING := preload("res://assets/audio/mechanicals/01_servo_warning.wav")
const ESCORT_LAYOUT := preload("res://scenes/levels/thorax/thorax_escort_layout.tscn")
const ATTACK_GAP := 0.45
const CORNER_WAKE_DISTANCE := 136.0
const TWIN_ROUTE_RADIUS := 14.0
const GUARD_ROUTE_RADIUS := 32.0

@export var patrol_bounds: Rect2

@onready var _lighting = $"../Lighting"
@onready var _deck: Polygon2D = $"../Floors/Deck"
@onready var _light_switch: Marker2D = $"../Markers/LeftNearSwitch"
@onready var _pipe = $Pipe

var cleaner
var blocker
var attack_owner: Node2D
var clock:
	get: return _lighting.timed_clock

var _player
var _escort
var _actors_by_circuit: Dictionary[StringName, Node2D]
var _warnings: Dictionary[StringName, AudioStreamPlayer2D]
var _layout: Node2D
var _cover: Marker2D
var _blocker_engaged := false
var _lock_gap := 0.0


func configure(player: Node2D) -> void:
	_player = player
	if cleaner == null:
		_lighting.switch_timing_changed.connect(_on_circuit_phase_changed)
		cleaner = _create_cleaner(_light_switch, _pipe, &"Pursuer")
	var origin := to_global(patrol_bounds.position)
	var world_bounds := Rect2(origin, to_global(patrol_bounds.end) - origin).abs()
	cleaner.configure(player, _pipe.global_position, world_bounds, _deck)
	cleaner.set_zone_lit(_lighting.is_switch_on(_light_switch.object_id))
	show()


func enable_right_patrols() -> void:
	_add_patrol($"../Markers/RightNearSwitch", Vector2(2499, 1271), Rect2(1850, 977, 935, 420))
	_add_patrol($"../Markers/RightFarSwitch", Vector2(1930, 720), Rect2(1830, 510, 950, 467))


func _add_patrol(marker: Marker2D, origin: Vector2, bounds: Rect2) -> void:
	var pipe := preload("res://scenes/levels/thorax/night_cleaner_pipe.gd").new()
	add_child(pipe)
	pipe.global_position = origin
	var actor := _create_cleaner(marker, pipe, marker.name + "Patrol")
	actor.configure(_player, origin, bounds, _deck)
	actor.set_zone_lit(_lighting.is_switch_on(marker.object_id))


func enable_escort_battle(rescue: Node2D) -> void:
	if is_instance_valid(blocker):
		return
	_escort = rescue
	_layout = ESCORT_LAYOUT.instantiate()
	add_child(_layout)
	_cover = _layout.get_node("TwinEscortCover")
	var far_switch: Marker2D = $"../Markers/LeftFarSwitch"
	var far_pipe: Node2D = _layout.get_node("BlockerPipe")
	blocker = _create_cleaner(far_switch, far_pipe, &"Blocker")
	var bounds := Rect2(_layout.to_global(Vector2(429, 752)), Vector2(192, 247))
	blocker.configure(_player, far_pipe.global_position, bounds, _deck)
	blocker.configure_escort_role(&"blocker", _point("Guard"), _point("ArcStart"),
		_point("ArcEnd"), _point("Yield"))
	blocker.set_escort_active(false)
	blocker.set_zone_lit(_lighting.is_switch_on(far_switch.object_id))
	cleaner.configure_escort_role(&"pursuer")
	for actor in [cleaner, blocker]:
		actor.escort_lock_permission = _request_attack_lock
		actor.escort_attack_ended.connect(_on_attack_ended.bind(actor))
	_escort.configure_escort_obstacles(is_escort_segment_blocked, _cover)
	process_physics_priority = -10


func _create_cleaner(marker: Marker2D, pipe: Node2D, actor_name: StringName) -> Node2D:
	var circuit := StringName(marker.object_id)
	var actor := CLEANER.instantiate() as Node2D
	actor.name = actor_name
	add_child(actor)
	_actors_by_circuit[circuit] = actor
	actor.encounter_state_changed.connect(_on_cleaner_phase_changed.bind(pipe))
	actor.attack_contact.connect(_on_cleaner_attack_contact)
	var warning_audio := AudioStreamPlayer2D.new()
	warning_audio.stream = LIGHT_WARNING
	warning_audio.volume_db = -15.0
	warning_audio.max_distance = 400.0
	marker.add_child(warning_audio)
	_warnings[circuit] = warning_audio
	_lighting.register_timed_switch(String(circuit))
	return actor


func _point(node_name: String) -> Vector2:
	var marker: Marker2D = _layout.get_node(node_name)
	return marker.global_position


func _physics_process(delta: float) -> void:
	_lock_gap = maxf(0.0, _lock_gap - delta)
	if not is_instance_valid(blocker):
		return
	cleaner.set_escort_active(_escort.phase >= _escort.Phase.ESCORT and not _escort.is_dialogue_open())
	if _escort.phase != _escort.Phase.ESCORT or _player.is_dead:
		if _blocker_engaged:
			_blocker_engaged = false
			blocker.set_escort_active(false)
		return
	if not _blocker_engaged and _escort.twin.global_position.distance_to(_cover.global_position) <= CORNER_WAKE_DISTANCE:
		_blocker_engaged = true
		blocker.set_escort_active(true)


func _request_attack_lock(actor: Node2D, proposed: PackedVector2Array) -> bool:
	if attack_owner != null or _lock_gap > 0.00001:
		return false
	if actor == cleaner and not blocker.escort_threat_areas().is_empty():
		# Leave the wall-side bypass if the previous sweep is still arcing near the island.
		var bypass := PackedVector2Array([_point("BypassSouthWest"), _point("BypassSouthEast"),
			_point("BypassNorthEast"), _point("BypassNorthWest")])
		if not Geometry2D.intersect_polygons(proposed, bypass).is_empty():
			return false
	attack_owner = actor
	escort_attack_locked.emit(actor)
	return true


func _on_attack_ended(actor: Node2D) -> void:
	if attack_owner != actor:
		return
	attack_owner = null
	_lock_gap = ATTACK_GAP
	escort_attack_released.emit(actor)


func is_escort_segment_blocked(from: Vector2, to: Vector2) -> bool:
	if not is_instance_valid(blocker):
		return false
	for actor in [cleaner, blocker]:
		if _body_blocks_segment(actor, from, to):
			return true
		for area in actor.escort_threat_areas():
			if _threat_blocks_segment(area, from, to):
				return true
	return false


func _body_blocks_segment(actor: Node2D, from: Vector2, to: Vector2) -> bool:
	var state: StringName = actor.get_encounter_state()
	# Reserve the corner before the blocker leaves its pipe so the twin can reach
	# cover on the near side of the attack. A retreating actor still occupies its feet.
	if actor == blocker and actor.is_reserving_escort_corner() and _foot_blocks_segment(_point("Guard"), from, to):
		return true
	if state not in [&"stalk", &"windup", &"strike", &"recovery", &"retreat"]:
		return false
	return _foot_blocks_segment(actor.global_position, from, to)


func _foot_blocks_segment(at: Vector2, from: Vector2, to: Vector2) -> bool:
	var nearest := Geometry2D.get_closest_point_to_segment(at, from, to)
	return at.distance_squared_to(nearest) <= GUARD_ROUTE_RADIUS * GUARD_ROUTE_RADIUS


func _threat_blocks_segment(area: PackedVector2Array, from: Vector2, to: Vector2) -> bool:
	if Geometry2D.is_point_in_polygon(from, area) or Geometry2D.is_point_in_polygon(to, area):
		return true
	for index in range(area.size()):
		var closest := Geometry2D.get_closest_points_between_segments(from, to, area[index], area[(index + 1) % area.size()])
		if closest[0].distance_squared_to(closest[1]) <= TWIN_ROUTE_RADIUS * TWIN_ROUTE_RADIUS:
			return true
	return false


func reset_encounter() -> void:
	if cleaner == null:
		return
	_lighting.reset_timed_switches()
	on_player_death()


func on_player_death() -> void:
	if cleaner == null:
		return
	for warning in _warnings.values():
		warning.stop()
	for actor in _actors_by_circuit.values():
		actor.reset_encounter()
	if is_instance_valid(blocker):
		blocker.set_escort_active(false)
		_layout.get_node("BlockerPipe").set_warning(false)
	_blocker_engaged = false
	attack_owner = null
	_lock_gap = 0.0
	if is_instance_valid(_player) and _player.has_method("clear_paralysis"):
		_player.clear_paralysis()
	_pipe.set_warning(false)


func _on_circuit_phase_changed(switch_id: StringName, phase: int) -> void:
	var actor := _actors_by_circuit.get(switch_id) as Node2D
	if actor == null:
		return
	actor.set_zone_lit(phase == TIMED_LIGHTING.Phase.LIT or phase == TIMED_LIGHTING.Phase.WARNING)
	var warning: AudioStreamPlayer2D = _warnings[switch_id]
	if phase == TIMED_LIGHTING.Phase.WARNING:
		if DisplayServer.get_name() != "headless":
			warning.play()
	else:
		warning.stop()


func _on_cleaner_phase_changed(state: StringName, pipe: Node2D) -> void:
	pipe.set_warning(state == &"emerging")


func _on_cleaner_attack_contact(at: Vector2) -> void:
	if _player.apply_night_cleaner_hit():
		attack_contact.emit(at)
