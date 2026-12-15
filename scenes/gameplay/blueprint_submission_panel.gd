extends CanvasLayer
## Confirms the item required by the current device.

signal confirmed(item: StringName)

const CATALOG := preload("res://scenes/gameplay/inventory_items.gd")
const UI_THEME := preload("res://scenes/gameplay/inventory_theme.tres")
const GOLD := Color("dcbc7d")
const PALE := Color("ebebdc")
const STEEL := Color("17282f")

var _frame: PanelContainer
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
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.04, 0.05, 0.65)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.theme = UI_THEME
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_frame = PanelContainer.new()
	var frame_style := _plate(Color("101c22"), Color("688185"), 16)
	frame_style.border_width_bottom = 3
	frame_style.shadow_color = Color(0.015, 0.028, 0.03, 0.65)
	frame_style.shadow_size = 16
	frame_style.shadow_offset = Vector2(0, 7)
	_frame.add_theme_stylebox_override("panel", frame_style)
	center.add_child(_frame)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	_frame.add_child(layout)
	_build_header(layout)
	_question = _label(layout, "", 17, PALE)
	_build_preview(layout)
	_build_actions(layout)
	get_viewport().size_changed.connect(_resize_frame)
	_resize_frame()

func _build_header(layout: Control) -> void:
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", _plate(STEEL, Color("567176"), 5))
	layout.add_child(header)
	_title = _label(header, "", 21, GOLD)
	_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_title.custom_minimum_size.y = 32

	var close := _button(header, "×", Color("253b41"), Color("6e8789"), PALE)
	close.accessibility_name = "关闭"
	close.custom_minimum_size = Vector2(32, 32)
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(dismiss)

func _build_preview(layout: Control) -> void:
	var display := PanelContainer.new()
	display.add_theme_stylebox_override("panel", _plate(Color("0a171d"), Color("405f65"), 8))
	layout.add_child(display)
	_preview = TextureRect.new()
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	display.add_child(_preview)
	var caption := VBoxContainer.new()
	caption.add_theme_constant_override("separation", 0)
	layout.add_child(caption)
	_item_name = _label(caption, "", 16, PALE)
	_quantity = _label(caption, "", 15, GOLD)

func _build_actions(layout: Control) -> void:
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	layout.add_child(actions)
	_cancel = _button(actions, "取消", Color("20353c"), Color("658085"), PALE)
	_cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cancel.pressed.connect(dismiss)
	_confirm = _button(actions, "确认提交", Color("a77743"), GOLD, Color("16150f"))
	_confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm.pressed.connect(_confirm_submission)

func present(item: StringName, available := true) -> void:
	_quantity.text = "1 / 1" if available else "0 / 1"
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
	if not visible:
		_was_paused = get_tree().paused
		get_tree().paused = true
		show()
	_cancel.grab_focus()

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
	_frame.custom_minimum_size.x = minf(476.0, view.x - 32.0)
	_preview.custom_minimum_size.y = clampf(view.y - 281.0, 64.0, 174.0)

func _label(parent: Control, caption: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label

func _button(parent: Control, caption: String, fill: Color, edge: Color, color: Color) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 40
	button.add_theme_color_override("font_color", color)
	button.add_theme_color_override("font_hover_color", color)
	button.add_theme_color_override("font_focus_color", color)
	button.add_theme_color_override("font_pressed_color", color)
	button.add_theme_stylebox_override("normal", _plate(fill, edge, 6))
	button.add_theme_stylebox_override("hover", _plate(fill.lightened(0.16), edge.lightened(0.15), 6))
	button.add_theme_stylebox_override("pressed", _plate(fill.darkened(0.12), edge, 6))
	var focus := _plate(Color.TRANSPARENT, Color("e9dab8"), 6)
	focus.draw_center = false
	button.add_theme_stylebox_override("focus", focus)
	parent.add_child(button)
	return button

func _plate(fill: Color, edge: Color, margin: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, margin)
	return style
