extends Node2D
## The left-chest rescue shared by the journey and the F6 playtest.

signal phase_changed(next_phase: Phase)
signal right_control_power_changed(powered: bool)
signal bridge_submission_requested
signal snapshot_changed
signal dialogue_changed(open: bool)

enum Phase {
	INSPECT, POWER_SWITCH, WAKING, TALK_READY, TALK, STANDING, ESCORT, MEET_AT_CHAMBER,
	FAREWELL, ENTER_CHAMBER, SEAL, SEALING, TAKE_BRIDGE, SEAT_BRIDGE, COMPLETE,
}

enum CoverState { NONE, APPROACH, ENTER, HOLD, EXIT, RETURN }

const TWIN_REACH := 62.0
const FOLLOW_GAP := 46.0
const FOLLOW_LEASH := 220.0
const ESCORT_MARKER_REACH := 56.0
const COVER_MARKER_REACH := 150.0
const COVER_CLEARANCE_RADIUS := 14.0
const SUPPLY_DELAY := 0.62
const POINT_LINE := 2
const INTERACTION_PHASES := [Phase.INSPECT, Phase.POWER_SWITCH, Phase.TALK_READY,
	Phase.MEET_AT_CHAMBER, Phase.SEAL, Phase.TAKE_BRIDGE, Phase.SEAT_BRIDGE]
const STABLE_PHASES := [Phase.INSPECT, Phase.POWER_SWITCH, Phase.TALK_READY, Phase.ESCORT,
	Phase.MEET_AT_CHAMBER, Phase.SEAL, Phase.TAKE_BRIDGE, Phase.SEAT_BRIDGE, Phase.COMPLETE]
const ESCORT_ROUTE := [
	Vector2(590, 1336), Vector2(535, 1221), Vector2(530, 1050), Vector2(527, 951),
	Vector2(529, 867), Vector2(556, 833), Vector2(570, 795), Vector2(619, 774),
	Vector2(696, 752), Vector2(764, 722),
]
const INSIDE_ROUTE := [Vector2(764, 677), Vector2(764, 608)]
const RESCUE_LINES := [
	[&"twin", "……你也是听见神明的召唤，才来到这里的吗？"],
	[&"xiaoyi", "是。可通往生命的大门关着，我试过了，打不开。"],
	[&"twin", "看北边那座隔离舱。它连着桥片柜，能释放一枚打开大门的桥片。"],
	[&"xiaoyi", "要怎么启动它？"],
	[&"twin", "它需要一台机器人的核心电力。接上以后，供电的机器人就再也醒不过来了。"],
	[&"twin", "备用电让我还能走一段。你在前面带路，我跟着你。"],
]
const ESCORT_CHOICES := ["我护送你过去", "先准备一下"]
const FAREWELL_LINES := [
	[&"twin", "到了。我的核心还能供最后一次电，我愿意试。"],
	[&"xiaoyi", "我在舱外等你。你准备好了，我再拉闸。"],
	[&"twin", "等门开了，替我看看外面是什么样子。"],
]

@onready var twin: Node2D = $ThoraxTwin
@onready var _rest_point: Marker2D = $TwinRest
@onready var _release_lever: Node2D = $TwinReleaseLever
@onready var _supply_cable: Line2D = $TwinReleaseCable
@onready var _live_cable: Line2D = $TwinLiveCable
@onready var _supply_sound: AudioStreamPlayer2D = $TwinRest/SupplySound
@onready var _dialogue: Control = $DialogueLayer/TwinDialogue
@onready var _objective: Node2D = $TwinObjective
var interaction_cue := preload("res://scenes/gameplay/interaction_point.gd").new()

var phase := Phase.INSPECT
var has_left_bridge := false
var right_control_powered := false
var escort_waiting := false
var escort_cover_state := CoverState.NONE
var core_extinguished := false

var _player: CharacterBody2D
var _camera: Camera2D
var _seal_console: Marker2D
var _bridge_cabinet: Marker2D
var _service_console: Marker2D
var _left_socket: Marker2D
var _chamber: Node2D
var _cabinet: Node2D
var _core_service: Node2D
var _core_cables: Node2D
var _escort_route := PackedVector2Array()
var _inside_route := PackedVector2Array()
var _allow_console_insert := false
var _interaction_held := false
var _owns_control_lock := false
var _was_controllable := true
var _route_index := 0
var _lead_index := 0
var _escort_obstacle_query: Callable
var _cover_marker: Marker2D
var _cover_origin: Vector2
var _cover_target: Vector2
var _cover_clearance := CircleShape2D.new()
var _deferred_escort := false
var _talk_line := 0
var _farewell_finished := false
var _farewell_confirmed := false
var _shutdown_finished := false
var _power_tween: Tween
var _supply_length := 0.0


func _ready() -> void:
	add_child(interaction_cue)
	interaction_cue.z_index = _objective.z_index
	interaction_cue.material = $TwinObjective/Outline.material
	interaction_cue.hide()
	_cover_clearance.radius = COVER_CLEARANCE_RADIUS
	twin.action_finished.connect(_on_twin_action_finished)
	twin.chest_light_extinguished.connect(_on_twin_core_extinguished)
	_dialogue.advance_requested.connect(_advance_dialogue)
	_dialogue.choice_selected.connect(_on_escort_choice)
	set_physics_process(false)


func configure(map: Node2D, player: CharacterBody2D, camera: Camera2D,
		dialogue_parent: CanvasLayer = null, allow_console_insert := false) -> void:
	_player = player
	_camera = camera
	_allow_console_insert = allow_console_insert
	global_transform = map.global_transform
	_seal_console = map.get_node("Markers/LeftSealingConsole")
	_bridge_cabinet = map.get_node("Markers/LeftBridgeCabinet")
	_service_console = map.get_node("Markers/CoreMaintenanceConsole")
	_left_socket = map.get_node("Markers/LeftBridgeSocket")
	_chamber = map.get_node("Art/LeftIsolationChamber")
	_cabinet = map.get_node("Art/LeftBridgeCabinet")
	_core_service = map.get_node("Art/CoreService")
	_core_cables = map.get_node("Art/EdgingAndCables")
	_chamber.get_node("DoorLayer").z_index = 5
	_escort_route = _read_route(map, "TwinEscort", ESCORT_ROUTE)
	_inside_route = _read_route(map, "TwinChamberEntry", INSIDE_ROUTE)
	var rest := map.get_node_or_null("Markers/TwinRest") as Marker2D
	var lever := map.get_node_or_null("Markers/TwinReleaseLever") as Marker2D
	var cable := _supply_cable.points
	if rest != null:
		_rest_point.global_position = rest.global_position
		cable[-1] = _supply_cable.to_local(rest.global_position) + Vector2(0, 3)
	if lever != null:
		_release_lever.global_position = lever.global_position
		cable[0] = _supply_cable.to_local(lever.global_position)
	_supply_cable.points = cable
	_supply_length = 0.0
	for index in range(1, cable.size()):
		_supply_length += cable[index - 1].distance_to(cable[index])
	if dialogue_parent != null:
		_dialogue.reparent(dialogue_parent, false)
	restore_snapshot({})
	set_physics_process(true)


## The query reports whether a world-space segment is blocked by a live threat.
func configure_escort_obstacles(query: Callable, cover_marker: Marker2D) -> void:
	_escort_obstacle_query = query
	_cover_marker = cover_marker


func _read_route(map: Node2D, route_name: String, fallback: Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	var route := map.get_node_or_null("RouteWaypoints/" + route_name)
	if route != null:
		for marker: Node in route.get_children():
			if marker is Marker2D:
				points.append(marker.global_position)
	if points.is_empty():
		for point: Vector2 in fallback:
			points.append(map.to_global(point))
	return points


func snapshot() -> Dictionary:
	var step := _stable_phase()
	return {"phase": Phase.keys()[step], "deferred_escort": _deferred_escort,
		"escort_checkpoint": _route_index if step == Phase.ESCORT else 0}


func _stable_phase() -> Phase:
	match phase:
		Phase.WAKING, Phase.TALK: return Phase.TALK_READY
		Phase.STANDING: return Phase.ESCORT
		Phase.FAREWELL: return Phase.MEET_AT_CHAMBER
		Phase.ENTER_CHAMBER: return Phase.SEAL
		Phase.SEALING: return Phase.SEAL
		Phase.ESCORT: return Phase.MEET_AT_CHAMBER if _route_index == _escort_route.size() else Phase.ESCORT
	return phase


func restore_snapshot(data: Dictionary) -> void:
	if not is_instance_valid(_player):
		return
	if is_instance_valid(_power_tween):
		_power_tween.kill()
	_power_tween = null
	_supply_sound.stop()
	_dialogue.close_dialogue()
	_unlock_controls()
	_interaction_held = false
	_talk_line = 0
	_farewell_finished = false
	_farewell_confirmed = false
	_shutdown_finished = false
	escort_waiting = false
	escort_cover_state = CoverState.NONE
	var phase_key: Variant = data.get("phase")
	var saved_phase := Phase.INSPECT
	if phase_key is String or phase_key is StringName:
		saved_phase = Phase.get(String(phase_key), Phase.INSPECT)
	phase = saved_phase if saved_phase in STABLE_PHASES else Phase.INSPECT
	_deferred_escort = phase == Phase.TALK_READY and data.get("deferred_escort", false) == true
	var checkpoint: Variant = data.get("escort_checkpoint", 0)
	_route_index = 0
	if phase == Phase.ESCORT and (checkpoint is int or checkpoint is float) and is_finite(float(checkpoint)):
		_route_index = clampi(int(checkpoint), 0, _escort_route.size() - 1)
	_lead_index = _route_index
	has_left_bridge = phase == Phase.SEAT_BRIDGE
	right_control_powered = phase == Phase.COMPLETE
	core_extinguished = phase >= Phase.TAKE_BRIDGE
	var powered := phase >= Phase.TALK_READY
	_release_lever.set_powered(powered)
	if powered:
		_draw_supply_flow(1.0)
	else:
		_live_cable.clear_points()
	var foot := _rest_point.global_position
	if phase == Phase.ESCORT and _route_index > 0:
		foot = _escort_route[_route_index - 1]
	elif phase == Phase.MEET_AT_CHAMBER:
		foot = _escort_route[-1]
	elif phase >= Phase.SEAL:
		foot = _inside_route[-1]
	twin.reset_actor(foot)
	if core_extinguished:
		twin.restore_dark_pose()
	elif phase >= Phase.ESCORT:
		twin.show_idle()
	elif powered:
		twin.show_last_pose(&"wake_up")
	else:
		twin.show_pose(&"damaged_sit")
	_chamber.set_chamber_state(phase >= Phase.SEAL, core_extinguished, true)
	_cabinet.set_cabinet_state(core_extinguished, has_left_bridge or right_control_powered)
	_cabinet.set_interlock_powered(core_extinguished)
	_apply_bridge_power()
	_update_objective_marker()


func reset() -> void:
	var previous := phase
	var powered := right_control_powered
	var dialogue := is_dialogue_open()
	restore_snapshot({})
	if dialogue:
		dialogue_changed.emit(false)
	if previous != phase:
		phase_changed.emit(phase)
	if powered:
		right_control_power_changed.emit(false)
	snapshot_changed.emit()


func retry_position() -> Vector2:
	if _stable_phase() != Phase.ESCORT:
		return Vector2.INF
	if phase == Phase.STANDING or _route_index == 0:
		return _rest_point.global_position
	return _escort_route[_route_index - 1]


func get_objective_position() -> Vector2:
	if not is_instance_valid(_player):
		return Vector2.INF
	match phase:
		Phase.INSPECT, Phase.WAKING, Phase.TALK_READY, Phase.STANDING, Phase.MEET_AT_CHAMBER:
			return twin.global_position
		Phase.POWER_SWITCH:
			return _release_lever.global_position
		Phase.TALK:
			if _talk_line == POINT_LINE:
				return _escort_route[-1]
		Phase.ESCORT:
			if escort_cover_state != CoverState.NONE or _escort_separated():
				return twin.global_position
			return _escort_route[mini(_lead_index, _escort_route.size() - 1)]
		Phase.ENTER_CHAMBER, Phase.SEAL, Phase.SEALING:
			return _seal_console.global_position
		Phase.TAKE_BRIDGE:
			return _bridge_cabinet.global_position
		Phase.SEAT_BRIDGE:
			return _service_console.global_position if _allow_console_insert else _left_socket.global_position
	return Vector2.INF


func handle_input(event: InputEvent) -> bool:
	if not is_instance_valid(_player) or _player.is_dead:
		return false
	if is_dialogue_open() and event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_1, KEY_KP_1:
				_dialogue.activate_choice(0)
				return true
			KEY_2, KEY_KP_2:
				_dialogue.activate_choice(1)
				return true
	if event.is_action_released(&"interact"):
		_interaction_held = false
	if not event.is_action_pressed(&"interact"):
		return false
	var dialogue := is_dialogue_open()
	var available := is_interaction_available()
	if not dialogue and not available:
		return false
	if not _interaction_held:
		_interaction_held = true
		if dialogue:
			_advance_dialogue()
		else:
			_interact_with_story()
	return true


func is_dialogue_open() -> bool:
	return _dialogue.is_open()


func is_interaction_available() -> bool:
	if (not is_instance_valid(_player) or not _player.controls_enabled or _player.is_dead
			or phase not in INTERACTION_PHASES):
		return false
	if phase == Phase.SEAL and (not _chamber.is_target_inside() or _inside_chamber(_player.global_position)):
		return false
	return _in_reach(get_objective_position()) or (
		phase == Phase.SEAT_BRIDGE and _allow_console_insert and _in_reach(_left_socket.global_position))


func _inside_chamber(point: Vector2) -> bool:
	return _chamber.contains_interior(point)


func _in_reach(target: Vector2) -> bool:
	var from := _player.global_position
	if from.distance_squared_to(target) > TWIN_REACH * TWIN_REACH:
		return false
	if from.is_equal_approx(target):
		return true
	var query := PhysicsRayQueryParameters2D.create(from, target, 1)
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func _interact_with_story() -> void:
	match phase:
		Phase.INSPECT:
			_set_phase(Phase.POWER_SWITCH)
		Phase.POWER_SWITCH:
			_connect_backup_supply()
		Phase.TALK_READY:
			_talk_line = RESCUE_LINES.size() - 1 if _deferred_escort else 0
			_set_phase(Phase.TALK)
			_begin_dialogue()
		Phase.MEET_AT_CHAMBER:
			_talk_line = 0
			_farewell_finished = false
			_farewell_confirmed = false
			_set_phase(Phase.FAREWELL)
			_begin_dialogue()
			twin.play_action(&"farewell")
		Phase.SEAL:
			_shutdown_finished = false
			_set_phase(Phase.SEALING)
			_chamber.set_chamber_state(true, true)
			twin.play_action(&"chest_light_off")
		Phase.TAKE_BRIDGE:
			_begin_dialogue()
		Phase.SEAT_BRIDGE:
			if bridge_submission_requested.get_connections().is_empty():
				submit_left_bridge()
			else:
				# The modal pauses input before the interact release can arrive.
				_interaction_held = false
				bridge_submission_requested.emit()


func _collect_left_bridge() -> void:
	has_left_bridge = true
	_cabinet.set_cabinet_state(true, true)
	_set_phase(Phase.SEAT_BRIDGE)


func submit_left_bridge(commit: Callable = Callable()) -> void:
	if phase != Phase.SEAT_BRIDGE or not has_left_bridge:
		return
	phase = Phase.COMPLETE
	if commit.is_valid() and not commit.call():
		phase = Phase.SEAT_BRIDGE
		return
	has_left_bridge = false
	right_control_powered = true
	_apply_bridge_power()
	phase_changed.emit(phase)
	if not commit.is_valid():
		snapshot_changed.emit()
	right_control_power_changed.emit(true)


func _connect_backup_supply() -> void:
	_release_lever.set_powered(true)
	_set_phase(Phase.WAKING)
	if DisplayServer.get_name() != "headless":
		_supply_sound.play()
	_power_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_power_tween.tween_method(_draw_supply_flow, 0.0, 1.0, SUPPLY_DELAY)
	_power_tween.tween_callback(twin.play_action.bind(&"wake_up"))


func _draw_supply_flow(progress: float) -> void:
	var length_left := progress * _supply_length
	var cable := _supply_cable.points
	var active := PackedVector2Array([cable[0]])
	for index in range(1, cable.size()):
		var segment_length := cable[index - 1].distance_to(cable[index])
		if length_left < segment_length:
			active.append(cable[index - 1].move_toward(cable[index], length_left))
			break
		active.append(cable[index])
		length_left -= segment_length
	_live_cable.points = active


func _begin_dialogue() -> void:
	_was_controllable = _player.controls_enabled
	_owns_control_lock = true
	_player.controls_enabled = false
	_player.velocity = Vector2.ZERO
	if is_instance_valid(_player.pulse_gun):
		_player.pulse_gun.cancel()
	if phase != Phase.TAKE_BRIDGE:
		twin.face_toward(_player.global_position)
	_show_dialogue_line()
	dialogue_changed.emit(true)


func _unlock_controls() -> void:
	if _owns_control_lock and not _player.is_dead:
		_player.controls_enabled = _was_controllable
	_owns_control_lock = false


func _show_dialogue_line() -> void:
	if phase == Phase.TAKE_BRIDGE:
		_dialogue.show_line(&"xiaoyi", "……我会带着你的那一份，去外面。")
		return
	var lines := RESCUE_LINES if phase == Phase.TALK else FAREWELL_LINES
	var entry: Array = lines[_talk_line]
	var choices := PackedStringArray()
	if phase == Phase.TALK:
		if _talk_line == POINT_LINE:
			twin.face_toward(_escort_route[-1])
			twin.play_action(&"point_device")
		elif _talk_line == POINT_LINE + 1:
			twin.show_last_pose(&"wake_up")
			twin.face_toward(_player.global_position)
		if _talk_line == RESCUE_LINES.size() - 1:
			choices = PackedStringArray(ESCORT_CHOICES)
	_dialogue.show_line(entry[0], entry[1], choices)


func _advance_dialogue() -> void:
	if not _dialogue.is_open():
		return
	if phase == Phase.TAKE_BRIDGE:
		_dialogue.close_dialogue()
		dialogue_changed.emit(false)
		_unlock_controls()
		_interaction_held = false
		_collect_left_bridge()
	elif phase == Phase.TALK and _talk_line < RESCUE_LINES.size() - 1:
		_talk_line += 1
		_show_dialogue_line()
	elif phase == Phase.FAREWELL:
		_talk_line += 1
		if _talk_line < FAREWELL_LINES.size():
			_show_dialogue_line()
			return
		_dialogue.close_dialogue()
		dialogue_changed.emit(false)
		_farewell_confirmed = true
		_finish_farewell()


func _on_escort_choice(index: int) -> void:
	if phase != Phase.TALK or _talk_line != RESCUE_LINES.size() - 1:
		return
	_dialogue.close_dialogue()
	dialogue_changed.emit(false)
	if index == 1:
		_deferred_escort = true
		_unlock_controls()
		_set_phase(Phase.TALK_READY)
	else:
		_deferred_escort = false
		_set_phase(Phase.STANDING)
		twin.play_action(&"stand_up")


func _physics_process(delta: float) -> void:
	if _player.is_dead:
		interaction_cue.hide()
		return
	match phase:
		Phase.ESCORT:
			_advance_escort(delta)
		Phase.ENTER_CHAMBER:
			if twin.move_toward_point(_inside_route[_route_index], delta):
				_route_index += 1
				if _route_index == _inside_route.size():
					_chamber.set_chamber_state(_inside_chamber(twin.global_position), false)
					_set_phase(Phase.SEAL)
		Phase.SEALING:
			if core_extinguished and _shutdown_finished and _chamber.is_door_closed():
				_cabinet.set_cabinet_state(true, false)
				_set_phase(Phase.TAKE_BRIDGE)
	_update_objective_marker()


func _advance_escort(delta: float) -> void:
	# Only the player clears the markers. The twin walks the same safe route behind her.
	var destination := _escort_route[_route_index]
	if _advance_escort_cover(destination, delta):
		return
	if _escort_separated():
		if not escort_waiting:
			escort_waiting = true
			twin.show_idle()
		return
	if _lead_index < _escort_route.size() and _player.global_position.distance_to(
			_escort_route[_lead_index]) <= ESCORT_MARKER_REACH:
		_lead_index += 1
	var follow_target := destination
	if _route_index >= _lead_index:
		var previous := _rest_point.global_position if _route_index == 0 else _escort_route[_route_index - 1]
		var projected := Geometry2D.get_closest_point_to_segment(_player.global_position, previous, destination)
		follow_target = projected.move_toward(previous, FOLLOW_GAP)
		if previous.distance_squared_to(follow_target) <= previous.distance_squared_to(twin.global_position) + 1.0:
			if not escort_waiting:
				escort_waiting = true
				twin.show_idle()
			return
	escort_waiting = false
	var reached: bool = twin.move_toward_point(follow_target, delta)
	if reached and follow_target.is_equal_approx(destination):
		_route_index += 1
		if _route_index == _escort_route.size():
			_set_phase(Phase.MEET_AT_CHAMBER)
		else:
			snapshot_changed.emit()


func _advance_escort_cover(destination: Vector2, delta: float) -> bool:
	if escort_cover_state == CoverState.NONE:
		if not _escort_path_blocked(twin.global_position, destination):
			return false
		_cover_origin = twin.global_position
		_approach_cover()
	match escort_cover_state:
		CoverState.APPROACH:
			if not _clear_cover_path(twin.global_position, _cover_target):
				_enter_cover()
			elif twin.move_toward_point(_cover_target, delta):
				_enter_cover()
		CoverState.HOLD:
			if _can_leave_cover(destination):
				escort_cover_state = CoverState.EXIT
				twin.face_toward(_cover_origin if not _cover_origin.is_equal_approx(twin.global_position) else destination)
				twin.play_action(&"cover_exit")
		CoverState.EXIT:
			if not _can_leave_cover(destination):
				_enter_cover()
		CoverState.RETURN:
			if _escort_separated():
				twin.show_idle()
			elif not _can_leave_cover(destination):
				_approach_cover()
			elif twin.move_toward_point(_cover_origin, delta):
				escort_cover_state = CoverState.NONE
				escort_waiting = false
	return true


func _approach_cover() -> void:
	escort_waiting = true
	if is_instance_valid(_cover_marker):
		var at := _cover_marker.global_position
		if twin.global_position.distance_to(at) <= COVER_MARKER_REACH and _clear_cover_path(twin.global_position, at):
			_cover_target = at
			escort_cover_state = CoverState.APPROACH
			return
	# A newly locked attack can cut off the detour. Stop before crossing it.
	_enter_cover()


func _enter_cover() -> void:
	escort_cover_state = CoverState.ENTER
	twin.face_toward(_escort_route[_route_index])
	twin.play_action(&"cover_enter")


func _can_leave_cover(destination: Vector2) -> bool:
	return (not _escort_separated() and not _escort_path_blocked(_cover_origin, destination)
		and _clear_cover_path(twin.global_position, _cover_origin))


func _escort_path_blocked(from: Vector2, to: Vector2) -> bool:
	return _escort_obstacle_query.is_valid() and bool(_escort_obstacle_query.call(from, to))


func _clear_cover_path(from: Vector2, to: Vector2) -> bool:
	if from.is_equal_approx(to):
		return true
	if _escort_path_blocked(from, to):
		return false
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = _cover_clearance
	query.collision_mask = 1
	query.transform = Transform2D(0.0, from)
	query.motion = to - from
	var travel := get_world_2d().direct_space_state.cast_motion(query)
	return travel.size() == 2 and is_equal_approx(travel[0], 1.0)


func _escort_separated() -> bool:
	return _player.global_position.distance_squared_to(twin.global_position) > FOLLOW_LEASH * FOLLOW_LEASH


func _on_twin_core_extinguished() -> void:
	if phase == Phase.SEALING:
		core_extinguished = true


func _on_twin_action_finished(action: StringName) -> void:
	match action:
		&"cover_enter":
			if phase == Phase.ESCORT and escort_cover_state == CoverState.ENTER:
				escort_cover_state = CoverState.HOLD
				twin.play_action(&"cover_hold")
		&"cover_exit":
			if phase == Phase.ESCORT and escort_cover_state == CoverState.EXIT:
				escort_cover_state = CoverState.RETURN
		&"wake_up":
			if phase == Phase.WAKING:
				_set_phase(Phase.TALK_READY)
		&"stand_up":
			if phase == Phase.STANDING:
				twin.show_idle()
				_route_index = 0
				_lead_index = 0
				escort_waiting = false
				_unlock_controls()
				_set_phase(Phase.ESCORT)
		&"farewell":
			_farewell_finished = true
			_finish_farewell()
		&"chest_light_off":
			_shutdown_finished = true


func _finish_farewell() -> void:
	if phase == Phase.FAREWELL and _farewell_finished and _farewell_confirmed:
		_route_index = 0
		_unlock_controls()
		_set_phase(Phase.ENTER_CHAMBER)


func _apply_bridge_power() -> void:
	_core_service.set_bridge_state(right_control_powered, false)
	_core_cables.set_core_line_power(right_control_powered, right_control_powered, true)


func _set_phase(next_phase: Phase) -> void:
	if phase == next_phase:
		return
	phase = next_phase
	phase_changed.emit(phase)
	snapshot_changed.emit()


func _update_objective_marker() -> void:
	var target := get_objective_position()
	# Keep the route diamond for movement and scripted beats only.
	interaction_cue.visible = phase in INTERACTION_PHASES and target.is_finite() and not _player.is_dead and not is_dialogue_open()
	if interaction_cue.visible:
		var height := 60.0 if phase in [Phase.INSPECT, Phase.TALK_READY, Phase.MEET_AT_CHAMBER] else 35.0
		if phase == Phase.SEAT_BRIDGE:
			height = 12.0 if _allow_console_insert else 10.0
		interaction_cue.global_position = target + Vector2.UP * height
		interaction_cue.set_focused(is_interaction_available())
	_objective.visible = target.is_finite() and phase not in INTERACTION_PHASES
	if _objective.visible:
		var along_route := phase == Phase.ESCORT and escort_cover_state == CoverState.NONE and not _escort_separated()
		var lift := -8.0 if along_route else -35.0
		_objective.global_position = target + Vector2(0, lift)
		_objective.scale = Vector2.ONE * clampf(1.0 / _camera.zoom.x, 0.8, 3.0)


func story_hint() -> String:
	match phase:
		Phase.INSPECT: return "甲板上坐着一台受损的机器人。靠近检查。"
		Phase.POWER_SWITCH: return "她的核心没有反应。沿地上的线找到备用电源，拉下摇杆。"
		Phase.WAKING: return "备用电正在送进核心。留意她胸口的灯。"
		Phase.TALK_READY: return "可以再问她是否准备出发。" if _deferred_escort else "她醒了。回她身边说话。"
		Phase.STANDING: return "等她撑地站稳。"
		Phase.ESCORT:
			if _escort_separated():
				return "孪生机停在后面。靠近她，再继续护送。"
			if escort_cover_state in [CoverState.APPROACH, CoverState.ENTER, CoverState.HOLD]:
				return "孪生机在等前路让开。可以拉闸，或等清扫者收招后带她通过。"
			return "沿地上的标记带她去隔离舱。左侧电闸可以驱离暗夜清扫者。"
		Phase.MEET_AT_CHAMBER: return "孪生机到了舱前。先和她说话。"
		Phase.ENTER_CHAMBER: return "她正在入舱。去右侧舱外操作台等她。"
		Phase.SEAL: return "孪生机已入舱。在外侧操作台亲手封舱。"
		Phase.SEALING: return "舱门正在合拢。"
		Phase.TAKE_BRIDGE: return "左桥片柜已开。回到柜前取出桥片。"
		Phase.SEAT_BRIDGE:
			return "带着左桥片去中央检修台或核心门左槽。" if _allow_console_insert else "把左桥片插入中央核心门的左槽。"
		Phase.COMPLETE: return "左桥片已归位，右胸控制线路已通电。"
	return ""
