extends CanvasLayer
## Acknowledges an award that has already been granted by the room.

signal dismissed

const PROJECTION := preload("res://scenes/gameplay/projection_menu.gd")
const CATALOG := preload("res://scenes/gameplay/inventory_items.gd")
const UI_THEME := preload("res://scenes/gameplay/inventory_theme.tres")
const BACKDROP := preload("res://scenes/gameplay/item_acquisition_backdrop.gdshader")

var _dismiss_surface: Button
var _layout: VBoxContainer
var _picture: TextureRect
var _item_info: Label
var _was_paused := false

func _ready() -> void:
	name = "ItemAcquisition"
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 28
	hide()

	var backdrop := ColorRect.new()
	var material := ShaderMaterial.new()
	material.shader = BACKDROP
	backdrop.material = material
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.theme = UI_THEME
	backdrop.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := PROJECTION.new()
	frame.configure(PROJECTION.Kind.AWARD)
	center.add_child(frame)
	_layout = VBoxContainer.new()
	_layout.add_theme_constant_override("separation", 16)
	frame.add_child(_layout)
	frame.decorate_title(_label(_layout, "获得物品", 30, PROJECTION.MINT))
	_picture = PROJECTION.item_display(_layout)
	_label(_layout, "×1", 16, PROJECTION.MINT)
	_item_info = _label(_layout, "", 18, Color("d6fff3"))
	_item_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label(_layout, "点击关闭", 15, Color("94c5c0"))

	# A full click is required, so releasing the button used by the dialogue
	# cannot close the newly presented award.
	_dismiss_surface = Button.new()
	_dismiss_surface.accessibility_name = "关闭"
	var invisible_style := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "focus"]:
		_dismiss_surface.add_theme_stylebox_override(state, invisible_style)
	_dismiss_surface.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_dismiss_surface.pressed.connect(dismiss)
	backdrop.add_child(_dismiss_surface)
	_dismiss_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_viewport().size_changed.connect(_resize_display)
	_resize_display()

func present(item: StringName) -> void:
	var info: Dictionary = CATALOG.ITEMS[item]
	_picture.texture = info.image
	_item_info.text = "%s · %s" % [info.name, info.acquisition_info]
	if not visible:
		_was_paused = get_tree().paused
		get_tree().paused = true
		show()
	_dismiss_surface.grab_focus()

func dismiss() -> void:
	if not visible:
		return
	hide()
	get_tree().paused = _was_paused
	dismissed.emit()

func _resize_display() -> void:
	var view := get_viewport().get_visible_rect().size
	var image_height := clampf(view.y * 0.22, 64, 156)
	_layout.custom_minimum_size.x = minf(482, view.x - 140)
	_picture.custom_minimum_size = Vector2(0, image_height)

func _label(parent: Control, caption: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label
