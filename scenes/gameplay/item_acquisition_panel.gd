extends CanvasLayer
## Acknowledges an award that has already been granted by the room.

signal dismissed

const UI_FX := preload("res://scenes/ui/projection_audio.gd")
const PROJECTION := preload("res://scenes/gameplay/projection_menu.gd")
const CATALOG := preload("res://scenes/gameplay/inventory_items.gd")
const UI_THEME := preload("res://scenes/gameplay/inventory_theme.tres")
const OPTICAL := preload("res://scenes/gameplay/optical_ui.gd")

var _dismiss_surface: Button
var _layout: VBoxContainer
var _picture: TextureRect
var _item_name: Label
var _item_info: Label
var _was_paused := false

func _ready() -> void:
	name = "ItemAcquisition"
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 28
	hide()

	var backdrop := OPTICAL.backdrop(self)
	var center := CenterContainer.new()
	center.theme = UI_THEME
	backdrop.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := PROJECTION.new()
	frame.configure(PROJECTION.Kind.AWARD)
	center.add_child(frame)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 34)
	frame.add_child(row)
	var holder := OPTICAL.dial(row, 0)
	_picture = TextureRect.new()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	holder.add_child(_picture)
	_layout = VBoxContainer.new()
	_layout.alignment = BoxContainer.ALIGNMENT_CENTER
	_layout.add_theme_constant_override("separation", 16)
	row.add_child(_layout)
	_label(_layout, "获得物品", 20, OPTICAL.LIGHT)
	_item_name = _label(_layout, "", 32, OPTICAL.WHITE)
	_item_info = _label(_layout, "", 17, OPTICAL.MUTED)
	_item_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var confirm := Button.new()
	confirm.text = "确认收下"
	confirm.custom_minimum_size = Vector2(208, 48)
	confirm.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	OPTICAL.action(confirm, "play")
	confirm.pressed.connect(dismiss)
	_layout.add_child(confirm)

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
	backdrop.move_child(_dismiss_surface, 0)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ignore_layout(row)
	_dismiss_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_viewport().size_changed.connect(_resize_display)
	_resize_display()

func _ignore_layout(node: Control) -> void:
	if node is Button:
		return
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_ignore_layout(child)


func present(item: StringName) -> void:
	var info: Dictionary = CATALOG.ITEMS[item]
	_picture.texture = info.image
	_item_name.text = "%s  ×1" % info.name
	_item_info.text = info.acquisition_info
	if not visible:
		_was_paused = get_tree().paused
		get_tree().paused = true
		show()
		# Keep the left bridge acknowledgement dry and subdued after the farewell.
		UI_FX.play(self, UI_FX.RECEIVE, -17.0 if item == CATALOG.LEFT_BRIDGE else -10.0)
	_dismiss_surface.grab_focus()

func dismiss() -> void:
	if not visible:
		return
	hide()
	get_tree().paused = _was_paused
	dismissed.emit()

func _resize_display() -> void:
	var view := get_viewport().get_visible_rect().size
	var image_height := clampf(view.y * 0.39, 120, 286)
	_layout.custom_minimum_size.x = minf(330, (view.x-132)*0.5)
	_picture.custom_minimum_size = Vector2(minf(320, (view.x-132)*0.5), image_height)

func _label(parent: Control, caption: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label
