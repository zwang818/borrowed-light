extends CanvasLayer
## Confirms the item required by the current device.

signal confirmed(item: StringName)

const UI_FX := preload("res://scenes/ui/projection_audio.gd")
const PROJECTION := preload("res://scenes/gameplay/projection_menu.gd")
const CATALOG := preload("res://scenes/gameplay/inventory_items.gd")
const UI_THEME := preload("res://scenes/gameplay/inventory_theme.tres")
const OPTICAL := preload("res://scenes/gameplay/optical_ui.gd")

var _frame: PROJECTION
var _preview: TextureRect
var _item_name: Label
var _quantity: Label
var _title: Label
var _question: Label
var _cancel: Button
var _confirm: Button
var _required_item: StringName
var _was_paused := false

func _ready() -> void:
	name = "BlueprintSubmission"
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 27
	hide()
	var shade := OPTICAL.backdrop(self)
	var center := CenterContainer.new()
	center.theme = UI_THEME
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_frame = PROJECTION.new()
	_frame.configure(PROJECTION.Kind.SUBMIT)
	center.add_child(_frame)

	var layout := OPTICAL.station(_frame)
	var scope := layout.get_parent().get_node("Scope")
	_preview = TextureRect.new()
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview.custom_minimum_size = Vector2(302, 204)
	scope.add_child(_preview)
	var header := HBoxContainer.new()
	layout.add_child(header)
	_title = _label(header, "", 16, OPTICAL.LIGHT)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close := Button.new()
	close.text = "×"
	close.flat = true
	close.accessibility_name = "关闭"
	close.custom_minimum_size = Vector2(36, 32)
	close.pressed.connect(dismiss)
	header.add_child(close)
	var caption := HBoxContainer.new()
	layout.add_child(caption)
	_item_name = _label(caption, "", 30, OPTICAL.WHITE)
	_item_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quantity = _label(caption, "", 19, OPTICAL.LIGHT)
	_question = _label(layout, "", 18, OPTICAL.MUTED)
	_question.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_question.custom_minimum_size.y = 42
	_cancel = _button(layout, "取消")
	OPTICAL.action(_cancel, "back")
	_cancel.pressed.connect(dismiss)
	_confirm = _button(layout, "确认提交")
	OPTICAL.action(_confirm, "check")
	_confirm.pressed.connect(_confirm_submission)
	get_viewport().size_changed.connect(_resize_frame)
	_resize_frame()

func present(item: StringName, available := true) -> void:
	_quantity.text = "1 / 1" if available else "0 / 1"
	_quantity.add_theme_color_override("font_color", PROJECTION.MINT if available else PROJECTION.AMBER)
	_confirm.disabled = not available
	_required_item = item
	var info: Dictionary = CATALOG.ITEMS[item]
	if item == CATALOG.STARTUP_CHIP:
		_title.text = "提交启动芯片"
		_question.text = "将启动芯片插入吊臂控制台？"
	elif item in [CATALOG.LEFT_BRIDGE, CATALOG.RIGHT_BRIDGE]:
		_title.text = "提交桥片"
		_question.text = "将%s插入检修台的%s杆？" % [info.name, "上" if item == CATALOG.LEFT_BRIDGE else "下"]
	else:
		_title.text = "提交图纸"
		_question.text = "提交这份图纸，开始装配？"
	_item_name.text = info.name
	_preview.texture = info.image
	_preview.modulate.a = 1.0 if available else 0.45
	if not visible:
		_was_paused = get_tree().paused
		get_tree().paused = true
		show()
		if not available:
			UI_FX.reject(self)
	(_confirm if available else _cancel).grab_focus()

func dismiss() -> void:
	if visible:
		hide()
		get_tree().paused = _was_paused

func _confirm_submission() -> void:
	if not visible or _confirm.disabled:
		return
	var item := _required_item
	dismiss()
	confirmed.emit(item)

func _resize_frame() -> void:
	var view := get_viewport().get_visible_rect().size
	_frame.custom_minimum_size.x = minf(820.0, view.x - 32.0)

func _label(parent: Control, caption: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label

func _button(parent: Control, caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 52
	button.add_theme_font_size_override("font_size", 18)
	parent.add_child(button)
	return button
