extends Control
## 《借光》序章。字幕、配音和音效已混入各镜头，分段播放以支持手动推进。
signal intro_finished

const ENTRY_LOADING := preload("res://scenes/ui/intro_cutscene/entry_loading.gd")
const FONT := preload("res://assets/fonts/lxgw_wenkai.ttf")
const FILM_SIZE := Vector2(1920, 1080)
const TITLE_AT := 5.9

@export var auto_start := true
@export var skip_allowed := true
@export var crossfade_to_scene: PackedScene
@export var frames: Array[Dictionary] = [
	{"film": preload("res://assets/video/prologue/01.ogv"), "duration": 8.5, "mode": "click"},
	{"film": preload("res://assets/video/prologue/02.ogv"), "duration": 4.1, "mode": "click"},
	{"film": preload("res://assets/video/prologue/03.ogv"), "duration": 4.0, "mode": "click"},
	{"film": preload("res://assets/video/prologue/04.ogv"), "duration": 4.1, "mode": "click"},
	{"film": preload("res://assets/video/prologue/05.ogv"), "duration": 3.8, "mode": "auto"},
	{"film": preload("res://assets/video/prologue/06.ogv"), "duration": 8.4, "mode": "click", "show_hud": true},
]

var _video := VideoStreamPlayer.new()
var _enter_button := Button.new()
var _hint := Label.new()
var _frame_index := -1
var _frame_timer := 0.0
var _finishing := false


func _ready() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color.BLACK
	backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(backdrop)
	_video.expand = true
	_video.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_video)
	_video.finished.connect(_on_clip_end)
	_build_controls()
	resized.connect(_fit_scene_art)
	_fit_scene_art()
	if auto_start and has_node("TitleDeparture"):
		$TitleDeparture.reveal.connect(_advance, CONNECT_ONE_SHOT)
	elif auto_start:
		_advance()


func _build_controls() -> void:
	_hint.mouse_filter = MOUSE_FILTER_IGNORE
	_hint.add_theme_font_override("font", FONT)
	_hint.add_theme_color_override("font_color", Color("e3ebf2cf"))
	_hint.add_theme_color_override("font_outline_color", Color("0b1422bf"))
	_hint.add_theme_constant_override("outline_size", 3)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_hint)

	_enter_button.text = "进入游戏"
	_enter_button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	_enter_button.add_theme_font_override("font", FONT)
	_enter_button.add_theme_color_override("font_color", Color("f6ecd6"))
	_enter_button.add_theme_color_override("font_focus_color", Color("fff7e7"))
	for state in ["normal", "hover", "pressed", "focus"]:
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(4)
		style.set_border_width_all(1)
		style.bg_color = Color("102034bd") if state == "normal" else Color("304862e0")
		style.border_color = Color("f4dfaba8") if state == "normal" else Color("fff0c6")
		if state == "focus":
			style.draw_center = false
		_enter_button.add_theme_stylebox_override(state, style)
	_enter_button.hide()
	_enter_button.pressed.connect(_finish)
	add_child(_enter_button)


func _fit_scene_art() -> void:
	var fit := minf(size.x / FILM_SIZE.x, size.y / FILM_SIZE.y)
	_video.size = FILM_SIZE * fit
	_video.position = (size - _video.size) * 0.5
	_hint.add_theme_font_size_override("font_size", maxi(12, roundi(23 * fit)))
	_hint.size = Vector2(600, 56) * fit
	_hint.position = _video.position + _video.size - _hint.size - Vector2(50, 30) * fit
	# 末镜左上方片名与目标的中心线为 x=438。
	_enter_button.add_theme_font_size_override("font_size", maxi(14, roundi(33 * fit)))
	_enter_button.size = Vector2(258, 72) * fit
	_enter_button.position = _video.position + Vector2(438, 551) * fit - _enter_button.size * 0.5


func _input(event: InputEvent) -> void:
	if _finishing:
		return
	if skip_allowed and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_finish()
		return
	if _frame_index < 0 or frames[_frame_index].mode != "click":
		return
	var accept := event.is_action_pressed("ui_accept") or event.is_action_pressed("dialogue_next")
	var click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
	if _enter_button.visible:
		if accept:
			get_viewport().set_input_as_handled()
			_finish()
	elif (accept or click) and not frames[_frame_index].get("show_hud", false):
		get_viewport().set_input_as_handled()
		_advance()


func _advance() -> void:
	if _finishing:
		return
	_frame_index += 1
	_frame_timer = 0.0
	if _frame_index >= frames.size():
		_finish()
		return
	var frame := frames[_frame_index]
	_hint.text = "点击继续" if frame.mode == "click" and not frame.get("show_hud", false) else ""
	if skip_allowed:
		_hint.text += "    Esc 跳过"
	_video.stop()
	_video.stream = frame.film
	_video.paused = false
	_video.play()


func _process(delta: float) -> void:
	if _finishing or _frame_index < 0 or _video.paused:
		return
	var frame := frames[_frame_index]
	_frame_timer += delta
	var pos := _video.stream_position
	if frame.get("show_hud", false) and pos >= TITLE_AT and not _enter_button.visible:
		_show_entry()
	# 最后一秒画面已静止。提前定格，保留标题，避免播完后显示黑屏。
	if frame.get("show_hud", false) and pos >= float(frame.duration) - 0.25:
		_video.paused = true
	elif pos >= float(frame.duration) or _frame_timer > float(frame.duration) + 1.0:
		# Theora 偶尔会停在音频缓冲末尾，不触发 finished。
		_on_clip_end()


func _on_clip_end() -> void:
	if _finishing:
		return
	if frames[_frame_index].get("show_hud", false):
		_video.paused = true
		_show_entry()
	else:
		_advance()


func _show_entry() -> void:
	_hint.hide()
	_enter_button.show()
	_enter_button.grab_focus()


func _finish() -> void:
	if _finishing:
		return
	_finishing = true
	if has_node("TitleDeparture"):
		$TitleDeparture.queue_free()
	_enter_button.disabled = true
	_video.paused = true
	intro_finished.emit()
	var loading := ENTRY_LOADING.new()
	loading.name = "EntryLoading"
	loading.cancelled.connect(func():
		_finishing = false
		_enter_button.disabled = false
		_show_entry())
	get_tree().root.add_child(loading)
	loading.begin("res://scenes/gameplay/abdomen_level.tscn", crossfade_to_scene)
