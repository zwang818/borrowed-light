extends CanvasLayer
## This root-level UI survives room and title scene changes.

const PROJECTION := preload("res://scenes/gameplay/projection_menu.gd")
const PREFS := preload("res://scenes/ui/user_settings.gd")
const UNLOCK_SOUND := preload("res://assets/audio/achievement_unlocked.wav")
const UI_THEME := preload("res://scenes/gameplay/gameplay_ui_theme.tres")

var display_seconds := 3.0
var _queue: Array[Dictionary] = []
var _active_id := ""
var _host: Control
var _card: PROJECTION
var _icon := PROJECTION.MEDAL.new(50)
var _stars := PROJECTION.MEDAL.make_stars(1, true, 10.0)
var _title: Label
var _description: Label
var _progress: Label
var _slide := 0.0
var _animation: Tween
var _chime := AudioStreamPlayer.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 120
	PREFS.ensure_audio_buses()
	_chime.bus = PREFS.UI_BUS
	_chime.stream = UNLOCK_SOUND
	add_child(_chime)
	_host = Control.new()
	_host.theme = UI_THEME
	_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_host)
	_host.resized.connect(_place_card)
	_card = PROJECTION.new()
	_card.configure(PROJECTION.Kind.TOAST)
	_card.custom_minimum_size = Vector2(396, 116)
	_host.add_child(_card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_card.add_child(row)
	row.add_child(_icon)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_theme_constant_override("separation", 4)
	row.add_child(details)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	var caption := _label("成就已解锁", 12, PROJECTION.CYAN)
	header.add_child(caption)
	header.add_child(_stars)
	details.add_child(header)
	_title = _label("", 19, PROJECTION.GOLD)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(_title)
	_description = _label("", 13, Color(0.81, 0.86, 0.86))
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.custom_minimum_size.x = 270
	details.add_child(_description)
	_progress = _label("", 12, Color(0.55, 0.66, 0.68))
	details.add_child(_progress)
	_ignore_mouse(_host)
	_card.hide()
	_show_next()


func _process(_delta: float) -> void:
	if get_tree().has_group(&"achievement_toast_cover"):
		if _host.visible:
			_host.hide()
			if _animation != null:
				_animation.pause()
	elif not _host.visible:
		_host.show()
		if _active_id.is_empty():
			_show_next()
		else:
			_animation.play()


func show_achievement(id: String, definition: Dictionary, completed: int, total: int) -> void:
	_queue.append({"id": id, "title": definition.title, "description": definition.description, "stars": int(definition.get("stars", 1)), "completed": completed, "total": total})
	if is_node_ready() and _active_id.is_empty():
		_show_next()


func reset_notifications() -> void:
	if _animation != null:
		_animation.kill()
	_chime.stop()
	_queue.clear()
	_active_id = ""
	set_process(false)
	if is_instance_valid(_card):
		_card.hide()


func _show_next() -> void:
	if _queue.is_empty():
		_active_id = ""
		_card.hide()
		set_process(false)
		return
	set_process(true)
	if get_tree().has_group(&"achievement_toast_cover"):
		_active_id = ""
		_host.hide()
		_card.hide()
		return
	_host.show()
	var entry: Dictionary = _queue.pop_front()
	_active_id = entry.id
	_icon.show_badge(entry.id, true)
	_stars.configure(int(entry.get("stars", 1)), true)
	_title.text = entry.title
	_description.text = entry.description
	_progress.text = "%d / %d 项成就完成" % [entry.completed, entry.total]
	_card.show()
	_chime.play()
	_card.modulate.a = 0.0
	_slide = 16.0
	_place_card()
	_animation = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_animation.set_parallel(true)
	_animation.tween_property(_card, "modulate:a", 1.0, 0.22)
	_animation.tween_method(_set_slide, 16.0, 0.0, 0.22)
	_animation.chain().tween_interval(display_seconds)
	_animation.chain().tween_property(_card, "modulate:a", 0.0, 0.22)
	_animation.chain().tween_callback(_show_next)


func _set_slide(value: float) -> void:
	_slide = value
	_place_card()


func _place_card() -> void:
	if not is_instance_valid(_card):
		return
	_card.size = _card.get_combined_minimum_size()
	_card.position = _host.size - _card.size - Vector2(20, 20) + Vector2(0, _slide)


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _ignore_mouse(node: Node) -> void:
	if node is Control:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_ignore_mouse(child)
