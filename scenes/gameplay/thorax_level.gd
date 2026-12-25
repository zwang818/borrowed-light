extends Node2D
## Exploration, both bridge slots, and the handoff to the maintenance mainframe.

signal right_control_power_changed(powered: bool)

const UI_FX := preload("res://scenes/ui/projection_audio.gd")
const JOURNEY := preload("res://scenes/gameplay/journey_save.gd")
const FLOW := preload("res://scenes/gameplay/spine_flow_state.gd")
const MENUS := preload("res://scenes/gameplay/game_menus.gd")
const ITEMS := preload("res://scenes/gameplay/inventory_items.gd")
const INVENTORY := preload("res://scenes/gameplay/inventory_panel.gd")
const NOTICE := preload("res://scenes/gameplay/spine_hud_notice.gd")
const AMMO := preload("res://scenes/gameplay/scatter_ammo_display.gd")
const SALVAGE := preload("res://scenes/gameplay/thorax_salvage.gd")
const INTERACTION_POINT := preload("res://scenes/gameplay/interaction_point.gd")
const FINALE := preload("res://scenes/gameplay/thorax_finale.tscn")
const LOADING := preload("res://scenes/gameplay/spine_flow_loading.gd")
const VISUAL := preload("res://scenes/weapons/thermal_module/thermal_actor_visual.gd")
const MECHANICS := preload("res://scenes/gameplay/journey_mechanics.gd")
const INTERACTION_REACH := 56.0

@onready var map: Node2D = $Map
@onready var lighting = $Map/Lighting
@onready var spawn: Marker2D = $Map/Markers/PlayerSpawn
@onready var core_door: Marker2D = $Map/Markers/CoreDoor
@onready var player = $Player
@onready var camera: Camera2D = $Camera
@onready var left_rescue = $LeftRescue
@onready var night_encounter = $Map/NightCleanerEncounter

var transfer_payload: Dictionary = {}
var save_path := ""
var save_data: Dictionary = {}
var state := FLOW.fresh()
var entry_ready := false
var menus: MENUS
var inventory: INVENTORY
# The inherited F6 scene replaces this script before entering the tree.
# Allocate child nodes only for the final instance that can adopt them.
@onready var item_acquisition := preload("res://scenes/gameplay/item_acquisition_panel.gd").new()
@onready var item_submission := preload("res://scenes/gameplay/blueprint_submission_panel.gd").new()
var _transmission := preload("res://scenes/gameplay/thorax_transmission.gd").new()
var status: NOTICE
@onready var switch_prompt := preload("res://scenes/gameplay/interaction_hint.gd").new()
@onready var escort_notice := NOTICE.new()
var ammo: AMMO
var arrival_notice_left := 0.0
var _chip_followup := false
var _monologue_voice := AudioStreamPlayer.new()
var _chip_hint_seen := false
var _drip_hint_seen := false
var transfer_pending := false
var breaker_points: Dictionary[Marker2D, INTERACTION_POINT] = {}
var baffle: INTERACTION_POINT
var gantry_check: INTERACTION_POINT
var door_check: INTERACTION_POINT
var door_checked := false
var objective: INTERACTION_POINT
@onready var cooling := preload("res://scenes/gameplay/thorax_cooling_puzzle.gd").new()
@onready var cooling_line := preload("res://scenes/gameplay/thorax_cooling_line.gd").new()
@onready var tank := preload("res://scenes/gameplay/thorax_generator.gd").new()
@onready var gantry = $Map/Art/RightGantry
@onready var gantry_session := preload("res://scenes/gameplay/thorax_gantry_session.gd").new()
@onready var pause_input := preload("res://scenes/gameplay/pause_input.gd").new()
@onready var cabinet = $Map/Art/RightBridgeCabinet
var right_control_powered: bool:
	get:
		return is_instance_valid(left_rescue) and left_rescue.right_control_powered


# The room is streamed from Spine. Resolve this nested scene on the main thread
# when the room is instantiated, after the worker has finished loading this script.
@onready var calibrator = load("res://power_calibrator/calibrator.tscn").instantiate()
@onready var calibration_feedback := preload("res://scenes/gameplay/thorax_calibration_feedback.gd").new()
var _pending_breaker: Marker2D
# Calibration belongs to the physical handle, even when two handles power the same lights.
var _locked_reels: Dictionary[String, int] = {}
var _calibrated: Array[String] = []
var _left_retreat_seen := false
var _calibrator_clean := false
var _calibrator_started_reel := 0
var _escort_damaged := false
var _last_player_health := 0
var _used_emergency_drip := false


# Build the entire arena under the chapter loading screen. A separate
# viewport keeps its cameras, collision shapes and HUD out of exploration.
var _prepared_finale: Node


func _prepare_finale() -> void:
	var stage := SubViewport.new()
	stage.size = Vector2i(get_viewport_rect().size)
	stage.world_2d = World2D.new()
	stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(stage)
	_prepared_finale = FINALE.instantiate()
	_prepared_finale.staging = true
	stage.add_child(_prepared_finale)
	while not _prepared_finale.initialized:
		await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		stage.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
	stage.remove_child(_prepared_finale)
	stage.queue_free()


func _exit_tree() -> void:
	if is_instance_valid(_prepared_finale) and not _prepared_finale.get_parent():
		_prepared_finale.free()
	_prepared_finale = null


func _ready() -> void:
	var session := transfer_payload
	if session.is_empty() and get_tree().has_meta("journey_session"):
		session = get_tree().get_meta("journey_session")
		get_tree().remove_meta("journey_session")
	save_path = session.get("path", "")
	save_data = session.get("data", {}).duplicate(true)
	state = FLOW.sanitize(session.get("state", save_data.get("spine_flow", {})))
	state.room = "spine"
	# Journeys already in Thorax predate the mandatory handoff of both parts.
	state.hauler_parts_collected = true
	# Keep the original handoff separate from the live player.
	var entry: Variant = save_data.get("thorax_entry")
	if not transfer_payload.is_empty():
		entry = {"health": session.get("health", player.max_health), "ammo": state.ammo,
			"attack_mode": session.get("attack_mode", player.AttackMode.LASER)}
	if not entry is Dictionary:
		# Older saves only know the remaining pressure.
		entry = {"health": player.max_health, "ammo": state.ammo, "attack_mode": player.AttackMode.LASER}
	save_data.thorax_entry = entry
	if session.get("defer_save", false):
		state.ammo = FLOW.sanitize(entry).ammo
		session.health = entry.health if JOURNEY.SNAPSHOT.number(entry.get("health")) else player.max_health
		session.attack_mode = player.AttackMode.SCATTER if entry.get("attack_mode") == player.AttackMode.SCATTER else player.AttackMode.LASER
	for marker in $Map/Markers.get_children():
		marker.show_guide = false
	_setup_interface()
	player.restore_player(spawn.global_position, clampi(int(session.get("health", player.max_health)), 1, player.max_health), [&"pulse_gun"])
	player.scatter_unlocked = state.assembled
	player.pressure_limited = true
	player.pressure = state.ammo
	player.set_attack_mode(session.get("attack_mode", player.AttackMode.LASER))
	player.equip_revised_weapons(self)
	var bounds: Rect2 = map.get_meta("map_bounds").grow(64.0)
	player.pulse_gun.configure_space(bounds, Callable())
	_setup_camera(bounds)
	var visual := VISUAL.new()
	visual.name = "XiaoyiCombatVisual"
	visual.display_height = 60.0
	visual.enhanced_gait = true
	visual.relaxed_walk_arms = true
	visual.dynamic_walk_preview = true
	player.setup_movement_feedback(visual)
	player.facing.get_node("Body").hide()
	player.facing.get_node("DirectionIndicator").hide()
	player.facing.add_child(visual)
	while not visual.preparation_complete:
		await get_tree().process_frame
	if get_tree().root.has_node("EntryLoading") and SALVAGE.phase(save_data) != SALVAGE.OPEN:
		await _prepare_finale()
	night_encounter.configure(player)
	night_encounter.enable_right_patrols()
	left_rescue.configure(map, player, camera)
	night_encounter.enable_escort_battle(left_rescue)
	for cleaner in [night_encounter.cleaner, night_encounter.blocker]:
		cleaner.encounter_state_changed.connect(_on_left_cleaner_state_changed)
	left_rescue.snapshot_changed.connect(_save_journey)
	left_rescue.phase_changed.connect(_on_rescue_phase_changed)
	left_rescue.dialogue_changed.connect(_on_dialogue_changed)
	left_rescue.puzzle.visibility_changed.connect(_sync_rescue_hud)
	left_rescue.sync_puzzle.visibility_changed.connect(_sync_rescue_hud)
	left_rescue.right_control_power_changed.connect(right_control_power_changed.emit)
	if transfer_payload.is_empty() and save_data.get("scene") == JOURNEY.THORAX:
		_restore_room(save_data.snapshot)
	add_child(calibrator)
	calibrator.allow_emergency_release = true
	calibrator.enable_interaction_time()
	# Stagger the first three contacts so a clean run needs no extra revolution.
	calibrator.set_roll_frame(0, 18)
	calibrator.set_roll_frame(1, 9)
	calibrator.set_roll_frame(2, 21)
	calibrator.attempted.connect(_on_reel_attempt)
	calibrator.powered.connect(_commit_breaker)
	calibrator.closed.connect(_release_breaker)
	calibrator.interrupted.connect(_release_breaker.bind(false))
	calibrator.add_child(calibration_feedback)
	calibration_feedback.bind_hunt(player, night_encounter)
	_setup_salvage_points()
	if not player.health_changed.is_connected(_on_player_health_changed):
		player.health_changed.connect(_on_player_health_changed)
	_last_player_health = player.health
	menus.set_achievement_progress("thorax_all_lights", _calibrated.size(), breaker_points.size())
	if right_control_powered and SALVAGE.reached(save_data, SALVAGE.READY):
		_restore_safe_deck()
	_update_camera()
	camera.reset_smoothing()
	_update_ammo(player.pressure)
	entry_ready = true
	if not save_path.is_empty():
		var window_close := preload("res://scenes/gameplay/journey_window_close.gd").new()
		window_close.save_before_exit = _save_journey
		add_child(window_close)
	if not get_tree().root.has_node("EntryLoading"):
		on_entry_revealed()


func _on_dialogue_changed(open: bool) -> void:
	if open and left_rescue.phase in [left_rescue.Phase.INSPECT, left_rescue.Phase.CLIMB]:
		arrival_notice_left = 0.0
		status.hide()
		_monologue_voice.stop()
	_sync_rescue_hud()
	if not open and SALVAGE.phase(save_data) == SALVAGE.READY:
		_show_salvage_notice()


func _sync_rescue_hud() -> void:
	# Gameplay hints otherwise remain frozen across the panel's title and controls.
	$HUD.visible = not (left_rescue.is_dialogue_open() or left_rescue.puzzle.visible or left_rescue.sync_puzzle.visible)


func _setup_interface() -> void:
	menus = MENUS.new()
	menus.recovery_player = player
	menus.bind_achievement_journey(save_path, save_data)
	add_child(menus)
	menus.retry_requested.connect(_retry)
	menus.restart_level_requested.connect(_restart_level)
	menus.title_requested.connect(_return_to_title)
	inventory = INVENTORY.new()
	add_child(inventory)
	add_child(item_acquisition)
	add_child(item_submission)
	item_submission.confirmed.connect(_submit_item)
	left_rescue.bridge_submission_requested.connect(_request_submission.bind(ITEMS.LEFT_BRIDGE))
	pause_input.target = self
	pause_input.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(pause_input)
	ammo = preload("res://scenes/gameplay/thorax_player_hud.gd").install($HUD, player)
	player.died.connect(_on_player_died)
	player.pressure_changed.connect(_update_ammo)
	var notices := NOTICE.top_stack($HUD)
	status = NOTICE.new()
	notices.add_child(escort_notice)
	notices.add_child(status)
	status.add_child(_transmission)
	_monologue_voice.volume_db = -2.0
	_monologue_voice.process_mode = Node.PROCESS_MODE_PAUSABLE
	status.add_child(_monologue_voice)
	status.hidden.connect(_monologue_voice.stop)
	$HUD.add_child(preload("res://scenes/gameplay/journey_objective_hud.gd").new(_current_goal, notices))
	get_viewport().size_changed.connect(_resize_notices)
	_resize_notices()
	$HUD.add_child(switch_prompt)
	player.scatter_empty.connect(_show_notice.bind("右臂弹量已耗尽。"))


func _resize_notices() -> void:
	var width := clampf(get_viewport_rect().size.x - 48.0, 0.0, 560.0)
	status.custom_minimum_size.x = width
	escort_notice.custom_minimum_size.x = width


func _setup_salvage_points() -> void:
	add_child(cooling)
	cooling.solved.connect(_cool_exchanger)
	map.add_child(cooling_line)
	map.add_child(tank)
	tank.global_position = Vector2(2625, 715)
	tank.commit_ignition = _advance_right.bind(SALVAGE.RUNNING)
	tank.output_in_transit.connect(gantry.set_supply_in_transit)
	player.generator_ignition_burst.connect(tank.on_ignition_burst)
	player.generator_ignition_finished.connect(tank.on_ignition_finished)
	player.generator_ignition_finished.connect(_ignition_finished)
	objective = INTERACTION_POINT.new()
	add_child(objective)
	objective.z_index = 8
	for marker in $Map/Markers.get_children():
		if marker is Marker2D and marker.get_meta("role", "") == "light_switch":
			var point := _add_interaction_point(marker)
			point.cue_offset = Vector2.DOWN * 22.5
			point.material = marker.get_node("Breaker/PowerWindow").material
			breaker_points[marker as Marker2D] = point
	baffle = _add_interaction_point($Map/Markers/RightBridgeCabinet)
	baffle.cue_offset = Vector2.UP * 12
	baffle.material = $Map/Art/RightBridgeCabinet/CabinetLayer/CabinetIndicators.material
	door_check = _add_interaction_point(core_door)
	door_check.global_position.y = $Map/Markers/LeftBridgeSocket.global_position.y
	door_check.cue_offset = Vector2.UP * 10
	door_check.material = baffle.material
	gantry_check = _add_interaction_point($Map/Markers/RightGantryConsole)
	gantry_check.cue_offset = Vector2.UP * 10
	gantry_check.material = baffle.material
	add_child(gantry_session)
	gantry_session.configure(self, pause_input)
	_restore_gantry()
	# A pre-crane journey may have stopped on the new storage or socket pad.
	# Move only feet covered by a newly introduced load to the console approach.
	if transfer_payload.is_empty() and save_data.get("scene") == JOURNEY.THORAX:
		var motion = gantry.puzzle.motion
		for id in ["A", "B", "D"]:
			var center: Vector2 = map.to_global(motion.PADS[motion.pads[id]])
			var size: Vector2 = motion.oriented_size(id, motion.turns[id])
			if Rect2(center - size * 0.5, size).grow(10).has_point(player.global_position):
				player.global_position = gantry_check.global_position
				player.velocity = Vector2.ZERO
				player.reset_physics_interpolation()
				break
	_refresh_salvage_points()


func _restore_gantry() -> void:
	var stored: Variant = save_data.get("snapshot", {}).get("room", {}).get("right_gantry")
	var moved := SALVAGE.reached(save_data, SALVAGE.MOVED)
	if not stored is Dictionary or not stored.get("pads") is Dictionary or not SALVAGE.reached(save_data, SALVAGE.RUNNING):
		stored = {}
	gantry.puzzle.restore_snapshot(stored, moved)


func _add_interaction_point(marker: Marker2D) -> INTERACTION_POINT:
	var point := INTERACTION_POINT.new()
	point.interaction_id = StringName(marker.object_id)
	add_child(point)
	point.z_index = 8
	point.global_position = marker.global_position
	return point


func _refresh_salvage_points() -> void:
	var phase := SALVAGE.phase(save_data)
	door_check.visible = left_rescue.phase == left_rescue.Phase.GATE
	gantry_check.visible = not right_control_powered
	baffle.visible = not SALVAGE.reached(save_data, SALVAGE.MOVED)
	gantry.set_control_powered(right_control_powered)
	gantry.set_generator_running(right_control_powered and SALVAGE.reached(save_data, SALVAGE.RUNNING))
	objective.hide()
	objective.cue_offset = Vector2.ZERO
	if not right_control_powered:
		return
	var has_module := SALVAGE.reached(save_data, SALVAGE.MODULE)
	cooling_line.refresh(SALVAGE.reached(save_data, SALVAGE.SEEK_MODULE), SALVAGE.reached(save_data, SALVAGE.COOLED), has_module)
	if has_module:
		player.equip_thermal_module(false)
	var tank_state: int = player.GeneratorState.EMPTY
	if SALVAGE.reached(save_data, SALVAGE.RUNNING):
		tank_state = player.GeneratorState.RUNNING
	elif phase == SALVAGE.FILLED:
		tank_state = player.GeneratorState.FILLED
	tank.restore_state(tank_state)
	var moved := SALVAGE.reached(save_data, SALVAGE.MOVED)
	if moved and not gantry.is_baffle_moved():
		gantry.set_gantry_state(true, true)
	cabinet.set_cabinet_state(moved and not gantry.is_animating(), SALVAGE.reached(save_data, SALVAGE.CARRYING))
	$Map/Art/CoreService.set_bridge_state(true, SALVAGE.reached(save_data, SALVAGE.READY))
	match phase:
		SALVAGE.PARTS_COLLECTED, SALVAGE.RUNNING:
			objective.global_position = gantry_check.global_position
			objective.cue_offset = gantry_check.cue_offset
		SALVAGE.SEEK_MODULE, SALVAGE.COOLED:
			objective.global_position = map.to_global(cooling_line.RACK)
		SALVAGE.COOLING:
			objective.global_position = map.to_global(cooling_line.TANKS)
		SALVAGE.UNLOCKED, SALVAGE.MODULE, SALVAGE.FILLED:
			objective.global_position = tank.global_position + Vector2.DOWN * 29
			objective.cue_offset = Vector2.UP * 8
		SALVAGE.MOVED:
			if gantry.is_animating():
				return
			objective.global_position = $Map/Markers/RightBridgeCabinet.global_position
		SALVAGE.CARRYING, SALVAGE.READY:
			objective.global_position = $Map/Markers/CoreMaintenanceConsole.global_position
			objective.cue_offset = Vector2.UP * 12
		SALVAGE.OPEN:
			objective.global_position = $Map/Markers/CoreExit.global_position
		_: return
	objective.show()


func _restore_safe_deck() -> void:
	night_encounter.reset_encounter()
	night_encounter.process_mode = Node.PROCESS_MODE_DISABLED
	night_encounter.hide()
	lighting.set_inspection_mode(true)
	if SALVAGE.phase(save_data) == SALVAGE.OPEN:
		$Map/CoreGateBlocker/Collision.set_deferred("disabled", true)
		$Map/CoreGateBlocker/Occluder.hide()
		$Map/Art/CoreGate.hide()
		$Map/Art/CoreBeacon.hide()


func _current_goal() -> String:
	if not entry_ready or transfer_pending or player.is_dead or not player.controls_enabled \
			or calibrator.is_open() or gantry_session.active or cooling.visible \
			or item_acquisition.visible or item_submission.visible or inventory.visible:
		return ""
	# Keep milestones stable across local interactions and escort interruptions.
	if not right_control_powered:
		match left_rescue.phase:
			left_rescue.Phase.GATE: return "循着灯光前进"
			left_rescue.Phase.UNCOVER, left_rescue.Phase.INSPECT: return "探索左胸区域"
			left_rescue.Phase.CALIBRATE: return "接通管路"
			left_rescue.Phase.WAKING, left_rescue.Phase.CLIMB:
				return "启动升降装置"
			left_rescue.Phase.TALK_READY: return "与孪生机交谈"
			left_rescue.Phase.JOIN, left_rescue.Phase.SYNC: return "协同启动双罐装置"
			left_rescue.Phase.ESCORT, left_rescue.Phase.MEET_AT_CHAMBER:
				return "护送孪生机前往隔离舱"
			left_rescue.Phase.ENTER_CHAMBER, left_rescue.Phase.SEAL, left_rescue.Phase.SEALING:
				return "关闭隔离舱"
			left_rescue.Phase.TAKE_BRIDGE, left_rescue.Phase.SEAT_BRIDGE:
				return "取出并插入左桥片"
		return ""
	match SALVAGE.phase(save_data):
		SALVAGE.PARTS_COLLECTED, SALVAGE.UNLOCKED: return "探索右胸区域"
		SALVAGE.SEEK_MODULE, SALVAGE.COOLING, SALVAGE.COOLED: return "取得热工模块"
		SALVAGE.MODULE: return "启动应急滴注" if player.pressure == 0 else "启动发电罐"
		SALVAGE.FILLED: return "启动发电罐"
		SALVAGE.RUNNING: return "操控吊臂移开挡板"
		SALVAGE.MOVED, SALVAGE.CARRYING: return "取出并插入右桥片"
		SALVAGE.READY: return "启动维护总机"
		SALVAGE.OPEN: return "进入核心"
	return ""


func _objective_label() -> String:
	match SALVAGE.phase(save_data):
		SALVAGE.PARTS_COLLECTED: return "插入启动芯片" if _chip_hint_seen else "检查吊臂控制台"
		SALVAGE.UNLOCKED: return "检查发电罐"
		SALVAGE.SEEK_MODULE: return "检查热能交换器"
		SALVAGE.COOLING: return "启动双罐冷却循环"
		SALVAGE.COOLED: return "取出热工模块"
		SALVAGE.MODULE: return "注入一格脊液" if player.pressure > 0 else ("启动应急滴注" if _drip_hint_seen else "检查发电罐")
		SALVAGE.FILLED: return "热工模块点火"
		SALVAGE.RUNNING: return "操纵检修吊臂"
		SALVAGE.MOVED: return "取出右桥片"
		SALVAGE.CARRYING: return "插入右桥片"
		SALVAGE.READY: return "启动维护总机"
		SALVAGE.OPEN: return "进入核心"
	return ""


func _advance_right(next: String) -> bool:
	if next == SALVAGE.MOVED and (not gantry_session.committing or SALVAGE.phase(save_data) != SALVAGE.RUNNING):
		return false
	if next == SALVAGE.RUNNING and _used_emergency_drip:
		menus.unlock_achievement("thorax_emergency_drip")
		_used_emergency_drip = false
	if next == SALVAGE.MOVED and gantry.puzzle.reset_count == 0 and gantry.puzzle.move_count > 0 and gantry.puzzle.move_count <= 4:
		menus.unlock_achievement("thorax_gantry_optimal")
	if not _save_journey(next):
		return false
	if next == SALVAGE.MOVED:
		gantry.set_gantry_state(true, true)
	if next == SALVAGE.READY:
		_restore_safe_deck()
	_refresh_salvage_points()
	if next == SALVAGE.FILLED:
		tank.play_fill()
	if next == SALVAGE.READY:
		MECHANICS.play(self, preload("res://assets/audio/journey_mechanics/bridge_right.wav"), -12.0)
		MECHANICS.play(self, preload("res://assets/audio/journey_mechanics/mainframe_wake.wav"), -16.0)
		status.hide()
		_chip_followup = false
		left_rescue.speak_in_right_chest(left_rescue.MAINFRAME_LINES)
	elif next != SALVAGE.MOVED or not gantry.is_animating():
		_show_salvage_notice()
	return true


func _cool_exchanger() -> void:
	if cooling.move_count > 0 and cooling.move_count <= 6:
		menus.unlock_achievement("thorax_cooling_optimal")
	if not _save_journey(SALVAGE.COOLED):
		cooling.reset()
		return
	_refresh_salvage_points()
	objective.hide()
	await cooling_line.play_flow()
	if SALVAGE.phase(save_data) == SALVAGE.COOLED:
		objective.show()
		_show_salvage_notice()


func _use_objective() -> void:
	match SALVAGE.phase(save_data):
		SALVAGE.PARTS_COLLECTED:
			if not _chip_hint_seen:
				_chip_hint_seen = true
				_show_monologue("这台装置好像需要一枚启动芯片……", preload("res://assets/audio/voices/xiaoyi/x46.wav"), 2.5)
				_chip_followup = true
				return
			arrival_notice_left = 0.0
			_chip_followup = false
			status.hide()
			switch_prompt.hide()
			_request_submission(ITEMS.STARTUP_CHIP)
		SALVAGE.UNLOCKED: _advance_right(SALVAGE.SEEK_MODULE)
		SALVAGE.SEEK_MODULE: _advance_right(SALVAGE.COOLING)
		SALVAGE.COOLING:
			player.pulse_gun.cancel()
			player.velocity = Vector2.ZERO
			cooling.present()
		SALVAGE.COOLED:
			if _advance_right(SALVAGE.MODULE):
				item_acquisition.present(ITEMS.THERMAL_MODULE)
		SALVAGE.MODULE:
			if player.pressure == 0 and not _drip_hint_seen:
				_drip_hint_seen = true
				arrival_notice_left = 0.0
				_chip_followup = false
				status.hide()
				left_rescue.speak_in_right_chest(left_rescue.EMERGENCY_DRIP_LINES)
				return
			var before: int = player.pressure
			player.pressure = maxi(0, before - 1)
			if before == 0:
				_used_emergency_drip = true
			if not _advance_right(SALVAGE.FILLED):
				player.pressure = before
				state.ammo = before
			player.pressure_changed.emit(player.pressure)
		SALVAGE.FILLED:
			if player.try_ignite_generator(tank) != player.IgnitionResult.ACCEPTED:
				_show_notice("靠近发电罐，保持点火位置。")
		SALVAGE.RUNNING:
			if right_control_powered and tank.state == player.GeneratorState.RUNNING:
				gantry_session.begin()
		SALVAGE.MOVED:
			if _advance_right(SALVAGE.CARRYING):
				item_acquisition.present(ITEMS.RIGHT_BRIDGE)
		SALVAGE.CARRYING: _request_submission(ITEMS.RIGHT_BRIDGE)
		SALVAGE.READY: _enter_finale(FINALE.resource_path)
		SALVAGE.OPEN: _enter_finale(JOURNEY.CORE)


func _request_submission(item: StringName) -> void:
	player.pulse_gun.cancel()
	var available := item in SALVAGE.inventory_items(save_data)
	if item == ITEMS.LEFT_BRIDGE:
		available = left_rescue.has_left_bridge
	item_submission.present(item, available)


func _submit_item(item: StringName) -> void:
	# Both bridges already play their own latch after the save commits.
	if item == ITEMS.LEFT_BRIDGE and left_rescue.has_left_bridge and left_rescue.is_interaction_available():
		left_rescue.submit_left_bridge(_save_journey)
		if not left_rescue.has_left_bridge:
			return
	elif _salvage_target() == objective:
		if item == ITEMS.STARTUP_CHIP and SALVAGE.phase(save_data) == SALVAGE.PARTS_COLLECTED:
			if _advance_right(SALVAGE.UNLOCKED):
				UI_FX.play(item_submission, UI_FX.RECEIVE, -12.0)
				return
		elif item == ITEMS.RIGHT_BRIDGE and SALVAGE.phase(save_data) == SALVAGE.CARRYING:
			if _advance_right(SALVAGE.READY):
				return
	UI_FX.reject(item_submission)


func _ignition_finished(_target: Node2D, success: bool) -> void:
	if not success and not player.is_dead:
		UI_FX.reject(self)
		_show_notice("点火未完成，脊液已保留。可重新点火。")


func _enter_finale(path: String) -> void:
	if get_tree().root.has_node("EntryLoading") or not _save_journey():
		return
	transfer_pending = true
	player.controls_enabled = false
	player.pulse_gun.cancel()
	var loader := LOADING.new()
	loader.name = "EntryLoading"
	loader.source = self
	loader.crossfade = path == FINALE.resource_path
	loader.payload = {"path": save_path, "data": save_data, "attack_mode": player.selected_mode}
	if loader.crossfade:
		loader.destination = _prepared_finale
		_prepared_finale = null
	get_tree().root.add_child(loader)
	loader.begin(path, FINALE if loader.crossfade else null)


func _salvage_target() -> INTERACTION_POINT:
	if transfer_pending or not player.controls_enabled or player.is_dead or player.is_paralyzed():
		return null
	for point: INTERACTION_POINT in [objective, baffle, gantry_check, door_check]:
		if point.visible and point.can_interact_from(player.global_position, INTERACTION_REACH):
			return point
	return null


func _setup_camera(bounds: Rect2) -> void:
	camera.limit_left = floori(bounds.position.x)
	camera.limit_top = floori(bounds.position.y)
	camera.limit_right = ceili(bounds.end.x)
	camera.limit_bottom = ceili(bounds.end.y)


func _update_camera() -> void:
	if left_rescue.camera_focus.is_finite():
		camera.global_position = left_rescue.camera_focus
		return
	var distance: float = player.global_position.distance_to(core_door.global_position)
	var rise := minf(112.0, get_viewport_rect().size.y * 0.16 / camera.zoom.y)
	camera.global_position = player.global_position + Vector2.UP * rise * (1.0 - smoothstep(176.0, 480.0, distance))
	if cooling_line.camera_weight > 0.0 and not gantry_session.active:
		var midpoint := map.to_global((cooling_line.TANKS + cooling_line.RACK) * 0.5)
		camera.global_position += (midpoint - camera.global_position).limit_length(200.0) * cooling_line.camera_weight


func _physics_process(delta: float) -> void:
	if not entry_ready:
		return
	_update_camera()
	if right_control_powered and SALVAGE.phase(save_data) == SALVAGE.MOVED and not objective.visible and not gantry.is_animating():
		_refresh_salvage_points()
		_show_salvage_notice()
	var marker = lighting.switch_near(player.global_position) if night_encounter.visible else null
	if marker != null and not _breaker_enabled(marker):
		marker = null
	var can_interact: bool = player.controls_enabled and not player.is_dead and not calibrator.is_open()
	var can_talk: bool = can_interact and left_rescue.is_interaction_available()
	var at_breaker: bool = can_interact and marker != null
	var escort_cover: bool = can_interact and left_rescue.escort_cover_state != left_rescue.CoverState.NONE
	var target := _salvage_target() if not can_talk else null
	for breaker: Marker2D in breaker_points:
		var point := breaker_points[breaker]
		point.visible = _breaker_enabled(breaker) and night_encounter.visible and not player.is_dead and not left_rescue.is_dialogue_open() and lighting.can_pull_switch(lighting.circuit_id(breaker))
		point.set_focused(point.visible and at_breaker and breaker == marker and not can_talk and target == null)
	door_check.set_focused(target == door_check)
	gantry_check.set_focused(target == gantry_check)
	baffle.set_focused(target == baffle)
	objective.set_focused(target == objective)
	escort_notice.visible = escort_cover
	if escort_cover:
		escort_notice.label.text = left_rescue.story_hint()
	if can_talk:
		switch_prompt.show_action(_rescue_action())
	elif target != null:
		if target == door_check:
			switch_prompt.show_action("与神明交谈")
		elif target == gantry_check:
			switch_prompt.show_action("检查吊臂控制台")
		elif target == baffle:
			switch_prompt.show_action("检查挡板")
		else:
			switch_prompt.show_action(_objective_label())
	elif at_breaker:
		var id := StringName(lighting.circuit_id(marker))
		if lighting.can_pull_switch(id):
			switch_prompt.show_action(_breaker_prompt(marker.object_id))
		else:
			var remaining: float = night_encounter.clock.seconds_remaining(id)
			var label := "区域灯" if lighting.is_switch_on(id) else "电闸冷却"
			switch_prompt.label.text = "%s  %d 秒" % [label, ceili(remaining)]
			switch_prompt.show()
	else:
		switch_prompt.hide()
	arrival_notice_left = maxf(0.0, arrival_notice_left - delta)
	if arrival_notice_left == 0.0 and _chip_followup and not player.is_dead:
		_show_monologue("对了，从回流清运机残骸里拆下的那枚，插进去试试吧。", preload("res://assets/audio/voices/xiaoyi/x47.wav"), 4.0)
	status.visible = arrival_notice_left > 0.0 and not player.is_dead and not escort_cover


func _rescue_action() -> String:
	match left_rescue.phase:
		left_rescue.Phase.CALIBRATE: return "校准管路"
		left_rescue.Phase.UNCOVER: return "打开通风盖板"
		left_rescue.Phase.INSPECT: return "查看下方通道"
		left_rescue.Phase.CLIMB: return "启动检修平台"
		left_rescue.Phase.SYNC: return "双机接通"
		left_rescue.Phase.TALK_READY, left_rescue.Phase.MEET_AT_CHAMBER: return "与孪生机交谈"
		left_rescue.Phase.SEAL: return "关闭隔离舱"
		left_rescue.Phase.TAKE_BRIDGE: return "取出左桥片"
		left_rescue.Phase.SEAT_BRIDGE: return "插入左桥片"
	return "交互"


func _breaker_enabled(marker: Marker2D) -> bool:
	return marker != null and (left_rescue.phase >= left_rescue.Phase.UNCOVER or str(marker.object_id).begins_with("p3_right"))


func _breaker_prompt(id: String) -> String:
	if not id in _calibrated:
		var count := int(_locked_reels.get(id, 0))
		if count == 3:
			return "继续合闸"
		return "校准电闸  %d/3" % count
	match id:
		"p3_left_near_switch": return "拉下左近电闸"
		"p3_right_near_switch": return "拉下右近电闸"
		"p3_right_far_switch": return "拉下右远电闸"
		"p3_left_far_switch": return "拉下左远电闸"
	return "拉下电闸"


func _input(event: InputEvent) -> void:
	if entry_ready and left_rescue.is_dialogue_open() and left_rescue.handle_input(event):
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not entry_ready or transfer_pending or player.is_dead or event.is_echo():
		return
	if calibrator.is_open():
		return
	if left_rescue.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	if not player.controls_enabled or not event.is_action_pressed("interact"):
		return
	var target := _salvage_target()
	if target != null:
		get_viewport().set_input_as_handled()
		if target == objective:
			_use_objective()
		elif target == door_check:
			left_rescue.speak_at_gate()
		elif target == gantry_check:
			_show_notice("先插入左桥片，接通右胸控制电。")
		elif target == baffle:
			_show_monologue("右桥片好像被压在这下面了，得想办法启动吊臂装置", preload("res://assets/audio/voices/xiaoyi/x69.wav"), 4.0)
		return
	if _begin_breaker(lighting.switch_near(player.global_position)):
		get_viewport().set_input_as_handled()


func _begin_breaker(marker: Marker2D) -> bool:
	if not entry_ready or transfer_pending or not is_instance_valid(marker) or player.is_dead \
			or not player.controls_enabled or player.is_paralyzed() or not night_encounter.visible \
			or calibrator.is_open() or get_tree().paused or not _breaker_enabled(marker) \
			or lighting.switch_near(player.global_position) != marker:
		return false
	var circuit: String = lighting.circuit_id(marker)
	if not lighting.can_pull_switch(circuit):
		return false
	_pending_breaker = marker
	if marker.object_id in _calibrated:
		_commit_breaker()
		return lighting.is_switch_on(circuit)
	var started_reel: int = _locked_reels.get(marker.object_id, 0)
	if calibrator.open_panel(started_reel):
		_calibrator_started_reel = started_reel
		_calibrator_clean = started_reel == 0
		player.set_meta(&"calibrating", true)
		player.pulse_gun.cancel()
		player.controls_enabled = false
		switch_prompt.hide()
		breaker_points[marker].set_focused(false)
		calibration_feedback.show_panel()
		return true
	_pending_breaker = null
	return false


func _on_reel_attempt(reel: int, success: bool) -> void:
	if not success:
		_calibrator_clean = false
	if success and is_instance_valid(_pending_breaker):
		_locked_reels[_pending_breaker.object_id] = mini(reel + 1, 3)


func _commit_breaker() -> void:
	var handle := _pending_breaker
	var perfect := _calibrator_clean and _calibrator_started_reel == 0
	_calibrator_clean = false
	# F17 and cancellation return movement immediately. The cover finishes on its own.
	_release_breaker(true)
	if not player.is_dead and is_instance_valid(handle) and night_encounter.visible \
			and lighting.switch_near(player.global_position) == handle and lighting.pull_switch(player.global_position):
		var id: String = handle.object_id
		if id not in _calibrated:
			_calibrated.append(id)
		_locked_reels.erase(id)
		if perfect:
			menus.unlock_achievement("thorax_perfect_calibrator")
		menus.set_achievement_progress("thorax_all_lights", _calibrated.size(), breaker_points.size())
		if breaker_points.size() > 0 and _calibrated.size() >= breaker_points.size():
			menus.unlock_achievement("thorax_all_lights")
		if _left_retreat_seen or not id.begins_with("p3_left_"):
			_show_notice("区域灯已亮，清扫者即将撤离。", 2.5)
		_save_journey()


func _on_left_cleaner_state_changed(phase: StringName) -> void:
	# The hunt enters retreat only after sustained light exposure.
	if phase != &"retreat" or _left_retreat_seen or player.is_dead:
		return
	_left_retreat_seen = true
	menus.unlock_achievement("thorax_light_repel")
	_show_monologue("嘿嘿，果然怕光！", preload("res://assets/audio/voices/xiaoyi/x80.wav"), 2.5)
	_save_journey()


func _release_breaker(_success: bool) -> void:
	_pending_breaker = null
	if not player.has_meta(&"calibrating"):
		return
	player.remove_meta(&"calibrating")
	player.controls_enabled = not player.is_dead and not transfer_pending and not left_rescue.is_dialogue_open()
	calibration_feedback.release_panel()


func _reset_breaker() -> void:
	_release_breaker(false)
	calibration_feedback.reset_feedback()
	calibrator.reset_panel()


func _show_notice(message: String, seconds := 3.0, speaker := "") -> void:
	_monologue_voice.stop()
	_chip_followup = false
	status.label.text = message
	status.label.visible = speaker.is_empty()
	if speaker.is_empty():
		_transmission.hide()
	else:
		_transmission.present(speaker, message.trim_prefix(speaker + "："))
	status.show()
	arrival_notice_left = seconds


func _show_rescue_hint() -> void:
	match left_rescue.phase:
		left_rescue.Phase.INSPECT:
			_show_monologue("咦？下面好像有什么声音……", preload("res://assets/audio/voices/xiaoyi/x81.wav"), 5.0)
		left_rescue.Phase.CLIMB:
			_show_monologue("亮起来了！快回去接她吧！", preload("res://assets/audio/voices/xiaoyi/x82.wav"), 5.0)
		_:
			_show_notice(left_rescue.story_hint(), 5.0)


func _on_player_health_changed(current: int, _maximum: int) -> void:
	if is_instance_valid(left_rescue) and left_rescue.phase in [left_rescue.Phase.ESCORT, left_rescue.Phase.MEET_AT_CHAMBER] \
			and current < _last_player_health:
		_escort_damaged = true
	_last_player_health = current


func _on_rescue_phase_changed(phase: int) -> void:
	if phase == left_rescue.Phase.ESCORT:
		_escort_damaged = false
		_last_player_health = player.health
	if phase == left_rescue.Phase.ENTER_CHAMBER and not _escort_damaged:
		menus.unlock_achievement("thorax_escort_no_hit")
		_save_journey()
	if phase == left_rescue.Phase.UNCOVER:
		door_checked = true
		door_check.hide()
	if phase == left_rescue.Phase.WAKING:
		# Let the cable light up before Xiaoyi reacts at the well.
		arrival_notice_left = 0.0
		status.hide()
		return
	if phase in [left_rescue.Phase.UNCOVER, left_rescue.Phase.INSPECT, left_rescue.Phase.CLIMB, left_rescue.Phase.CALIBRATE, left_rescue.Phase.SYNC]:
		_show_rescue_hint()
		return
	if phase == left_rescue.Phase.SEAT_BRIDGE:
		player.pulse_gun.cancel()
		item_acquisition.present(ITEMS.LEFT_BRIDGE)
	if phase == left_rescue.Phase.COMPLETE:
		menus.unlock_achievement("thorax_twin_escort")
		_save_journey()
		_refresh_salvage_points()
		_show_monologue("好啦，左边已经接通了！接下来去右边找找另一块桥片吧。", preload("res://assets/audio/voices/xiaoyi/x45.wav"))
		return
	var hint: String = left_rescue.story_hint()
	if not hint.is_empty() and phase in [
		left_rescue.Phase.JOIN, left_rescue.Phase.TALK_READY,
		left_rescue.Phase.ESCORT, left_rescue.Phase.MEET_AT_CHAMBER,
		left_rescue.Phase.ENTER_CHAMBER, left_rescue.Phase.SEAL, left_rescue.Phase.TAKE_BRIDGE,
		left_rescue.Phase.SEAT_BRIDGE,
	]:
		_show_notice(hint)


func _show_monologue(message: String, voice: AudioStream, seconds := 5.0) -> void:
	_show_notice(message, maxf(seconds, voice.get_length() + 0.2), "小一")
	_monologue_voice.stream = voice
	_monologue_voice.play()


func _show_salvage_notice() -> void:
	match SALVAGE.phase(save_data):
		SALVAGE.PARTS_COLLECTED:
			_show_notice("右胸控制电已接通。前往右上方吊臂工作台插入启动芯片。")
		SALVAGE.UNLOCKED: _show_monologue("机械锁解开了！不过好像还没有电……去看看右边的发电罐吧。", preload("res://assets/audio/voices/xiaoyi/x48.wav"))
		SALVAGE.SEEK_MODULE: _show_monologue("还缺一个热工模块……下面那台热能交换器里会不会有？", preload("res://assets/audio/voices/xiaoyi/x49.wav"))
		SALVAGE.COOLING: _show_monologue("好烫！得先让它冷却下来……试试左边的双罐装置吧。", preload("res://assets/audio/voices/xiaoyi/x50.wav"))
		SALVAGE.COOLED: _show_monologue("温度降下来了！现在应该能把热工模块取出来了。", preload("res://assets/audio/voices/xiaoyi/x51.wav"))
		SALVAGE.MODULE:
			if player.pressure == 0:
				_show_monologue("糟了，脊液已经用完了……先回发电罐那边看看吧。", preload("res://assets/audio/voices/xiaoyi/x53.wav"))
			else:
				_show_monologue("模块到手！再往发电罐里注入一点脊液就行了吧。", preload("res://assets/audio/voices/xiaoyi/x52.wav"))
		SALVAGE.FILLED: _show_monologue("注满啦！接下来就用刚拿到的热工模块点火吧。", preload("res://assets/audio/voices/xiaoyi/x54.wav"))
		SALVAGE.RUNNING: _show_monologue("动起来了！这下应该可以操纵吊臂了吧。", preload("res://assets/audio/voices/xiaoyi/x55.wav"))
		SALVAGE.MOVED: _show_monologue("终于移开了！右桥片就在吊臂左边！", preload("res://assets/audio/voices/xiaoyi/x56.wav"))
		SALVAGE.CARRYING: _show_monologue("找到啦！快回生命之门，把它插进检修台的下杆吧。", preload("res://assets/audio/voices/xiaoyi/x57.wav"))
		SALVAGE.READY: _show_monologue("好……准备好了，就去检修台启动维护总机吧。", preload("res://assets/audio/voices/xiaoyi/x58.wav"))
		SALVAGE.OPEN: _show_monologue(SALVAGE.OPEN_LINE, SALVAGE.OPEN_VOICE)


func flow_transfer_cancelled() -> void:
	if not transfer_pending:
		return
	transfer_pending = false
	player.controls_enabled = not player.is_dead
	_show_notice("载入失败。可重新交互。")


func _on_player_died() -> void:
	tank.stop_audio()
	cooling_line.stop_feedback()
	gantry_session.abort()
	left_rescue.close_puzzles_for_death()
	_reset_breaker()
	night_encounter.on_player_death()
	_update_ammo(player.pressure)
	var checkpoint: Vector2 = left_rescue.retry_position()
	if right_control_powered:
		menus.show_death(true, "重试将保留右胸进度")
		return
	menus.show_death(checkpoint.is_finite(), "重试将回到护送检查点" if checkpoint.is_finite() else "")


func _update_ammo(amount: int) -> void:
	ammo.set_ammo(amount, state.capacity, state.assembled and not player.is_dead)


func _toggle_pause() -> void:
	if calibrator.is_open():
		calibrator.cancel_panel()
		return
	if cooling.visible:
		cooling.dismiss()
	elif left_rescue.sync_puzzle.visible:
		left_rescue.sync_puzzle.dismiss()
	elif left_rescue.puzzle.visible:
		left_rescue.puzzle.dismiss()
	elif item_acquisition.visible:
		item_acquisition.dismiss()
	elif item_submission.visible:
		item_submission.dismiss()
	elif inventory.visible:
		inventory.dismiss()
	else:
		menus.toggle_pause()


func _toggle_inventory() -> bool:
	if calibrator.is_open():
		return true
	if cooling.visible or left_rescue.sync_puzzle.visible or left_rescue.puzzle.visible or item_acquisition.visible or item_submission.visible:
		return true
	if inventory.visible:
		inventory.dismiss()
		return true
	if entry_ready and left_rescue.is_dialogue_open():
		return true
	if not entry_ready or menus.page != menus.Page.CLOSED or player.is_dead:
		return false
	player.pulse_gun.cancel()
	var items := SALVAGE.inventory_items(save_data)
	if left_rescue.has_left_bridge and not items.has(ITEMS.LEFT_BRIDGE):
		items.append(ITEMS.LEFT_BRIDGE)
	inventory.present(items)
	return true


func _restart_level() -> void:
	SALVAGE.restart_chapter(self, save_path, save_data, menus.saved_achievement_ids())


func commit_level_restart() -> bool:
	return finish_flow_transfer({})


func _retry() -> void:
	gantry_session.abort()
	_reset_breaker()
	menus.close_and_resume()
	var progress: Dictionary = left_rescue.snapshot()
	left_rescue.restore_snapshot(progress)
	_restore_gantry()
	_refresh_salvage_points()
	tank.restore_state(tank.state, true)
	$HUD.show()
	night_encounter.reset_encounter()
	var checkpoint: Vector2 = left_rescue.retry_position()
	if right_control_powered:
		checkpoint = $Map/Markers/CoreMaintenanceConsole.global_position if SALVAGE.reached(save_data, SALVAGE.READY) else $Map/Markers/BossRetry.global_position
	if not checkpoint.is_finite():
		checkpoint = spawn.global_position
	player.restore_player(checkpoint, player.max_health, [&"pulse_gun"])
	_last_player_health = player.health
	_escort_damaged = false
	_update_ammo(player.pressure)
	_update_camera()
	camera.reset_smoothing()
	_save_journey()
	if right_control_powered:
		_show_salvage_notice()


func _return_to_title() -> void:
	if _save_journey():
		preload("res://scenes/ui/intro_cutscene/entry_loading.gd").return_home(get_tree())


func is_entry_ready() -> bool:
	return entry_ready


func on_entry_revealed() -> void:
	if not has_node("ThoraxMusic"):
		add_child(preload("res://scenes/gameplay/thorax_music.gd").new())
	if player.is_dead:
		_on_player_died()
	elif right_control_powered:
		_show_salvage_notice()
	else:
		_show_rescue_hint()


func finish_flow_transfer(_payload: Dictionary) -> bool:
	var deck: Polygon2D = $Map/Floors/Deck
	if not Geometry2D.is_point_in_polygon(deck.to_local(player.global_position), deck.polygon):
		return false
	var feet: CollisionShape2D = player.get_node("CollisionShape2D")
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = feet.shape
	query.transform = feet.global_transform
	query.collision_mask = 1
	if not get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty():
		return false
	return _save_journey()


func _save_journey(next_phase := "") -> bool:
	if not entry_ready:
		return true
	var candidate := save_data.duplicate(true)
	if not next_phase.is_empty():
		candidate.thorax_flow = {"phase": next_phase}
	state.ammo = player.pressure
	candidate.spine_flow = FLOW.sanitize(state)
	candidate.achievements = menus.saved_achievement_ids()
	candidate.snapshot = JOURNEY.SNAPSHOT.capture(self, player, [], $EnemyProjectiles)
	candidate.snapshot.room = _facility_snapshot()
	if not save_path.is_empty() and JOURNEY.write_save(save_path, candidate, JOURNEY.THORAX) != OK:
		_show_notice("存档失败，请检查磁盘空间或文件权限。")
		return false
	save_data = candidate
	return true


func _facility_snapshot() -> Dictionary:
	return {
		"door_checked": door_checked,
		"lit_switches": lighting.lit_switch_ids(),
		"calibrated_circuits": _calibrated.duplicate(),
		"left_retreat_seen": _left_retreat_seen,
		"breaker_locks": _locked_reels.duplicate(),
		"escort_lights": night_encounter.clock.snapshot_remaining(),
		"thorax_twin": left_rescue.snapshot(),
		"right_gantry": gantry.puzzle.snapshot(),
	}


func _restore_room(snapshot: Dictionary) -> void:
	JOURNEY.SNAPSHOT.restore(player, [], $EnemyProjectiles, snapshot)
	_restore_facilities(snapshot.room)
	if right_control_powered and SALVAGE.phase(save_data) == SALVAGE.READY:
		player.restore_player($Map/Markers/CoreMaintenanceConsole.global_position, player.max_health, [&"pulse_gun"])
	player.controls_enabled = not player.is_dead


func _restore_facilities(room: Dictionary) -> void:
	_reset_breaker()
	_calibrated.clear()
	var circuits: Variant = room.get("calibrated_circuits", [])
	if circuits is Array:
		for circuit in circuits:
			if circuit is String and circuit not in _calibrated:
				_calibrated.append(circuit)
	_left_retreat_seen = room.get("left_retreat_seen", _calibrated.any(
		func(id: String) -> bool: return id.begins_with("p3_left_"))) == true
	_locked_reels.clear()
	var locks: Variant = room.get("breaker_locks", {})
	if locks is Dictionary:
		for marker in map.get_node("Markers").get_children():
			if marker.get_meta("role", "") != "light_switch":
				continue
			var id: String = marker.object_id
			var count: Variant = locks.get(id)
			if not id in _calibrated and (count is int or count is float) and is_finite(float(count)):
				_locked_reels[id] = clampi(int(count), 0, 3)
	door_checked = room.get("door_checked", false) == true
	night_encounter.reset_encounter()
	var saved_switches: Variant = room.get("lit_switches")
	var escort_lights: Variant = room.get("escort_lights")
	lighting.restore_lit_switches(saved_switches if saved_switches is Array else [], escort_lights)
	var saved_rescue: Variant = room.get("thorax_twin")
	left_rescue.restore_snapshot(saved_rescue if saved_rescue is Dictionary else {})
