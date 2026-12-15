extends Control
## Title presentation and the archive empty state. Assign start_scene for gameplay.

signal start_requested
signal archive_opened
const BUTTON_FEEDBACK := preload("res://scenes/ui/ui_button_feedback.gd")
const PREFS := preload("res://scenes/ui/user_settings.gd")
const SETTINGS_PANEL := preload("res://scenes/ui/title_screen/settings_panel.gd")
const SPINE_FLOW := preload("res://scenes/gameplay/spine_flow_state.gd")
const JOURNEY_SAVE := preload("res://scenes/gameplay/journey_save.gd")
@export var game_save_path := JOURNEY_SAVE.DEFAULT_PATH
@export var settings_path := PREFS.DEFAULT_PATH
var _preferences: Dictionary = {}
var _settings_panel: Control
var _save_data: Dictionary = {}
var _archive_action := ""
var _load_button: Button
var _new_button: Button
var _delete_button: Button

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
@onready var lamp_glow: TextureRect = $Presentation/WorldLayers/RobotAnchor/LampGlow
@onready var robot: TextureRect = $Presentation/WorldLayers/RobotAnchor/Robot
@onready var archive_button: Button = $Presentation/WorldLayers/RobotAnchor/SaveButton
@onready var archive_caption: Label = $Presentation/WorldLayers/RobotAnchor/SaveCaption
@onready var archive_overlay: Control = $Presentation/SaveOverlay
@onready var archive_close: Button = $Presentation/SaveOverlay/ArchivePanel/CloseButton
@onready var start_button: Button = $Presentation/Menu/Buttons/StartButton
@onready var restart_button: Button = $Presentation/Menu/Buttons/RestartButton
@onready var settings_button: Button = $Presentation/Menu/Buttons/SettingsButton
@onready var quit_button: Button = $Presentation/Menu/Buttons/QuitButton
@onready var status_label: Label = $Presentation/Menu/Status
@onready var restart_overlay: Control = $Presentation/RestartOverlay
@onready var restart_confirm: Button = $Presentation/RestartOverlay/Panel/ConfirmButton
@onready var restart_cancel: Button = $Presentation/RestartOverlay/Panel/CancelButton

var _bgm_player := AudioStreamPlayer.new()
var _elapsed := 0.0
var _is_starting := false
var _robot_animation
var _robot_hovered := false
var _robot_emphasis := 0.0
var _previous_focus: Control


func _ready() -> void:
	_robot_animation = preload("res://scenes/ui/title_screen/xiaoyi_title_animation.gd").new()
	_robot_animation.update(robot, 0.0, robot_motion_enabled)
	resized.connect(_fit_presentation)
	start_button.pressed.connect(_on_start_pressed)
	restart_button.pressed.connect(_open_restart_confirmation)
	restart_confirm.pressed.connect(_confirm_restart)
	restart_cancel.pressed.connect(_close_restart_confirmation)
	quit_button.pressed.connect(_on_quit_pressed)
	settings_button.pressed.connect(_open_settings)
	archive_button.pressed.connect(_open_archive)
	archive_close.pressed.connect(_close_archive)
	archive_button.mouse_entered.connect(func(): _robot_hovered = true)
	archive_button.mouse_exited.connect(func(): _robot_hovered = false)
	start_button.disabled = start_scene == null
	status_label.visible = start_scene == null
	_fit_presentation()
	_init_preferences()
	_init_bgm()
	_build_settings()
	_build_archive_actions()
	_refresh_archive()
	_setup_button_feedback()

func _setup_button_feedback() -> void:
	for control in presentation.find_children("*","Button",true,false):
		if control is OptionButton: continue
		BUTTON_FEEDBACK.attach(control,control == archive_button,control.get_parent() == $Presentation/Menu/Buttons)
	BUTTON_FEEDBACK.reveal($Presentation/Menu/Buttons)

func _build_archive_actions() -> void:
	var panel: Control = archive_close.get_parent()
	panel.position.y = 140
	panel.size.y = 440
	var font: Font = preload("res://scenes/gameplay/gameplay_ui_theme.tres").default_font
	for label in panel.find_children("*", "Label", true, false):
		label.add_theme_font_override("font", font)
	var description: Label = panel.get_node("Description")
	description.size.y = 48
	description.text = "自动保存图纸、能力、记录与管道解锁。\n从存档点继续，恢复耐久和关卡进度。"
	archive_close.position.y = 350
	archive_close.add_theme_font_override("font", font)
	var actions := HBoxContainer.new()
	actions.position = Vector2(38, 272)
	actions.size = Vector2(544, 44)
	actions.add_theme_constant_override("separation", 12)
	actions.theme = preload("res://scenes/gameplay/gameplay_ui_theme.tres")
	panel.add_child(actions)
	_load_button = Button.new()
	_new_button = Button.new()
	_delete_button = Button.new()
	for action in [_load_button, _new_button, _delete_button]:
		action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(action)
	_load_button.pressed.connect(_continue_journey)
	_new_button.pressed.connect(_new_journey)
	_delete_button.pressed.connect(_delete_journey)
	start_button.add_theme_font_override("font", font)
	restart_button.add_theme_font_override("font", font)
	quit_button.add_theme_font_override("font", font)

func _refresh_archive() -> void:
	_save_data = JOURNEY_SAVE.read_save(game_save_path)
	var has_save := not _save_data.is_empty()
	start_button.text = "继续旅程" if has_save else "开始旅程"
	restart_button.visible = has_save
	restart_button.disabled = start_scene == null
	status_label.position.y = 669.0 if has_save else 612.0
	var cleared: bool = has_save and _save_data.get("first_level_cleared", false)
	var spine_flow := SPINE_FLOW.sanitize(_save_data.get("spine_flow",{}))
	var in_spine := has_save and JOURNEY_SAVE.resume_scene(_save_data) == JOURNEY_SAVE.SPINE
	var in_core := has_save and JOURNEY_SAVE.resume_scene(_save_data) == JOURNEY_SAVE.CORE
	var in_thorax := in_core or (has_save and JOURNEY_SAVE.resume_scene(_save_data) == JOURNEY_SAVE.THORAX)
	var chapter := "第四关 · 核心" if in_core else "第三关 · 胸腔"
	status_label.visible = cleared or start_scene == null
	if cleared:
		status_label.add_theme_font_override("font", preload("res://scenes/gameplay/gameplay_ui_theme.tres").default_font)
		status_label.text = "腹腔 · 散射制造" if spine_flow.room=="workshop" else ("第二关 · 输能脊柱" if in_spine else "第一关已通关")
		if in_thorax:
			status_label.add_theme_font_override("font", preload("res://scenes/gameplay/spine_flow_theme.tres").default_font)
			status_label.text = chapter
		elif spine_flow.completed:
			status_label.add_theme_font_override("font",preload("res://assets/fonts/noto_sans_sc_spine_flow.ttf"))
			status_label.text = "第二关 · 输能脊柱完成"
	_load_button.text = "继续旅程"
	_load_button.disabled = not has_save
	_new_button.text = "确认新旅程" if _archive_action == "new" else ("重新开始旅程" if has_save else "开始旅程")
	_delete_button.text = "确认删除" if _archive_action == "delete" else "删除存档"
	_delete_button.disabled = not FileAccess.file_exists(game_save_path) and not FileAccess.file_exists(game_save_path + ".bak")
	var slot: Node = archive_close.get_parent().get_node("EmptySlot")
	var slot_title: Label = slot.get_node("EmptyTitle")
	if not in_thorax:
		slot_title.remove_theme_font_override("font")
	if has_save:
		if in_thorax:
			slot_title.add_theme_font_override("font", preload("res://scenes/gameplay/spine_flow_theme.tres").default_font)
			slot_title.text = chapter
		else:
			slot_title.text = "第二关 · 输能脊柱" if in_spine else "腹腔 · " + ("脉冲机械臂已解锁" if _save_data.pulse_learned else ("已记录图纸" if _save_data.blueprint_known else "旅程起点"))
		slot.get_node("EmptyHint").text = "%s · 管道 %d/3%s" % [_save_data.saved_at, _save_data.ducts.size(), " · 备份恢复" if _save_data.get("recovered", false) else ""]
	else:
		slot_title.text = "尚无存档" if _delete_button.disabled else "存档无法读取"
		slot.get_node("EmptyHint").text = "开启新旅程后自动建立记录。"
	if not _archive_action.is_empty():
		slot.get_node("EmptyHint").text = "再次点击确认将覆盖当前旅程，并重置成就。" if _archive_action == "new" else "再次点击确认删除存档。"

func _continue_journey() -> void:
	if _is_starting:
		return
	var data := JOURNEY_SAVE.read_save(game_save_path)
	if data.is_empty():
		_refresh_archive()
		_open_archive()
		return
	_is_starting = true
	get_tree().set_meta("journey_session", {"path": game_save_path, "data": data, "resume_at_checkpoint": true})
	var loading := preload("res://scenes/ui/intro_cutscene/entry_loading.gd").new()
	loading.name = "EntryLoading"
	loading.cancelled.connect(func():
		_is_starting = false
		get_tree().remove_meta("journey_session"))
	get_tree().root.add_child(loading)
	var destination := JOURNEY_SAVE.resume_scene(data)
	if destination not in [JOURNEY_SAVE.THORAX, JOURNEY_SAVE.CORE] and SPINE_FLOW.sanitize(data.get("spine_flow",{})).room == "workshop":
		destination = "res://scenes/gameplay/spine_workshop_visit.tscn"
	loading.begin(destination)

func _new_journey() -> void:
	if _is_starting:
		return
	if (FileAccess.file_exists(game_save_path) or FileAccess.file_exists(game_save_path + ".bak")) and _archive_action != "new":
		_archive_action = "new"
		_refresh_archive()
		return
	_start_new_journey()

func _delete_journey() -> void:
	if _archive_action != "delete":
		_archive_action = "delete"
		_refresh_archive()
		return
	var error := JOURNEY_SAVE.erase(game_save_path)
	_archive_action = ""
	_refresh_archive()
	if error != OK:
		archive_close.get_parent().get_node("EmptySlot/EmptyHint").text = "删除失败，请检查文件权限。"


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
	settings_button.add_theme_font_override("font",preload("res://assets/fonts/noto_sans_sc_settings.ttf"))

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
	var emphasized := (_robot_hovered or archive_button.has_focus()) and not _modal_open()
	_robot_emphasis = move_toward(_robot_emphasis, 1.0 if emphasized else 0.0, delta * 5.0)
	var pulse := sin(_elapsed * lamp_pulse_speed) * lamp_pulse_amount if lamp_pulse_enabled else 0.0
	lamp_glow.modulate.a = 0.78 + pulse + _robot_emphasis * 0.12
	_robot_animation.update(robot, _elapsed, robot_motion_enabled)
	robot.scale = Vector2.ONE * (1.0 + _robot_emphasis * 0.035)
	robot.modulate = Color.WHITE.lerp(Color(1.15, 1.12, 1.04), _robot_emphasis)
	archive_caption.modulate.a = 0.8 + _robot_emphasis * 0.2


func _input(event: InputEvent) -> void:
	if is_instance_valid(_settings_panel) and _settings_panel.visible and _settings_panel.capture_event(event):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") and _modal_open():
		if _settings_panel.visible:
			if _settings_panel.popup_visible(): return
			_settings_panel.save_and_close()
		elif restart_overlay.visible:
			_close_restart_confirmation()
		else:
			_close_archive()
		get_viewport().set_input_as_handled()


func _modal_open() -> bool:
	return archive_overlay.visible or restart_overlay.visible or (is_instance_valid(_settings_panel) and _settings_panel.visible)


func _set_menu_focus_enabled(enabled: bool) -> void:
	for control in [archive_button, start_button, restart_button, settings_button, quit_button]:
		if control != null:
			control.focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE


func _restore_menu_focus() -> void:
	_set_menu_focus_enabled(true)
	if is_instance_valid(_previous_focus) and _previous_focus.is_visible_in_tree():
		_previous_focus.grab_focus()
	else:
		start_button.grab_focus()


func _open_restart_confirmation() -> void:
	if _is_starting or _modal_open() or start_scene == null:
		return
	_previous_focus = get_viewport().gui_get_focus_owner()
	restart_overlay.show()
	BUTTON_FEEDBACK.reveal($Presentation/RestartOverlay/Panel,true)
	_set_menu_focus_enabled(false)
	restart_cancel.grab_focus()


func _close_restart_confirmation() -> void:
	restart_overlay.hide()
	_restore_menu_focus()


func _confirm_restart() -> void:
	if _is_starting or not restart_overlay.visible:
		return
	_close_restart_confirmation()
	_start_new_journey()


func _open_archive() -> void:
	if _is_starting or _modal_open():
		return
	_archive_action = ""
	_refresh_archive()
	_previous_focus = get_viewport().gui_get_focus_owner()
	archive_overlay.show()
	BUTTON_FEEDBACK.reveal(archive_close.get_parent(),true)
	# Prevent keyboard focus from leaving the modal and triggering background actions.
	_set_menu_focus_enabled(false)
	archive_close.grab_focus()
	archive_opened.emit()


func _close_archive() -> void:
	_archive_action = ""
	archive_overlay.hide()
	_restore_menu_focus()


func _fit_presentation() -> void:
	if design_size.x <= 0.0 or design_size.y <= 0.0:
		return
	var fit_scale := minf(size.x / design_size.x, size.y / design_size.y)
	presentation.scale = Vector2.ONE * fit_scale
	presentation.position = (size - design_size * fit_scale) * 0.5


@onready var _intro_scene_path := "res://scenes/ui/intro_cutscene/intro_cutscene.tscn"


func _on_start_pressed() -> void:
	if start_scene == null or _is_starting or _modal_open():
		return
	if not JOURNEY_SAVE.read_save(game_save_path).is_empty():
		_continue_journey()
	elif FileAccess.file_exists(game_save_path) or FileAccess.file_exists(game_save_path + ".bak"):
		_open_archive()
	else:
		_start_new_journey()

func _start_new_journey() -> void:
	_is_starting = true
	start_requested.emit()
	get_tree().set_meta("journey_session", {"path": game_save_path, "new_journey": true})
	var error := get_tree().change_scene_to_file(_intro_scene_path)
	if error != OK:
		get_tree().remove_meta("journey_session")
		_is_starting = false
		push_error("Title could not open intro cutscene: %s" % error)


func _on_quit_pressed() -> void:
	if not _is_starting and not _modal_open():
		get_tree().quit()
