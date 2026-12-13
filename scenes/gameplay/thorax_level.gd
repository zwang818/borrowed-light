extends Node2D
## The journey version of the thorax map, including the left rescue encounter.

signal right_control_power_changed(powered: bool)

const JOURNEY := preload("res://scenes/gameplay/journey_save.gd")
const FLOW := preload("res://scenes/gameplay/spine_flow_state.gd")
const INPUT := preload("res://scenes/gameplay/input_bindings.gd")
const MENUS := preload("res://scenes/gameplay/game_menus.gd")
const INVENTORY := preload("res://scenes/gameplay/inventory_panel.gd")
const NOTICE := preload("res://scenes/gameplay/spine_hud_notice.gd")
const AMMO := preload("res://scenes/gameplay/scatter_ammo_display.gd")
const VISUAL := preload("res://tests/manual/b_combat/xiaoyi_scatter_pose_visual.gd")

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
var status: NOTICE
var switch_prompt: NOTICE
var ammo: AMMO
var arrival_notice_left := 0.0
var right_control_powered: bool:
	get:
		return is_instance_valid(left_rescue) and left_rescue.right_control_powered


func _ready() -> void:
	for marker in $Map/Markers.get_children():
		marker.show_guide = false
	var session := transfer_payload
	if session.is_empty() and get_tree().has_meta("journey_session"):
		session = get_tree().get_meta("journey_session")
		get_tree().remove_meta("journey_session")
	save_path = session.get("path", "")
	save_data = session.get("data", {}).duplicate(true)
	state = FLOW.sanitize(session.get("state", save_data.get("spine_flow", {})))
	state.room = "spine"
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
	left_rescue.configure(map, player, camera)
	night_encounter.enable_escort_battle(left_rescue)
	left_rescue.snapshot_changed.connect(_save_journey)
	left_rescue.phase_changed.connect(_on_rescue_phase_changed)
	left_rescue.dialogue_changed.connect(func(open: bool): $HUD.visible = not open)
	left_rescue.right_control_power_changed.connect(right_control_power_changed.emit)
	if transfer_payload.is_empty() and save_data.get("scene") == JOURNEY.THORAX:
		_restore_room(save_data.snapshot)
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
	menus.restart_level_requested.connect(_retry)
	menus.title_requested.connect(_return_to_title)
	inventory = INVENTORY.new()
	add_child(inventory)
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
	status = _make_notice(Control.PRESET_CENTER_TOP, 25.0)
	switch_prompt = _make_notice(Control.PRESET_CENTER_BOTTOM, -64.0)
	player.scatter_empty.connect(_show_notice.bind("右臂弹量已耗尽。"))


func _make_notice(preset: int, offset: float) -> NOTICE:
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$HUD.add_child(center)
	center.set_anchors_and_offsets_preset(preset)
	center.anchor_left = 0.0
	center.anchor_right = 1.0
	center.offset_left = 24.0
	center.offset_right = -24.0
	center.offset_top = offset
	center.offset_bottom = offset + 38.0
	var banner := NOTICE.new()
	banner.label.autowrap_mode = TextServer.AUTOWRAP_OFF
	center.add_child(banner)
	return banner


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
	var marker = lighting.switch_near(player.global_position)
	var can_interact: bool = player.controls_enabled and not player.is_dead
	var can_talk: bool = can_interact and left_rescue.is_interaction_available()
	var can_pull: bool = can_interact and marker != null and lighting.can_pull_switch(marker.object_id)
	var escort_cover: bool = can_interact and left_rescue.escort_cover_state != left_rescue.CoverState.NONE
	switch_prompt.visible = can_talk or can_pull or escort_cover
	if can_talk:
		switch_prompt.label.text = "%s  [%s] 交互" % [left_rescue.story_hint(), INPUT.action_label(&"interact")]
	elif can_pull:
		switch_prompt.label.text = "[%s] %s" % [INPUT.action_label(&"interact"), _breaker_prompt(marker.object_id)]
	elif escort_cover:
		switch_prompt.label.text = left_rescue.story_hint()
	arrival_notice_left = maxf(0.0, arrival_notice_left - delta)
	status.visible = arrival_notice_left > 0.0


func _breaker_prompt(id: String) -> String:
	match id:
		"p3_left_near_switch": return "拉下左近电闸，驱离追击者"
		"p3_left_far_switch": return "拉下左远电闸，驱离截路者"
	return "拉下电闸"


func _input(event: InputEvent) -> void:
	if entry_ready and left_rescue.is_dialogue_open() and left_rescue.handle_input(event):
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not entry_ready or player.is_dead or event.is_echo():
		return
	if left_rescue.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	if not player.controls_enabled:
		return
	if event.is_action_pressed("interact") and lighting.pull_switch(player.global_position):
		_show_notice("区域灯已亮")
		_save_journey()
		get_viewport().set_input_as_handled()


func _show_notice(message: String) -> void:
	status.label.text = message
	status.show()
	arrival_notice_left = 4.0


func _on_rescue_phase_changed(phase: int) -> void:
	var hint: String = left_rescue.story_hint()
	if not hint.is_empty() and phase in [
		left_rescue.Phase.POWER_SWITCH, left_rescue.Phase.WAKING, left_rescue.Phase.TALK_READY,
		left_rescue.Phase.STANDING, left_rescue.Phase.ESCORT, left_rescue.Phase.ENTER_CHAMBER,
		left_rescue.Phase.SEAT_BRIDGE, left_rescue.Phase.COMPLETE,
	]:
		_show_notice(hint)


func _on_player_died() -> void:
	night_encounter.on_player_death()
	_update_ammo(player.pressure)
	var checkpoint: Vector2 = left_rescue.retry_position()
	menus.show_death(checkpoint.is_finite(), "重试将回到护送检查点" if checkpoint.is_finite() else "")


func _update_ammo(amount: int) -> void:
	ammo.set_ammo(amount, state.capacity, state.assembled and not player.is_dead)


func _toggle_pause() -> void:
	if inventory.visible:
		inventory.dismiss()
	else:
		menus.toggle_pause()


func _toggle_inventory() -> bool:
	if inventory.visible:
		inventory.dismiss()
		return true
	if entry_ready and left_rescue.is_dialogue_open():
		return true
	if not entry_ready or menus.page != menus.Page.CLOSED or player.is_dead:
		return false
	player.pulse_gun.cancel()
	inventory.present([])
	return true


func _retry() -> void:
	menus.close_and_resume()
	var progress: Dictionary = left_rescue.snapshot()
	left_rescue.restore_snapshot(progress)
	$HUD.show()
	night_encounter.reset_encounter()
	var checkpoint: Vector2 = left_rescue.retry_position()
	if not checkpoint.is_finite():
		checkpoint = spawn.global_position
	player.restore_player(checkpoint, player.max_health, [&"pulse_gun"])
	_update_ammo(player.pressure)
	_update_camera()
	camera.reset_smoothing()
	_save_journey()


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
	elif not transfer_payload.is_empty() or save_data.is_empty():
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


func _save_journey() -> bool:
	if not entry_ready or save_path.is_empty():
		return true
	var candidate := save_data.duplicate(true)
	state.ammo = player.pressure
	candidate.spine_flow = FLOW.sanitize(state)
	candidate.achievements = menus.saved_achievement_ids()
	candidate.snapshot = JOURNEY.SNAPSHOT.capture(self, player, [], $EnemyProjectiles)
	candidate.snapshot.room = {
		"lit_switches": lighting.lit_switch_ids(),
		"escort_lights": night_encounter.clock.snapshot_remaining(),
		"thorax_twin": left_rescue.snapshot(),
	}
	if JOURNEY.write_save(save_path, candidate, JOURNEY.THORAX) != OK:
		_show_notice("存档失败，请检查磁盘空间或文件权限。")
		return false
	save_data = candidate
	return true


func _restore_room(snapshot: Dictionary) -> void:
	JOURNEY.SNAPSHOT.restore(player, [], $EnemyProjectiles, snapshot)
	night_encounter.reset_encounter()
	var saved_switches: Variant = snapshot.room.get("lit_switches")
	var escort_lights: Variant = snapshot.room.get("escort_lights")
	lighting.restore_lit_switches(saved_switches if saved_switches is Array else [], escort_lights)
	var saved_rescue: Variant = snapshot.room.get("thorax_twin")
	left_rescue.restore_snapshot(saved_rescue if saved_rescue is Dictionary else {})
	player.controls_enabled = not player.is_dead
