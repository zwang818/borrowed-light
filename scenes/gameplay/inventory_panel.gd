extends CanvasLayer
## Read-only view of the items supplied by the room.

const CATALOG := preload("res://scenes/gameplay/inventory_items.gd")
const INVENTORY_THEME := preload("res://scenes/gameplay/inventory_theme.tres")
const ALL_CATEGORIES := &""
const TEXT := Color("dfebe3")
const MUTED := Color("a4bcb7")
const GOLD := Color("e9c988")

var _frame: PanelContainer
var _category_column: PanelContainer
var _category_buttons: ButtonGroup
var _items_scroll: ScrollContainer
var _entries: GridContainer
var _empty_list: Label
var _detail_scroll: ScrollContainer
var _detail_title: Label
var _detail_image: TextureRect
var _preview_frame: PanelContainer
var _description: Label
var _close: Button
var _items: Array[StringName] = []
var _category: StringName = ALL_CATEGORIES
var _selected_item: StringName
var _was_paused := false

func _ready() -> void:
	name = "InventoryPanel"
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 27
	hide()
	var shade := ColorRect.new()
	shade.color = Color(0.015, 0.028, 0.036, 0.80)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.theme = INVENTORY_THEME
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame = PanelContainer.new()
	_frame.add_theme_stylebox_override("panel", _style(Color("101b21"), Color("4c686b"), 16))
	center.add_child(_frame)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	_frame.add_child(layout)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	layout.add_child(header)
	var stripe := ColorRect.new()
	stripe.color = GOLD
	stripe.custom_minimum_size = Vector2(3, 22)
	stripe.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(stripe)
	var title_label := _label(header, 25, TEXT)
	title_label.text = "背包"
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_close = _button(header, "关闭")
	_close.pressed.connect(dismiss)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(body)
	_build_categories(body)
	_build_items(body)
	_build_details(body)
	get_viewport().size_changed.connect(_resize_frame)
	_resize_frame()

func _build_categories(body: HBoxContainer) -> void:
	_category_column = _panel(body, Color("14242b"), Color("345058"), 10)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 9)
	_category_column.add_child(list)
	_label(list, 14, MUTED).text = "分类"
	_category_buttons = ButtonGroup.new()
	_add_category_button(list, ALL_CATEGORIES, "全部").set_pressed_no_signal(true)
	for category in CATALOG.CATEGORIES:
		_add_category_button(list, category, CATALOG.CATEGORIES[category])

func _add_category_button(list: Control, category: StringName, caption: String) -> Button:
	var button := _button(list, caption)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.toggle_mode = true
	button.button_group = _category_buttons
	button.pressed.connect(_filter_items.bind(category))
	return button

func _build_items(body: HBoxContainer) -> void:
	var panel := _panel(body, Color("142b33"), Color("41666c"), 12)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = 1.18
	panel.custom_minimum_size.x = 126
	var grid_backdrop := Control.new()
	grid_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(grid_backdrop)
	grid_backdrop.draw.connect(_draw_grid.bind(grid_backdrop))
	grid_backdrop.resized.connect(grid_backdrop.queue_redraw)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	panel.add_child(layout)
	_label(layout, 16, TEXT).text = "物品"

	_items_scroll = ScrollContainer.new()
	_items_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_items_scroll.follow_focus = true
	_items_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(_items_scroll)
	_entries = GridContainer.new()
	_entries.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_entries.add_theme_constant_override("h_separation", 8)
	_entries.add_theme_constant_override("v_separation", 8)
	_items_scroll.add_child(_entries)
	_empty_list = _label(layout, 14, MUTED)
	_empty_list.text = "暂无物品"
	layout.move_child(_empty_list, 1)

func _build_details(body: HBoxContainer) -> void:
	var panel := _panel(body, Color("15242b"), Color("3d565e"), 12)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size.x = 158
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	panel.add_child(layout)
	_detail_scroll = ScrollContainer.new()
	_detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(_detail_scroll)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_theme_constant_override("separation", 12)
	_detail_scroll.add_child(details)
	_detail_title = _label(details, 21, GOLD)
	_detail_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview_frame = _panel(details, Color("0a161d"), Color("46666a"), 5)
	_detail_image = _image(_preview_frame)
	details.add_child(HSeparator.new())
	_description = _label(details, 16, TEXT)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.add_theme_constant_override("line_spacing", 5)

func present(items: Array[StringName]) -> void:
	_items.assign(items)
	_selected_item = &""
	_category = ALL_CATEGORIES
	_category_buttons.get_buttons()[0].set_pressed_no_signal(true)
	var first := _refresh_entries()
	if not visible:
		_was_paused = get_tree().paused
		get_tree().paused = true
		show()
	if first != null:
		first.grab_focus()
	else:
		_close.grab_focus()

func dismiss() -> void:
	if visible:
		hide()
		get_tree().paused = _was_paused

func _filter_items(category: StringName) -> void:
	_category = category
	_refresh_entries()

func _refresh_entries() -> Button:
	_items_scroll.scroll_vertical = 0
	for child in _entries.get_children():
		_entries.remove_child(child)
		child.queue_free()
	var selection := ButtonGroup.new()
	var first: Button
	var selected: Button
	var first_item: StringName
	for item in _items:
		var info: Dictionary = CATALOG.ITEMS[item]
		if _category != ALL_CATEGORIES and info.category != _category:
			continue
		var entry := _item_card(info)
		entry.toggle_mode = true
		entry.button_group = selection
		entry.pressed.connect(_select_item.bind(item))
		if first == null:
			first = entry
			first_item = item
		if item == _selected_item:
			selected = entry
	_empty_list.visible = first == null
	if selected != null:
		selected.set_pressed_no_signal(true)
		_select_item(_selected_item)
	elif first != null:
		first.set_pressed_no_signal(true)
		_select_item(first_item)
	else:
		_select_item(&"")
	return first

func _item_card(info: Dictionary) -> Button:
	var card := _button(_entries, "")
	card.custom_minimum_size = Vector2(100, 138)
	card.accessibility_name = info.name
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var padding := MarginContainer.new()
	padding.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["top", "left", "right", "bottom"]:
		padding.add_theme_constant_override("margin_" + side, 6)
	card.add_child(padding)
	padding.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 4)
	padding.add_child(content)
	var thumbnail := _image(content)
	thumbnail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	thumbnail.texture = info.image
	var caption := _label(content, 13, TEXT)
	caption.text = info.name
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if thumbnail.texture == null:
		thumbnail.hide()
		caption.size_flags_vertical = Control.SIZE_EXPAND_FILL
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return card

func _select_item(item: StringName) -> void:
	_selected_item = item
	_detail_scroll.scroll_vertical = 0
	_preview_frame.visible = not item.is_empty()
	if item.is_empty():
		_detail_image.texture = null
		_detail_title.text = "物品详情"
		_description.text = ""
		return
	var info: Dictionary = CATALOG.ITEMS[item]
	_detail_title.text = info.name
	_detail_image.texture = info.image
	_preview_frame.visible = _detail_image.texture != null
	_description.text = info.description

func _resize_frame() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var width := minf(1160, viewport_size.x - 32)
	var height := minf(660, viewport_size.y - 32)
	_frame.custom_minimum_size = Vector2(width, height)
	_category_column.custom_minimum_size.x = clampf(width * 0.15, 80, 164)
	_entries.columns = 2 if width >= 730 else 1
	_detail_image.custom_minimum_size.y = clampf(height * 0.43, 110, 270)

func _draw_grid(surface: Control) -> void:
	var grid_color := Color(0.49, 0.74, 0.73, 0.105)
	for x in range(0, ceili(surface.size.x), 24):
		surface.draw_line(Vector2(x, 0), Vector2(x, surface.size.y), grid_color)
	for y in range(0, ceili(surface.size.y), 24):
		surface.draw_line(Vector2(0, y), Vector2(surface.size.x, y), grid_color)

func _panel(parent: Control, fill: Color, edge: Color, inset: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(fill, edge, inset))
	parent.add_child(panel)
	return panel

func _image(parent: Control) -> TextureRect:
	var display := TextureRect.new()
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	display.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	parent.add_child(display)
	return display

func _label(parent: Control, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _button(parent: Control, caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 40
	button.add_theme_stylebox_override("normal", _style(Color("1c3138"), Color("446469"), 10))
	button.add_theme_stylebox_override("hover", _style(Color("29464c"), Color("82aaa6"), 10))
	button.add_theme_stylebox_override("pressed", _style(Color("30433e"), GOLD, 10))
	button.add_theme_stylebox_override("disabled", _style(Color("15242a"), Color("32474c"), 10))
	var focus := _style(Color.TRANSPARENT, Color("97c3ba"), 10)
	focus.draw_center = false
	button.add_theme_stylebox_override("focus", focus)
	button.add_theme_color_override("font_color", TEXT)
	button.add_theme_color_override("font_pressed_color", GOLD)
	button.add_theme_color_override("font_disabled_color", Color("839795"))
	parent.add_child(button)
	return button

func _style(fill: Color, edge: Color, padding: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, padding)
	return style
