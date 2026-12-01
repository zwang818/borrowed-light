extends CanvasLayer
## Acknowledges an award that has already been granted by the room.

signal dismissed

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
	_layout = VBoxContainer.new()
	_layout.add_theme_constant_override("separation", 12)
	center.add_child(_layout)

	var heading := _label(_layout, "获得物品", 34, Color("e4f7ff"))
	heading.add_theme_color_override("font_shadow_color", Color("21678e"))
	heading.add_theme_constant_override("shadow_outline_size", 5)
	heading.add_theme_constant_override("shadow_offset_x", 0)
	heading.add_theme_constant_override("shadow_offset_y", 2)
	_build_item_display()
	_label(_layout, "点击关闭", 14, Color("c3dbe3"))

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

func _build_item_display() -> void:
	var band := PanelContainer.new()
	var band_style := StyleBoxFlat.new()
	band_style.bg_color = Color(0.105, 0.222, 0.322, 0.88)
	band_style.border_color = Color("588dab")
	band_style.border_width_top = 1
	band_style.border_width_bottom = 2
	band_style.content_margin_top = 19
	band_style.content_margin_bottom = 17
	band_style.content_margin_left = 16
	band_style.content_margin_right = 16
	band.add_theme_stylebox_override("panel", band_style)
	_layout.add_child(band)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 9)
	band.add_child(content)

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color("101f2a")
	card_style.border_color = Color("79abbe")
	card_style.set_border_width_all(1)
	card_style.set_corner_radius_all(4)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		card_style.set_content_margin(side, 6)
	card.add_theme_stylebox_override("panel", card_style)
	content.add_child(card)
	var card_content := VBoxContainer.new()
	card_content.add_theme_constant_override("separation", 2)
	card.add_child(card_content)

	_picture = TextureRect.new()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	card_content.add_child(_picture)
	var quantity := _label(card_content, "×1", 14, Color("d5e5eb"))
	quantity.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_item_info = _label(content, "", 17, Color("ebf3f3"))
	_item_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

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
	_layout.custom_minimum_size.x = view.x
	_picture.custom_minimum_size = Vector2(image_height * 1.60, image_height)

func _label(parent: Control, caption: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label
