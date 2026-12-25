extends "res://tests/manual/b_combat/thorax_mainframe/combat_art/art_room.gd"
## The exploration save remains the pre-fight checkpoint until shutdown.
const JOURNEY := preload("res://scenes/gameplay/journey_save.gd")
const FLOW := preload("res://scenes/gameplay/thorax_salvage.gd")
const LOADING := preload("res://scenes/gameplay/spine_flow_loading.gd")
const HUD_NOTICE := preload("res://scenes/gameplay/spine_hud_notice.gd")
const DIALOGUE := preload("res://scenes/gameplay/thorax_boss_dialogue.gd")
const VOICES := {2: preload("res://assets/audio/voices/deity/c01.wav"), 16: FLOW.OPEN_VOICE}
var _dialogue := DIALOGUE.new()
var _door_saved := false
var _transmission := preload("res://scenes/gameplay/thorax_transmission.gd").new()
var _deity_radio := AudioStreamPlayer.new()
var _system_voice: AudioStreamPlayer
var _pending_system: AudioStreamPlayer
var transfer_payload: Dictionary
const MENUS := preload("res://scenes/gameplay/game_menus.gd")
var menus: MENUS
var checkpoint_ammo := 0
var initialized := false
var staging := false
var _boss_damaged := false
var _boss_arm_revived := false
var _last_player_health := 0
var console_cue := preload("res://scenes/gameplay/interaction_point.gd").new()


func _setup_practice_tools() -> void:
	# No practice starts, contact overlay or debug shortcuts during a journey.
	pass


# Keep the original machine announcements independent of caption changes.
func play_system_voice(voice: AudioStreamPlayer) -> void:
	_pending_system = voice
	_flush_system_voice()


func _can_overlap_protocol(id: int, voice: AudioStreamPlayer) -> bool:
	return id == DIALOGUE.REPAIR_START and voice == boss.service._voice


func _flush_system_voice() -> void:
	if _pending_system == null or (_system_voice and _system_voice.playing):
		return
	if _deity_radio.playing and not _can_overlap_protocol(_dialogue.current, _pending_system):
		return
	_system_voice = _pending_system
	_pending_system = null
	super.play_system_voice(_system_voice)


func show_intro_line(message: String, seconds := 2.4) -> void:
	# The shared practice arena also sends mechanical captions and clears them
	# when a repair opens. Only the journey's own expiry/reset may clear a line.
	if not message.is_empty() or (_dialogue.current and _encounter_started and not player.is_dead):
		return
	_transmission.hide()
	_deity_radio.stop()
	super.show_intro_line("", seconds)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if entry_ready and _encounter_started and not passage_open and is_instance_valid(boss) and boss.service != null:
		for side in boss.service.sides:
			if side is Dictionary and side.get("revived", false):
				_boss_arm_revived = true
	if not entry_ready or not _encounter_started or player.is_dead or _intro_line_left > 0.0:
		return
	_flush_system_voice()
	var id := _dialogue.advance(boss, delta, _deity_radio.playing, _door_saved)
	if id == DIALOGUE.CLEAR:
		show_intro_line("")
	elif id > 0:
		_present_line(id)


func _present_line(id: int) -> void:
	var text: String = DIALOGUE.LINES[id]
	var framed := id in [2, 16]
	super.show_intro_line(text, 0.0)
	controls.hide()
	_caption.visible = not framed
	if framed:
		var parts := text.split("：", true, 1)
		_transmission.present(parts[0], parts[1], 22 if id == 2 else 18)
	else:
		_transmission.hide()
		var banner := _caption.get_parent() as Control
		banner.anchor_top = 0.0
		banner.anchor_bottom = 0.0
		_caption.add_theme_font_size_override("font_size", 18)
		_caption.add_theme_color_override("font_color", Color("fff0ce"))
		_caption.add_theme_color_override("font_outline_color", Color("20181b"))
		_caption.add_theme_constant_override("outline_size", 4)
		_place_overhead_caption()
	_deity_radio.stop()
	var blocked := _system_voice != null and _system_voice.playing and not _can_overlap_protocol(id, _system_voice)
	if VOICES.has(id) and not blocked and DisplayServer.get_name() != "headless":
		_deity_radio.stream = VOICES[id]
		_deity_radio.volume_db = -2.0
		_deity_radio.play()


func _show_error(message: String) -> void:
	_transmission.hide()
	_deity_radio.stop()
	_caption.show()
	super.show_intro_line(message)


func _ready() -> void:
	_caption.add_theme_font_override("font", preload("res://scenes/gameplay/thorax_story_font.tres"))
	add_child(_deity_radio)
	HUD_NOTICE.top_stack($HUD).add_child(_transmission)
	var data: Dictionary = transfer_payload.get("data", {})
	checkpoint_ammo = data.get("spine_flow", {}).get("ammo", 0)
	left_bridge_ready = data.get("snapshot", {}).get("room", {}).get("thorax_twin", {}).get("phase") == "COMPLETE"
	right_bridge_ready = FLOW.phase(data) == FLOW.READY
	await super._ready()
	add_child(console_cue)
	console_cue.global_position = _console.global_position
	console_cue.z_index = 12
	_refresh_player_hud()
	$Map/Art/RightGantry.set_gantry_state(true, true)
	$Map/Art/RightBridgeCabinet.set_cabinet_state(true, true)
	$Map/Art/LeftBridgeCabinet.set_cabinet_state(true, true)
	$Map/Art/LeftIsolationChamber.set_chamber_state(true, true, true)
	initialized = true
	if staging:
		music.stop()
		return
	_bind_journey()


func _bind_journey() -> void:
	var data: Dictionary = transfer_payload.get("data", {})
	menus = MENUS.new()
	menus.recovery_player = player
	menus.bind_achievement_journey(transfer_payload.get("path", ""), data)
	add_child(menus)
	menus.retry_requested.connect(_retry)
	menus.restart_level_requested.connect(_restart_level)
	menus.title_requested.connect(_home)
	encounter_completed.connect(_enter_core)
	player_failed.connect(func(): menus.show_death(true, "重试将回到门左检修台"))
	passage_opened.connect(_on_passage_opened)
	if not player.health_changed.is_connected(_on_finale_health_changed):
		player.health_changed.connect(_on_finale_health_changed)
	_last_player_health = player.health
	var close := preload("res://scenes/gameplay/journey_window_close.gd").new()
	close.save_before_exit = _save_shutdown
	add_child(close)


func is_entry_ready() -> bool:
	return initialized


func finish_flow_transfer(_payload: Dictionary) -> bool:
	if staging:
		staging = false
		var data: Dictionary = transfer_payload.data
		checkpoint_ammo = data.get("spine_flow", {}).get("ammo", 0)
		var twin: Dictionary = data.get("snapshot", {}).get("room", {}).get("thorax_twin", {})
		set_bridges_ready(twin.get("phase") == "COMPLETE", FLOW.phase(data) == FLOW.READY)
		get_viewport().size_changed.connect(_on_viewport_resized)
		camera.make_current()
		player.pressure = checkpoint_ammo
		player.pressure_changed.emit(player.pressure)
		player.set_attack_mode(transfer_payload.get("attack_mode", player.AttackMode.LASER))
		_on_viewport_resized()
		_refresh_player_hud()
		_bind_journey()
		music.play()
	return has_required_bridges()


func on_entry_revealed() -> void:
	_boss_damaged = false
	_boss_arm_revived = false
	_last_player_health = player.health
	if boss.start_encounter(player):
		_encounter_started = true
		_refresh_hud()
		encounter_started.emit()


func reset_playtest() -> void:
	_pending_system = null
	_system_voice = null
	_door_saved = false
	_boss_damaged = false
	_boss_arm_revived = false
	_dialogue = DIALOGUE.new()
	_intro_line_left = 0.0
	super.reset_playtest()
	_last_player_health = player.health
	player.pressure = checkpoint_ammo
	player.pressure_changed.emit(player.pressure)
	player.set_attack_mode(transfer_payload.get("attack_mode", player.AttackMode.LASER))


func _pressure_capacity() -> int:
	return preload("res://scenes/gameplay/spine_flow_state.gd").SCATTER_CAPACITY


func _refresh_player_hud() -> void:
	super._refresh_player_hud()
	if _encounter_started:
		controls.hide()
	if console_cue.is_inside_tree():
		console_cue.visible = not _encounter_started and not player.is_dead and has_required_bridges()
		console_cue.set_focused(console_cue.visible and _near_console())


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.physical_keycode != KEY_P and not player.is_dead:
		super._unhandled_key_input(event)


func _toggle_pause() -> void:
	if initialized and not get_tree().root.has_node("EntryLoading"):
		menus.toggle_pause()


func _restart_level() -> void:
	FLOW.restart_chapter(self, transfer_payload.path, transfer_payload.data, menus.saved_achievement_ids())


func _retry() -> void:
	menus.close_and_resume()
	if passage_open:
		player.global_position = _console.global_position
		return
	reset_playtest()


func _on_finale_health_changed(current: int, _maximum: int) -> void:
	if _encounter_started and not passage_open and current < _last_player_health:
		_boss_damaged = true
	_last_player_health = current


func _on_passage_opened() -> void:
	if is_instance_valid(menus):
		menus.unlock_achievement("thorax_boss_clear")
		if not _boss_arm_revived:
			menus.unlock_achievement("thorax_boss_no_repair")
		if not _boss_damaged:
			menus.unlock_achievement("thorax_boss_no_hit")
	_door_saved = _save_shutdown()


func _save_shutdown() -> bool:
	if not passage_open:
		# Keep the pre-combat snapshot intact on close or return to title.
		# Persist elapsed play and the observed encounter, never a mid-attack pose.
		var checkpoint_path: String = transfer_payload.get("path", "")
		if JOURNEY.CLOCK.id_for(checkpoint_path) != 0 and initialized:
			var checkpoint := JOURNEY.read_save(checkpoint_path)
			if checkpoint.is_empty() or not checkpoint.has("snapshot"):
				return false
			checkpoint.snapshot.room.mainframe_engaged = _encounter_started
			checkpoint.achievements = menus.saved_achievement_ids()
			if JOURNEY.write_save(checkpoint_path, checkpoint, JOURNEY.THORAX) != OK:
				_show_error("存档失败，请检查磁盘空间或文件权限。")
				return false
		return true
	var data: Dictionary = transfer_payload.data
	data.thorax_flow = {"phase": FLOW.OPEN}
	data.spine_flow.ammo = player.pressure
	data.achievements = menus.saved_achievement_ids()
	data.snapshot = JOURNEY.SNAPSHOT.with_player_spawn(data.snapshot, _console.global_position)
	data.snapshot.player.health = player.health
	data.snapshot.player.selected_mode = player.selected_mode
	data.snapshot.player.attack_mode = player.selected_mode
	data.snapshot.projectiles = []
	var path: String = transfer_payload.path
	if path.is_empty() or JOURNEY.write_save(path, data, JOURNEY.THORAX) == OK:
		return true
	_show_error("存档失败，请检查磁盘空间或文件权限。")
	return false


func _home() -> void:
	if _save_shutdown():
		preload("res://scenes/ui/intro_cutscene/entry_loading.gd").return_home(get_tree())


func _enter_core() -> void:
	if not _save_shutdown():
		flow_transfer_cancelled()
		return
	var loader := LOADING.new()
	loader.name = "EntryLoading"
	loader.source = self
	loader.payload = transfer_payload
	get_tree().root.add_child(loader)
	loader.begin(JOURNEY.CORE)


func flow_transfer_cancelled() -> void:
	completed = false
	player.global_position = _console.global_position
	_show_error("核心载入失败。请重新进入核心门。")
