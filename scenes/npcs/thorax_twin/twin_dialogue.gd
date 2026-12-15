extends Control
## Presents the current conversation line. The encounter owns input and progression.

signal advance_requested
signal choice_selected(index: int)

const INPUT_BINDINGS := preload("res://scenes/gameplay/input_bindings.gd")
const XIAOYI_TINT := Color("#edbc7e")
const TWIN_TINT := Color("#a4d8d9")
const LISTENING := Color("#8e99ae")

@onready var _choices: VBoxContainer = %Choices
@onready var _xiaoyi_portrait: TextureRect = %XiaoyiPortrait
@onready var _twin_portrait: TextureRect = %TwinPortrait
@onready var _speaker: Label = %Speaker
@onready var _line: Label = %Line
@onready var _advance: Button = %Advance

var illustration := preload("res://scenes/npcs/thorax_twin/rescue_illustration.gd").new()
var _choice_texts := PackedStringArray()


func _ready() -> void:
	add_child(illustration)
	move_child(illustration, 0)
	illustration.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	illustration.mouse_filter = Control.MOUSE_FILTER_IGNORE
	illustration.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	illustration.hide()
	_advance.pressed.connect(_request_advance)
	resized.connect(_fit_window)
	_fit_window()


func show_line(speaker: StringName, line: String, choices := PackedStringArray()) -> void:
	_twin_portrait.show()
	var twin_is_speaking := speaker == &"twin"
	_speaker.text = "孪生机" if twin_is_speaking else "小一"
	_speaker.add_theme_color_override("font_color", TWIN_TINT if twin_is_speaking else XIAOYI_TINT)
	_xiaoyi_portrait.modulate = LISTENING if twin_is_speaking else Color.WHITE
	_twin_portrait.modulate = Color.WHITE if twin_is_speaking else LISTENING
	_line.text = line
	_advance.text = "%s  继续" % INPUT_BINDINGS.action_label(&"interact")
	_advance.visible = choices.is_empty()
	_choices.visible = not choices.is_empty()
	if choices != _choice_texts:
		_rebuild_choices(choices)
	show()


func close_dialogue() -> void:
	illustration.hide()
	hide()


func is_open() -> bool:
	return is_visible_in_tree()


func activate_choice(index: int) -> void:
	if is_open() and index >= 0 and index < _choice_texts.size():
		choice_selected.emit(index)


func _request_advance() -> void:
	if is_open() and _choice_texts.is_empty():
		advance_requested.emit()


func _rebuild_choices(choices: PackedStringArray) -> void:
	for child in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	_choice_texts = choices.duplicate()
	for index in _choice_texts.size():
		var button := Button.new()
		button.text = "%d   %s" % [index + 1, _choice_texts[index]]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(activate_choice.bind(index))
		_choices.add_child(button)
	_fit_window()


func _fit_window() -> void:
	var compact := size.x < 850.0 or size.y < 500.0
	var portrait_size := Vector2(56, 66) if compact else Vector2(82, 90)
	_xiaoyi_portrait.custom_minimum_size = portrait_size
	_twin_portrait.custom_minimum_size = portrait_size
	_speaker.add_theme_font_size_override("font_size", 16 if compact else 19)
	_line.add_theme_font_size_override("font_size", 18 if compact else 22)
	for child in _choices.get_children():
		var button := child as Button
		button.custom_minimum_size = Vector2(minf(290.0, size.x * 0.54), 34.0 if compact else 37.0)
		button.add_theme_font_size_override("font_size", 16 if compact else 19)

func show_gate_speaker(speaker: StringName) -> void:
	_twin_portrait.hide()
	if speaker == &"god":
		_speaker.text = "神明"
		_xiaoyi_portrait.modulate = LISTENING
