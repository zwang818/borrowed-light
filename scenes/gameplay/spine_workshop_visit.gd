extends "res://scenes/gameplay/abdomen_level.gd"
## Revisit the actual abdomen map/workbench. First-level combat is already finished.
const FLOW := preload("res://scenes/gameplay/spine_flow_state.gd")
const AMMO_DISPLAY := preload("res://scenes/gameplay/scatter_ammo_display.gd")
const ASSEMBLY_GUIDE := "可以按[%s]切换手臂"
const RETURN_NOTICE := "请通过管道返回"
const AMMO_GUIDE := "还记得脊柱里流动的那些液体吗？那就是你右臂的弹药。"
const REFILL_GUIDE := "先从管道回去，给右臂补充些脊液吧。"
var transfer_payload: Dictionary = {}
var flow_state := FLOW.fresh()
var flow_data: Dictionary = {}
var flow_path := ""
var visit_ready := false
var visit_busy := false
var craft_token := 0
var pending_live_snapshot: Dictionary = {}
var pressure_panel: AMMO_DISPLAY

func _exploration_goal() -> String:
	if not visit_ready or visit_busy:
		return ""
	return "返回输能脊柱" if flow_state.assembled else "在制造台装配散射臂"


func _setup_hud() -> void:
	super._setup_hud()
	# Retain the abdomen HUD's original face and metrics; fill only its missing
	# characters from the bundled second-level subset, without changing shared fonts.
	var visit_theme: Theme = UI_THEME.duplicate()
	var visit_font: Font = UI_THEME.default_font.duplicate()
	visit_font.fallbacks = [preload("res://assets/fonts/noto_sans_sc_spine_flow.ttf"),
		preload("res://assets/fonts/noto_sans_sc_protocol_glyphs.ttf")]
	visit_theme.default_font = visit_font
	(hud_canvas.get_child(0) as Control).theme = visit_theme
	pressure_panel = AMMO_DISPLAY.new()
	pressure_panel.attach_above_health(health_display)

const CRAFT_ART: Array[Texture2D] = [
	preload("res://assets/backgrounds/abdomen_dialogue/scatter-assembly-01.webp"),
	preload("res://assets/backgrounds/abdomen_dialogue/scatter-assembly-02.webp"),
	preload("res://assets/backgrounds/abdomen_dialogue/scatter-assembly-03.webp"),
]
var craft_dialogue: ABDOMEN_VOICE


func _ready() -> void:
	if transfer_payload.is_empty() and get_tree().has_meta("journey_session"):
		var session: Dictionary = get_tree().get_meta("journey_session")
		flow_path = session.path
		flow_data = session.get("data",{}).duplicate(true)
		flow_state = FLOW.sanitize(flow_data.get("spine_flow",{}))
	else:
		flow_path = transfer_payload.get("path","")
		flow_data = transfer_payload.get("data",{}).duplicate(true)
		flow_state = FLOW.sanitize(transfer_payload.get("state",{}))
		var transfer_data := flow_data.duplicate(true)
		transfer_data.erase("snapshot") # A spine snapshot is never an abdomen snapshot.
		# A direct Spine start can carry only the achievements and world
		# baseline. Supply the completed first-room fields before restoration.
		transfer_data.merge({"first_level_cleared": true, "blueprint_known": true,
			"pulse_learned": true, "workshop_seen": false, "ducts": [], "explored": []}, false)
		get_tree().set_meta("journey_session",{"path":flow_path,"data":transfer_data})
	await super._ready()
	entry_ready = false
	journey_save_path = "" # Only the flow writer may update the owning journey.
	first_level_cleared = true
	blueprint_known = true
	pulse_learned = true
	workshop_seen = true
	terminal_activated = true
	for enemy in enemies:
		var snapshot: Dictionary = enemy.get_combat_state()
		snapshot.health = 0
		snapshot.alive = false
		enemy.restore_combat_state(snapshot)
	for object in interactables:
		if object.get_meta("is_door",false):
			object.get_child(0).set_deferred("disabled",true)
			object.set_meta("is_open",true)
			object.get_node("FacilityVisual").open_amount = 1.0
	for id in ducts:
		unlocked_ducts[id] = true
		ducts[id].visual.set_unlocked(true)
		ducts[id].point.visible = id == &"duct_arrival"
	for id in interaction_points:
		interaction_points[id].visible = id == &"pulse_workbench"
	var old = player
	old.set_script(preload("res://scenes/gameplay/spine_flow_player.gd"))
	player = old
	# Script replacement preserves Node children; bind inherited onready references.
	player.facing = player.get_node("Facing")
	player.pulse_gun = player.get_node("Facing/PulseGun")
	player.pulse_gun.muzzle_owner = player
	player.equip_revised_weapons(self)
	player.pressure_limited = true
	player.scatter_unlocked = flow_state.assembled
	player.pressure = flow_state.ammo
	player.pressure_changed.connect(func(value): flow_state.ammo = value)
	var landing = _duct_landing(&"duct_arrival")
	if landing != null and pending_live_snapshot.is_empty(): player.restore_player(landing,transfer_payload.get("health",player.max_health),[&"pulse_gun"])
	camera.global_position = player.global_position
	camera.reset_smoothing()
	flow_state.room = "workshop"
	interaction_sheet.finished.disconnect(finish_interaction)
	craft_dialogue = ABDOMEN_VOICE.new()
	add_child(craft_dialogue)
	craft_dialogue.layer = 121
	craft_dialogue.finished.connect(_finish_craft_dialogue)
	interaction_sheet.presentation_theme = preload("res://scenes/gameplay/spine_flow_theme.tres")
	if not pending_live_snapshot.is_empty():
		super._restore_room_snapshot(pending_live_snapshot)
		pending_live_snapshot = {}
		camera.global_position = player.global_position
		camera.reset_smoothing()
	_update_pressure_display()
	if flow_state.assembled:
		_show_return_notice()
	visit_ready = true
	entry_ready = true
	if not get_tree().root.has_node("EntryLoading"):
		on_entry_revealed()

func on_entry_revealed() -> void:
	if not visit_ready:
		return
	if not flow_path.is_empty():
		FLOW.restore_achievements(game_menus, flow_state)
	super.on_entry_revealed()

func _configure_player() -> void:
	await super._configure_player()

func _process(delta: float) -> void:
	if not visit_ready: return
	super._process(delta)
	_update_pressure_display()

func _update_pressure_display() -> void:
	pressure_panel.set_ammo(player.pressure, flow_state.capacity, flow_state.assembled and not player.is_dead)

func _update_interaction() -> void:
	nearest_interactable = null
	if not visit_ready or visit_busy or player.is_dead or not player.controls_enabled or get_tree().paused:
		return
	var bench = interaction_points[&"pulse_workbench"]
	var duct = ducts[&"duct_arrival"].point
	if bench.can_interact_from(player.global_position, 47.5):
		nearest_interactable = bench
	elif duct.can_interact_from(player.global_position, 44.0):
		nearest_interactable = duct

func _point_prompt(id: StringName) -> String:
	var key := INPUT_BINDINGS.action_label(&"interact")
	if id == &"pulse_workbench":
		if flow_state.assembled:
			return "散射机械臂已完成"
		return "[%s] 接入散射制造台" % key if flow_state.scatter_blueprint else "[%s] 查看制造台" % key
	return "[%s] 返回输能脊柱" % key

func _try_interact() -> void:
	_update_interaction()
	if nearest_interactable == null: return
	if nearest_interactable == interaction_points[&"pulse_workbench"]:
		if not flow_state.assembled: _request_blueprint_submission(ITEMS.SCATTER_BLUEPRINT)
	elif nearest_interactable == ducts[&"duct_arrival"].point:
		if flow_state.assembled: _return_spine()
		else: _show_notification("请先到制造台完成右臂装配。", 3.0)

func _inventory_items() -> Array[StringName]:
	var items: Array[StringName] = []
	if flow_state.scatter_blueprint and not flow_state.assembled:
		items.append(ITEMS.SCATTER_BLUEPRINT)
	if flow_state.hauler_parts_collected:
		items.append(ITEMS.STARTUP_CHIP)
	return items

func _on_blueprint_submitted(item: StringName) -> void:
	if item != ITEMS.SCATTER_BLUEPRINT or not _inventory_items().has(item) or visit_busy:
		return
	visit_busy = true
	craft_token += 1
	get_tree().paused = true
	craft_dialogue.present(craft_token, [
		"小一：图纸和右臂接口对上了。",
		"神明：把散射模块接入右臂。",
		"完成装配",
	], CRAFT_ART, "完成装配", 41, [
		preload("res://assets/audio/mechanicals/06_terminal_power.wav"),
		MODULE_SEAT_AUDIO,
		preload("res://assets/audio/mechanicals/08_duct_latch.wav"),
	])

func _toggle_pause() -> void:
	if visit_busy and is_instance_valid(craft_dialogue) and craft_dialogue.visible:
		_finish_craft_dialogue(craft_token, false)
		return
	super._toggle_pause()

func _finish_craft_dialogue(token: int, completed: bool) -> void:
	if token != craft_token or not visit_busy: return
	craft_dialogue.dismiss()
	visit_busy = false
	get_tree().paused = false
	if not completed or not _inventory_items().has(ITEMS.SCATTER_BLUEPRINT): return
	flow_state.assembled = true
	if _save_journey() != OK:
		flow_state.assembled = false
		return
	player.learn_scatter()
	game_menus.unlock_achievement("spine_scatter_assembled")
	_update_pressure_display()
	_play_mechanical(MODULE_COMPLETE_AUDIO, player.global_position, -3.0, 320.0, true)
	notification_revision += 1
	_display_notification("")
	var key := INPUT_BINDINGS.action_label(INPUT_BINDINGS.SWITCH_ARM)
	await _show_monologue(ASSEMBLY_GUIDE % key, preload("res://assets/audio/voices/xiaoyi/x94.wav"), 3.0).finished
	if not is_inside_tree() or visit_busy:
		return
	await _show_monologue(AMMO_GUIDE, preload("res://assets/audio/voices/deity/a70.wav"), 5.0, null, "神明").finished
	if not is_inside_tree() or visit_busy:
		return
	await _show_monologue(REFILL_GUIDE, preload("res://assets/audio/voices/deity/a71.wav"), 4.0, null, "神明").finished
	if is_inside_tree() and not visit_busy:
		_show_return_notice()

func _show_return_notice() -> void:
	idle_notification_text = RETURN_NOTICE
	_display_notification(idle_notification_text)

func _on_floor(point: Vector2) -> bool:
	for floor_node in map.get_node("Floors").get_children():
		if Rect2(Vector2.ZERO,floor_node.size).grow(-18).has_point(floor_node.to_local(point)):
			var shape := PhysicsShapeQueryParameters2D.new()
			var circle := CircleShape2D.new()
			circle.radius = 14
			shape.shape = circle
			shape.transform = Transform2D(0,point)
			shape.collision_mask = 1
			return get_world_2d().direct_space_state.intersect_shape(shape,1).is_empty()
	return false

func _on_exit_entered(_body: Node,_id: String) -> void:
	pass # Revisit leaves through the same arrival duct, never repeats level one.

func _setup_checkpoint() -> void:
	pass # The workshop visit belongs to the spine's manufacturing objective.

func _restart_level() -> void:
	# The workshop is part of the spine's assembly objective.
	preload("res://scenes/gameplay/spine_flow_loading.gd").restart_level(
		self, JOURNEY_SAVE.SPINE, flow_path, JOURNEY_SAVE.before_spine(flow_data))

func _retry_level() -> void:
	game_menus.close_and_resume()
	var landing = _duct_landing(&"duct_arrival")
	if landing != null:
		player.restore_player(landing,player.max_health,[&"pulse_gun"])
		player.scatter_unlocked = flow_state.assembled

func _retry_spawn() -> Vector2:
	var landing = _duct_landing(&"duct_arrival")
	return landing if landing != null else _find_spawn_position()

func _save_journey() -> Error:
	if not visit_ready: return OK
	flow_state.ammo = player.pressure
	var candidate := flow_data.duplicate(true)
	candidate.achievements = game_menus.saved_achievement_ids()
	candidate.snapshot = _capture_room_snapshot()
	var result := FLOW.save(flow_path,candidate,flow_state)
	if result == OK: flow_data = candidate
	else: _show_notification("存档失败，请检查磁盘空间或文件权限。",4)
	return result

func _restore_room_snapshot(snapshot: Dictionary) -> void:
	# Replacing the player script later in _ready resets script-owned properties.
	# Defer until the real flow player, physics and persistent ability are installed.
	pending_live_snapshot = snapshot.duplicate(true)

func _return_to_title() -> void:
	if _save_journey()!=OK: return
	ENTRY_LOADING.return_home(get_tree())

func _return_spine() -> void:
	visit_busy = true
	_clear_monologue()
	idle_notification_text = ""
	_display_notification("")
	player.pulse_gun.cancel()
	var loader = preload("res://scenes/gameplay/spine_flow_loading.gd").new()
	loader.name = "EntryLoading"
	loader.source = self
	loader.payload = {"state":flow_state.duplicate(true),"path":flow_path,"data":flow_data.duplicate(true),"health":player.health,"isolated":transfer_payload.get("isolated",flow_path.is_empty())}
	get_tree().root.add_child(loader)
	loader.begin("res://scenes/gameplay/spine_level.tscn")

func finish_flow_transfer(_payload: Dictionary) -> bool:
	if not _on_floor(player.global_position): return false
	return _save_journey()==OK

func flow_transfer_cancelled() -> void:
	visit_busy = false
	_show_return_notice()
