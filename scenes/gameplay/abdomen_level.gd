extends Node2D
const UI_FX := preload("res://scenes/ui/projection_audio.gd")
const HUD_NOTICE := preload("res://scenes/gameplay/spine_hud_notice.gd")
const PROJECTION := preload("res://scenes/gameplay/projection_hint.gd")
const TRANSMISSION := preload("res://scenes/gameplay/thorax_transmission.gd")
const INPUT_BINDINGS := preload("res://scenes/gameplay/input_bindings.gd")
## 腹腔关卡运行场景：组装地图、玩家、敌人、交互对象
## First-level C flow: blueprint → workbench → combat → terminal → exit
## C 模块集成：引导 HUD、终端门禁、房间重试、场景切换、空间记忆

signal interaction_requested(content_id: StringName, payload: Dictionary, token: int)
signal interaction_finished(token: int, completed: bool)
## D may connect this signal and complete/cancel via finish_interaction(token, bool).
const ABDOMEN_VOICE := preload("res://scenes/gameplay/abdomen_voice.gd")
const CLEANER_INTRO := preload("res://scenes/gameplay/cleaner_intro_card.gd")
const CLEANER_INTRO_ID := &"cleaner_intro"
const CLEANER_INTRO_SECONDS := 3.0
const STORY_ART := {
	&"pulse_blueprint": [
		preload("res://scenes/gameplay/abdomen_animation/clean01.png"),
		preload("res://scenes/gameplay/abdomen_animation/clean02.png"),
		preload("res://scenes/gameplay/abdomen_animation/clean03.png"),
		preload("res://scenes/gameplay/abdomen_animation/clean04.png"),
		preload("res://scenes/gameplay/abdomen_animation/clean05.png"),
	],
	&"pulse_workbench": [
		preload("res://scenes/gameplay/abdomen_animation/alignment.png"),
		preload("res://assets/backgrounds/abdomen_dialogue/weapon-02.webp"),
		preload("res://assets/backgrounds/abdomen_dialogue/weapon-03.webp"),
	],
	&"workshop_origin": [
		preload("res://assets/backgrounds/abdomen_records/workshop-01.webp"),
		preload("res://assets/backgrounds/abdomen_records/workshop-02.webp"),
		preload("res://assets/backgrounds/abdomen_records/workshop-03.webp"),
	],
}
const WORKSHOP_CUES: Array[AudioStream] = [
	preload("res://assets/audio/mechanicals/01_connector_seat.wav"),
	preload("res://assets/audio/mechanicals/03_welder_pulse.wav"),
	preload("res://assets/audio/mechanicals/08_duct_latch.wav"),
]
const TERMINAL_INTRO_ART: Array[Texture2D] = [
	preload("res://assets/backgrounds/abdomen_records/terminal-01.webp"),
	preload("res://assets/backgrounds/abdomen_records/terminal-02.webp"),
]
const VOICE_POINT := &"abdomen_voice"
const ARRIVAL_GRIP_RADIUS := 172.0
const POINT_SCRIPT := preload("res://scenes/gameplay/interaction_point.gd")
const SHEET_SCRIPT := preload("res://scenes/gameplay/interaction_sheet.gd")
const FACILITY_SCRIPT := preload("res://scenes/gameplay/facility_visual.gd")
const DUCT_VISUAL := preload("res://scenes/gameplay/duct_visual.gd")
const HEALTH_SCRIPT := preload("res://scenes/gameplay/health_hearts.gd")
const JOURNEY_SAVE := preload("res://scenes/gameplay/journey_save.gd")
const ENTRY_LOADING := preload("res://scenes/ui/intro_cutscene/entry_loading.gd")
const CHECKPOINT_BEACON := preload("res://scenes/gameplay/checkpoint_beacon.gd")
const CHECKPOINT_SKIN := preload("res://scenes/levels/abdomen/abdomen_checkpoint_skin.gd")
const CHECKPOINT_MARKERS := {
	JOURNEY_SAVE.ABDOMEN_CHECKPOINT: "FirstCombat",
	JOURNEY_SAVE.ABDOMEN_BOSS_CHECKPOINT: "BossApproach",
}
var checkpoint_beacons: Dictionary[String, CHECKPOINT_BEACON] = {}
var last_checkpoint_id := ""
var journey_save_path := ""
var first_level_cleared := false
var entry_ready := false
var entry_progress := 0.0

func is_entry_ready() -> bool:
	return entry_ready

func get_entry_progress() -> float:
	return entry_progress
const TERMINAL_REQUEST := &"terminal_access"
const TERMINAL_CODE := "0417"
const TERMINAL_CLUES := {&"pulse_blueprint": "04", &"workshop_origin": "17"}
const PULSE_GATE_ID := "p1_pulse_assembly_gate"

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const MODULE_SEAT_AUDIO := preload("res://assets/audio/mechanicals/01_connector_seat.wav")
const GRIPPER_EXTEND_AUDIO := preload("res://assets/audio/mechanicals/02_gripper_extend.wav")
const WELD_START_AUDIO := preload("res://assets/audio/mechanicals/03_welder_pulse.wav")
const COMPRESSOR_STROKE_AUDIO := preload("res://assets/audio/mechanicals/04_compressor_spinup.wav")
const WEB_BREAK_AUDIO := preload("res://assets/audio/mechanicals/05_web_break.wav")
const TERMINAL_POWER_AUDIO := preload("res://assets/audio/mechanicals/06_terminal_power.wav")
const DUCT_SLIDE_AUDIO := preload("res://assets/audio/mechanicals/07_duct_slide.wav")
const DUCT_LATCH_AUDIO := preload("res://assets/audio/mechanicals/08_duct_latch.wav")
const MODULE_COMPLETE_AUDIO := preload("res://assets/audio/mechanicals/10_arm_assembly_complete.wav")
const CLEANER_WARNING_AUDIO := preload("res://assets/audio/mechanicals/01_servo_warning.wav")
const CLEANER_SCENE := preload("res://scenes/enemies/cleaner/cleaner.tscn")
const WEB_CLEANER := preload("res://tests/manual/b_combat/web_cleaner.gd")
const EXIT_CLEANER := preload("res://scenes/gameplay/abdomen_exit_cleaner.gd")
const EXIT_CLEANER_IDS := [&"abdomen_cleaner_02", &"abdomen_cleaner_03"]
const SENTRY_SCENE := preload("res://scenes/enemies/sentry/sentry.tscn")
const PAUSE_INPUT_SCRIPT := preload("res://scenes/gameplay/pause_input.gd")
const GAME_MENUS_SCRIPT := preload("res://scenes/gameplay/game_menus.gd")
const UI_THEME := preload("res://scenes/gameplay/gameplay_ui_theme.tres")
const PULSE_BLUEPRINT_TEXTURE := preload("res://assets/sprites/ui/pulse_arm_blueprint.svg")
const INVENTORY_PANEL := preload("res://scenes/gameplay/inventory_panel.gd")
const BLUEPRINT_SUBMISSION := preload("res://scenes/gameplay/blueprint_submission_panel.gd")
const ITEM_ACQUISITION := preload("res://scenes/gameplay/item_acquisition_panel.gd")
const ITEMS := preload("res://scenes/gameplay/inventory_items.gd")

## ---------- 常量配置 ----------

const C := {
	"panel_bg": Color(0, 0, 0, 0.65),
	"panel_bg_light": Color(0, 0, 0, 0.5),
	"panel_yellow": Color(0.8, 0.6, 0.1, 0.8),
	"text_gold": Color(1, 0.95, 0.8, 1),
	"text_white": Color(1, 1, 1, 1),
	"text_green": Color(0.3, 1.0, 0.5, 1),
	"text_notify": Color(1, 0.85, 0.4, 1),
	"text_arrow": Color(1, 0.8, 0.2, 1),
	"text_dist": Color(0.9, 0.9, 0.9, 0.9),
	"hp_full": Color(0.9, 0.2, 0.2, 1),
	"hp_empty": Color(0.3, 0.1, 0.1, 1),
	"interaction_range": 24.0,
	"weapon_prompt_range": 120.0,
	"welcome_duration": 4.0,
	"notify_default": 2.0,
	"level_complete_wait": 3.0,
	"fade_duration": 0.5,

	"t_all_enemies_down": "神明：警报停了……那台终端应该能响应你了。",
	"t_retry": "房间已重试",
	"t_level_complete": "样板完成",
	"t_weapon_prompt": "脉冲枪 - 靠近拾取",
	"t_terminal_prompt": "[E] 操作终端",
}

@onready var map := $AbdomenGraybox as Node2D
@onready var entry_grate = $AbdomenGraybox/Floors/EntryThreshold
@onready var bullets_parent := $Bullets as Node2D
@onready var interactables_parent := $Interactables as Node2D
@onready var camera := $Camera2D as Camera2D
@onready var mechanical_audio := $MechanicalAudio as Node2D
@onready var player_hurt_audio: AudioStreamPlayer = $PlayerHurtAudio
@onready var terminal_unlock_audio: AudioStreamPlayer = $TerminalUnlockAudio
@onready var blueprint_transfer_audio: AudioStreamPlayer = $BlueprintTransferAudio
@onready var exit_combat_zone: Polygon2D = $AbdomenGraybox/ExplorationRegions/ExitCombat
@onready var exit_approach_zone: Polygon2D = $AbdomenGraybox/ExplorationRegions/UpperPassage

var robot_visual: Node2D
var player: CharacterBody2D
var enemies: Array[Node] = []
var exit_cleaners: Array[EXIT_CLEANER] = []
var exit_encounter_active := false
var interactables: Array[Node] = []
var is_level_complete := false
var exit_retry_blocked := false
var nearest_interactable: Node = null

enum Objective { GET_WEAPON, KILL_ENEMIES, ACTIVATE_TERMINAL, REACH_EXIT, CRAFT_ARM }
var current_objective: int = Objective.GET_WEAPON
var total_enemies: int = 0
var first_cleaner: CharacterBody2D
var dead_enemies: int = 0
var terminal_activated := false
var weapon_pickup: Node = null
var terminal: Node = null
var final_exit: Node = null
var explored_positions: Array[Vector2] = []
var last_memory_record_time: float = 0.0
var game_menus
var enemy_baselines: Dictionary = {}
var door_tweens: Array[Tween] = []
var notification_revision := 0
var idle_notification_text := ""
var monologue: TRANSMISSION
var first_shot_seen := false
var _combat_line_timer: Tween
var first_cleaner_hint_seen := false
var missing_code_hint_seen := false
var wrong_code_hint_seen := false
var blueprint_known := false
var pulse_learned := false:
	set(value):
		if pulse_learned == value:
			return
		pulse_learned = value
		if is_instance_valid(pulse_assembly_gate):
			_sync_pulse_assembly_gate(entry_ready)
var pulse_assembly_gate: StaticBody2D
var touching_pulse_gate := false
var workshop_seen := false
var terminal_clues: Dictionary = {}
var pending_interaction: StringName = &"":
	set(value):
		pending_interaction = value
		if not value.is_empty() and is_instance_valid(interact_bg):
			interact_bg.hide()
			if is_instance_valid(blueprint_socket_light):
				blueprint_socket_light.hide()
var interaction_token := 0
var interaction_sheet
var abdomen_voice: CanvasLayer
var cleaner_intro: CanvasLayer
var cleaner_intro_seen := false
var terminal_gate: StaticBody2D
const EXIT_TERMINAL_PLATFORM := preload("res://scenes/gameplay/exit_terminal_platform.gd")
var health_display: Control
var interaction_points: Dictionary = {}
const ARRIVAL_GRIPPER = preload("res://scenes/levels/abdomen/arrival_gripper.gd")
var arrival_gripper: Node2D
var arrival_grip_tween: Tween
var arrival_grip_audio: AudioStreamPlayer2D
var arrival_grip_origin: Vector2
var arrival_player_z: int
var arrival_grip_armed := true
var ducts: Dictionary = {}
var unlocked_ducts: Dictionary = {}
var achievement_webs: Array[Node] = []
var room_damage_taken := false
var achievement_last_health := 0

## HUD 节点
var hud_canvas: CanvasLayer
var interact_label: Label
var interact_bg: Panel
var notify_label: Label
var notify_bg: HUD_NOTICE
var inventory_panel: INVENTORY_PANEL
var blueprint_submission: BLUEPRINT_SUBMISSION
var item_acquisition: ITEM_ACQUISITION
var blueprint_hint: TextureRect
var blueprint_hint_tween: Tween
var blueprint_transfer: Tween
var blueprint_transfer_socket: Vector2
var blueprint_player_z: int
var blueprint_transfer_complete := false
var blueprint_plug_ready := false
var blueprint_response_time := 0.0
var blueprint_socket_light: Polygon2D
@onready var blueprint_computer: Node2D = $AbdomenGraybox/Walls/GunRackBase/BlueprintComputer

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var pause_input := Node.new()
	pause_input.name = "PauseInput"
	pause_input.set_script(PAUSE_INPUT_SCRIPT)
	pause_input.set("target", self)
	pause_input.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(pause_input)
	print("[C-MODULE] abdomen_level.gd 已加载 - v4")
	await _spawn_from_markers()
	entry_progress = 0.35
	await _configure_player()
	entry_progress = 0.60
	var environment := map.get_node_or_null("Environment")
	if environment != null:
		while not environment.preparation_complete: await get_tree().process_frame
	entry_progress = 0.75
	_configure_enemies()
	_configure_camera()
	_setup_hud()
	game_menus = GAME_MENUS_SCRIPT.new()
	game_menus.name = "GameMenus"
	game_menus.recovery_player = player
	add_child(game_menus)
	game_menus.retry_requested.connect(_retry_level)
	game_menus.restart_level_requested.connect(_restart_level)
	game_menus.title_requested.connect(_return_to_title)
	interaction_sheet = SHEET_SCRIPT.new()
	add_child(interaction_sheet)
	interaction_sheet.finished.connect(finish_interaction)
	interaction_sheet.destination_selected.connect(_travel_duct)
	interaction_sheet.code_submitted.connect(_submit_terminal_code)
	inventory_panel = INVENTORY_PANEL.new()
	add_child(inventory_panel)
	blueprint_submission = BLUEPRINT_SUBMISSION.new()
	add_child(blueprint_submission)
	blueprint_submission.confirmed.connect(_on_blueprint_submitted)
	item_acquisition = ITEM_ACQUISITION.new()
	add_child(item_acquisition)
	abdomen_voice = ABDOMEN_VOICE.new()
	abdomen_voice.name = "AbdomenVoice"
	add_child(abdomen_voice)
	abdomen_voice.finished.connect(_finish_illustrated_interaction)
	cleaner_intro = CLEANER_INTRO.new()
	cleaner_intro.name = "CleanerIntro"
	add_child(cleaner_intro)
	_setup_story_points()
	_setup_pulse_assembly_gate()
	_setup_terminal_gate()
	_setup_ducts()
	_setup_achievement_events()
	_setup_checkpoint()
	var welder = map.get_node("Walls/AssemblyBase/EnvironmentSkin")
	welder.weld_started.connect(func():
		_play_mechanical(WELD_START_AUDIO, welder.global_position, -12.0, 180.0))
	var compressor = map.get_node("Walls/TeachingMachine/EnvironmentSkin")
	compressor.cycle_started.connect(func():
		_play_mechanical(COMPRESSOR_STROKE_AUDIO, compressor.global_position, -13.0, 200.0))
	_restore_journey()
	if not first_level_cleared and not first_shot_seen:
		player.pulse_gun.shot_fired.connect(_on_first_shot, CONNECT_ONE_SHOT)
	if not journey_save_path.is_empty():
		var window_close := preload("res://scenes/gameplay/journey_window_close.gd").new()
		window_close.save_before_exit = func() -> bool:
			return is_level_complete or _save_journey() == OK
		add_child(window_close)
	entry_progress = 1.0
	entry_ready = true
	if not get_tree().root.has_node("EntryLoading"):
		on_entry_revealed()

func on_entry_revealed() -> void:
	if player.is_dead:
		_on_player_died()

func _restore_journey() -> void:
	if not get_tree().has_meta("journey_session"):
		return
	var session: Dictionary = get_tree().get_meta("journey_session")
	get_tree().remove_meta("journey_session")
	journey_save_path = session.path
	var data: Dictionary = session.get("data", {})
	game_menus.bind_achievement_journey(journey_save_path, data)
	if session.get("new_journey", false):
		game_menus.reset_journey_achievements()
	if not data.is_empty():
		first_level_cleared = data.get("first_level_cleared", false)
		blueprint_known = data.blueprint_known
		pulse_learned = data.pulse_learned
		workshop_seen = data.workshop_seen
		_restore_checkpoints(data)
		if blueprint_known:
			terminal_clues[&"pulse_blueprint"] = TERMINAL_CLUES[&"pulse_blueprint"]
		if workshop_seen:
			terminal_clues[&"workshop_origin"] = TERMINAL_CLUES[&"workshop_origin"]
		for id in data.ducts:
			unlocked_ducts[StringName(id)] = true
			ducts[StringName(id)].visual.set_unlocked(true)
		for point in data.explored:
			explored_positions.append(Vector2(point[0], point[1]))
		var resume_at_checkpoint: bool = session.get("resume_at_checkpoint", false)
		var spawn := _retry_spawn() if resume_at_checkpoint else _find_spawn_position()
		player.restore_player(spawn, player.max_health, ["pulse_gun"] if pulse_learned else [])
		current_objective = Objective.KILL_ENEMIES if pulse_learned else (Objective.CRAFT_ARM if blueprint_known else Objective.GET_WEAPON)
		if data.has("snapshot"):
			var snapshot: Dictionary = data.snapshot
			if resume_at_checkpoint:
				snapshot = JOURNEY_SAVE.SNAPSHOT.with_player_spawn(snapshot, spawn)
			_restore_room_snapshot(snapshot)
		game_menus.set_achievement_progress("duct_network", unlocked_ducts.size(), ducts.size())
		camera.global_position = player.global_position
		camera.reset_smoothing()
		_update_hud()
	elif not session.get("defer_save", false):
		_save_journey()

func _restart_level() -> void:
	preload("res://scenes/gameplay/spine_flow_loading.gd").restart_level(
		self, scene_file_path, journey_save_path)

func commit_level_restart() -> bool:
	return journey_save_path.is_empty() or _save_journey() == OK

func _setup_checkpoint() -> void:
	var feet: CircleShape2D = player.get_node("CollisionShape2D").shape
	for id in CHECKPOINT_MARKERS:
		var marker := map.get_node("Checkpoints/" + CHECKPOINT_MARKERS[id])
		var beacon := CHECKPOINT_BEACON.new()
		beacon.name = "CheckpointBeacon"
		beacon.use_default_visual = false
		var skin := CHECKPOINT_SKIN.new()
		skin.name = "Housing"
		beacon.contact_outlines = [skin.outline]
		beacon.contact_radius = feet.radius
		if id == JOURNEY_SAVE.ABDOMEN_CHECKPOINT:
			beacon.configure_pass_zone(Vector2.UP, 330.0, 320.0, 16.0, 48.0, 90.0)
		elif id == JOURNEY_SAVE.ABDOMEN_BOSS_CHECKPOINT:
			beacon.configure_pass_zone(Vector2.UP, 400.0, 460.0, 16.0, 48.0, 90.0)
		beacon.add_child(skin)
		beacon.activation_changed.connect(skin.set_active)
		beacon.touched.connect(_activate_checkpoint.bind(id))
		marker.add_child(beacon)
		checkpoint_beacons[id] = beacon

func _restore_checkpoints(data: Dictionary) -> void:
	if not pulse_learned:
		return
	var saved_id: String = data.get("abdomen_checkpoint", "")
	if checkpoint_beacons.has(saved_id):
		last_checkpoint_id = saved_id
	var saved_beacons: Array = data.get("abdomen_saved_beacons", [])
	for id in checkpoint_beacons:
		checkpoint_beacons[id].activated = id == last_checkpoint_id or id in saved_beacons

func _has_active_checkpoint() -> bool:
	return checkpoint_beacons.has(last_checkpoint_id)

func _activate_checkpoint(id: String) -> void:
	var previous_checkpoint_id := last_checkpoint_id
	last_checkpoint_id = id
	if not journey_save_path.is_empty() and _save_journey() != OK:
		last_checkpoint_id = previous_checkpoint_id
		return
	checkpoint_beacons[id].confirm_saved()
	_show_notification("存档点已保存", 2.5)

func _capture_room_snapshot() -> Dictionary:
	var webs: Array = map.get_node("Environment").webs
	var snapshot := JOURNEY_SAVE.SNAPSHOT.capture(self, player, enemies, bullets_parent, webs)
	# A lift is an in-progress interaction, so resume it from its legal approach.
	if pending_interaction == &"arrival_gripper":
		snapshot.player.global_position = JOURNEY_SAVE.SNAPSHOT.pack_vector(arrival_grip_origin)
	var broken_webs := {}
	for web in webs:
		if web.broken:
			broken_webs[String(web.name)] = web._age
	var open_doors := {}
	for door in interactables:
		if door != pulse_assembly_gate and door.get_meta("is_open", false):
			open_doors[String(door.get_meta("door_id"))] = door.get_node("FacilityVisual").open_amount
	snapshot["room"] = {"broken_webs": broken_webs, "open_doors": open_doors,
		"first_shot_seen": first_shot_seen, "first_cleaner_hint_seen": first_cleaner_hint_seen,
		"missing_code_hint_seen": missing_code_hint_seen, "wrong_code_hint_seen": wrong_code_hint_seen,
		"cleaner_intro_seen": cleaner_intro_seen,
		"terminal_powered": terminal.get_node("FacilityVisual").powered,
		"terminal_activated": terminal_activated, "exit_encounter_active": exit_encounter_active,
		"room_damage_taken": room_damage_taken, "exit_retry_blocked": exit_retry_blocked}
	return snapshot

func _restore_room_snapshot(snapshot: Dictionary) -> void:
	var state: Dictionary = snapshot.room
	cleaner_intro_seen = state.get("cleaner_intro_seen", false) == true
	var webs: Array = map.get_node("Environment").webs
	var broken_webs = state.get("broken_webs")
	if broken_webs is Dictionary:
		for web in webs:
			var age = broken_webs.get(String(web.name))
			if JOURNEY_SAVE.SNAPSHOT.number(age):
				web.restore_broken(float(age))
	var open_doors = state.get("open_doors")
	if open_doors is Dictionary:
		for door in interactables:
			if door == pulse_assembly_gate:
				continue
			var id: String = door.get_meta("door_id", "")
			var amount = open_doors.get(id)
			if id.is_empty() or not JOURNEY_SAVE.SNAPSHOT.number(amount):
				continue
			door.set_meta("is_open", true)
			door.collision_layer = 0
			var visual = door.get_node("FacilityVisual")
			visual.open_amount = clampf(amount, 0.0, 1.0)
			_door_flash_animation(door)
	terminal_activated = state.get("terminal_activated") == true
	terminal.set_meta("activated", terminal_activated)
	var console = terminal.get_node("FacilityVisual")
	console.powered = state.get("terminal_powered") == true
	console.lever = 1.0 if console.powered else 0.0
	console.set_status(false, false, terminal_activated)
	_position_terminal_marker()
	exit_encounter_active = state.get("exit_encounter_active") == true
	exit_retry_blocked = state.get("exit_retry_blocked") == true
	JOURNEY_SAVE.SNAPSHOT.restore(player, enemies, bullets_parent, snapshot, webs)
	first_shot_seen = state.get("first_shot_seen") == true
	first_cleaner_hint_seen = state.get("first_cleaner_hint_seen") == true or (is_instance_valid(first_cleaner) and first_cleaner.health <= 0)
	missing_code_hint_seen = state.get("missing_code_hint_seen") == true
	wrong_code_hint_seen = state.get("wrong_code_hint_seen") == true
	room_damage_taken = state.get("room_damage_taken") == true
	dead_enemies = 0
	for enemy in enemies:
		if enemy.health <= 0:
			dead_enemies += 1
	if terminal_activated:
		current_objective = Objective.REACH_EXIT
	elif pulse_learned and _remaining_cleaners() == 0:
		current_objective = Objective.ACTIVATE_TERMINAL
	_refresh_web_achievement(false)

func _save_journey() -> Error:
	if journey_save_path.is_empty():
		return ERR_UNAVAILABLE
	var explored: Array = []
	for point in explored_positions:
		explored.append([point.x, point.y])
	var saved_beacons := checkpoint_beacons.keys().filter(
		func(id: String) -> bool: return id == last_checkpoint_id or checkpoint_beacons[id].activated)
	var error := JOURNEY_SAVE.write_save(journey_save_path, {
		"first_level_cleared": first_level_cleared,
		"blueprint_known": blueprint_known, "pulse_learned": pulse_learned,
		"workshop_seen": workshop_seen, "ducts": unlocked_ducts.keys(), "explored": explored,
		"abdomen_checkpoint": last_checkpoint_id, "abdomen_saved_beacons": saved_beacons,
		"achievements": game_menus.saved_achievement_ids(),
		"snapshot": _capture_room_snapshot()})
	if error != OK:
		_show_notification("存档失败，请检查磁盘空间或文件权限。", 4.0)
	return error

func _process(delta: float) -> void:
	if not entry_ready or get_tree().paused:
		return
	if is_instance_valid(robot_visual):
		robot_visual.global_rotation = 0
		robot_visual.global_position = player.global_position
	_update_automatic_interactions()
	if get_tree().paused:
		return
	_update_interaction()
	_update_hud(delta)

func _update_automatic_interactions() -> void:
	if player.is_dead or is_level_complete or not pending_interaction.is_empty():
		return
	if not cleaner_intro_seen:
		var room := map.get_node("ExplorationRegions/FirstCombat") as Polygon2D
		if Geometry2D.is_point_in_polygon(room.to_local(player.global_position), room.polygon):
			_show_cleaner_intro()
			return
	var arm := map.get_node("Environment/Decor/ArrivalExteriorArm") as Node2D
	var offset := player.global_position - arm.global_position
	var inside := offset.x < 0.0 and offset.length_squared() <= ARRIVAL_GRIP_RADIUS * ARRIVAL_GRIP_RADIUS
	if not inside:
		arrival_grip_armed = true
	elif arrival_grip_armed:
		# Use the inboard reach point so the arm can reach across its own wall,
		# while a player on the other side of a partition won't be captured.
		var reach := arm.global_position + Vector2(-128, 0)
		var query := PhysicsRayQueryParameters2D.create(player.global_position, reach, 1)
		if get_world_2d().direct_space_state.intersect_ray(query).is_empty():
			arrival_grip_armed = false
			_start_arrival_grip()

func _show_cleaner_intro() -> void:
	cleaner_intro_seen = true
	if current_objective == Objective.KILL_ENEMIES:
		hud_canvas.get_node("JourneyObjective").clear_goal()
	interaction_token += 1
	var token := interaction_token
	pending_interaction = CLEANER_INTRO_ID
	cleaner_intro.present(CLEANER_INTRO_SECONDS)
	get_tree().paused = true
	await get_tree().create_timer(CLEANER_INTRO_SECONDS, true).timeout
	finish_interaction(token, true)

func _physics_process(delta: float) -> void:
	if get_tree().paused:
		return
	if player != null and not player.is_dead:
		if entry_ready and player.controls_enabled and not is_level_complete:
			if not pulse_learned:
				_update_pulse_gate_contact()
			else:
				for id in checkpoint_beacons:
					checkpoint_beacons[id].check_contact(player.global_position, id != last_checkpoint_id)
		_update_exit_encounter()
		camera.global_position = player.global_position
		last_memory_record_time += delta
		if last_memory_record_time >= 0.5:
			last_memory_record_time = 0.0
			_record_exploration(player.global_position)
		# A large damage silhouette can enter an Area before the player's feet.
		# Poll the legal foot landing too, including already-overlapping players.
		if is_instance_valid(final_exit):
			var exit_shape: CollisionShape2D = final_exit.get_child(0)
			if exit_shape.shape.get_rect().has_point(exit_shape.to_local(player.global_position)):
				_on_exit_entered(player, final_exit.get_meta("exit_id"))
			else:
				exit_retry_blocked = false

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") and not get_tree().paused and not is_level_complete:
		get_viewport().set_input_as_handled()
		if not event.is_echo():
			_try_interact()

## ---------- 空间记忆 ----------

func _record_exploration(pos: Vector2) -> void:
	var grid_pos := Vector2i(int(pos.x / 64), int(pos.y / 64))
	var already: bool = false
	for p in explored_positions:
		if Vector2i(int(p.x / 64), int(p.y / 64)) == grid_pos:
			already = true
			break
	if not already:
		explored_positions.append(pos)

func get_exploration_ratio() -> float:
	var map_bounds: Rect2 = map.get_meta("map_bounds", Rect2())
	if map_bounds.size.x <= 0 or map_bounds.size.y <= 0:
		return 0.0
	var total_cells: float = (map_bounds.size.x / 64.0) * (map_bounds.size.y / 64.0)
	return minf(explored_positions.size() / total_cells, 1.0)

## ---------- Gameplay HUD ----------

func _setup_hud() -> void:
	hud_canvas = CanvasLayer.new()
	add_child(hud_canvas)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UI_THEME
	hud_canvas.add_child(root)
	health_display = HEALTH_SCRIPT.new()
	health_display.name = "HealthDisplay"
	health_display.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	health_display.offset_left = 16
	health_display.offset_top = -98
	health_display.offset_right = 268
	health_display.offset_bottom = -16
	root.add_child(health_display)
	player.health_changed.connect(func(value: int, maximum: int): health_display.set_health(float(value), float(maximum)))
	_update_hp_bar()
	interact_bg = Panel.new()
	interact_bg.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	interact_bg.offset_left = -196
	interact_bg.offset_right = 196
	interact_bg.offset_top = -68
	interact_bg.offset_bottom = -34
	interact_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	interact_bg.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	root.add_child(interact_bg)
	interact_label = Label.new()
	interact_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	interact_label.offset_left = 18
	interact_label.offset_right = -18
	interact_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	interact_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	interact_label.add_theme_font_size_override("font_size", 15)
	interact_bg.add_child(interact_label)
	PROJECTION.new(interact_label, false)
	var notices := HUD_NOTICE.top_stack(hud_canvas)
	notify_bg = HUD_NOTICE.new()
	notify_label = notify_bg.label
	notices.add_child(notify_bg)
	get_viewport().size_changed.connect(_resize_notice)
	_resize_notice()
	hud_canvas.add_child(preload("res://scenes/gameplay/journey_objective_hud.gd").new(_current_goal, notices))
	blueprint_hint = TextureRect.new()
	blueprint_hint.name = "WorkbenchBlueprintHint"
	blueprint_hint.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	blueprint_hint.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	blueprint_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	blueprint_hint.offset_left = 100
	blueprint_hint.offset_right = 500
	blueprint_hint.offset_top = -150
	blueprint_hint.offset_bottom = 100
	root.add_child(blueprint_hint)
	blueprint_hint.hide()
	interact_bg.hide()
	notify_bg.hide()
	for control in root.find_children("*", "Control", true, false):
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE

## ---------- HUD 更新 ----------

func _resize_notice() -> void:
	notify_bg.custom_minimum_size.x = clampf(get_viewport_rect().size.x - 48.0, 0.0, 560.0)


func _current_goal() -> String:
	if not entry_ready or is_level_complete or player.is_dead or not player.controls_enabled \
			or not pending_interaction.is_empty() or inventory_panel.visible \
			or blueprint_submission.visible or item_acquisition.visible:
		return ""
	return _exploration_goal()


func _exploration_goal() -> String:
	match current_objective:
		Objective.GET_WEAPON: return "探索腹腔区域"
		Objective.CRAFT_ARM: return "返回制造台装配激光模块"
		Objective.KILL_ENEMIES:
			if exit_encounter_active:
				return "清除清扫者"
			if cleaner_intro_seen and is_instance_valid(first_cleaner) and first_cleaner.health > 0:
				return "清除清扫者"
			return "继续探索腹腔区域"
		Objective.ACTIVATE_TERMINAL: return "激活检修终端"
		Objective.REACH_EXIT: return "前往腹腔出口"
	return ""


func _update_hud(delta := 0.0) -> void:
	_update_hp_bar()
	_update_world_prompts(delta)

func _update_hp_bar() -> void:
	health_display.set_health(float(player.health), float(player.max_health))

func _update_world_prompts(delta := 0.0) -> void:
	var origin := player.global_position
	var active: bool = player.controls_enabled and not player.is_dead and not is_level_complete and pending_interaction.is_empty()
	var terminal_open: bool = terminal_gate.get_meta("is_open", false)
	var terminal_access = terminal.get_node("InteractionMarker")
	var terminal_available := terminal_open and not terminal_activated
	terminal_access.visible = terminal_available
	var terminal_selected: bool = active and terminal_available and nearest_interactable == terminal
	terminal_access.update_approach(origin, terminal_selected, delta)
	var terminal_visual = terminal.get_node("FacilityVisual")
	terminal_visual.z_index = 0 if origin.y > terminal_visual.global_position.y else 6
	terminal_visual.set_status(terminal_open, active and terminal_access.nearby, terminal_activated)

	var selected_prompt := ""
	for obj in interactables:
		if not is_instance_valid(obj):
			continue
		if obj.has_meta("is_door"):
			obj.get_node("FacilityVisual").z_index = 0 if origin.y > obj.global_position.y else 5
		if obj.get_script() != POINT_SCRIPT:
			continue
		var selected: bool = active and obj == nearest_interactable
		obj.update_approach(origin, selected, delta)
		if obj.interaction_id == &"pulse_blueprint":
			_update_blueprint_response(active and obj.nearby, delta)
		if obj.prompt_ready:
			selected_prompt = _point_prompt(obj.interaction_id)

	if terminal_access.prompt_ready:
		selected_prompt = _terminal_prompt()
	if active and selected_prompt.is_empty() and nearest_interactable == null and not terminal_open:
		if origin.distance_to(terminal_gate.global_position) < 96:
			selected_prompt = "终端区域入口锁定 · 剩余 %d 台清扫者" % _remaining_cleaners()
	interact_label.text = selected_prompt
	interact_label.visible = not selected_prompt.is_empty()
	interact_bg.visible = interact_label.visible

func _update_blueprint_response(nearby: bool, delta: float) -> void:
	blueprint_response_time = blueprint_response_time + delta if nearby and not blueprint_known else 0.0
	blueprint_socket_light.visible = blueprint_response_time > 0.0 and blueprint_response_time < 0.65
	blueprint_socket_light.modulate.a = 1.0 - smoothstep(0.25, 0.65, blueprint_response_time)
	blueprint_computer.set_response(blueprint_response_time >= 0.12, blueprint_known)

## ---------- 通知系统 ----------

func _clear_monologue() -> void:
	_combat_line_timer = null
	if is_instance_valid(monologue):
		monologue.hide()
		monologue.queue_free()
	monologue = null

func _show_monologue(message: String, voice: AudioStream, seconds := 5.0, overlay: Node = null, speaker := "小一") -> Tween:
	_clear_monologue()
	# The terminal and fusion card pause the world. Their lines live on the
	# corresponding overlay so closing it also removes its caption.
	monologue = TRANSMISSION.new()
	var host := overlay if overlay != null else hud_canvas
	host.add_child(monologue)
	monologue.process_mode = Node.PROCESS_MODE_ALWAYS if overlay != null else Node.PROCESS_MODE_PAUSABLE
	monologue.present(speaker, message)
	monologue.reset_size()
	monologue.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_KEEP_SIZE, 16)
	if voice != null:
		var speech := AudioStreamPlayer.new()
		speech.name = "Speech"
		speech.stream = voice
		speech.volume_db = -2.0
		monologue.add_child(speech)
		monologue.hidden.connect(speech.stop)
		speech.play()
		seconds = maxf(seconds, voice.get_length() + 0.2)
	var timer := monologue.create_tween()
	timer.tween_interval(seconds)
	timer.tween_callback(monologue.queue_free)
	return timer

func _on_first_shot(_origin: Vector2) -> void:
	first_shot_seen = true
	_combat_line_timer = _show_monologue("哇！我的手臂真的能发射激光了！", preload("res://assets/audio/voices/xiaoyi/x70.wav"), 3.0)

func _show_hit_monologue(message: String, voice: AudioStream) -> void:
	# A single shot can trigger both the web and cleaner reactions.
	while _combat_line_timer != null and _combat_line_timer.is_running():
		await _combat_line_timer.finished
	_combat_line_timer = _show_monologue(message, voice, 3.5)


func _show_notification(text: String, duration: float = C.notify_default) -> void:
	notification_revision += 1
	var revision := notification_revision
	_display_notification(text)
	await get_tree().create_timer(duration, false).timeout
	if revision == notification_revision:
		_display_notification(idle_notification_text)

func _display_notification(text: String) -> void:
	if not is_instance_valid(notify_label) or not is_instance_valid(notify_bg):
		return
	var has_text := not text.is_empty()
	if has_text:
		notify_label.text = text
	notify_label.visible = has_text
	notify_bg.visible = has_text

func _show_blueprint_hint(item: StringName) -> void:
	_hide_blueprint_hint()
	blueprint_hint.texture = ITEMS.ITEMS[item].image
	blueprint_hint.modulate.a = 0.78
	blueprint_hint.show()
	blueprint_hint_tween = create_tween()
	blueprint_hint_tween.tween_interval(1.5)
	blueprint_hint_tween.tween_property(blueprint_hint, "modulate:a", 0.0, 0.65).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	blueprint_hint_tween.tween_callback(blueprint_hint.hide)

func _hide_blueprint_hint() -> void:
	if blueprint_hint_tween != null:
		blueprint_hint_tween.kill()
		blueprint_hint_tween = null
	blueprint_hint.hide()

## ---------- 标记生成系统 ----------

func _spawn_from_markers() -> void:
	var markers := map.get_node_or_null("Markers")
	if markers == null:
		push_error("AbdomenLevel: 找不到 Markers 节点")
		return
	for marker in markers.get_children():
		if marker is Marker2D:
			await _match_marker(marker)

func _match_marker(marker: Marker2D) -> void:
	var otype: String = marker.object_type
	var pos: Vector2 = marker.global_position
	match otype:
		"spawn":
			if player == null:
				player = PLAYER_SCENE.instantiate()
				player.set_script(preload("res://scenes/player/xiaoyi_journey_player.gd"))
				player.global_position = pos
				player.pulse_gun_equipped = false
				add_child(player)
		"weapon":
			if marker.content_id == "pulse_gun":
				marker.global_position = _weapon_display_position()
				marker.hide()
				weapon_pickup = _add_weapon_pickup(marker.global_position, marker.content_id)
		"cleaner":
			var cleaner := CLEANER_SCENE.instantiate()
			var id := StringName(marker.object_id)
			cleaner.set_script(EXIT_CLEANER if id in EXIT_CLEANER_IDS else WEB_CLEANER)
			cleaner.persistent_projectiles = true
			cleaner.global_position = pos
			cleaner.entity_id = id
			cleaner.name = marker.object_id
			add_child(cleaner)
			cleaner.get_node("Facing/Body").hide()
			var cleaner_model := preload("res://tests/manual/b_combat/web_cleaner_visual.gd").new()
			cleaner_model.name = "CleanerModel"
			cleaner_model.match_hurtbox = true
			cleaner_model.hide()
			cleaner.add_child(cleaner_model)
			while not cleaner_model.preparation_complete: await get_tree().process_frame
			cleaner_model.show()
			marker.hide()
			enemies.append(cleaner)
			if id == &"abdomen_cleaner_01":
				first_cleaner = cleaner
			if cleaner is EXIT_CLEANER:
				exit_cleaners.append(cleaner)
			total_enemies += 1
		"sentry":
			var sentry := SENTRY_SCENE.instantiate()
			sentry.set_script(preload("res://tests/manual/b_combat/floating_sentry.gd"))
			sentry.alternating_attacks = true
			sentry.screen_detection = true
			sentry.persistent_projectiles = true
			sentry.global_position = pos
			sentry.entity_id = StringName(marker.object_id)
			sentry.name = marker.object_id
			add_child(sentry)
			enemies.append(sentry)
			total_enemies += 1
		"terminal":
			terminal = _add_terminal(pos, marker.object_id, marker.linked_ids)
		"door":
			_add_door(pos, marker.object_id)
		"exit":
			var is_final: bool = marker.target_room_id == "p1_landing_01"
			var exit_node := _add_exit(pos, marker.object_id, marker.target_room_id, is_final)
			if is_final:
				final_exit = exit_node

## ---------- 运行时对象工厂 ----------

func _weapon_display_position() -> Vector2:
	var rack = map.get_node("Walls/GunRackBase")
	return rack.to_global(rack.size * 0.5)

func _add_weapon_pickup(_pos: Vector2, _weapon_id: String) -> Node:
	var rack = map.get_node("Walls/GunRackBase")
	return _add_story_point(&"pulse_blueprint", rack.to_global(Vector2(rack.size.x * 0.5, rack.size.y + 16)))

func _add_terminal(pos: Vector2, term_id: String, linked: Array) -> Node:
	var area := Area2D.new()
	area.name = "Terminal_" + term_id
	area.position = pos
	area.collision_layer = 64
	area.collision_mask = 2
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 20.0
	shape.shape = circle
	area.add_child(shape)
	var visual := preload("res://scenes/gameplay/exit_terminal_visual.gd").new()
	visual.name = "FacilityVisual"
	visual.position = Vector2(0, -63)
	visual.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	area.add_child(visual)
	var cabinet := StaticBody2D.new()
	cabinet.name = "TerminalCabinet"
	# The player collider is at the feet. Reserve the projected head clearance
	# in front of the wall-mounted casing as part of its solid footprint.
	cabinet.position = visual.position + Vector2(0, 21)
	cabinet.collision_layer = 1
	cabinet.collision_mask = 0
	var cabinet_shape := CollisionShape2D.new()
	var casing := RectangleShape2D.new()
	casing.size = Vector2(112, 78)
	cabinet_shape.shape = casing
	cabinet.add_child(cabinet_shape)
	area.add_child(cabinet)
	var platform := EXIT_TERMINAL_PLATFORM.new()
	platform.name = "ExitTerminalSteps"
	map.add_child(platform)
	platform.global_position = interactables_parent.to_global(pos)
	# Presentation only: the Area2D remains the sole terminal interaction target.
	var marker := POINT_SCRIPT.new()
	marker.name = "InteractionMarker"
	area.add_child(marker)
	marker.hide()
	area.set_meta("terminal_id", term_id)
	area.set_meta("linked_ids", linked)
	area.set_meta("is_terminal", true)
	area.set_meta("activated", false)
	interactables_parent.add_child(area)
	marker.z_index = 7
	interactables.append(area)
	return area

func _add_door(pos: Vector2, door_id: String) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.name = "Door_" + door_id
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(64, 32)
	shape.shape = rect
	body.add_child(shape)
	var visual := FACILITY_SCRIPT.new()
	visual.name = "FacilityVisual"
	visual.dimensions = rect.size
	body.add_child(visual)
	body.set_meta("door_id", door_id)
	body.set_meta("is_open", false)
	body.set_meta("is_door", true)
	interactables_parent.add_child(body)
	interactables.append(body)
	return body

func _add_exit(pos: Vector2, exit_id: String, target_room: String, is_final: bool = false) -> Node:
	var area := Area2D.new()
	area.name = "Exit_" + exit_id
	area.position = pos
	area.collision_layer = 0
	area.collision_mask = 2
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(64, 32)
	shape.shape = rect
	area.add_child(shape)
	area.set_meta("exit_id", exit_id)
	area.set_meta("target_room", target_room)
	area.set_meta("is_exit", true)
	area.set_meta("is_final_exit", is_final)
	area.body_entered.connect(func(body): _on_exit_entered(body, exit_id))
	interactables_parent.add_child(area)
	return area

## ---------- 配置 ----------

func _configure_player() -> void:
	if player == null:
		push_error("AbdomenLevel: 未生成玩家")
		return
	var map_bounds: Rect2 = map.get_meta("map_bounds", Rect2(128, 32, 1120, 2688))
	player.get_node("Facing/Body").hide()
	player.get_node("Facing/DirectionIndicator").hide()
	robot_visual = preload("res://tests/manual/b_combat/xiaoyi_scatter_pose_visual.gd").new()
	robot_visual.name = "XiaoyiCombatVisual"
	robot_visual.relaxed_walk_arms = true
	robot_visual.dynamic_walk_preview = true
	robot_visual.dust_color = Color(0.48,0.48,0.48,0.65)
	robot_visual.display_height = 60.0
	robot_visual.sparks_enabled = false
	robot_visual.enhanced_gait = true
	robot_visual.face_firing_beam = true
	robot_visual.hide()
	player.get_node("Facing").add_child(robot_visual)
	while not robot_visual.preparation_complete: await get_tree().process_frame
	robot_visual.show()
	blueprint_socket_light = Polygon2D.new()
	blueprint_socket_light.polygon = PackedVector2Array([Vector2(-2, -1), Vector2(2, -1), Vector2(2, 1), Vector2(-2, 1)])
	blueprint_socket_light.position = Vector2(0, -22)
	blueprint_socket_light.color = Color("a5dfcb")
	blueprint_socket_light.z_index = 7
	blueprint_socket_light.hide()
	robot_visual.add_child(blueprint_socket_light)
	var hurtbox := preload("res://tests/manual/b_combat/player_model_hurtbox.gd").new()
	hurtbox.name = "PlayerModelHurtbox"
	player.add_child(hurtbox)
	player.pulse_gun.configure_space(map_bounds, _enemy_visible_query)
	player.died.connect(_on_player_died)

func _configure_enemies() -> void:
	for enemy in enemies:
		if enemy.has_method("configure"):
			if enemy is StaticBody2D:
				enemy.configure(player, _sentry_visible_query, bullets_parent)
			else:
				enemy.configure(player, _cleaner_visible_query, _in_protocol_query)
				var warning_audio := AudioStreamPlayer2D.new()
				warning_audio.name = "MeleeWarningAudio"
				warning_audio.stream = CLEANER_WARNING_AUDIO
				warning_audio.max_distance = 320.0
				enemy.add_child(warning_audio)
				enemy.melee_warning_changed.connect(func(active: bool):
					if active:
						warning_audio.play()
					else:
						warning_audio.stop()
				)
		enemy.add_child(preload("res://scenes/gameplay/journey_enemy_audio.gd").new())
		enemy.died.connect(_on_enemy_died)
		enemy_baselines[enemy.entity_id] = enemy.get_combat_state().duplicate(true)
	if exit_cleaners.size() == 2:
		var machine: Node2D = map.get_node("Walls/ExitMachine")
		var passage: Node2D = map.get_node("Floors/UpperPassage")
		var retreat_point := passage.to_global(Vector2(passage.size.x * 0.5, 56.0))
		exit_cleaners[0].configure_pair(exit_cleaners[1], machine, retreat_point)
		exit_cleaners[1].configure_pair(exit_cleaners[0], machine, retreat_point)

func _update_exit_encounter() -> void:
	if not entry_ready or not player.controls_enabled or exit_cleaners.size() != 2:
		return
	var inside := Geometry2D.is_point_in_polygon(exit_combat_zone.to_local(player.global_position), exit_combat_zone.polygon)
	if exit_encounter_active:
		if not inside and not Geometry2D.is_point_in_polygon(exit_approach_zone.to_local(player.global_position), exit_approach_zone.polygon):
			_reset_exit_encounter()
	elif inside:
		var west := exit_cleaners[0]
		var east := exit_cleaners[1]
		var west_covers := west.global_position.distance_squared_to(player.global_position) >= east.global_position.distance_squared_to(player.global_position)
		west.engage(west_covers)
		east.engage(not west_covers)
		exit_encounter_active = true

func _reset_exit_encounter() -> void:
	exit_encounter_active = false
	for cleaner in exit_cleaners:
		cleaner.disengage()

func _configure_camera() -> void:
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 8.0
	var bounds: Rect2 = map.get_meta("map_bounds", Rect2())
	camera.limit_left = int(bounds.position.x) - 64
	camera.limit_top = int(bounds.position.y) - 64
	camera.limit_right = int(bounds.end.x) + 64
	camera.limit_bottom = int(bounds.end.y) + 64
	camera.make_current()

## ---------- 交互系统 ----------

func _update_interaction() -> void:
	nearest_interactable = null
	if player == null or not player.controls_enabled or player.is_dead or get_tree().paused:
		return
	var nearest_dist: float = C.interaction_range
	for obj in interactables:
		if not is_instance_valid(obj):
			continue
		if not obj.has_meta("is_terminal") and obj.get_script() != POINT_SCRIPT:
			continue
		var point = obj
		if obj == terminal:
			if terminal_activated or not terminal_gate.get_meta("is_open", false):
				continue
			point = terminal.get_node("InteractionMarker")
		if point.can_interact_from(player.global_position, nearest_dist):
			nearest_interactable = obj
			nearest_dist = player.global_position.distance_to(point.global_position)

func _remaining_cleaners() -> int:
	var count := 0
	for enemy in enemies:
		if is_instance_valid(enemy) and enemy.is_in_group("cleaners"):
			if enemy.get_combat_state().alive:
				count += 1
	return count

func _terminal_prompt() -> String:
	var remaining := _remaining_cleaners()
	if terminal_activated:
		return "终端已激活 · 出口门已开启"
	return "终端锁定 · 剩余 %d 台清扫者" % remaining if remaining > 0 else (("[" + INPUT_BINDINGS.action_label(&"interact") + "] 接入终端") if terminal.get_node("FacilityVisual").powered else ("[" + INPUT_BINDINGS.action_label(&"interact") + "] 拉下电闸"))

func _try_interact() -> void:
	if player.is_dead or get_tree().paused:
		return
	_update_interaction()
	if nearest_interactable == null:
		return
	if nearest_interactable.get_script() == POINT_SCRIPT:
		if ducts.has(nearest_interactable.interaction_id):
			_request_duct(nearest_interactable.interaction_id)
		else:
			_request_story(nearest_interactable.interaction_id)
		return
	if nearest_interactable.has_meta("is_terminal") and not nearest_interactable.get_meta("activated"):
		if _remaining_cleaners() > 0:
			_show_notification(_terminal_prompt(), 1.5)
			return
		var console = terminal.get_node("FacilityVisual")
		if not console.powered:
			console.set_power(true)
			_position_terminal_marker()
			_update_interaction()
			_update_world_prompts()
			_play_mechanical(TERMINAL_POWER_AUDIO, terminal.global_position, -3.0)
			return
		_request_terminal_code()

func _position_terminal_marker() -> void:
	var console = terminal.get_node("FacilityVisual")
	var marker = terminal.get_node("InteractionMarker")
	var control: Vector2 = console.position + console.active_control_center()
	# Draw on the control while measuring reach and occlusion from the open landing.
	marker.position = Vector2(control.x, 18)
	marker.cue_offset = control - marker.position
	marker.queue_redraw()

func _terminal_access_position() -> Vector2:
	return terminal.get_node("InteractionMarker").global_position

func _can_use_terminal() -> bool:
	if player.is_dead or terminal_activated or _remaining_cleaners() > 0 or not terminal_gate.get_meta("is_open", false):
		return false
	return (terminal.get_node("FacilityVisual").powered
		and terminal.get_node("InteractionMarker").can_interact_from(player.global_position, C.interaction_range))

func _request_terminal_code() -> void:
	if not pending_interaction.is_empty() or not _can_use_terminal():
		return
	interaction_token += 1
	pending_interaction = TERMINAL_REQUEST
	get_tree().paused = true
	var subtitles: Array[String] = ["终端：已通电。", "终端：请输入四位维护口令。"]
	var cues: Array[AudioStream] = [TERMINAL_POWER_AUDIO, MODULE_SEAT_AUDIO]
	abdomen_voice.present(interaction_token, subtitles, TERMINAL_INTRO_ART, "输入口令", 11, cues)

func _finish_illustrated_interaction(token: int, completed: bool) -> void:
	if token == interaction_token and pending_interaction == TERMINAL_REQUEST and completed and not terminal_activated:
		abdomen_voice.dismiss()
		_present_terminal_input.call_deferred(token)
		return
	finish_interaction(token, completed)

func _present_terminal_input(token: int) -> void:
	if token != interaction_token or pending_interaction != TERMINAL_REQUEST or terminal_activated:
		return
	# Functional input belongs to C; D's story presenter never grants authorization.
	interaction_sheet.present(token, {
		"title": "EXIT MAINTENANCE", "category": "BL / SERVICE CONSOLE",
		"summary": "POWER: ONLINE\nEXIT LOCK: ENGAGED\nAUTH: ENTER 4-DIGIT ACCESS CODE",
		"code_hint": "口令前段在图纸台，后段在小制造室的操作台。\n按 Esc 退出终端，可回去查看记录。",
		"confirm": "Enter", "input_mode": "terminal_code", "center_card": true})
	if not workshop_seen and not missing_code_hint_seen:
		missing_code_hint_seen = true
		_show_monologue("还差后面两位……是不是还有什么记录没找到？", preload("res://assets/audio/voices/xiaoyi/x71.wav"), 5.0, interaction_sheet.overlay)

func _submit_terminal_code(token: int, code: String) -> void:
	if token != interaction_token or pending_interaction != TERMINAL_REQUEST or terminal_activated:
		return
	if not _can_use_terminal():
		finish_interaction(token, false)
		return
	if code.length() != 4 or not code.is_valid_int() or code != TERMINAL_CODE:
		interaction_sheet.show_code_error(token)
		if not wrong_code_hint_seen:
			wrong_code_hint_seen = true
			_show_monologue("不对吗？让我再想想……", preload("res://assets/audio/voices/xiaoyi/x72.wav"), 3.0, interaction_sheet.overlay)
		return
	terminal.set_meta("activated", true)
	terminal_activated = true
	terminal.get_node("InteractionMarker").hide()
	for door_id in terminal.get_meta("linked_ids", []):
		_open_door(door_id, 0.12)
	for child in terminal.get_children():
		if child is Polygon2D:
			child.color = Color(0.5, 0.5, 0.5, 0.5)
	terminal_unlock_audio.play()
	game_menus.unlock_achievement("first_terminal")
	current_objective = Objective.REACH_EXIT
	finish_interaction(token, true)
	_display_notification("")
	_show_monologue("门开了。", preload("res://assets/audio/voices/xiaoyi/x73.wav"), 2.4)

func _open_door(door_id: String, unlock_delay: float = 0.0) -> void:
	for obj in interactables:
		if not is_instance_valid(obj):
			continue
		if obj.has_meta("door_id") and obj.get_meta("door_id") == door_id:
			obj.set_meta("is_open", true)
			obj.collision_layer = 0
			_door_flash_animation(obj, unlock_delay)

func _door_flash_animation(door: Node, unlock_delay: float = 0.0) -> void:
	var visual = door.get_node("FacilityVisual")
	visual.set_status(true)
	var tween := create_tween()
	door_tweens.append(tween)
	if unlock_delay > 0.0:
		tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tween.tween_interval(unlock_delay)
	tween.tween_property(visual, "open_amount", 1.0, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

## ---------- 事件回调 ----------

func _on_exit_entered(body: Node, exit_id: String) -> void:
	if body.has_method("get_damage_receiver"):
		body = body.get_damage_receiver()
	if body != player or player.is_dead or get_tree().paused or is_level_complete or exit_retry_blocked:
		return
	for obj in interactables_parent.get_children():
		if obj.has_meta("exit_id") and obj.get_meta("exit_id") == exit_id:
			var exit_shape: CollisionShape2D = obj.get_child(0)
			if not exit_shape.shape.get_rect().has_point(exit_shape.to_local(player.global_position)):
				return
			if obj.get_meta("is_final_exit", false) and terminal_activated:
				is_level_complete = true
				game_menus.unlock_achievement("first_exit")
				_show_level_complete()
			break

func _on_player_died() -> void:
	_update_hp_bar()
	game_menus.show_death(_has_active_checkpoint())

func _on_enemy_died(entity_id: StringName) -> void:
	if not first_cleaner_hint_seen and is_instance_valid(first_cleaner) and entity_id == first_cleaner.entity_id:
		first_cleaner_hint_seen = true
		_show_hit_monologue("呼……吓我一跳！还好这只手臂挺管用的。", preload("res://assets/audio/voices/xiaoyi/x74.wav"))
	dead_enemies += 1
	if _remaining_cleaners() == 0:
		_open_door("p1_terminal_access_gate")
	var remaining: int = total_enemies - dead_enemies
	if remaining <= 0:
		game_menus.unlock_achievement("first_clear")
		if not room_damage_taken:
			game_menus.unlock_achievement("clean_clear")
	if remaining <= 0 and current_objective == Objective.KILL_ENEMIES:
		current_objective = Objective.ACTIVATE_TERMINAL
		_show_notification(C.t_all_enemies_down, 2.5)
		if entity_id == &"parallel_cleaner": # Boss victory has a full voiced line.
			return
		var signal_tone := AudioStreamPlayer.new()
		signal_tone.stream = preload("res://assets/audio/voices/deity/calm.wav")
		signal_tone.volume_db = -6.0
		add_child(signal_tone)
		signal_tone.finished.connect(signal_tone.queue_free)
		signal_tone.play()

## ---------- 查询函数 ----------

func _enemy_visible_query(enemy: Node) -> bool:
	var bounds: Rect2 = map.get_meta("map_bounds", Rect2())
	return bounds.has_point(enemy.global_position)

func _sentry_visible_query(enemy: Node) -> bool:
	return enemy.is_model_on_screen()

func _cleaner_visible_query(enemy: Node) -> bool:
	if enemy is EXIT_CLEANER:
		return enemy.engaged
	return enemy.is_on_screen()

func _in_protocol_query() -> bool:
	return player.has_protocol

## ---------- 关卡完成 / 重试 ----------

func _show_level_complete() -> void:
	var previously_cleared := first_level_cleared
	first_level_cleared = true
	if not journey_save_path.is_empty() and _save_journey() != OK:
		first_level_cleared = previously_cleared
		is_level_complete = false
		exit_retry_blocked = true
		return
	player.controls_enabled = false
	player.velocity = Vector2.ZERO
	player.pulse_gun.cancel()
	get_tree().set_meta("spine_entry", {"health": player.health, "path": journey_save_path})
	var transition := preload("res://scenes/ui/intro_cutscene/level_transition.gd").new()
	transition.cancelled.connect(func():
		is_level_complete = false
		exit_retry_blocked = true
		first_level_cleared = previously_cleared
		get_tree().remove_meta("spine_entry")
		player.controls_enabled = true)
	get_tree().root.add_child(transition)

func _fade_to_black() -> ColorRect:
	var canvas := CanvasLayer.new()
	canvas.layer = 100
	add_child(canvas)
	var rect := ColorRect.new()
	rect.color = Color(0, 0, 0, 0)
	rect.anchors_preset = Control.PRESET_FULL_RECT
	canvas.add_child(rect)
	var tween := create_tween()
	tween.tween_property(rect, "color:a", 1.0, C.fade_duration)
	await tween.finished
	return rect

func _play_mechanical(stream: AudioStream, position: Vector2, volume_db: float = -4.0, distance: float = 320.0, during_pause: bool = false) -> AudioStreamPlayer2D:
	var audio := AudioStreamPlayer2D.new()
	audio.stream = stream
	audio.volume_db = volume_db
	audio.max_distance = distance
	if during_pause:
		audio.process_mode = Node.PROCESS_MODE_ALWAYS
	mechanical_audio.add_child(audio)
	audio.global_position = position
	audio.finished.connect(audio.queue_free)
	audio.play()
	return audio

func _retry_level() -> void:
	_clear_monologue()
	player_hurt_audio.stop()
	terminal_unlock_audio.stop()
	var retry_after_death: bool = player.is_dead
	if not pending_interaction.is_empty():
		finish_interaction(interaction_token, false)
	for audio in mechanical_audio.get_children():
		audio.stop()
		audio.queue_free()
	var environment := map.get_node_or_null("Environment")
	if environment != null and environment.has_method("reset_breakable_webs"):
		environment.reset_breakable_webs()
	for tween in door_tweens:
		tween.kill()
	door_tweens.clear()
	for bullet in bullets_parent.get_children():
		bullet.queue_free()
	player.restore_player(_retry_spawn(), player.max_health, ["pulse_gun"] if pulse_learned else [])
	robot_visual.trail.clear()
	current_objective = Objective.KILL_ENEMIES if pulse_learned else (Objective.CRAFT_ARM if blueprint_known else Objective.GET_WEAPON)
	terminal_activated = false
	if is_instance_valid(terminal):
		terminal.set_meta("activated", false)
		terminal.get_node("FacilityVisual").set_power(false)
		_position_terminal_marker()
		for child in terminal.get_children():
			if child is Polygon2D:
				child.color = Color(0.2, 0.8, 0.4, 0.7)
	for obj in interactables:
		if is_instance_valid(obj) and obj != pulse_assembly_gate and obj.has_meta("is_door"):
			obj.set_meta("is_open", false)
			obj.collision_layer = 1
			var visual = obj.get_node("FacilityVisual")
			visual.set_status(false)
			visual.open_amount = 0.0
	_sync_pulse_assembly_gate()
	dead_enemies = 0
	_reset_exit_encounter()
	_show_notification(C.t_retry, 2.0)
	for enemy in enemies:
		if not is_instance_valid(enemy):
			continue
		if enemy.has_method("get_combat_state") and enemy.has_method("restore_combat_state"):
			enemy.restore_combat_state(_retry_enemy_state(enemy))
			if enemy.health <= 0:
				dead_enemies += 1
	camera.global_position = player.global_position
	camera.reset_smoothing()
	nearest_interactable = null
	game_menus.close_and_resume()
	_update_hud()
	room_damage_taken = false
	achievement_last_health = player.health
	_refresh_web_achievement()
	if retry_after_death:
		game_menus.unlock_achievement("first_retry")

func _retry_spawn() -> Vector2:
	return checkpoint_beacons[last_checkpoint_id].global_position if _has_active_checkpoint() else _find_spawn_position()

func _retry_enemy_state(enemy: Node) -> Dictionary:
	return enemy_baselines[enemy.entity_id].duplicate(true)

func _find_spawn_position() -> Vector2:
	var markers := map.get_node_or_null("Markers")
	if markers == null:
		return Vector2.ZERO
	for marker in markers.get_children():
		if marker is Marker2D and marker.object_type == "spawn":
			return marker.global_position
	return Vector2.ZERO

func _inventory_items() -> Array[StringName]:
	# Journey flags retain blueprint knowledge for re-reading and the terminal clue.
	var items: Array[StringName] = []
	if blueprint_known and not pulse_learned:
		items.append(ITEMS.LASER_BLUEPRINT)
	return items

func _toggle_inventory() -> bool:
	if not entry_ready or is_level_complete or player.is_dead or not player.controls_enabled:
		return false
	if inventory_panel.visible:
		inventory_panel.dismiss()
		return true
	if get_tree().paused:
		return false
	_prepare_item_modal()
	inventory_panel.present(_inventory_items())
	return true

func _prepare_item_modal() -> void:
	player.pulse_gun.cancel()
	player.velocity = Vector2.ZERO
	interact_bg.hide()
	_hide_blueprint_hint()

func _request_blueprint_submission(item: StringName) -> void:
	if not _inventory_items().has(item):
		UI_FX.reject(self)
		if item == ITEMS.LASER_BLUEPRINT:
			_show_monologue("咦？这里好像可以放一张图纸……去附近找找看吧！", preload("res://assets/audio/voices/xiaoyi/x75.wav"))
		else:
			_show_notification("这台设备似乎还在等待一份图纸。")
		_show_blueprint_hint(item)
		return
	_prepare_item_modal()
	blueprint_submission.present(item)

func _toggle_pause() -> void:
	if is_instance_valid(item_acquisition) and item_acquisition.visible:
		item_acquisition.dismiss()
		return
	if is_instance_valid(blueprint_submission) and blueprint_submission.visible:
		blueprint_submission.dismiss()
		return
	if is_instance_valid(inventory_panel) and inventory_panel.visible:
		inventory_panel.dismiss()
		return
	if not pending_interaction.is_empty():
		finish_interaction(interaction_token, false)
		return
	if not is_level_complete and is_instance_valid(game_menus):
		game_menus.toggle_pause()

## ---------- C interaction contract for D ----------

func _add_story_point(id: StringName, pos: Vector2) -> Node2D:
	var point := POINT_SCRIPT.new()
	point.name = String(id)
	point.interaction_id = id
	point.position = pos
	interactables_parent.add_child(point)
	interactables.append(point)
	interaction_points[id] = point
	return point

func _setup_story_points() -> void:
	_add_story_point(VOICE_POINT, entry_grate.to_global(entry_grate.size * 0.5))
	map.get_node("Environment/FloorDecals/EntryTread").hide()
	var base = map.get_node("Walls/AssemblyBase")
	_add_story_point(&"pulse_workbench", base.to_global(Vector2(base.size.x * 0.5, base.size.y + 16)))
	var bench = map.get_node("Walls/WorkshopBench")
	var record_offset := Vector2(bench.size.x * 0.5, bench.size.y + 16)
	_add_story_point(&"workshop_origin", bench.to_global(record_offset))

func _point_prompt(id: StringName) -> String:
	if ducts.has(id):
		return ("[" + INPUT_BINDINGS.action_label(&"interact") + "] 打开管道 · ") + ducts[id].title if unlocked_ducts.has(id) else ("[" + INPUT_BINDINGS.action_label(&"interact") + "] 解锁管道 · ") + ducts[id].title
	match id:
		VOICE_POINT:
			return ("[" + INPUT_BINDINGS.action_label(&"interact") + "] 听一听")
		&"pulse_blueprint":
			return ("[" + INPUT_BINDINGS.action_label(&"interact") + "] 重看图纸") if blueprint_known else ("[" + INPUT_BINDINGS.action_label(&"interact") + "] 查看图纸")
		&"pulse_workbench":
			if pulse_learned:
				return "脉冲机械臂已制造完成"
			return ("[" + INPUT_BINDINGS.action_label(&"interact") + "] 接入制造台") if blueprint_known else ("[" + INPUT_BINDINGS.action_label(&"interact") + "] 查看制造台")
		&"workshop_origin":
			return ("[" + INPUT_BINDINGS.action_label(&"interact") + "] 查看操作台记录") if not workshop_seen else ("[" + INPUT_BINDINGS.action_label(&"interact") + "] 重读操作台记录")
	return ""

func get_interaction_state() -> Dictionary:
	return {"blueprint_known": blueprint_known, "pulse_learned": pulse_learned,
		"workshop_seen": workshop_seen, "terminal_activated": terminal_activated,
		"terminal_clues": terminal_clues.duplicate()}

func _request_story(id: StringName) -> void:
	if not pending_interaction.is_empty() or not interaction_points.has(id):
		return
	if id == VOICE_POINT:
		_start_abdomen_voice()
		return
	if id == &"pulse_workbench":
		if pulse_learned:
			_show_notification("脉冲模块已经装配完成。")
		else:
			_request_blueprint_submission(ITEMS.LASER_BLUEPRINT)
		return
	_begin_story_dialogue(id)

func _on_blueprint_submitted(item: StringName) -> void:
	if item == ITEMS.LASER_BLUEPRINT and _inventory_items().has(item) and pending_interaction.is_empty():
		_clear_monologue()
		_begin_story_dialogue(&"pulse_workbench")

func _begin_story_dialogue(id: StringName) -> void:
	var payloads := {
		&"pulse_blueprint": {"title": "图纸台的通讯", "summary": "", "confirm": "接入图纸", "category": "通讯", "blueprint_preview": PULSE_BLUEPRINT_TEXTURE, "dialogue": [
			{"speaker": "小一", "text": "这上面画的……是我的手臂？"},
			{"speaker": "神明", "text": "是我为你预留的战斗模块。只是，还没来得及替你装上。"},
			{"speaker": "神明", "text": "你醒来时，左手边有一台制造设备。带着这份图纸回去，它能帮你完成装配。"},
			{"speaker": "小一", "text": "我记得那台机器。我去试试。"},
			{"speaker": "小一", "text": "图纸页脚还有一行字：维护口令前段，04。"},
			{"speaker": "神明", "text": "我把它拆开留在了不同的记录里。那些旧设备，仍然认得这个口令。"}]},
		&"pulse_workbench": {"title": "接入制造台", "summary": "", "confirm": "完成装配", "category": "通讯", "dialogue": [
			{"speaker": "小一", "text": "图纸和接口对上了。"},
			{"speaker": "神明", "text": "把模块接入左臂。它会先蓄力，再释放一道脉冲。"},
			{"speaker": "神明", "text": "按住攻击键蓄力，松开就射。蓄满也会自动发射。前面有维护单元，小心些。"}]},
		&"workshop_origin": {"title": "操作台的记录", "summary": "", "confirm": "结束通话", "category": "通讯", "dialogue": [
			{"speaker": "小一", "text": "这里的接口，和我身上的一样。"},
			{"speaker": "神明", "text": "这里……就是我制造你的地方。"},
			{"speaker": "小一", "text": "记录末尾写着：维护口令后段，17。原来，这些记录也是留给我的。"}]},
	}
	pending_interaction = id
	interaction_token += 1
	var payload: Dictionary = payloads[id].duplicate(true)
	payload["state"] = get_interaction_state()
	payload["replay"] = (id == &"pulse_blueprint" and blueprint_known) or (id == &"workshop_origin" and workshop_seen)
	get_tree().paused = true
	if id == &"pulse_workbench":
		_play_mechanical(MODULE_SEAT_AUDIO, player.global_position, -4.0, 320.0, true)
	# A connected presenter owns the whole display. No automatic success fallback.
	if not interaction_requested.get_connections().is_empty():
		interaction_requested.emit(id, payload, interaction_token)
	elif STORY_ART.has(id):
		var illustrations: Array[Texture2D] = []
		illustrations.assign(STORY_ART[id])
		var subtitles: Array[String] = []
		for line in payload.dialogue:
			subtitles.append("%s：%s" % [line.speaker, line.text])
		if id == &"pulse_blueprint":
			var reply: String = subtitles.pop_back()
			subtitles[subtitles.size() - 1] += "\n" + reply
		var first_shot := 0
		var cues: Array[AudioStream] = []
		if id == &"pulse_workbench":
			first_shot = 5
		elif id == &"workshop_origin":
			first_shot = 8
			cues = WORKSHOP_CUES
		abdomen_voice.present(interaction_token, subtitles, illustrations, payload.confirm, first_shot, cues)
	else:
		interaction_sheet.present(interaction_token, payload)

func _start_abdomen_voice() -> void:
	if not pending_interaction.is_empty():
		return
	interaction_token += 1
	pending_interaction = VOICE_POINT
	get_tree().paused = true
	abdomen_voice.present(interaction_token)

func _start_arrival_grip() -> void:
	if not pending_interaction.is_empty():
		return
	var arm := map.get_node("Environment/Decor/ArrivalExteriorArm") as Node2D
	arrival_grip_origin = player.global_position
	arrival_player_z = player.z_index
	interaction_token += 1
	pending_interaction = &"arrival_gripper"
	get_tree().paused = true
	arrival_gripper = ARRIVAL_GRIPPER.new()
	arrival_gripper.z_index = 31
	add_child(arrival_gripper)
	player.z_index = 30
	robot_visual.set_front_pose(true)
	arm.hide()
	arrival_gripper.shoulder = arrival_gripper.to_local(arm.global_position + Vector2(-16, 19))
	var socket := arrival_grip_origin + ARRIVAL_GRIPPER.SOCKET
	var parked := arm.global_position + Vector2(37, -10)
	arrival_gripper.pose(parked, 0.0)
	arrival_grip_audio = _play_mechanical(GRIPPER_EXTEND_AUDIO, arrival_grip_origin, -3.0, 320.0, true)
	arrival_grip_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	arrival_grip_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	arrival_grip_tween.tween_method(func(t: float): arrival_gripper.pose(parked.lerp(socket, t), 0.0), 0.0, 1.0, 0.65)
	arrival_grip_tween.tween_method(func(t: float): arrival_gripper.pose(socket, t), 0.0, 1.0, 0.24)
	arrival_grip_tween.tween_method(_lift_arrival_player, 0.0, 1.0, 0.65)
	arrival_grip_tween.tween_callback(func(): interaction_sheet.present(interaction_token, {
		"title": "机械臂", "category": "维护设备", "confirm": "松开",
		"summary": "", "backdrop_alpha": 0.0, "card_width": 360.0,
		"dialogue": [{"speaker": "小一", "text": "咦，我怎么被抓起来啦"}],
	}))

func _lift_arrival_player(progress: float) -> void:
	player.global_position = arrival_grip_origin + Vector2(12, -35) * progress
	arrival_gripper.pose(player.global_position + ARRIVAL_GRIPPER.SOCKET, 1.0)

func _restore_arrival_grip() -> void:
	arrival_grip_tween.kill()
	if is_instance_valid(arrival_grip_audio):
		arrival_grip_audio.stop()
		arrival_grip_audio.queue_free()
	player.global_position = arrival_grip_origin
	player.z_index = arrival_player_z
	robot_visual.set_front_pose(false)
	arrival_gripper.queue_free()
	map.get_node("Environment/Decor/ArrivalExteriorArm").show()

func _play_blueprint_transfer(token: int) -> void:
	blueprint_plug_ready = true
	blueprint_player_z = player.z_index
	player.z_index = maxi(blueprint_player_z, blueprint_computer.z_index + 1)
	robot_visual.set_front_pose(true)
	blueprint_transfer_socket = player.global_position + Vector2(16, -19)
	interaction_sheet.dismiss()
	blueprint_transfer_audio.play()
	blueprint_transfer = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	blueprint_transfer.tween_method(_draw_blueprint_transfer, 0.0, 5.0, 5.0)
	blueprint_transfer.tween_callback(func():
		blueprint_transfer_complete = true
		finish_interaction(token, true)
	)

func _draw_blueprint_transfer(seconds: float) -> void:
	blueprint_computer.show_transfer(seconds, blueprint_transfer_socket)

func finish_interaction(token: int, completed: bool) -> void:
	if token != interaction_token or pending_interaction.is_empty():
		return
	var id := pending_interaction
	var received_item: StringName
	if STORY_ART.has(id) or id == TERMINAL_REQUEST:
		abdomen_voice.dismiss()
	if id == &"pulse_blueprint":
		if not blueprint_known and blueprint_transfer == null and completed:
			_play_blueprint_transfer(token)
			return
		if blueprint_transfer != null:
			if completed and not blueprint_transfer_complete:
				return
			blueprint_transfer_audio.stop()
			blueprint_transfer.kill()
			blueprint_transfer = null
			blueprint_transfer_complete = false
		if blueprint_plug_ready:
			blueprint_plug_ready = false
			blueprint_computer.show_transfer(-1.0, blueprint_transfer_socket)
			player.z_index = blueprint_player_z
			robot_visual.set_front_pose(false)
	if id == &"arrival_gripper":
		_restore_arrival_grip()
	# A generic story-completed callback must never bypass the password check.
	if id == TERMINAL_REQUEST:
		completed = terminal_activated
	if id == &"pulse_workbench" and completed:
		completed = _inventory_items().has(ITEMS.LASER_BLUEPRINT)
		if completed:
			pulse_learned = true
			if not journey_save_path.is_empty() and _save_journey() != OK:
				pulse_learned = false
				completed = false
	pending_interaction = &""
	interaction_sheet.dismiss()
	if id == VOICE_POINT:
		abdomen_voice.dismiss()
	if id == CLEANER_INTRO_ID:
		cleaner_intro.hide()
	if ducts.has(id):
		ducts[id].visual.set_open(false)
		if completed and not unlocked_ducts.has(id):
			unlocked_ducts[id] = true
			ducts[id].visual.set_unlocked(true)
			game_menus.set_achievement_progress("duct_network", unlocked_ducts.size(), ducts.size())
			if unlocked_ducts.size() == ducts.size():
				game_menus.unlock_achievement("duct_network")
			if unlocked_ducts.size() == 1:
				_show_monologue("原来这些管道是连在一起的！以后就能抄近路啦。", preload("res://assets/audio/voices/xiaoyi/x76.wav"))
			else:
				_show_notification("管道已解锁，可与其他已解锁管道联通")
	if completed:
		if TERMINAL_CLUES.has(id):
			terminal_clues[id] = TERMINAL_CLUES[id]
		match id:
			&"pulse_blueprint":
				if not blueprint_known and not pulse_learned:
					received_item = ITEMS.LASER_BLUEPRINT
				blueprint_known = true
				if not pulse_learned:
					current_objective = Objective.CRAFT_ARM
			&"pulse_workbench":
				player.learn_pulse()
				_play_mechanical(MODULE_COMPLETE_AUDIO, player.global_position, -3.0, 320.0, true)
				game_menus.unlock_achievement("first_weapon")
				current_objective = Objective.ACTIVATE_TERMINAL if _remaining_cleaners() == 0 else Objective.KILL_ENEMIES
			&"workshop_origin":
				if not workshop_seen and blueprint_known:
					_show_monologue("原来是这样……把两段数字拼起来，就是完整的口令了！", preload("res://assets/audio/voices/xiaoyi/x77.wav"))
				workshop_seen = true
				game_menus.unlock_achievement("workshop_reader")
	# Finish this event before enabling the world again (prevents input leaking).
	if completed and id not in [&"pulse_workbench", &"arrival_gripper", VOICE_POINT, CLEANER_INTRO_ID]:
		_save_journey()
	interaction_finished.emit(token, completed)
	_resume_story.call_deferred(received_item)

func _resume_story(received_item: StringName) -> void:
	if pending_interaction.is_empty() and game_menus.page == game_menus.Page.CLOSED:
		get_tree().paused = false
		if not received_item.is_empty():
			if received_item == ITEMS.LASER_BLUEPRINT:
				_display_notification("")
				var key := INPUT_BINDINGS.action_label(INPUT_BINDINGS.INVENTORY)
				var hint := "制造台就在我醒来的地方！按 [%s] 打开背包就能看图纸啦。" % key
				item_acquisition.dismissed.connect(_show_monologue.bind(hint, preload("res://assets/audio/voices/xiaoyi/x79.wav"), 6.0), CONNECT_ONE_SHOT)
			item_acquisition.present(received_item)

func _setup_pulse_assembly_gate() -> void:
	var threshold = map.get_node("Floors/GunThreshold")
	pulse_assembly_gate = _add_door(threshold.to_global(threshold.size * 0.5), PULSE_GATE_ID)

func _update_pulse_gate_contact() -> void:
	for index in player.get_slide_collision_count():
		if player.get_slide_collision(index).get_collider() == pulse_assembly_gate:
			if not touching_pulse_gate:
				touching_pulse_gate = true
				_clear_monologue()
				_show_notification("请先到制造台装配激光装置。")
			return
	touching_pulse_gate = false

func _sync_pulse_assembly_gate(animate: bool = false) -> void:
	if pulse_learned and animate:
		_open_door(PULSE_GATE_ID)
		return
	pulse_assembly_gate.collision_layer = 0 if pulse_learned else 1
	pulse_assembly_gate.set_meta("is_open", pulse_learned)
	var visual = pulse_assembly_gate.get_node("FacilityVisual")
	visual.set_status(pulse_learned)
	visual.open_amount = 1.0 if pulse_learned else 0.0

func _setup_terminal_gate() -> void:
	_position_terminal_marker()
	var origin: Vector2 = terminal.position
	_add_door(origin + Vector2(0, 48), "p1_terminal_access_gate")
	terminal_gate = interactables[-1]
	var gate_shape: CollisionShape2D = terminal_gate.get_child(0)
	gate_shape.shape.size = Vector2(144, 16)
	terminal_gate.get_node("FacilityVisual").dimensions = Vector2(144, 16)

func _return_to_title() -> void:
	if not journey_save_path.is_empty() and _save_journey() != OK:
		return
	ENTRY_LOADING.return_home(get_tree())

## ---------- Discovered duct shortcuts ----------

func _setup_ducts() -> void:
	for config in [
		[&"duct_arrival", "ArrivalHatch", "出生区管道"],
		[&"duct_weapon", "WeaponHatch", "图纸区管道"],
		[&"duct_exit", "ExitHatch", "终端区管道"],
	]:
		var decal = map.get_node("Environment/FloorDecals/" + config[1])
		var point := POINT_SCRIPT.new()
		point.interaction_id = config[0]
		point.position = decal.to_global(decal.size * 0.5)
		point.name = String(config[0])
		interactables_parent.add_child(point)
		point.z_index = 10
		interactables.append(point)
		var visual := DUCT_VISUAL.new()
		visual.dimensions = decal.size
		visual.position = point.position
		interactables_parent.add_child(visual)
		visual.open_changed.connect(func(opened: bool):
			var stream: AudioStream = DUCT_SLIDE_AUDIO if opened else DUCT_LATCH_AUDIO
			_play_mechanical(stream, visual.global_position, -5.0, 320.0, true))
		decal.hide()
		ducts[config[0]] = {"title": config[2], "point": point, "visual": visual}

func _request_duct(id: StringName) -> void:
	if not pending_interaction.is_empty() or not ducts.has(id):
		return
	interaction_token += 1
	pending_interaction = id
	var payload := {"title": ducts[id].title, "category": "维护管道", "location": "腹腔维护通路", "replay": false,
		"summary": "解锁当前管道口后，可与其他已解锁的管道口互相传送。", "confirm": "解锁管道", "next_step": "每个管道口需要到达后单独解锁"}
	if unlocked_ducts.has(id):
		var choices: Array = []
		for target in ducts:
			if target != id and unlocked_ducts.has(target):
				choices.append({"id": target, "title": "前往 · " + ducts[target].title})
		payload["choices"] = choices
		payload["disable_confirm"] = true
		payload["confirm"] = "请选择目的地" if not choices.is_empty() else "暂无已联通的目的地"
		payload["summary"] = "选择已解锁的管道口前往。" if not choices.is_empty() else "当前管道已解锁。到达其他管道口并解锁后，即可联通。"
		payload["next_step"] = "Esc 关闭井盖并返回"
	payload["badge"] = "已解锁" if unlocked_ducts.has(id) else "未解锁"
	get_tree().paused = true
	if unlocked_ducts.has(id):
		ducts[id].visual.set_open(true)
	interaction_sheet.present(interaction_token, payload)

func _duct_landing(id: StringName) -> Variant:
	var center: Vector2 = ducts[id].point.global_position
	var exit_offset := Vector2(0, ducts[id].visual.dimensions.y * 0.5 + 12)
	var feet := player.get_node("CollisionShape2D") as CollisionShape2D
	for offset in [exit_offset, Vector2.ZERO, Vector2(36, 0), Vector2(-36, 0), Vector2(0, -36), Vector2(36, 36), Vector2(-36, 36)]:
		var candidate: Vector2 = center + offset
		var on_floor := false
		for floor_node in map.get_node("Floors").get_children():
			if Rect2(Vector2.ZERO, floor_node.size).has_point(floor_node.to_local(candidate)):
				on_floor = true
				break
		if not on_floor:
			continue
		var query := PhysicsShapeQueryParameters2D.new()
		query.shape = feet.shape
		query.transform = feet.global_transform.translated(candidate - player.global_position)
		query.collision_mask = player.collision_mask | 4
		query.exclude = [player.get_rid()]
		if player.get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty():
			return candidate
	return null

func _travel_duct(token: int, target: StringName) -> void:
	if token != interaction_token or player.is_dead or not ducts.has(pending_interaction):
		return
	if not ducts.has(target) or target == pending_interaction or not unlocked_ducts.has(pending_interaction) or not unlocked_ducts.has(target):
		return
	var destination = _duct_landing(target)
	if destination == null:
		_show_notification("目的地暂时被阻挡，请稍后再试")
		return
	player.pulse_gun.cancel()
	player.velocity = Vector2.ZERO
	player.global_position = destination
	game_menus.unlock_achievement("duct_traveler")
	camera.global_position = destination
	camera.reset_smoothing()
	finish_interaction(token, false)
	ducts[target].visual.set_open(true)
	_close_arrival_duct(target)
	_show_notification("已抵达 · " + ducts[target].title)

func _close_arrival_duct(id: StringName) -> void:
	await get_tree().create_timer(0.6, false).timeout
	if pending_interaction != id:
		ducts[id].visual.set_open(false)

## Achievement events consume actual game state; no rewards or enemy counters change.
func _setup_achievement_events() -> void:
	achievement_last_health = player.health
	player.health_changed.connect(_achievement_health_changed)
	for web in map.get_node("Environment").webs:
		web.broken_once.connect(func(broken_web: Area2D):
			_play_mechanical(WEB_BREAK_AUDIO, broken_web.global_position, -4.0, 240.0))
		# Only A's reachable placed targets, not the hundreds of background patches.
		if not web.background_region.has_area():
			achievement_webs.append(web)
			web.broken_once.connect(_on_achievement_web_broken)
	_refresh_web_achievement()
	game_menus.set_achievement_progress("duct_network", unlocked_ducts.size(), ducts.size())

func _achievement_health_changed(health: int, _maximum: int) -> void:
	if health < achievement_last_health:
		room_damage_taken = true
		player_hurt_audio.play()
	achievement_last_health = health

func _on_achievement_web_broken(_web: Area2D) -> void:
	if game_menus.unlock_achievement("first_web") and not first_level_cleared:
		_show_hit_monologue("哇！里面居然还藏着小蜘蛛！", preload("res://assets/audio/voices/xiaoyi/x78.wav"))
	_refresh_web_achievement()

func _refresh_web_achievement(allow_unlock: bool = true) -> void:
	var broken_count := 0
	for web in achievement_webs:
		if is_instance_valid(web) and web.broken:
			broken_count += 1
	game_menus.set_achievement_progress("web_sweeper", broken_count, achievement_webs.size())
	if allow_unlock and not achievement_webs.is_empty() and broken_count == achievement_webs.size():
		game_menus.unlock_achievement("web_sweeper")
