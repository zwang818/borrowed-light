extends CharacterBody2D
## A local pursuer whose owning light circuit can drive it back to a fixed pipe.

signal encounter_state_changed(state: StringName)
signal attack_contact(at: Vector2)
signal escort_attack_locked(area: PackedVector2Array)
signal escort_attack_ended

const PATHFINDER := preload("res://scenes/enemies/cleaner/cleaner_pathfinder.gd")
const ESCORT_ATTACK := preload("night_cleaner_escort_attack.gd")
const EMERGE_SOUND := preload("res://assets/audio/mechanicals/02_gripper_extend.wav")
const DRAG_SOUND := preload("res://assets/audio/mechanicals/07_duct_slide.wav")
const CHARGE_SOUND := preload("res://assets/audio/mechanicals/03_welder_pulse.wav")
const STRIKE_SOUND := preload("res://assets/audio/mechanicals/night_cleaner_strike.wav")
const LIGHT_RECOIL_SOUND := preload("res://assets/audio/mechanicals/night_cleaner_light_recoil.wav")

const WAITING := &"waiting"
const EMERGING := &"emerging"
const STALK := &"stalk"
const WINDUP := &"windup"
const STRIKE := &"strike"
const RECOVERY := &"recovery"
const RETREAT := &"retreat"
const ENTERING_PIPE := &"entering_pipe"

const EMERGE_TIME := 0.95
const WINDUP_TIME := 0.82
const CHARGE_CUE_START := WINDUP_TIME - 0.28
const WINDUP_TINT := Color(0.74, 0.79, 0.86)
const STRIKE_TIME := 0.24
const STRIKE_FIRST_FRAME := 8
const STRIKE_TIPS := [Vector2(51, 29), Vector2(12, 70), Vector2(13, 81), Vector2(25, 92)]
const TRAIL_SAMPLES := 6
const TRAIL_FADE_TIME := 0.10
const CONTACT_ARC_TIME := 0.08
const CONTACT_VISUAL_OFFSET := Vector2(0.0, -16.0)
const RECOVERY_TIME := 0.58
const ENTER_TIME := 0.38
const PIPE_CLEARANCE := 96.0
const BLOCKER_PIPE_CLEARANCE := 48.0
const TRIGGER_DISTANCE := 118.0
const DASH_DISTANCE := 79.0
const BATON_REACH := 49.0
const SWEEP_BACK_REACH := 8.0
const SWEEP_HALF_WIDTH := 28.0
const PATH_REPLAN_DISTANCE := 28.0
const PATH_RETRY_SECONDS := 0.32
const DRAG_INTERVAL := 0.94

@export_range(30.0, 240.0, 1.0) var stalk_speed := 110.0
@export_range(30.0, 360.0, 1.0) var retreat_speed := 178.0
@export_range(125.0, 900.0, 1.0) var activation_distance := 440.0

var escort_lock_permission := Callable()

@onready var _sprite: Sprite2D = $BodySprite
@onready var _audio: AudioStreamPlayer2D = $ActionAudio
@onready var _ground_warning: Node2D = $GroundWarning

var _target: Node2D
var _deck: Polygon2D
var _pipe := Vector2.ZERO
var _bounds := Rect2()
var _configured := false
var _zone_lit := false
var _light_exposure := 0.0
var _patrol := PackedVector2Array()
var _waypoint := 0
var hold_corner := false
const LIGHT_RESISTANCE := 1.0
var _state := WAITING
var _state_time := 0.0
var _gait_time := 0.0
var _drag_delay := 0.13
var _facing := Vector2(-0.8, 0.6)
var _attack_origin := Vector2.ZERO
var _locked_direction := Vector2.LEFT
var _dash_length := 0.0
var _sweep_reach := 0.0
var _hit_emitted := false
var _path := PackedVector2Array()
var _path_goal := Vector2.INF
var _path_retry := 0.0
var _baton_trail := PackedVector2Array()
var _contact_at := Vector2.ZERO
var _contact_arc_left := 0.0
var _escort: ESCORT_ATTACK
var hunt


func configure_hunt(circuit: StringName, points: PackedVector2Array, leash: Rect2, index: int, powered_at: Callable) -> void:
	if hunt == null:
		hunt = load("res://scenes/enemies/night_cleaner/hunt_brain.gd").new()
	hunt.setup(self, circuit, points, leash, index, powered_at)


func hunt_warning_areas() -> Array[PackedVector2Array]:
	var areas := escort_threat_areas()
	if hunt != null and not hunt.attack.locked:
		areas.append_array(hunt.attack.regions)
	if _escort != null and _state == WINDUP and not _escort.locked and not _escort._preview_band.is_empty():
		areas.append(_escort._preview_band.area)
	return areas


func _ready() -> void:
	if _configured:
		global_position = _pipe
	_ground_warning.draw.connect(_draw_windup_band)
	if _escort != null:
		_escort.install_art()
	_update_presentation()


func configure(player: Node2D, pipe_global: Vector2, patrol_bounds: Rect2, deck: Polygon2D = null) -> void:
	_target = player
	_pipe = pipe_global
	_bounds = patrol_bounds
	_deck = deck
	_configured = true
	reset_encounter()


func configure_patrol(destination: Vector2) -> void:
	_patrol = PackedVector2Array([destination, _pipe])
	_waypoint = 0


func reset_encounter() -> void:
	if hunt != null:
		hunt.reset(false)
		return
	_waypoint = 0
	_light_exposure = 0.0
	hold_corner = false
	if _escort != null:
		_escort.cancel()
	_clear_route()
	_hit_emitted = false
	_gait_time = 0.0
	_facing = Vector2(-0.8, 0.6)
	if is_node_ready():
		global_position = _pipe
		reset_physics_interpolation()
		_audio.stop()
	_transition(WAITING)


func get_encounter_state() -> StringName:
	return _state


func configure_escort_role(role: StringName, guard := Vector2.INF, lane_start := Vector2.INF,
		lane_end := Vector2.INF, yield_at := Vector2.INF) -> void:
	assert(role in [ESCORT_ATTACK.PURSUER, ESCORT_ATTACK.BLOCKER])
	if _escort != null:
		_escort.cancel()
	_escort = ESCORT_ATTACK.new()
	_escort.configure(self, role, guard, lane_start, lane_end, yield_at)
	if is_node_ready():
		_escort.install_art()
		_update_presentation()


func set_escort_active(active: bool) -> void:
	if hunt != null:
		hunt.set_protected(not active)
		return
	if _escort == null or _escort.enabled == active:
		return
	_escort.enabled = active
	if active:
		return
	_escort.cancel()
	if is_node_ready():
		_audio.stop()
	_clear_route()
	if _state in [WINDUP, STRIKE, RECOVERY]:
		_transition(STALK)


func request_escort_attack(area: PackedVector2Array) -> bool:
	return not escort_lock_permission.is_valid() or bool(escort_lock_permission.call(self, area))


func escort_threat_areas() -> Array[PackedVector2Array]:
	var areas: Array[PackedVector2Array] = []
	if _escort != null:
		areas.append_array(_escort.threat_areas())
	if hunt != null and hunt.attack.locked:
		areas.append_array(hunt.attack.regions)
	return areas


func is_holding_escort_corner() -> bool:
	return _escort != null and _escort.holds_corner()


func is_reserving_escort_corner() -> bool:
	return _escort != null and _escort.reserves_corner()


func get_escort_frame() -> int:
	return _escort.frame if _escort != null else -1


func escort_arc_remaining() -> float:
	return _escort.arc_remaining() if _escort != null else 0.0


func set_zone_lit(lit: bool) -> void:
	if hunt != null:
		# The main deck samples each powered circuit at the actor's feet.
		return
	if not lit:
		_light_exposure = 0.0
	elif not _patrol.is_empty() and _state in [STALK, WINDUP, STRIKE, RECOVERY]:
		if _light_exposure == 0.0:
			_light_exposure = LIGHT_RESISTANCE
		return
	_apply_light(lit)


func _apply_light(lit: bool) -> void:
	if _zone_lit == lit:
		return
	_zone_lit = lit
	if not lit:
		return
	# A light activation cancels both the tell and an already moving sweep.
	if _escort != null:
		_escort.cancel()
	if is_node_ready():
		_audio.stop()
	_hit_emitted = false
	_clear_route()
	match _state:
		WAITING, ENTERING_PIPE:
			pass
		EMERGING:
			_transition(WAITING)
		_:
			_play_sound(LIGHT_RECOIL_SOUND, -4.0, 1.0)
			_transition(RETREAT)


func _physics_process(delta: float) -> void:
	if not _configured:
		return
	if hunt != null:
		hunt.tick(delta)
		return
	if _light_exposure > 0.0:
		_light_exposure = maxf(0.0, _light_exposure - delta)
		if _light_exposure <= 0.0:
			_apply_light(true)
	var previous_state_time := _state_time
	_state_time += delta
	_contact_arc_left = maxf(0.0, _contact_arc_left - delta)
	_path_retry = maxf(0.0, _path_retry - delta)
	if _escort != null:
		_escort.advance_ambient(delta)
	match _state:
		WAITING:
			if _can_emerge():
				_start_appearance()
		EMERGING:
			if not _can_emerge():
				_audio.stop()
				_transition(WAITING)
			elif _state_time >= EMERGE_TIME:
				_transition(STALK)
		STALK:
			if not _patrol.is_empty() and not hold_corner and (
					not _target_inside() or global_position.distance_to(_target.global_position) > activation_distance):
				_patrol_step(delta)
			elif _escort != null:
				_escort.advance_stalk(delta)
			else:
				_stalk(delta)
		WINDUP:
			if _escort != null:
				_escort.advance_windup(delta)
			elif _state_time >= WINDUP_TIME:
				_transition(STRIKE)
				if _state == STRIKE:
					_play_sound(STRIKE_SOUND, -4.0)
					_test_baton_contact(global_position)
			elif previous_state_time < CHARGE_CUE_START and _state_time >= CHARGE_CUE_START:
				_play_sound(CHARGE_SOUND, -13.0, 1.32)
		STRIKE:
			if _escort != null:
				_escort.advance_strike(delta)
			else:
				_sweep(delta)
		RECOVERY:
			if _escort != null:
				_escort.advance_recovery()
			elif _state_time >= RECOVERY_TIME:
				_transition(STALK)
		RETREAT:
			_retreat(delta)
		ENTERING_PIPE:
			if _state_time >= ENTER_TIME:
				_transition(WAITING)
	if velocity.length_squared() > 16.0:
		_gait_time += delta
		if _state == STALK:
			_drag_delay -= delta
			if _drag_delay <= 0.0:
				_play_sound(DRAG_SOUND, -10.0, 0.9)
				_drag_delay = DRAG_INTERVAL
	_update_presentation()
	if _state == STRIKE and _escort == null:
		_record_baton_tip()


func _start_appearance() -> void:
	_orient_toward(_target.global_position - global_position)
	_transition(EMERGING)
	_play_sound(EMERGE_SOUND, -4.0)


func _patrol_step(delta: float) -> void:
	if global_position.distance_squared_to(_patrol[_waypoint]) < 9.0:
		_waypoint = 1 - _waypoint
	_move_toward(_patrol[_waypoint], stalk_speed * 0.55, 0.0, delta)
	if velocity.is_zero_approx():
		_waypoint = 1 - _waypoint


func _can_emerge() -> bool:
	if not _patrol.is_empty():
		if _zone_lit or not is_instance_valid(_target) or _target.is_dead or not _can_stand_at(_pipe):
			return false
		return not _target_inside() or _target.global_position.distance_to(_pipe) >= PIPE_CLEARANCE
	var clearance := BLOCKER_PIPE_CLEARANCE if _escort != null and _escort.role == ESCORT_ATTACK.BLOCKER else PIPE_CLEARANCE
	return (
		not _zone_lit
		and (_escort == null or _escort.enabled)
		and _target_inside()
		and _can_stand_at(_pipe)
		and _target.global_position.distance_to(_pipe) >= clearance
		and _target.global_position.distance_to(_pipe) <= activation_distance
	)


func _target_inside() -> bool:
	if hunt != null:
		return hunt.target_valid() and hunt.in_range(_target.global_position)
	if not is_instance_valid(_target) or _target.is_queued_for_deletion():
		return false
	if "is_dead" in _target and _target.get("is_dead"):
		return false
	return _can_stand_at(_target.global_position)


func _can_stand_at(at: Vector2) -> bool:
	return (
		(not _bounds.has_area() or _bounds.has_point(at))
		and (not is_instance_valid(_deck) or Geometry2D.is_point_in_polygon(_deck.to_local(at), _deck.polygon))
	)


func _stalk(delta: float) -> void:
	if not _target_inside() or global_position.distance_to(_target.global_position) > activation_distance:
		velocity = Vector2.ZERO
		return
	var target_position := _target.global_position
	if (
		global_position.distance_to(target_position) <= TRIGGER_DISTANCE
		and PATHFINDER.has_clear_line(self, global_position, target_position)
	):
		_begin_windup(target_position)
		return
	_move_toward(target_position, stalk_speed, TRIGGER_DISTANCE - 18.0, delta)


func _begin_windup(target_position: Vector2) -> void:
	_attack_origin = global_position
	var direction := global_position.direction_to(target_position)
	_locked_direction = direction if not direction.is_zero_approx() else _facing
	_orient_toward(_locked_direction)
	_dash_length = 0.0
	# Small motion probes reserve space for the body instead of just its centre ray.
	while _dash_length < DASH_DISTANCE:
		var next_length := minf(_dash_length + 8.0, DASH_DISTANCE)
		if not _can_travel(_attack_origin, _attack_origin + _locked_direction * next_length):
			break
		_dash_length = next_length
	_sweep_reach = _clear_reach(_attack_origin, _locked_direction, _dash_length + BATON_REACH)
	_hit_emitted = false
	_clear_route()
	_audio.stop()
	_transition(WINDUP)


func _sweep(delta: float) -> void:
	var before := global_position
	var progress := clampf(_state_time / STRIKE_TIME, 0.0, 1.0)
	var travel := progress * (2.0 - progress)
	var desired := _attack_origin + _locked_direction * _dash_length * travel
	var collision := _step(desired - global_position, delta)
	_test_baton_contact(before)
	if _state == STRIKE and (collision or _state_time >= STRIKE_TIME):
		_transition(RECOVERY)


func _test_baton_contact(from: Vector2) -> void:
	if _zone_lit or _state != STRIKE or _hit_emitted or not _target_inside():
		return
	var offset := _target.global_position - _attack_origin
	var ahead := offset.dot(_locked_direction)
	var near_end := (from - _attack_origin).dot(_locked_direction) - SWEEP_BACK_REACH
	var far_end := (global_position - _attack_origin).dot(_locked_direction) + BATON_REACH
	if ahead < near_end or ahead > minf(far_end, _sweep_reach):
		return
	if absf(offset.dot(_locked_direction.orthogonal())) > SWEEP_HALF_WIDTH:
		return
	if not PATHFINDER.has_clear_line(self, global_position, _target.global_position):
		return
	_hit_emitted = true
	_contact_at = _target.global_position
	_contact_arc_left = CONTACT_ARC_TIME
	attack_contact.emit(_contact_at)


func _retreat(delta: float) -> void:
	if global_position.distance_squared_to(_pipe) <= 4.0:
		_transition(ENTERING_PIPE)
		_play_sound(EMERGE_SOUND, -8.0)
		return
	_move_toward(_pipe, retreat_speed, 0.0, delta)


func _move_toward(destination: Vector2, speed: float, stop_distance: float, delta: float) -> void:
	var approach := destination.move_toward(global_position, stop_distance)
	if _can_travel(global_position, approach) and (
			stop_distance <= 0.0 or PATHFINDER.has_clear_line(self, approach, destination)
	):
		_clear_route()
		_walk_step(approach, speed, delta)
		return
	if _path_retry <= 0.0 or _path_goal.distance_to(destination) > PATH_REPLAN_DISTANCE:
		_path = PATHFINDER.find_route(self, destination, stop_distance)
		_path_goal = destination
		_path_retry = PATH_RETRY_SECONDS
	while not _path.is_empty() and global_position.distance_squared_to(_path[0]) < 2.25:
		_path.remove_at(0)
	if _path.is_empty() or not _can_travel(global_position, _path[0]):
		velocity = Vector2.ZERO
		return
	_walk_step(_path[0], speed, delta)


func _walk_step(to: Vector2, speed: float, delta: float) -> void:
	var step := (to - global_position).limit_length(speed * delta)
	_orient_toward(step)
	_step(step, delta)


func _step(step: Vector2, delta: float) -> bool:
	velocity = Vector2.ZERO
	if step.is_zero_approx() or not _can_stand_at(global_position + step):
		return false
	var before := global_position
	var collision := move_and_collide(step)
	velocity = (global_position - before) / delta
	return collision != null


func _can_travel(from: Vector2, to: Vector2) -> bool:
	return _can_stand_at(to) and (
		from.is_equal_approx(to) or PATHFINDER.can_travel(self, from, to)
	)


func _clear_reach(origin: Vector2, direction: Vector2, reach: float) -> float:
	var end := origin + direction * reach
	var ray := PhysicsRayQueryParameters2D.create(origin, end, collision_mask)
	ray.hit_from_inside = true
	var hit := get_world_2d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		reach = origin.distance_to(hit.position)
	while reach > 0.0 and not _can_stand_at(origin + direction * reach):
		reach = maxf(0.0, reach - 4.0)
	return reach


func _clear_route() -> void:
	_path.clear()
	_path_goal = Vector2.INF
	_path_retry = 0.0


func _orient_toward(direction: Vector2) -> void:
	if not direction.is_zero_approx():
		_facing = direction.normalized()


func _transition(next: StringName) -> void:
	_state_time = 0.0
	velocity = Vector2.ZERO
	var changed := next != _state
	_state = next
	if next != STRIKE and next != RECOVERY:
		_baton_trail.clear()
		_contact_arc_left = 0.0
	if next == STALK:
		_drag_delay = 0.13
	if is_node_ready():
		_update_presentation()
	if changed:
		encounter_state_changed.emit(next)


func _play_sound(sound: AudioStream, volume: float, pitch: float = 1.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_audio.stream = sound
	_audio.volume_db = volume
	_audio.pitch_scale = pitch
	_audio.play()


func _actor_opacity() -> float:
	match _state:
		WAITING:
			return 0.0
		EMERGING:
			return smoothstep(0.32, EMERGE_TIME, _state_time)
		ENTERING_PIPE:
			return 1.0 - smoothstep(0.0, ENTER_TIME, _state_time)
	return 1.0


func _update_presentation() -> void:
	if hunt != null:
		hunt.present()
		return
	var opacity := _actor_opacity()
	_sprite.visible = opacity > 0.0
	_sprite.modulate.a = opacity
	if _escort != null:
		_escort.present(opacity)
		_ground_warning.visible = _escort.ground_visible()
		_ground_warning.queue_redraw()
		queue_redraw()
		return
	_sprite.self_modulate = WINDUP_TINT if _state == WINDUP else Color.WHITE
	_sprite.position = (Vector2(0.0, lerpf(10.0, 0.0, opacity)) + _attack_pose_offset()).round()
	if absf(_facing.x) > 0.12:
		_sprite.flip_h = _facing.x > 0.0
		_sprite.offset.x = -58.0 if _sprite.flip_h else -70.0
	_sprite.frame = _action_frame() + (0 if _zone_lit else 16)
	_ground_warning.visible = _state == WINDUP and _sweep_reach > 0.0
	if _ground_warning.visible:
		_ground_warning.queue_redraw()
	queue_redraw()


func _attack_pose_offset() -> Vector2:
	match _state:
		WINDUP:
			var weight := smoothstep(0.0, CHARGE_CUE_START, _state_time)
			return (Vector2(0.0, 4.0) - _locked_direction * 5.0) * weight
		STRIKE:
			var release := smoothstep(0.0, STRIKE_TIME * 0.5, _state_time)
			return _locked_direction * lerpf(-5.0, 6.0, release) + Vector2(0.0, 4.0 * (1.0 - release))
		RECOVERY:
			var settle := 1.0 - smoothstep(0.0, 0.20, _state_time)
			return _locked_direction * (6.0 * settle)
	return Vector2.ZERO


func _action_frame() -> int:
	match _state:
		EMERGING:
			return 15 - _clip_frame(_state_time, EMERGE_TIME)
		WINDUP:
			if _state_time < CHARGE_CUE_START:
				return 4 if _state_time < 0.24 else 5
			return 6 if _state_time < WINDUP_TIME - 0.10 else 7
		STRIKE:
			return STRIKE_FIRST_FRAME + _clip_frame(_state_time, STRIKE_TIME * 0.75)
		RECOVERY:
			if _state_time < TRAIL_FADE_TIME:
				return 11
			return 4 if _state_time < 0.24 else 0
		RETREAT:
			return 12 + int(_gait_time * 10.0) % 4
		ENTERING_PIPE:
			return 12 + _clip_frame(_state_time, ENTER_TIME)
	return int(_gait_time * 8.0) % 4 if not velocity.is_zero_approx() else 0


func _clip_frame(elapsed: float, duration: float) -> int:
	return clampi(floori(elapsed * 4.0 / duration), 0, 3)


func _draw() -> void:
	if _state == EMERGING:
		var beat := 0.5 + sin(_state_time * 18.0) * 0.45
		_draw_pipe_cue(beat)
	elif hunt != null:
		return
	elif _escort != null:
		_escort.draw_baton()
	elif _state == STRIKE or (_state == RECOVERY and _state_time < TRAIL_FADE_TIME):
		_draw_baton_trail()
		if _contact_arc_left > 0.0 and not _baton_trail.is_empty():
			_draw_contact_arc()


func _draw_pipe_cue(beat: float) -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, 28.0, Color(0.47, 0.08, 0.12, 0.22 * beat))
	draw_arc(Vector2.ZERO, 21.0 + beat * 3.0, 0.0, TAU, 32, Color(0.94, 0.18, 0.25, beat), 1.5)
	draw_set_transform(Vector2.ZERO)


func _draw_windup_band() -> void:
	if hunt != null:
		hunt.attack.draw(_ground_warning)
		if _escort != null and _escort.ground_visible():
			_escort.draw_ground(_ground_warning)
		return
	if _escort != null:
		_escort.draw_ground(_ground_warning)
		return
	var start := -_locked_direction * SWEEP_BACK_REACH
	var end := _locked_direction * _sweep_reach
	var side := _locked_direction.orthogonal() * SWEEP_HALF_WIDTH
	var corners := PackedVector2Array([start - side, end - side, end + side, start + side])
	var charge := smoothstep(0.0, WINDUP_TIME, _state_time)
	var edge := Color(0.98, lerpf(0.34, 0.52, charge), 0.26, lerpf(0.55, 0.85, charge))
	_ground_warning.draw_colored_polygon(corners, Color(0.91, 0.24, 0.18, lerpf(0.12, 0.21, charge)))
	corners.append(corners[0])
	_ground_warning.draw_polyline(corners, Color(0.19, 0.07, 0.07, 0.58), 3.5)
	_ground_warning.draw_polyline(corners, edge, 1.5)


func _record_baton_tip() -> void:
	# Both light variants share the tip anchors from night_cleaner.frames.json.
	var tip: Vector2 = STRIKE_TIPS[_sprite.frame % 16 - STRIKE_FIRST_FRAME]
	if _sprite.flip_h:
		tip.x = _sprite.get_rect().size.x - 1.0 - tip.x
	var point := _sprite.to_global(_sprite.offset + tip).round()
	_baton_trail.append(point)
	if _baton_trail.size() > TRAIL_SAMPLES:
		_baton_trail.remove_at(0)


func _draw_baton_trail() -> void:
	var fade := 1.0
	if _state == RECOVERY:
		fade -= smoothstep(0.0, TRAIL_FADE_TIME, _state_time)
	var segments := _baton_trail.size() - 1
	for index in range(segments):
		var strength := float(index + 1) / float(segments)
		var from := to_local(_baton_trail[index])
		var to := to_local(_baton_trail[index + 1])
		draw_line(from, to, Color(0.25, 0.57, 0.88, 0.52 * strength * fade), lerpf(2.0, 6.0, strength))
		draw_line(from, to, Color(0.72, 0.88, 1.0, 0.85 * strength * fade), lerpf(1.0, 2.5, strength))


func _draw_contact_arc() -> void:
	var from := to_local(_baton_trail[-1])
	var to := to_local(_contact_at + CONTACT_VISUAL_OFFSET)
	var kink := from.direction_to(to).orthogonal() * 5.0
	var arc := PackedVector2Array([
		from,
		(from.lerp(to, 0.34) + kink).round(),
		(from.lerp(to, 0.68) - kink).round(),
		to,
	])
	var flash := _contact_arc_left / CONTACT_ARC_TIME
	draw_polyline(arc, Color(0.27, 0.61, 1.0, 0.62 * flash), 4.0)
	draw_polyline(arc, Color(0.83, 0.95, 1.0, flash), 1.5)
