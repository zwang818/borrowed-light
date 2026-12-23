extends Control
## Title navigation. Only entering a journey binds the target file and starts its clock.

signal start_requested
signal archive_opened
const BUTTON_FEEDBACK := preload("res://scenes/ui/ui_button_feedback.gd")
const PREFS := preload("res://scenes/ui/user_settings.gd")
const SETTINGS_PANEL := preload("res://scenes/ui/title_screen/settings_panel.gd")
const SPINE_FLOW := preload("res://scenes/gameplay/spine_flow_state.gd")
const JOURNEY_SAVE := preload("res://scenes/gameplay/journey_save.gd")
const ARCHIVE := preload("res://scenes/gameplay/journey_archive.gd")
const CLOCK := preload("res://scenes/gameplay/journey_clock.gd")
const MENUS := preload("res://scenes/gameplay/game_menus.gd")
const SUMMARY := preload("res://scenes/gameplay/journey_summary.gd")
const DEPARTURE := preload("res://scenes/ui/title_screen/title_departure.gd")
# Direct room tests supply their own single file. The game never writes the legacy path.
@export var game_save_path := ""
var archive := ARCHIVE.new()
var archive_panel
var _latest := 0
var _rows: Array[Dictionary] = []
var _storage_error := OK
var _ready_archive := false
var _request_busy := false
@export var settings_path := PREFS.DEFAULT_PATH
var _preferences: Dictionary = {}
var _settings_panel: Control
@export_group("Presentation")
@export var design_size := Vector2(1280.0, 720.0)
@export var lamp_pulse_enabled := true
@export_range(0.0, 0.3, 0.01) var lamp_pulse_amount := 0.08
@export_range(0.1, 3.0, 0.1) var lamp_pulse_speed := 0.8
@export var robot_motion_enabled := true
@export_range(0.0, 0.04, 0.002) var robot_sway_amount := 0.012

@export_group("Scene Navigation")
@export var start_scene: PackedScene

@export_group("Audio")
@export var title_bgm: AudioStream = preload("res://assets/audio/title_bgm.wav")
@export_range(0.0, 1.0, 0.05) var title_bgm_volume := 0.35

@onready var presentation: Control = $Presentation
@onready var landscape: TextureRect = $Presentation/WorldLayers/Landscape
@onready var menu := $Presentation/Menu
@onready var lamp_glow: TextureRect = $Presentation/WorldLayers/RobotAnchor/LampGlow
@onready var robot: TextureRect = $Presentation/WorldLayers/RobotAnchor/Robot
@onready var archive_button: Button = $Presentation/WorldLayers/RobotAnchor/SaveButton
@onready var archive_caption: Label = $Presentation/WorldLayers/RobotAnchor/SaveCaption
@onready var archive_overlay: Control = $Presentation/SaveOverlay

@onready var start_button: Button = $Presentation/Menu/Buttons/StartButton
@onready var restart_button: Button = $Presentation/Menu/Buttons/RestartButton
@onready var settings_button: Button = $Presentation/Menu/Buttons/SettingsButton
@onready var quit_button: Button = $Presentation/Menu/Buttons/QuitButton
@onready var status_label: Label = $Presentation/Menu/Status


var _bgm_player := AudioStreamPlayer.new()
var _elapsed := 0.0
var _is_starting := false
var _robot_animation
var _robot_emphasis := 0.0
var _previous_focus: Button


func _ready() -> void:
	CLOCK.finish()
	_robot_animation = preload("res://scenes/ui/title_screen/xiaoyi_title_animation.gd").new()
	_robot_animation.update(robot, 0.0, robot_motion_enabled)
	resized.connect(_fit_presentation)
	start_button.pressed.connect(_on_start_pressed)
	restart_button.pressed.connect(_new_journey)
	quit_button.pressed.connect(_on_quit_pressed)
	settings_button.pressed.connect(_open_settings)
	archive_button.pressed.connect(_open_archive)
	start_button.disabled = start_scene == null
	status_label.visible = start_scene == null
	_fit_presentation()
	_init_preferences()
	_init_bgm()
	_build_settings()
	var menu_font := FontVariation.new()
	menu_font.base_font = preload("res://assets/fonts/noto_sans_sc_gameplay_ui.ttf")
	# Extra Noto Sans SC glyphs for archive and storage messages.
	menu_font.fallbacks = [
		preload("res://assets/fonts/noto_sans_sc_achievement_glyphs.ttf"),
		preload("res://scenes/ui/title_screen/archive_art/archive_glyphs.ttf"),
		preload("res://assets/fonts/noto_sans_sc_thorax_salvage.ttf"),
	]
	for control in [status_label, archive_button, archive_caption]:
		control.add_theme_font_override("font", menu_font)
	_refresh_archive()
	_setup_button_feedback()
	_focus_default()

func _setup_button_feedback() -> void:
	for control in presentation.find_children("*","Button",true,false):
		if control is OptionButton: continue
		var title_item := control == archive_button or control.get_parent() == $Presentation/Menu/Buttons
		BUTTON_FEEDBACK.attach(control,title_item)
		if title_item:
			control.mouse_entered.connect(_hover_item.bind(control))
	BUTTON_FEEDBACK.reveal(menu)

func _hover_item(button: Button) -> void:
	if not button.disabled and not _modal_open() and not _is_starting:
		button.grab_focus()

func _focus_default() -> void:
	var first := settings_button if start_button.disabled else start_button
	first.grab_focus()

func _update_navigation() -> void:
	var items: Array[Button] = []
	for button in [start_button, restart_button, settings_button, quit_button]:
		if button.visible and not button.disabled:
			items.append(button)
	for i in items.size():
		var b := items[i]
		b.focus_neighbor_top = b.get_path_to(items[i-1])
		b.focus_neighbor_bottom = b.get_path_to(items[(i+1) % items.size()])
		b.focus_neighbor_right = b.get_path_to(archive_button if not archive_button.disabled else b)
	archive_button.focus_neighbor_left = archive_button.get_path_to(items[0])

func _direct() -> bool:
	return not game_save_path.is_empty() and game_save_path != JOURNEY_SAVE.DEFAULT_PATH and CLOCK.id_for(game_save_path) == 0


func _has_seen_sky(data: Dictionary) -> bool:
	if data.get("scene") != JOURNEY_SAVE.CORE:
		return false
	var room: Dictionary = data.get("snapshot", {}).get("room", {})
	return room.get("synchronized", false) == true


func _refresh_archive() -> void:
	var data := {}
	archive_button.disabled = _direct()
	if _direct():
		data = JOURNEY_SAVE.read_save(game_save_path)
	else:
		if not _ready_archive:
			_storage_error = archive.setup()
			_ready_archive = _storage_error == OK
		_rows = archive.slots()
		_latest = archive.latest()
		if _latest > 0:
			data = _rows[_latest-1].data
	var has_save := not data.is_empty()
	menu.set_after_sync(_has_seen_sky(data))
	start_button.text = "继续旅程" if has_save else "开始旅程"
	restart_button.visible = has_save and not _direct()
	restart_button.disabled = start_scene == null
	restart_button.text = "新建旅程"
	_update_navigation()
	status_label.visible = has_save or start_scene == null
	var show_chapter := has_save
	if has_save:
		status_label.text = ("档案 %02d    " % _latest if not _direct() else "") + SUMMARY.describe(data).chapter
	if _storage_error != OK:
		show_chapter = false
		status_label.visible = true
		status_label.text = "档案初始化失败，请检查存储空间与权限"
	elif archive.migration_state in ["full","invalid"]:
		show_chapter = false
		status_label.visible = true
		status_label.text = "档位已满，旧档案已保留" if archive.migration_state == "full" else "旧档案无法读取，原文件已保留"
	menu.layout_status(show_chapter)


func _continue_journey(id := 0) -> void:
	if _is_starting: return
	var file := game_save_path
	if not _direct():
		if id == 0: id = archive.latest()
		if id not in ARCHIVE.IDS:
			_open_archive()
			return
		file = archive.path(id)
	var data := JOURNEY_SAVE.read_save(file)
	if data.is_empty() or (not _direct() and data.get("recovered",false)):
		_refresh_archive()
		if not archive_overlay.visible: _open_archive()
		return
	_is_starting = true
	if not _direct():
		MENUS.forget_journey(file)
		CLOCK.begin(get_tree(),archive,id,data,false)
	var session := {"slot_id":id,"path":file,"data":data,"resume_at_checkpoint":true}
	get_tree().set_meta("journey_session",session)
	var loading := preload("res://scenes/ui/intro_cutscene/entry_loading.gd").new()
	loading.name = "EntryLoading"
	loading.cancelled.connect(_cancel_start)
	get_tree().root.add_child(loading)
	var departure := DEPARTURE.new()
	departure.setup(self, _has_seen_sky(data))
	loading.add_child(departure)
	var destination := JOURNEY_SAVE.resume_scene(data)
	if destination not in [JOURNEY_SAVE.THORAX,JOURNEY_SAVE.CORE] and SPINE_FLOW.sanitize(data.get("spine_flow",{})).room == "workshop":
		destination = "res://scenes/gameplay/spine_workshop_visit.tscn"
	loading.begin(destination)


func _cancel_start() -> void:
	CLOCK.finish()
	_is_starting = false
	get_tree().remove_meta("journey_session")
	if archive_overlay.visible:
		_refresh_archive()
		archive_panel.refresh(_rows,_latest,archive_panel.selected_id,"读取失败，已返回档案。")


func _first_empty() -> int:
	for row in _rows:
		if row.status == "empty": return row.id
	return 0


func _new_journey() -> void:
	if _modal_open() or _is_starting or start_scene == null: return
	# Open with the first free slot selected. Occupied rows need a separate
	# confirmation. This never falls through to overwriting the current file.
	_open_archive(true)


func _init_preferences() -> void:
	_preferences = PREFS.read_preferences(settings_path)
	PREFS.apply_audio(_preferences)
	PREFS.BINDINGS.apply(_preferences.bindings)
	# Returning to the title should not undo a manual window resize.
	if not get_tree().has_meta("display_preferences_initialized"):
		get_tree().set_meta("display_preferences_initialized",true)
		if FileAccess.file_exists(settings_path): PREFS.apply_display(_preferences,get_window())

func _build_settings() -> void:
	_settings_panel = SETTINGS_PANEL.new()
	_settings_panel.save_path = settings_path
	presentation.add_child(_settings_panel)
	_settings_panel.closed.connect(func():
		_preferences = _settings_panel.values.duplicate(true)
		_restore_menu_focus())

func _open_settings() -> void:
	if _is_starting or _modal_open(): return
	_previous_focus = get_viewport().gui_get_focus_owner()
	_set_menu_focus_enabled(false)
	presentation.move_child(_settings_panel,-1)
	_settings_panel.open(_preferences)

func _init_bgm() -> void:
	add_child(_bgm_player)
	_bgm_player.bus = PREFS.MUSIC_BUS
	_bgm_player.volume_db = linear_to_db(title_bgm_volume)
	# Godot 4: loop 必须在 .import 的 edit/loop_mode 上设置，AudioStreamPlayer 本身没有 loop 属性
	_bgm_player.stream = title_bgm
	if title_bgm != null:
		_bgm_player.play()
	else:
		push_warning("Title BGM stream not assigned;  assign in scene Inspector or script.")


func _process(delta: float) -> void:
	_elapsed += delta
	var emphasized := archive_button.has_focus() and not _modal_open()
	_robot_emphasis = move_toward(_robot_emphasis, 1.0 if emphasized else 0.0, delta * 5.0)
	var pulse := sin(_elapsed * lamp_pulse_speed) * lamp_pulse_amount if lamp_pulse_enabled else 0.0
	lamp_glow.modulate.a = 0.78 + pulse + _robot_emphasis * 0.12
	_robot_animation.update(robot, _elapsed, robot_motion_enabled)
	robot.scale = Vector2.ONE * (0.68 + _robot_emphasis * 0.035)
	robot.modulate = Color(0.86, 0.84, 0.80).lerp(Color(1.09, 1.04, 0.98), _robot_emphasis)
	archive_caption.modulate.a = 0.94 + _robot_emphasis * 0.06
	menu.animate(delta, _elapsed, _robot_emphasis, pulse * 10.0)


func _input(event: InputEvent) -> void:
	if is_instance_valid(_settings_panel) and _settings_panel.visible and _settings_panel.capture_event(event):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") and _modal_open():
		if _settings_panel.visible:
			if _settings_panel.popup_visible(): return
			_settings_panel.save_and_close()
		elif archive_overlay.visible:
			archive_panel.back()
		get_viewport().set_input_as_handled()


func _modal_open() -> bool:
	return archive_overlay.visible or (is_instance_valid(_settings_panel) and _settings_panel.visible)


func _set_menu_focus_enabled(enabled: bool) -> void:
	for control in [archive_button, start_button, restart_button, settings_button, quit_button]:
		if control != null:
			control.focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE


func _restore_menu_focus() -> void:
	_set_menu_focus_enabled(true)
	if is_instance_valid(_previous_focus) and _previous_focus.is_visible_in_tree() and not _previous_focus.disabled:
		_previous_focus.grab_focus()
	else:
		_focus_default()


func _open_archive(choose_new := false) -> void:
	if _direct() or _is_starting or _modal_open(): return
	_refresh_archive()
	if not is_instance_valid(archive_panel):
		archive_panel = preload("res://scenes/ui/title_screen/archive_panel.gd").new()
		archive_overlay.add_child(archive_panel)
		archive_panel.closed.connect(_close_archive)
		archive_panel.requested.connect(_handle_request)
	_previous_focus = get_viewport().gui_get_focus_owner()
	_set_menu_focus_enabled(false)
	archive_overlay.show()
	archive_panel.open(_rows,_latest,_first_empty() if choose_new else _latest,choose_new)
	archive_opened.emit()


func _handle_request(action: String, id: int, target: int) -> void:
	if _is_starting or _request_busy or not archive_overlay.visible or id not in ARCHIVE.IDS:
		return
	if action == "copy" and (target not in ARCHIVE.IDS or target == id): return
	_request_busy = true
	var selected := target if action == "copy" else id
	var old := _rows
	_refresh_archive()
	var error := _storage_error
	var message := ""
	if old.size() != 3 or old[id-1] != _rows[id-1] or old[selected-1] != _rows[selected-1]:
		message = "档案已更新，请重新选择。"
	elif action == "continue" and _rows[id-1].status == "valid":
		_continue_journey(id)
	elif error == OK:
		match action:
			"new","restart":
				if (action == "new") == (_rows[id-1].status == "empty"):
					_start_new_journey(id)
			"copy":
				error = archive.copy_slot(id,target,_rows[target-1].status != "empty")
				message = "已复制到档案 %02d。" % target
			"delete":
				error = archive.delete_slot(id)
				message = "档案 %02d 已删除。" % id
			"recover":
				error = archive.recover(id)
				message = "已恢复档案 %02d。" % id
			_: error = ERR_INVALID_PARAMETER
		if action in ["copy","delete","recover"] and error == OK:
			MENUS.forget_journey(archive.path(selected))
	if not _is_starting:
		_refresh_archive()
		if error != OK: message = "操作失败，请检查磁盘空间与文件权限。"
		archive_panel.refresh(_rows,_latest,selected,message)
	_request_busy = false


func _close_archive() -> void:
	if _is_starting: return
	archive_overlay.hide()
	_restore_menu_focus()


func _fit_presentation() -> void:
	if design_size.x <= 0.0 or design_size.y <= 0.0:
		return
	var fit_scale := minf(size.x / design_size.x, size.y / design_size.y)
	if fit_scale <= 0.0: return
	presentation.scale = Vector2.ONE * fit_scale
	presentation.position = (size - design_size * fit_scale) * 0.5
	landscape.size = size / fit_scale
	landscape.position = (design_size - landscape.size) * 0.5
	landscape.material.set_shader_parameter("coverage", landscape.size / design_size)


@onready var _intro_scene_path := "res://scenes/ui/intro_cutscene/intro_cutscene.tscn"


func _on_start_pressed() -> void:
	if start_scene == null or _is_starting or _modal_open(): return
	_refresh_archive()
	if _direct():
		if JOURNEY_SAVE.read_save(game_save_path).is_empty(): _start_new_journey()
		else: _continue_journey()
	elif _latest:
		if _rows.any(func(row): return row.status == "valid" and row.id != _latest):
			_open_archive()
		else:
			_continue_journey(_latest)
	elif _storage_error != OK or _rows.any(func(row): return row.status != "empty"):
		_open_archive()
	else:
		_start_new_journey(_first_empty())


func _start_new_journey(id := 0) -> void:
	if _is_starting: return
	var file := game_save_path
	if not _direct():
		if id not in ARCHIVE.IDS: return
		file = archive.path(id)
		CLOCK.begin(get_tree(),archive,id,{},true)
	_is_starting = true
	start_requested.emit()
	get_tree().set_meta("journey_session",{"slot_id":id,"path":file,"new_journey":true})
	var opening := load(_intro_scene_path) as PackedScene
	if opening == null:
		_cancel_start()
		return
	var intro := opening.instantiate()
	var departure := DEPARTURE.new()
	departure.setup(self, false)
	intro.add_child(departure)
	var error := get_tree().change_scene_to_node(intro)
	if error != OK:
		intro.queue_free()
		_cancel_start()
		push_error("Title could not open intro cutscene: %s" % error)


func _on_quit_pressed() -> void:
	if not _is_starting and not _modal_open():
		get_tree().quit()
