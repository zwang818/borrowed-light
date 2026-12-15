extends Node2D
## Exploration, both bridge slots, and the handoff to the maintenance mainframe.

signal right_control_power_changed(powered: bool)

const JOURNEY := preload("res://scenes/gameplay/journey_save.gd")
const FLOW := preload("res://scenes/gameplay/spine_flow_state.gd")
const MENUS := preload("res://scenes/gameplay/game_menus.gd")
const ITEMS := preload("res://scenes/gameplay/inventory_items.gd")
const INVENTORY := preload("res://scenes/gameplay/inventory_panel.gd")
const NOTICE := preload("res://scenes/gameplay/spine_hud_notice.gd")
const AMMO := preload("res://scenes/gameplay/scatter_ammo_display.gd")
const SALVAGE := preload("res://scenes/gameplay/thorax_salvage.gd")
const INTERACTION_POINT := preload("res://scenes/gameplay/interaction_point.gd")
const LOADING := preload("res://scenes/gameplay/spine_flow_loading.gd")
const VISUAL := preload("res://scenes/weapons/thermal_module/thermal_actor_visual.gd")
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
var item_acquisition := preload("res://scenes/gameplay/item_acquisition_panel.gd").new()
var item_submission := preload("res://scenes/gameplay/blueprint_submission_panel.gd").new()
var status: NOTICE
var switch_prompt := preload("res://scenes/gameplay/interaction_hint.gd").new()
var escort_notice := NOTICE.new()
var ammo: AMMO
var arrival_notice_left := 0.0
var transfer_pending := false
var breaker_points: Dictionary[Marker2D, INTERACTION_POINT] = {}
var baffle: INTERACTION_POINT
var generator_check := INTERACTION_POINT.new()
var gantry_check: INTERACTION_POINT
var empty_left_slot: INTERACTION_POINT
var empty_right_slot: INTERACTION_POINT
var door_check: INTERACTION_POINT
var door_checked := false
var cross_connect: INTERACTION_POINT
var spine_passage: INTERACTION_POINT
var passage_hatch: Node2D
var objective: INTERACTION_POINT
var tank := preload("res://scenes/gameplay/thorax_generator.gd").new()
@onready var gantry = $Map/Art/RightGantry
@onready var cabinet = $Map/Art/RightBridgeCabinet
var right_control_powered: bool:
	get:
		return is_instance_valid(left_rescue) and left_rescue.right_control_powered


func _ready() -> void:
	var session := transfer_payload
	if session.is_empty() and get_tree().has_meta("journey_session"):
		session = get_tree().get_meta("journey_session")
		get_tree().remove_meta("journey_session")
	save_path = session.get("path", "")
	save_data = session.get("data", {}).duplicate(true)
	state = FLOW.sanitize(session.get("state", save_data.get("spine_flow", {})))
	state.room = "spine"
	# Keep the original handoff separate from the live player and the parked room.
	var entry: Variant = save_data.get("thorax_entry")
	if not transfer_payload.is_empty() and not session.get("salvage_return", false):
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
	visual.dust_color = Color("7a7a82")
	player.facing.get_node("Body").hide()
	player.facing.get_node("DirectionIndicator").hide()
	player.facing.add_child(visual)
	while not visual.preparation_complete:
		await get_tree().process_frame
	night_encounter.configure(player)
	night_encounter.enable_right_patrols()
	left_rescue.configure(map, player, camera)
	night_encounter.enable_escort_battle(left_rescue)
	left_rescue.snapshot_changed.connect(_save_journey)
	left_rescue.phase_changed.connect(_on_rescue_phase_changed)
	left_rescue.dialogue_changed.connect(func(open: bool): $HUD.visible = not open)
	left_rescue.right_control_power_changed.connect(right_control_power_changed.emit)
	if transfer_payload.is_empty() and save_data.get("scene") == JOURNEY.THORAX:
		_restore_room(save_data.snapshot)
	elif session.get("salvage_return", false) and SALVAGE.visiting_spine(save_data):
		_restore_facilities(save_data.thorax_flow.parked_room)
		save_data.thorax_flow = {"phase": SALVAGE.phase(save_data)}
	_setup_salvage_points()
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
	var pause_input := preload("res://scenes/gameplay/pause_input.gd").new()
	pause_input.target = self
	pause_input.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(pause_input)
	var health := preload("res://scenes/gameplay/health_hearts.gd").new()
	health.theme = preload("res://scenes/gameplay/spine_flow_theme.tres")
	$HUD.add_child(health)
	health.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	health.offset_left = 20.0
	health.offset_right = 20.0 + health.custom_minimum_size.x
	health.offset_top = -20.0 - health.custom_minimum_size.y
	health.offset_bottom = -20.0
	health.set_health(player.health, player.max_health)
	player.health_changed.connect(health.set_health)
	player.died.connect(_on_player_died)
	ammo = AMMO.new()
	ammo.attach_above_health(health)
	player.pressure_changed.connect(_update_ammo)
	var notices := NOTICE.top_stack($HUD)
	status = NOTICE.new()
	notices.add_child(escort_notice)
	notices.add_child(status)
	get_viewport().size_changed.connect(_resize_notices)
	_resize_notices()
	$HUD.add_child(switch_prompt)
	player.scatter_empty.connect(_show_notice.bind("右臂弹量已耗尽。"))


func _resize_notices() -> void:
	var width := clampf(get_viewport_rect().size.x - 48.0, 0.0, 560.0)
	status.custom_minimum_size.x = width
	escort_notice.custom_minimum_size.x = width


func _setup_salvage_points() -> void:
	map.add_child(tank)
	tank.global_position = Vector2(2625, 715)
	tank.add_child(generator_check)
	generator_check.z_index = 8
	generator_check.position = Vector2.DOWN * 29
	generator_check.cue_offset = Vector2.UP * 8
	tank.commit_ignition = _advance_right.bind(SALVAGE.RUNNING)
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
	generator_check.material = baffle.material
	empty_left_slot = _add_interaction_point($Map/Markers/LeftBridgeSocket)
	empty_right_slot = _add_interaction_point($Map/Markers/RightBridgeSocket)
	door_check = _add_interaction_point(core_door)
	door_check.global_position.y = empty_left_slot.global_position.y
	for slot in [empty_left_slot, empty_right_slot, door_check]:
		slot.cue_offset = Vector2.UP * 10
		slot.material = baffle.material
	gantry_check = _add_interaction_point($Map/Markers/RightGantryConsole)
	gantry_check.cue_offset = Vector2.UP * 10
	gantry_check.material = baffle.material
	cross_connect = _add_interaction_point($Map/Markers/CoreMaintenanceConsole)
	cross_connect.cue_offset = Vector2.UP * 12
	spine_passage = _add_interaction_point($Map/Markers/SpineServicePassage)
	passage_hatch = preload("res://scenes/gameplay/duct_visual.gd").new()
	map.add_child(passage_hatch)
	passage_hatch.global_position = spine_passage.global_position
	passage_hatch.set_unlocked(true)
	_refresh_salvage_points()


func _add_interaction_point(marker: Marker2D) -> INTERACTION_POINT:
	var point := INTERACTION_POINT.new()
	point.interaction_id = StringName(marker.object_id)
	add_child(point)
	point.z_index = 8
	point.global_position = marker.global_position
	return point


func _refresh_salvage_points() -> void:
	var phase := SALVAGE.phase(save_data)
	generator_check.visible = not SALVAGE.reached(save_data, SALVAGE.UNLOCKED)
	empty_left_slot.visible = not right_control_powered and not left_rescue.has_left_bridge
	empty_right_slot.visible = not SALVAGE.reached(save_data, SALVAGE.CARRYING)
	door_check.visible = not door_checked and phase != SALVAGE.OPEN
	gantry_check.visible = not SALVAGE.reached(save_data, SALVAGE.PARTS_COLLECTED)
	baffle.visible = not SALVAGE.reached(save_data, SALVAGE.MOVED)
	cross_connect.visible = not right_control_powered or phase == SALVAGE.AWAIT_CROSS_CONNECT
	gantry.set_control_powered(right_control_powered and phase != SALVAGE.AWAIT_CROSS_CONNECT)
	gantry.set_generator_running(right_control_powered and SALVAGE.reached(save_data, SALVAGE.RUNNING))
	objective.hide()
	objective.cue_offset = Vector2.ZERO
	if not right_control_powered:
		return
	if SALVAGE.reached(save_data, SALVAGE.PARTS_COLLECTED):
		player.equip_thermal_module(false)
	tank.state = player.GeneratorState.EMPTY
	if SALVAGE.reached(save_data, SALVAGE.RUNNING):
		tank.state = player.GeneratorState.RUNNING
	elif phase == SALVAGE.FILLED:
		tank.state = player.GeneratorState.FILLED
	tank.queue_redraw()
	var moved := SALVAGE.reached(save_data, SALVAGE.MOVED)
	if moved and not gantry.is_baffle_moved():
		gantry.set_gantry_state(true, true)
	cabinet.set_cabinet_state(moved and not gantry.is_animating(), SALVAGE.reached(save_data, SALVAGE.CARRYING))
	$Map/Art/CoreService.set_bridge_state(true, SALVAGE.reached(save_data, SALVAGE.READY))
	match phase:
		SALVAGE.PARTS_COLLECTED, SALVAGE.RUNNING:
			objective.global_position = gantry_check.global_position
			objective.cue_offset = gantry_check.cue_offset
		SALVAGE.UNLOCKED, SALVAGE.FILLED:
			objective.global_position = generator_check.global_position
		SALVAGE.MOVED:
			if gantry.is_animating():
				return
			objective.global_position = $Map/Markers/RightBridgeCabinet.global_position
		SALVAGE.CARRYING:
			objective.global_position = $Map/Markers/RightBridgeSocket.global_position
			objective.cue_offset = Vector2.UP * 10
		SALVAGE.READY:
			objective.global_position = cross_connect.global_position
			objective.cue_offset = cross_connect.cue_offset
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


func _objective_label() -> String:
	match SALVAGE.phase(save_data):
		SALVAGE.PARTS_COLLECTED: return "插入启动芯片"
		SALVAGE.UNLOCKED: return "注入一格脊液" if player.pressure > 0 else "使用应急滴注"
		SALVAGE.FILLED: return "热工模块点火"
		SALVAGE.RUNNING: return "确认吊走挡板"
		SALVAGE.MOVED: return "取出右桥片"
		SALVAGE.CARRYING: return "插入右桥片"
		SALVAGE.READY: return "启动维护总机"
		SALVAGE.OPEN: return "进入核心"
	return ""


func _advance_right(next: String) -> bool:
	if not _save_journey(next):
		return false
	if next == SALVAGE.MOVED:
		gantry.set_gantry_state(true)
	if next == SALVAGE.READY:
		_restore_safe_deck()
	_refresh_salvage_points()
	_show_salvage_notice()
	return true


func _use_objective() -> void:
	match SALVAGE.phase(save_data):
		SALVAGE.PARTS_COLLECTED: _request_submission(ITEMS.STARTUP_CHIP)
		SALVAGE.UNLOCKED:
			var before: int = player.pressure
			player.pressure = maxi(0, before - 1)
			if not _advance_right(SALVAGE.FILLED):
				player.pressure = before
				state.ammo = before
			player.pressure_changed.emit(player.pressure)
		SALVAGE.FILLED:
			if player.try_ignite_generator(tank) != player.IgnitionResult.ACCEPTED:
				_show_notice("靠近发电罐，保持点火位置。")
		SALVAGE.RUNNING: _advance_right(SALVAGE.MOVED)
		SALVAGE.MOVED:
			if _advance_right(SALVAGE.CARRYING):
				item_acquisition.present(ITEMS.RIGHT_BRIDGE)
		SALVAGE.CARRYING: _request_submission(ITEMS.RIGHT_BRIDGE)
		SALVAGE.READY: _enter_finale("res://scenes/gameplay/thorax_finale.tscn")
		SALVAGE.OPEN: _enter_finale(JOURNEY.CORE)


func _request_submission(item: StringName) -> void:
	player.pulse_gun.cancel()
	var available := item in SALVAGE.inventory_items(save_data)
	if item == ITEMS.LEFT_BRIDGE:
		available = left_rescue.has_left_bridge
	item_submission.present(item, available)


func _submit_item(item: StringName) -> void:
	if item == ITEMS.LEFT_BRIDGE and left_rescue.has_left_bridge and left_rescue.is_interaction_available():
		left_rescue.submit_left_bridge(_save_journey)
	elif _salvage_target() == objective:
		if item == ITEMS.STARTUP_CHIP and SALVAGE.phase(save_data) == SALVAGE.PARTS_COLLECTED:
			_advance_right(SALVAGE.UNLOCKED)
		elif item == ITEMS.RIGHT_BRIDGE and SALVAGE.phase(save_data) == SALVAGE.CARRYING:
			_advance_right(SALVAGE.READY)


func _ignition_finished(_target: Node2D, success: bool) -> void:
	if not success and not player.is_dead:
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
	loader.payload = {"path": save_path, "data": save_data, "attack_mode": player.selected_mode}
	get_tree().root.add_child(loader)
	loader.begin(path)


func _salvage_target() -> INTERACTION_POINT:
	if transfer_pending or not player.controls_enabled or player.is_dead or player.is_paralyzed():
		return null
	for point: INTERACTION_POINT in [cross_connect, spine_passage, objective, baffle, generator_check, gantry_check,
			empty_left_slot, empty_right_slot, door_check]:
		if point.visible and point.can_interact_from(player.global_position, INTERACTION_REACH):
			return point
	return null


func _setup_camera(bounds: Rect2) -> void:
	camera.limit_left = floori(bounds.position.x)
	camera.limit_top = floori(bounds.position.y)
	camera.limit_right = ceili(bounds.end.x)
	camera.limit_bottom = ceili(bounds.end.y)


func _update_camera() -> void:
	var distance: float = player.global_position.distance_to(core_door.global_position)
	var rise := minf(112.0, get_viewport_rect().size.y * 0.16 / camera.zoom.y)
	camera.global_position = player.global_position + Vector2.UP * rise * (1.0 - smoothstep(176.0, 480.0, distance))


func _physics_process(delta: float) -> void:
	if not entry_ready:
		return
	_update_camera()
	if right_control_powered and SALVAGE.phase(save_data) == SALVAGE.MOVED and not objective.visible and not gantry.is_animating():
		_refresh_salvage_points()
		_show_salvage_notice()
	var marker = lighting.switch_near(player.global_position) if night_encounter.visible else null
	var can_interact: bool = player.controls_enabled and not player.is_dead
	var can_talk: bool = can_interact and left_rescue.is_interaction_available()
	var at_breaker: bool = can_interact and marker != null
	var escort_cover: bool = can_interact and left_rescue.escort_cover_state != left_rescue.CoverState.NONE
	var target := _salvage_target() if not can_talk else null
	for breaker: Marker2D in breaker_points:
		var point := breaker_points[breaker]
		point.visible = night_encounter.visible and not player.is_dead and not left_rescue.is_dialogue_open() and lighting.can_pull_switch(breaker.object_id)
		point.set_focused(point.visible and at_breaker and breaker == marker and not can_talk and target == null)
	generator_check.set_focused(target == generator_check)
	empty_left_slot.set_focused(target == empty_left_slot)
	empty_right_slot.set_focused(target == empty_right_slot)
	door_check.set_focused(target == door_check)
	gantry_check.set_focused(target == gantry_check)
	baffle.set_focused(target == baffle)
	objective.set_focused(target == objective)
	cross_connect.set_focused(target == cross_connect)
	spine_passage.set_focused(target == spine_passage)
	escort_notice.visible = escort_cover
	if escort_cover:
		escort_notice.label.text = left_rescue.story_hint()
	if can_talk:
		switch_prompt.show_action(_rescue_action())
	elif target != null:
		if target == cross_connect:
			switch_prompt.show_action("跨接右胸控制电" if right_control_powered else "查看核心门双槽")
		elif target == generator_check:
			switch_prompt.show_action("检查发电机")
		elif target == door_check:
			switch_prompt.show_action("查看大门")
		elif target == empty_left_slot or target == empty_right_slot:
			switch_prompt.show_action("插入左桥片" if target == empty_left_slot else "插入右桥片")
		elif target == gantry_check:
			switch_prompt.show_action("检查吊臂控制台")
		elif target == baffle:
			switch_prompt.show_action("检查挡板")
		elif target == spine_passage:
			switch_prompt.show_action("经检修通道回脊柱")
		else:
			switch_prompt.show_action(_objective_label())
	elif at_breaker:
		var id := StringName(marker.object_id)
		if lighting.can_pull_switch(id):
			switch_prompt.show_action(_breaker_prompt(id))
		else:
			var remaining: float = night_encounter.clock.seconds_remaining(id)
			var label := "区域灯" if lighting.is_switch_on(id) else "电闸冷却"
			switch_prompt.label.text = "%s  %d 秒" % [label, ceili(remaining)]
			switch_prompt.show()
	else:
		switch_prompt.hide()
	arrival_notice_left = maxf(0.0, arrival_notice_left - delta)
	status.visible = arrival_notice_left > 0.0 and not player.is_dead and not escort_cover


func _rescue_action() -> String:
	match left_rescue.phase:
		left_rescue.Phase.INSPECT: return "检查受损的机器人"
		left_rescue.Phase.POWER_SWITCH: return "接通备用电源"
		left_rescue.Phase.TALK_READY, left_rescue.Phase.MEET_AT_CHAMBER: return "与孪生机交谈"
		left_rescue.Phase.SEAL: return "关闭隔离舱"
		left_rescue.Phase.TAKE_BRIDGE: return "取出左桥片"
		left_rescue.Phase.SEAT_BRIDGE: return "插入左桥片"
	return "交互"


func _breaker_prompt(id: String) -> String:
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
			door_checked = true
			door_check.hide()
			if SALVAGE.phase(save_data) == SALVAGE.READY:
				_show_salvage_notice()
			elif right_control_powered:
				_show_notice("左桥片已归位。还需要插入右桥片。")
			else:
				_show_notice("通往生命的大门紧闭着。似乎要插入左右两枚桥片才能打开。")
			_save_journey()
		elif target == generator_check:
			_show_notice("发电机好像没燃料了，得找些燃料来启动它")
		elif target == empty_left_slot or target == empty_right_slot:
			_request_submission(ITEMS.LEFT_BRIDGE if target == empty_left_slot else ITEMS.RIGHT_BRIDGE)
		elif target == gantry_check:
			_show_notice("需要一个启动芯片。")
		elif target == baffle:
			_show_notice("右桥片好像被压在这下面了，得想办法启动吊臂装置")
		elif target == cross_connect and not right_control_powered:
			_show_notice("左槽恢复控制电，右桥片锁在吊臂下。左胸下方好像有求救信号。")
		elif target == cross_connect:
			if _save_journey(SALVAGE.AWAIT_SALVAGE):
				_refresh_salvage_points()
				_show_salvage_notice()
		else:
			_begin_salvage_visit()
		return
	if night_encounter.visible and lighting.pull_switch(player.global_position):
		_show_notice("区域灯已亮，清扫者撤离。", 2.5)
		_save_journey()
		get_viewport().set_input_as_handled()


func _show_notice(message: String, seconds := 4.0) -> void:
	status.label.text = message
	status.show()
	arrival_notice_left = seconds


func _on_rescue_phase_changed(phase: int) -> void:
	if phase == left_rescue.Phase.SEAT_BRIDGE:
		empty_left_slot.hide()
		player.pulse_gun.cancel()
		item_acquisition.present(ITEMS.LEFT_BRIDGE)
	if phase == left_rescue.Phase.COMPLETE:
		_refresh_salvage_points()
		_show_salvage_notice()
		return
	var hint: String = left_rescue.story_hint()
	if not hint.is_empty() and phase in [
		left_rescue.Phase.POWER_SWITCH, left_rescue.Phase.WAKING, left_rescue.Phase.TALK_READY,
		left_rescue.Phase.STANDING, left_rescue.Phase.ESCORT, left_rescue.Phase.MEET_AT_CHAMBER,
		left_rescue.Phase.ENTER_CHAMBER, left_rescue.Phase.SEAL, left_rescue.Phase.TAKE_BRIDGE,
		left_rescue.Phase.SEAT_BRIDGE,
	]:
		_show_notice(hint)


func _show_salvage_notice() -> void:
	match SALVAGE.phase(save_data):
		SALVAGE.AWAIT_CROSS_CONNECT:
			_show_notice("左桥片已归位。前往中央检修台跨接右胸。")
		SALVAGE.AWAIT_SALVAGE:
			_show_notice("右胸控制电已接通。经南端检修通道回脊柱取件。")
		SALVAGE.PARTS_COLLECTED:
			_show_notice("已带回启动芯片和热工模块。前往右上方吊臂工作台。")
		SALVAGE.UNLOCKED: _show_notice("机械锁已解除。到工作台右侧发电罐补充脊液。")
		SALVAGE.FILLED: _show_notice("发电罐已注满。在罐前使用热工模块点火。")
		SALVAGE.RUNNING: _show_notice("供能正常。返回吊臂控制台确认吊运。")
		SALVAGE.MOVED: _show_notice("吊运中，可离开台前。" if gantry.is_animating() else "挡板已移开。到吊臂左侧取右桥片。")
		SALVAGE.CARRYING: _show_notice("已取得右桥片。返回核心门右槽。")
		SALVAGE.READY: _show_notice("神明：双桥片已归位。去门左检修台，准备好再启动总机。")
		SALVAGE.OPEN: _show_notice("总机已停机。沿核心门向北进入核心。")


func _begin_salvage_visit() -> void:
	var window := get_tree().root
	if window.has_node("EntryLoading"):
		return
	var data := save_data.duplicate(true)
	data.thorax_flow = {"phase": SALVAGE.phase(save_data), "spine_visit": true, "parked_room": _facility_snapshot()}
	data.achievements = menus.saved_achievement_ids()
	var outgoing_state := state.duplicate(true)
	outgoing_state.ammo = player.pressure
	transfer_pending = true
	player.controls_enabled = false
	player.velocity = Vector2.ZERO
	player.pulse_gun.cancel()
	var loader := LOADING.new()
	loader.name = "EntryLoading"
	loader.source = self
	loader.payload = {"path": save_path, "data": data, "state": outgoing_state,
		"health": player.health, "attack_mode": player.selected_mode}
	window.add_child(loader)
	loader.begin(JOURNEY.SPINE)


func flow_transfer_cancelled() -> void:
	if not transfer_pending:
		return
	transfer_pending = false
	player.controls_enabled = not player.is_dead
	_show_notice("载入失败。可重新交互。")


func _on_player_died() -> void:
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
	if item_acquisition.visible:
		item_acquisition.dismiss()
	elif item_submission.visible:
		item_submission.dismiss()
	elif inventory.visible:
		inventory.dismiss()
	else:
		menus.toggle_pause()


func _toggle_inventory() -> bool:
	if item_acquisition.visible or item_submission.visible:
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
	menus.close_and_resume()
	var progress: Dictionary = left_rescue.snapshot()
	left_rescue.restore_snapshot(progress)
	_refresh_salvage_points()
	$HUD.show()
	night_encounter.reset_encounter()
	var checkpoint: Vector2 = left_rescue.retry_position()
	if right_control_powered:
		checkpoint = cross_connect.global_position if SALVAGE.reached(save_data, SALVAGE.READY) else $Map/Markers/BossRetry.global_position
	if not checkpoint.is_finite():
		checkpoint = spawn.global_position
	player.restore_player(checkpoint, player.max_health, [&"pulse_gun"])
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
	elif not transfer_payload.is_empty() or save_data.is_empty() or left_rescue.phase == left_rescue.Phase.INSPECT:
		_show_notice("循着核心门的灯光前进。")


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
		"escort_lights": night_encounter.clock.snapshot_remaining(),
		"thorax_twin": left_rescue.snapshot(),
	}


func _restore_room(snapshot: Dictionary) -> void:
	JOURNEY.SNAPSHOT.restore(player, [], $EnemyProjectiles, snapshot)
	_restore_facilities(snapshot.room)
	if right_control_powered and SALVAGE.phase(save_data) == SALVAGE.READY:
		player.restore_player($Map/Markers/CoreMaintenanceConsole.global_position, player.max_health, [&"pulse_gun"])
	player.controls_enabled = not player.is_dead


func _restore_facilities(room: Dictionary) -> void:
	door_checked = room.get("door_checked", false) == true
	night_encounter.reset_encounter()
	var saved_switches: Variant = room.get("lit_switches")
	var escort_lights: Variant = room.get("escort_lights")
	lighting.restore_lit_switches(saved_switches if saved_switches is Array else [], escort_lights)
	var saved_rescue: Variant = room.get("thorax_twin")
	left_rescue.restore_snapshot(saved_rescue if saved_rescue is Dictionary else {})
