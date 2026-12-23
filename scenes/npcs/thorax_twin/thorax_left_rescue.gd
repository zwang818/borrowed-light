extends Node2D
## The left-chest rescue shared by the journey and the F6 playtest.

signal phase_changed(next_phase: Phase)
signal right_control_power_changed(powered: bool)
signal bridge_submission_requested
signal snapshot_changed
signal dialogue_changed(open: bool)

enum Phase {
	GATE, UNCOVER, INSPECT, CALIBRATE, WAKING, CLIMB, TALK_READY, TALK, JOIN, SYNC, DECISION, ESCORT, MEET_AT_CHAMBER,
	FAREWELL, ENTER_CHAMBER, SEAL, SEALING, TAKE_BRIDGE, SEAT_BRIDGE, COMPLETE,
}

enum CoverState { NONE, APPROACH, ENTER, HOLD, EXIT, RETURN }

const MECHANICS := preload("res://scenes/gameplay/journey_mechanics.gd")
const MOTOR := preload("res://assets/audio/journey_mechanics/core_fade.wav")
const RELEASE := preload("res://assets/audio/journey_mechanics/cabinet_release.wav")

const TWIN_REACH := 62.0
const FOLLOW_LEASH := 220.0
const COVER_MARKER_REACH := 150.0
const COVER_CLEARANCE_RADIUS := 14.0
const SUPPLY_DELAY := 1.2
const PARTNER := Vector2(727, 1240)
const PANEL := Vector2(796, 1224)
const INTERACTION_PHASES := [Phase.CLIMB, Phase.CALIBRATE, Phase.UNCOVER, Phase.INSPECT, Phase.SYNC, Phase.TALK_READY,
	Phase.MEET_AT_CHAMBER, Phase.SEAL, Phase.TAKE_BRIDGE, Phase.SEAT_BRIDGE]
const STABLE_PHASES := [Phase.CLIMB, Phase.GATE, Phase.DECISION, Phase.CALIBRATE, Phase.UNCOVER, Phase.INSPECT, Phase.SYNC, Phase.TALK_READY, Phase.ESCORT,
	Phase.MEET_AT_CHAMBER, Phase.SEAL, Phase.TAKE_BRIDGE, Phase.SEAT_BRIDGE, Phase.COMPLETE]
const ESCORT_ROUTE := [
	Vector2(590, 1336), Vector2(535, 1221), Vector2(530, 1050), Vector2(527, 951),
	Vector2(529, 867), Vector2(556, 833), Vector2(570, 795), Vector2(619, 774),
	Vector2(696, 752), Vector2(764, 722),
]
const INSIDE_ROUTE := [Vector2(764, 677), Vector2(764, 608)]
const GATE_LINES := [
	[&"xiaoyi", "我到了。为什么门还关着？"],
	[&"god", "小一，看门边的两道光。左、右桥片各接通一道，生命之门才会打开。", preload("res://assets/audio/voices/deity/a25.wav")],
	[&"god", "先去左胸找左桥片吧。", preload("res://assets/audio/voices/deity/a26.wav")],
	[&"god", "等等，小一……还有一件事。", preload("res://assets/audio/voices/deity/a27.wav")],
	[&"xiaoyi", "怎么了？"],
	[&"god", "离开脊柱区域后，这里已经没有脊液可以补充了。", preload("res://assets/audio/voices/deity/a34.wav")],
	[&"xiaoyi", "那我的散弹岂不是用一发少一发？"],
	[&"god", "没错。剩下的弹药省着点用，接下来尽量使用激光吧。", preload("res://assets/audio/voices/deity/a35.wav")],
	[&"xiaoyi", "嘿嘿，还好我把它也带上了！"],
	[&"god", "不过，胸腔里还徘徊着一些巡逻的家伙。", preload("res://assets/audio/voices/deity/a36.wav")],
	[&"xiaoyi", "放心，我现在可是有两种武器了！"],
	[&"god", "恐怕……无论是激光还是散弹，都伤不了它们。", preload("res://assets/audio/voices/deity/a37.wav")],
	[&"xiaoyi", "啊？那我要怎么过去？"],
	[&"god", "留意附近的电闸，恢复供电产生的强光能驱散它们。", preload("res://assets/audio/voices/deity/a30.wav")],
	[&"xiaoyi", "明白了，这次要借助光的力量！"],
	[&"god", "嗯……小心些。", preload("res://assets/audio/voices/deity/a31.wav")],
]
const EMERGENCY_DRIP_LINES := [
	[&"xiaoyi", "脊液已经耗尽了……怎么办？"],
	[&"god", "发电罐里还有少量应急储液。", preload("res://assets/audio/voices/deity/a32.wav")],
	[&"god", "启动应急滴注，应该足够完成一次点火。", preload("res://assets/audio/voices/deity/a33.wav")],
	[&"xiaoyi", "呼……还好留了一手。"],
]
const MAINFRAME_LINES := [
	[&"xiaoyi", "两道光都亮了。咦？门没开……里面有什么在响。"],
	[&"god", "小一，别往前走！留在检修台旁边。门板后面有两条机械臂。", preload("res://assets/audio/voices/deity/a38.wav")],
	[&"xiaoyi", "机械臂？你怎么知道？连门缝都还没打开……"],
	[&"god", "……是胸腔维护总机。两枚桥片接通了它的电源。它还在执行最后一道指令。", preload("res://assets/audio/voices/deity/a39.wav")],
	[&"xiaoyi", "检修台上写着……「清除试图进入核心的外来机体」……它说的是我。"],
	[&"god", "它停机后，内闸才会开。可只有先唤醒它，装甲下的核心才会露出来。", preload("res://assets/audio/voices/deity/a40.wav")],
	[&"xiaoyi", "我答应过孪生机，要带着它的那一份走出去。……我来启动总机。"],
]

const HELP_LINES := [
	[&"twin", "上面……有人吗？我在井底！"],
	[&"xiaoyi", "我看见你的灯了！你能爬上来吗？"],
	[&"twin", "我摔坏了一条胳膊，抓不住梯子。脚下这台检修升降平台也断电了。"],
	[&"twin", "左上方有座圆形的换向站。接通那里的管路，平台就有电了。"],
	[&"xiaoyi", "你坐稳了。等井口的灯亮起来，我就回来接你。"],
]
const CLIMB_LINES := [
	[&"xiaoyi", "我回来了！坐稳，我要启动平台了。"],
	[&"twin", "动了……我能看见你了！"],
	[&"xiaoyi", "还差一点。来，抓住我的手。"],
	[&"twin", "抓住了！……谢谢你，真的回来接我了。"],
]
const RESCUE_LINES := [
	[&"xiaoyi", "站得稳吗？胳膊还好吗？"],
	[&"twin", "能走。还有这只手，刚才抓你抓得可紧了。你来这里找什么？"],
	[&"xiaoyi", "左桥片。你知道它在哪儿吗？"],
	[&"twin", "右上方那对储罐连着桥片柜。我一个人试了好多次，总够不到两边的开关。"],
	[&"xiaoyi", "那就一起试试。你稳住一边，另一边交给我。"],
]
const DECISION_LINES := [
	[&"twin", "读到了。左上方的隔离舱一启动，左桥片就会弹出来。"],
	[&"xiaoyi", "等等……启动要透支一台小型机器人的全部核心能量？"],
	[&"twin", "嗯。进了舱，就再也醒不过来了。"],
	[&"xiaoyi", "那我们再找找。一定还有别的路。"],
	[&"twin", "在井底的时候，我一直盼着有人能拉我一把。"],
	[&"twin", "你回来了，拉住了我。现在，换我替你把门打开。"],
	[&"xiaoyi", "可我们才刚见面……"],
	[&"twin", "所以，这一次让我自己选。陪我走到舱门口，好吗？"],
]
const FAREWELL_LINES := [
	[&"xiaoyi", "我还握着你的手呢。"],
	[&"twin", "嗯。现在，可以松开了。等我进去，你就合上舱门吧。"],
	[&"twin", "小一，门外的光……替我也看一眼。"],
]

@onready var twin: Node2D = $ThoraxTwin
@onready var _rest_point: Marker2D = $TwinRest
@onready var _supply_cable: Line2D = $TwinReleaseCable
@onready var _live_cable: Line2D = $TwinLiveCable
@onready var _supply_sound: AudioStreamPlayer2D = $TwinRest/SupplySound
@onready var _dialogue: Control = $DialogueLayer/TwinDialogue
@onready var _objective: Node2D = $TwinObjective
var interaction_cue := preload("res://scenes/gameplay/interaction_point.gd").new()

var phase := Phase.GATE
var sync_puzzle := preload("res://scenes/gameplay/thorax_sync_puzzle.gd").new()
var puzzle := preload("res://scenes/gameplay/thorax_pipe_puzzle.gd").new()
var _station: Marker2D
var _vent: Sprite2D
var _closed_position: Vector2
var _slide: Tween
var _meeting_point: Vector2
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
var _chamber: Node2D
var _cabinet: Node2D
var _core_service: Node2D
var _core_cables: Node2D
var _escort_route := PackedVector2Array()
var _inside_route := PackedVector2Array()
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
var _talk_line := 0
var _right_chest_lines: Array = []
var _farewell_finished := false
var _farewell_confirmed := false
var _shutdown_finished := false
var _latch_pending := false
var _seal_elapsed := 0.0
var _motor_started := false
var _darkening := false
var _motor := AudioStreamPlayer.new()
var _effects := Node2D.new()
var _power_tween: Tween
var _supply_length := 0.0
var _supply_path := Curve2D.new()
var _contacts := PackedFloat32Array()
var _current_distance := -1.0
var lit_connectors := 0
var _relay := AudioStreamPlayer2D.new()
var camera_focus := Vector2.INF


var escort_inset := preload("res://scenes/npcs/thorax_twin/twin_sequence.gd").new()


func _ready() -> void:
	add_child(_effects)
	_motor.stream = MOTOR
	_motor.volume_db = -9.0
	add_child(_motor)
	twin.footfall.connect(_on_footfall)
	$DialogueLayer.add_child(escort_inset)
	escort_inset.finished.connect(escort_inset.stop)
	escort_inset.stop()
	get_viewport().size_changed.connect(_fit_inset)
	_fit_inset()
	_live_cable.draw.connect(_draw_connectors)
	_relay.stream = preload("res://assets/audio/mechanicals/01_connector_seat.wav")
	_relay.max_distance = 610.0
	_relay.volume_db = -9
	_rest_point.add_child(_relay)
	add_child(sync_puzzle)
	sync_puzzle.committed.connect(_on_mechanism_committed.bind(Phase.SYNC))
	sync_puzzle.solved.connect(_on_synced)
	add_child(puzzle)
	puzzle.committed.connect(_on_mechanism_committed.bind(Phase.CALIBRATE))
	puzzle.solved.connect(_on_calibrated)
	add_child(interaction_cue)
	interaction_cue.z_index = _objective.z_index
	interaction_cue.material = $TwinObjective/Outline.material
	interaction_cue.hide()
	_cover_clearance.radius = COVER_CLEARANCE_RADIUS
	twin.action_finished.connect(_on_twin_action_finished)
	twin.chest_light_extinguished.connect(_on_twin_core_extinguished)
	_dialogue.advance_requested.connect(_advance_dialogue)
	set_physics_process(false)


func _fit_inset() -> void:
	var viewport := get_viewport_rect().size
	var ratio := minf(viewport.x * 0.27 / 1672, viewport.y * 0.26 / 941)
	escort_inset.scale = Vector2.ONE * ratio
	escort_inset.position = Vector2(viewport.x - 1672 * ratio - 16, 16)


func configure(map: Node2D, player: CharacterBody2D, camera: Camera2D,
		dialogue_parent: CanvasLayer = null) -> void:
	_player = player
	_camera = camera
	global_transform = map.global_transform
	_station = map.get_node("Markers/TwinPipeStation")
	_vent = map.get_node("Art/WestLipVent")
	_closed_position = _vent.position
	_vent.z_index = 1
	_seal_console = map.get_node("Markers/LeftSealingConsole")
	_bridge_cabinet = map.get_node("Markers/LeftBridgeCabinet")
	_service_console = map.get_node("Markers/CoreMaintenanceConsole")
	_chamber = map.get_node("Art/LeftIsolationChamber")
	_cabinet = map.get_node("Art/LeftBridgeCabinet")
	_core_service = map.get_node("Art/CoreService")
	_core_cables = map.get_node("Art/EdgingAndCables")
	_chamber.get_node("DoorLayer").z_index = 5
	_escort_route = _read_route(map, "TwinEscort", ESCORT_ROUTE)
	_inside_route = _read_route(map, "TwinChamberEntry", INSIDE_ROUTE)
	_rest_point.global_position = map.get_node("Markers/TwinRest").global_position
	var cable: PackedVector2Array = _core_cables.station_path()
	for i in cable.size():
		cable[i] = _supply_cable.to_local(_core_cables.to_global(cable[i]))
	_supply_cable.points = cable
	_supply_path.clear_points()
	for point in cable:
		_supply_path.add_point(point)
	_supply_length = _supply_path.get_baked_length()
	_contacts.clear()
	for mount in _core_cables.station_connectors():
		var local := _supply_cable.to_local(_core_cables.to_global(mount))
		_contacts.append(_supply_path.get_closest_offset(local))
	_contacts.sort()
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
	var data := {"phase": Phase.keys()[step], "vent_open": step >= Phase.INSPECT, "rescue_version": 2,
		"escort_checkpoint": _route_index if step == Phase.ESCORT else 0}
	if step == Phase.TALK_READY:
		data["meeting"] = [_meeting_point.x, _meeting_point.y]
	return data


func _stable_phase() -> Phase:
	match phase:
		Phase.CALIBRATE: return Phase.CLIMB if puzzle.complete else Phase.CALIBRATE
		Phase.SYNC: return Phase.DECISION if sync_puzzle.complete else Phase.SYNC
		Phase.WAKING: return Phase.CLIMB
		Phase.TALK: return Phase.TALK_READY
		Phase.JOIN: return Phase.SYNC
		Phase.FAREWELL: return Phase.MEET_AT_CHAMBER
		Phase.ENTER_CHAMBER: return Phase.SEAL
		Phase.SEALING: return Phase.SEAL
		Phase.ESCORT: return Phase.MEET_AT_CHAMBER if _route_index == _escort_route.size() else Phase.ESCORT
	return phase


func _clear_effects() -> void:
	for voice in _effects.get_children():
		voice.stop()
		voice.queue_free()
	_latch_pending = false
	_motor.stop()
	twin.set_core_flash(0.0)
	var music := get_node_or_null("../ThoraxMusic")
	if music != null and phase == Phase.SEALING:
		music.end_seal(true)


func _on_footfall(drag: bool) -> void:
	if _player.is_dead or not twin.visible:
		return
	if phase == Phase.ENTER_CHAMBER:
		MECHANICS.at(_effects, twin.global_position, preload("res://assets/audio/journey_mechanics/twin_chamber.wav"), -11.0)
	elif phase in [Phase.JOIN, Phase.ESCORT]:
		var clip := preload("res://assets/audio/journey_mechanics/twin_drag.wav") if drag else preload("res://assets/audio/journey_mechanics/twin_step.wav")
		MECHANICS.at(_effects, twin.global_position, clip, -16.0, 380.0)


func restore_snapshot(data: Dictionary) -> void:
	if not is_instance_valid(_player):
		return
	_clear_effects()
	if is_instance_valid(_power_tween):
		_power_tween.kill()
	_power_tween = null
	camera_focus = Vector2.INF
	_supply_sound.stop()
	_relay.stop()
	escort_inset.stop()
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
	var saved_phase := Phase.GATE
	if phase_key is String or phase_key is StringName:
		saved_phase = Phase.get(String(phase_key), Phase.GATE)
	phase = saved_phase if saved_phase in STABLE_PHASES else Phase.GATE
	if data.get("rescue_version") != 2:
		if phase_key == "POWER_SWITCH":
			phase = Phase.CALIBRATE
		elif phase == Phase.CALIBRATE or (phase == Phase.INSPECT and data.get("vent_open") != true):
			phase = Phase.GATE
	if is_instance_valid(_slide):
		_slide.kill()
	_slide = null
	_slide_vent(1.0 if phase >= Phase.INSPECT else 0.0)
	puzzle.reset()
	sync_puzzle.reset()
	twin.modulate = Color.WHITE
	var checkpoint: Variant = data.get("escort_checkpoint", 0)
	_route_index = 0
	if phase == Phase.ESCORT and (checkpoint is int or checkpoint is float) and is_finite(float(checkpoint)):
		_route_index = clampi(int(checkpoint), 0, _escort_route.size() - 1)
	_lead_index = _route_index
	has_left_bridge = phase == Phase.SEAT_BRIDGE
	right_control_powered = phase == Phase.COMPLETE
	core_extinguished = phase >= Phase.TAKE_BRIDGE
	var powered := phase >= Phase.CLIMB
	if powered:
		_draw_supply_flow(1.0)
	else:
		_live_cable.clear_points()
		_current_distance = -1
		lit_connectors = 0
		_live_cable.queue_redraw()
	_meeting_point = _station.position + Vector2(45, 12)
	var saved: Variant = data.get("meeting")
	if saved is Array and saved.size() == 2 and typeof(saved[0]) in [TYPE_FLOAT, TYPE_INT] and typeof(saved[1]) in [TYPE_FLOAT, TYPE_INT]:
		var point := Vector2(saved[0], saved[1])
		if point.distance_to(_station.position) < 128 or point.distance_to(_rest_point.position) < 144:
			_meeting_point = point
	var foot := to_global(_meeting_point)
	if phase in [Phase.SYNC, Phase.DECISION, Phase.ESCORT]:
		foot = to_global(PARTNER)
	if phase == Phase.ESCORT and _route_index > 0:
		foot = _escort_route[_route_index - 1]
	elif phase == Phase.MEET_AT_CHAMBER:
		foot = _escort_route[-1]
	elif phase >= Phase.SEAL:
		foot = _inside_route[-1]
	twin.reset_actor(foot)
	if phase < Phase.TALK_READY:
		twin.hide()
	elif core_extinguished:
		twin.restore_dark_pose()
	else:
		twin.show_idle()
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
	if _route_index == 0:
		return to_global(PARTNER)
	return _escort_route[_route_index - 1]


func get_objective_position() -> Vector2:
	if not is_instance_valid(_player):
		return Vector2.INF
	match phase:
		Phase.CALIBRATE: return _station.global_position
		Phase.UNCOVER, Phase.INSPECT, Phase.CLIMB: return _rest_point.global_position + Vector2(0, 25)
		Phase.TALK_READY, Phase.MEET_AT_CHAMBER:
			return twin.global_position
		Phase.SYNC, Phase.JOIN, Phase.DECISION:
			return to_global(PANEL)
		Phase.ESCORT:
			if escort_cover_state != CoverState.NONE or _escort_separated():
				return twin.global_position
			return _escort_route[mini(_lead_index, _escort_route.size() - 1)]
		Phase.ENTER_CHAMBER, Phase.SEAL, Phase.SEALING:
			return _seal_console.global_position
		Phase.TAKE_BRIDGE:
			return _bridge_cabinet.global_position
		Phase.SEAT_BRIDGE:
			return _service_console.global_position
	return Vector2.INF


func handle_input(event: InputEvent) -> bool:
	if not is_instance_valid(_player) or _player.is_dead:
		return false
	if event.is_action_released(&"interact"):
		_interaction_held = false
	if is_dialogue_open():
		if event.is_action_pressed(&"dialogue_next"):
			_advance_dialogue()
			return true
		return event.is_action_pressed(&"interact")
	if not event.is_action_pressed(&"interact") or not is_interaction_available():
		return false
	if not _interaction_held:
		_interaction_held = true
		_interact_with_story()
	return true


func is_dialogue_open() -> bool:
	return _dialogue.is_open()


func is_interaction_available() -> bool:
	if (not is_instance_valid(_player) or not _player.controls_enabled or _player.is_dead
			or phase not in INTERACTION_PHASES or _slide != null or puzzle.visible or sync_puzzle.visible or is_dialogue_open()):
		return false
	if phase == Phase.SEAL and (not _chamber.is_target_inside() or _inside_chamber(_player.global_position)):
		return false
	return _in_reach(get_objective_position())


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


func _on_mechanism_committed(expected: Phase) -> void:
	# The relay is the save boundary. Do not move the camera, start a dialogue
	# or consume the twin's energy while the panel still owns the screen.
	if phase == expected:
		snapshot_changed.emit()


func close_puzzles_for_death() -> void:
	_clear_effects()
	var stable := _stable_phase()
	if puzzle.visible or sync_puzzle.visible:
		puzzle.reset()
		sync_puzzle.reset()
		_interaction_held = false
		phase = stable


func _on_calibrated() -> void:
	if phase != Phase.CALIBRATE:
		return
	_interaction_held = false
	_connect_backup_supply()


func _on_synced() -> void:
	if phase != Phase.SYNC:
		return
	_interaction_held = false
	_set_phase(Phase.DECISION)
	_begin_dialogue()


func speak_in_right_chest(lines: Array) -> void:
	if phase == Phase.COMPLETE and not is_dialogue_open() and not lines.is_empty():
		_right_chest_lines = lines
		_begin_dialogue()


func speak_at_gate() -> void:
	if phase == Phase.GATE and not is_dialogue_open():
		_begin_dialogue()


func _draw() -> void:
	if not is_instance_valid(_vent) or _vent.position.x >= _closed_position.x:
		return
	var size := _vent.texture.get_size() * _vent.scale
	var pit := Rect2(_closed_position, size)
	draw_rect(pit, Color("050812"))
	draw_rect(pit.grow(-1), Color("39455a"), false, 2)
	draw_rect(pit.grow(-4), Color("121c2a"), false, 4)
	for i in 5:
		var edge := pit.position + Vector2(8 + i * 17, size.y - 4)
		draw_line(edge, edge + Vector2(6, -3), Color("987544"), 2)
	if phase >= Phase.CLIMB:
		for x in [7.0, size.x - 7.0]:
			var lamp := pit.position + Vector2(x, 7)
			draw_circle(lamp, 6, Color("83edda30"))
			draw_circle(lamp, 2, Color("98f8e2"))


func _slide_vent(progress: float) -> void:
	var travel := _vent.texture.get_width() * _vent.scale.x + 3.0
	_vent.position = _closed_position + Vector2.LEFT * travel * progress
	queue_redraw()


func _open_cover() -> void:
	_lock_controls()
	_supply_sound.play()
	_slide = create_tween()
	_slide.tween_method(_slide_vent, 0.0, 1.0, 0.72).set_trans(Tween.TRANS_SINE)
	_slide.tween_callback(_finish_slide)


func _finish_slide() -> void:
	_slide = null
	_unlock_controls()
	_set_phase(Phase.INSPECT)
	MECHANICS.play(_effects, preload("res://assets/audio/journey_mechanics/twin_well.wav"), -13.0)


func _interact_with_story() -> void:
	match phase:
		Phase.CALIBRATE, Phase.SYNC:
			_interaction_held = false
			_player.velocity = Vector2.ZERO
			_player.pulse_gun.cancel()
			var panel: CanvasLayer = puzzle if phase == Phase.CALIBRATE else sync_puzzle
			panel.present()
		Phase.UNCOVER:
			_open_cover()
		Phase.INSPECT, Phase.CLIMB:
			_begin_dialogue()
		Phase.TALK_READY:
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
			_lock_controls()
			_shutdown_finished = false
			_latch_pending = true
			_motor_started = false
			_darkening = false
			_seal_elapsed = 0.0
			var music := get_node_or_null("../ThoraxMusic")
			if music != null:
				music.begin_seal()
			MECHANICS.play(_effects, preload("res://assets/audio/journey_mechanics/twin_switch.wav"), -6.0)
			MECHANICS.play(_effects, preload("res://assets/audio/journey_mechanics/seal_slide.wav"), -11.0)
			_set_phase(Phase.SEALING)
			_chamber.set_chamber_state(true, true)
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
	MECHANICS.play(self, preload("res://assets/audio/journey_mechanics/bridge_left.wav"), -12.0)
	right_control_powered = true
	_apply_bridge_power()
	phase_changed.emit(phase)
	if not commit.is_valid():
		snapshot_changed.emit()
	right_control_power_changed.emit(true)


func _connect_backup_supply() -> void:
	_lock_controls()
	_set_phase(Phase.WAKING)
	if DisplayServer.get_name() != "headless":
		_supply_sound.play()
	_power_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_power_tween.tween_method(_draw_supply_flow, 0.0, 1.0, SUPPLY_DELAY)
	_power_tween.tween_callback(_finish_power_flow)


func _finish_power_flow() -> void:
	if DisplayServer.get_name() != "headless":
		_relay.play()
	camera_focus = Vector2.INF
	_unlock_controls()
	_set_phase(Phase.CLIMB)
	queue_redraw()


func _meet_player() -> void:
	camera_focus = Vector2.INF
	_meeting_point = to_local(_player.global_position) + Vector2(46, 0)
	twin.global_position = to_global(_meeting_point)
	twin.show_idle()
	twin.face_toward(_player.global_position)
	_camera.global_position = _player.global_position
	_camera.reset_smoothing()
	_set_phase(Phase.TALK_READY)
	MECHANICS.at(_effects, twin.global_position, preload("res://assets/audio/journey_mechanics/twin_steady.wav"), -10.0)


func _draw_supply_flow(progress: float) -> void:
	var length_left := progress * _supply_length
	_current_distance = length_left
	lit_connectors = 0
	for offset in _contacts:
		if offset > length_left + 0.01:
			break
		lit_connectors += 1
	var cable := _supply_cable.points
	var active := PackedVector2Array([cable[0]])
	for index in range(1, cable.size()):
		var segment_length := cable[index - 1].distance_to(cable[index])
		if length_left < segment_length:
			active.append(cable[index - 1].move_toward(cable[index], length_left))
			break
		active.append(cable[index])
		length_left -= segment_length
	if progress >= 1.0:
		active = cable
	_live_cable.points = active
	_live_cable.queue_redraw()
	if phase == Phase.WAKING:
		camera_focus = _player.global_position.lerp(_rest_point.global_position, smoothstep(0, 1, progress))


func _draw_connectors() -> void:
	if _current_distance < 0.0:
		return
	for index in lit_connectors:
		var at := _supply_path.sample_baked(_contacts[index]).round()
		var just_lit := _current_distance - _contacts[index] < 32 and _current_distance < _supply_length
		_live_cable.draw_rect(Rect2(at - Vector2(4, 3), Vector2(8, 6)), Color("083543"))
		_live_cable.draw_rect(Rect2(at - Vector2(3, 2), Vector2(6, 4)), Color("25c9ba"))
		_live_cable.draw_rect(Rect2(at - Vector2(2, 1), Vector2(4, 2)), Color("d5fffc"))
		if just_lit:
			_live_cable.draw_line(at - Vector2(0, 7), at + Vector2(0, 7), Color("b1fff6"), 2)
	if _current_distance < _supply_length:
		for i in 12:
			var distance := _current_distance - i * 2.0
			if distance < 0:
				break
			var at := _supply_path.sample_baked(distance).round()
			var tint := Color("d8fffb") if i < 3 else Color("40f9df")
			_live_cable.draw_rect(Rect2(at - Vector2(1, 2), Vector2(3, 4)), tint)


func _lock_controls() -> void:
	if _owns_control_lock:
		return
	_was_controllable = _player.controls_enabled
	_owns_control_lock = true
	_player.controls_enabled = false
	_player.velocity = Vector2.ZERO
	if is_instance_valid(_player.pulse_gun):
		_player.pulse_gun.cancel()


func _begin_dialogue() -> void:
	escort_inset.stop()
	_talk_line = 0
	_lock_controls()
	if phase not in [Phase.TAKE_BRIDGE, Phase.COMPLETE]:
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
	var entry: Array = _lines()[_talk_line]
	_dialogue.show_line(entry[0], entry[1])
	const CHAPTERS := {Phase.INSPECT: 1, Phase.CLIMB: 2, Phase.TALK: 3, Phase.DECISION: 4, Phase.FAREWELL: 6}
	if CHAPTERS.has(phase):
		_dialogue.present_story(CHAPTERS[phase], _talk_line)
	elif phase in [Phase.GATE, Phase.COMPLETE]:
		_dialogue.show_gate_speaker(entry[0], entry[2] if entry.size() > 2 else null)


func _lines() -> Array:
	match phase:
		Phase.GATE: return GATE_LINES
		Phase.COMPLETE: return _right_chest_lines
		Phase.INSPECT: return HELP_LINES
		Phase.CLIMB: return CLIMB_LINES
		Phase.TALK: return RESCUE_LINES
		Phase.DECISION: return DECISION_LINES
	return FAREWELL_LINES


func _advance_dialogue() -> void:
	if not _dialogue.is_open():
		return
	_talk_line += 1
	if phase != Phase.TAKE_BRIDGE and _talk_line < _lines().size():
		_show_dialogue_line()
		return
	_dialogue.close_dialogue()
	dialogue_changed.emit(false)
	if phase == Phase.FAREWELL:
		_farewell_confirmed = true
		_finish_farewell()
		return
	_unlock_controls()
	match phase:
		Phase.GATE: _set_phase(Phase.UNCOVER)
		Phase.INSPECT: _set_phase(Phase.CALIBRATE)
		Phase.CLIMB: _meet_player()
		Phase.TALK: _set_phase(Phase.JOIN)
		Phase.DECISION:
			_route_index = 0
			_lead_index = 0
			_set_phase(Phase.ESCORT)
			escort_inset.play("05.01")
		Phase.TAKE_BRIDGE:
			_interaction_held = false
			_collect_left_bridge()


func _physics_process(delta: float) -> void:
	if _player.is_dead:
		interaction_cue.hide()
		return
	match phase:
		Phase.DECISION:
			if not is_dialogue_open():
				_begin_dialogue()
		Phase.JOIN:
			if twin.move_toward_point(to_global(PARTNER), delta):
				_set_phase(Phase.SYNC)
		Phase.ESCORT:
			_advance_escort(delta)
		Phase.ENTER_CHAMBER:
			if twin.move_toward_point(_inside_route[_route_index], delta):
				_route_index += 1
				if _route_index == _inside_route.size():
					_chamber.set_chamber_state(_inside_chamber(twin.global_position), false)
					_set_phase(Phase.SEAL)
		Phase.SEALING:
			_advance_seal(delta)
	_update_objective_marker()


func _advance_seal(delta: float) -> void:
	if _latch_pending:
		if _chamber.is_door_closed():
			_latch_pending = false
			MECHANICS.play(_effects, preload("res://assets/audio/journey_mechanics/seal_latch.wav"), -6.0)
		return
	_seal_elapsed += delta
	if not _motor_started:
		if _seal_elapsed >= 0.24:
			_motor_started = true
			_seal_elapsed = 0.0
			_motor.play()
		return
	# The sprite extinguishes on frame 2, 0.59 s after the action starts.
	if not _darkening and _seal_elapsed >= 0.80:
		_darkening = true
		twin.play_action(&"chest_light_off")
	twin.set_core_flash(clampf(1.0 - absf(_seal_elapsed - 1.34) / 0.065, 0.0, 1.0))
	# The motor track ends with two seconds of silence on the audio clock.
	# Also respect game time when the mixer is disabled or running ahead.
	if not core_extinguished or not _shutdown_finished or _seal_elapsed < MOTOR.get_length():
		return
	# Never leave input locked if audio output stalls.
	if _motor.playing and _seal_elapsed < MOTOR.get_length() + 0.75:
		return
	_motor.stop()
	_cabinet.set_cabinet_state(true, false)
	MECHANICS.play(_effects, RELEASE, -8.0)
	var music := get_node_or_null("../ThoraxMusic")
	if music != null:
		music.end_seal(false)
	_unlock_controls()
	_set_phase(Phase.TAKE_BRIDGE)


func _advance_escort(delta: float) -> void:
	var destination := _escort_route[_route_index]
	if _advance_escort_cover(destination, delta):
		return
	escort_waiting = false
	if twin.move_toward_point(destination, delta):
		_lead_index = _route_index + 1
		_route_index += 1
		if _route_index == _escort_route.size():
			_set_phase(Phase.MEET_AT_CHAMBER)
			escort_inset.play("05.03")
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
	if escort_inset.id != "05.02":
		escort_inset.play("05.02")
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
	if phase == Phase.SEALING and not core_extinguished:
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
	interaction_cue.visible = _slide == null and phase in INTERACTION_PHASES and target.is_finite() and not _player.is_dead and not is_dialogue_open()
	if interaction_cue.visible:
		var height := 60.0 if phase in [Phase.TALK_READY, Phase.MEET_AT_CHAMBER] else 35.0
		if phase in [Phase.CALIBRATE, Phase.SYNC]:
			height = 14.0
		elif phase == Phase.UNCOVER:
			height = 5.0
		elif phase == Phase.SEAT_BRIDGE:
			height = 12.0
		interaction_cue.global_position = target + Vector2.UP * height
		if phase in [Phase.INSPECT, Phase.CLIMB]:
			interaction_cue.global_position = to_global(_closed_position + _vent.texture.get_size() * _vent.scale * 0.5)
		interaction_cue.set_focused(is_interaction_available())
	_objective.visible = target.is_finite() and phase not in INTERACTION_PHASES
	if _objective.visible:
		var along_route := phase == Phase.ESCORT and escort_cover_state == CoverState.NONE and not _escort_separated()
		var lift := -8.0 if along_route else -35.0
		_objective.global_position = target + Vector2(0, lift)
		_objective.scale = Vector2.ONE * clampf(1.0 / _camera.zoom.x, 0.8, 3.0)


func story_hint() -> String:
	match phase:
		Phase.GATE: return "循着灯光前进，生命之门就在前方。"
		Phase.UNCOVER: return "探索左胸区域，查找左桥片的线索。"
		Phase.INSPECT: return "盖板已打开。检查下方的通道。"
		Phase.CALIBRATE: return "到左上方的换向站接通管路。"
		Phase.WAKING: return "管路已接通，正在为检修平台供电。"
		Phase.CLIMB: return "沿着亮起的线路回到井口，启动检修平台。"
		Phase.TALK_READY: return "孪生机上来了。和她说话。"
		Phase.JOIN, Phase.SYNC: return "与孪生机一起启动右上方的双罐装置。"
		Phase.ESCORT:
			if escort_cover_state != CoverState.NONE:
				return "孪生机在等前路让开。拉闸驱离清扫者。"
			return "和孪生机一起去左上方的隔离舱。"
		Phase.MEET_AT_CHAMBER: return "孪生机到了舱前。先和她说话。"
		Phase.ENTER_CHAMBER: return "她正在入舱。去右侧舱外操作台等她。"
		Phase.SEAL: return "孪生机已入舱。在外侧操作台亲手封舱。"
		Phase.SEALING: return "舱门正在合拢。"
		Phase.TAKE_BRIDGE: return "左桥片柜已开。回到柜前取出桥片。"
		Phase.SEAT_BRIDGE:
			return "把左桥片插入门左检修台的上杆。"
		Phase.COMPLETE: return "左桥片已归位，右胸控制线路已通电。"
	return ""
