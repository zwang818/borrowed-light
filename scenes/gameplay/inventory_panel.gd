extends CanvasLayer
## Read-only view of the items supplied by the room.

const UI_FX := preload("res://scenes/ui/projection_audio.gd")
const OPTICAL := preload("res://scenes/gameplay/optical_ui.gd")
const PROJECTION := preload("res://scenes/gameplay/projection_menu.gd")
const CATALOG := preload("res://scenes/gameplay/inventory_items.gd")
const INVENTORY_THEME := preload("res://scenes/gameplay/inventory_theme.tres")
const ALL_CATEGORIES := &""
const TEXT := Color("dfebe3")
const MUTED := Color("94c5c0")
const PALE := Color("d6fff3")

var _frame: PROJECTION
var _category_buttons: ButtonGroup
var _items_scroll: ScrollContainer
var _entries: GridContainer
var _empty_list: Label
var _detail_scroll: ScrollContainer
var _kind: Label
var _count: Label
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
	var shade := OPTICAL.backdrop(self)
	var center := CenterContainer.new()
	center.theme = INVENTORY_THEME
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame = PROJECTION.new()
	_frame.configure(PROJECTION.Kind.INVENTORY)
	center.add_child(_frame)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	_frame.add_child(layout)
	var header := HBoxContainer.new()
	layout.add_child(header)
	_frame.decorate_title(_label_title(header))
	var toolbar := HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 12)
	layout.add_child(toolbar)
	_build_categories(toolbar)
	_count = _label(toolbar, 15, OPTICAL.MUTED)
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	_close = _button(header, "关闭")
	_close.custom_minimum_size.x = 80
	_close.pressed.connect(dismiss)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(body)
	_build_details(body)
	_build_items(body)
	_label(layout, 15, OPTICAL.MUTED).text = "选择物品查看详情"
	get_viewport().size_changed.connect(_resize_frame)
	_resize_frame()

func _label_title(layout: Control) -> Label:
	var title := _label(layout, 28, PALE)
	title.text = "背包"
	return title

func _build_categories(list: HBoxContainer) -> void:
	_category_buttons = ButtonGroup.new()
	_add_category_button(list, ALL_CATEGORIES, "全部").set_pressed_no_signal(true)
	for category in CATALOG.CATEGORIES:
		_add_category_button(list, category, CATALOG.CATEGORIES[category])

func _add_category_button(list: Control, category: StringName, caption: String) -> Button:
	var button := _button(list, caption)
	button.custom_minimum_size.x = 116
	button.toggle_mode = true
	button.button_group = _category_buttons
	button.pressed.connect(_filter_items.bind(category))
	return button

func _build_items(body: HBoxContainer) -> void:
	var panel := _panel(body, Color.TRANSPARENT, 8)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = 1.18
	panel.custom_minimum_size.x = 126
	var layout := VBoxContainer.new()
	panel.add_child(layout)
	_items_scroll = ScrollContainer.new()
	_items_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_theme_constant_override("separation", 0)
	_items_scroll.follow_focus = true
	_items_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(_items_scroll)
	_entries = GridContainer.new()
	_entries.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_entries.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_entries.add_theme_constant_override("h_separation", 8)
	_entries.add_theme_constant_override("v_separation", 8)
	_items_scroll.add_child(_entries)
	_items_scroll.get_v_scroll_bar().custom_minimum_size.x = 5
	_empty_list = _label(layout, 14, MUTED)
	_empty_list.text = "暂无物品"
	_empty_list.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_list.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty_list.size_flags_vertical = Control.SIZE_EXPAND_FILL

func _build_details(body: HBoxContainer) -> void:
	var panel := _panel(body, Color.TRANSPARENT, 8)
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
	details.add_theme_constant_override("separation", 8)
	_detail_scroll.add_child(details)
	_preview_frame = PanelContainer.new()
	_preview_frame.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	details.add_child(_preview_frame)
	var holder := OPTICAL.dial(_preview_frame, 0)
	_detail_image = _image(holder)
	_kind = _label(details, 14, OPTICAL.LIGHT)
	_kind.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_title = _label(details, 25, OPTICAL.WHITE)
	_detail_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_description = _label(details, 16, TEXT)
	_description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.add_theme_constant_override("line_spacing", 2)

func present(items: Array[StringName]) -> void:
	_items.assign(items)
	_count.text = "物品    %02d 件" % items.size()
	_selected_item = &""
	_category = ALL_CATEGORIES
	_category_buttons.get_buttons()[0].set_pressed_no_signal(true)
	var first := _refresh_entries()
	if not visible:
		_was_paused = get_tree().paused
		get_tree().paused = true
		show()
		UI_FX.play(self, UI_FX.SCAN, -13.0)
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
	_items_scroll.visible = first != null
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
	var card := Button.new()
	_entries.add_child(card)
	var number := _label(card, 12, OPTICAL.MUTED)
	number.position = Vector2(9, 4)
	number.text = "%02d" % _entries.get_child_count()
	card.add_theme_stylebox_override("normal", _style(Color("16384499"), Color("32636c77")))
	card.add_theme_stylebox_override("hover", _style(Color("204756"), PROJECTION.MINT))
	for state in ["pressed", "hover_pressed"]:
		card.add_theme_stylebox_override(state, _style(Color("19626b"), PROJECTION.MINT))
	card.add_theme_stylebox_override("focus", _style(Color.TRANSPARENT, Color("8ae2cb66")))
	card.custom_minimum_size = Vector2(103, 157)
	card.accessibility_name = info.name
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var padding := MarginContainer.new()
	padding.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["top", "left", "right", "bottom"]:
		padding.add_theme_constant_override("margin_" + side, 14)
	card.add_child(padding)
	padding.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 4)
	padding.add_child(content)
	var thumbnail := _image(content)
	thumbnail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	thumbnail.texture = info.image
	var caption := _label(content, 16, TEXT)
	caption.text = info.name
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if thumbnail.texture == null:
		thumbnail.hide()
		caption.size_flags_vertical = Control.SIZE_EXPAND_FILL
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return card

func _select_item(item: StringName) -> void:
	if visible and not item.is_empty() and item != _selected_item:
		UI_FX.play(self, UI_FX.SELECT, -20.0)
	_selected_item = item
	_detail_scroll.scroll_vertical = 0
	_preview_frame.visible = not item.is_empty()
	if item.is_empty():
		_kind.text = ""
		_detail_image.texture = null
		_detail_title.text = "物品详情"
		_description.text = ""
		return
	var info: Dictionary = CATALOG.ITEMS[item]
	_kind.text = "%s     /     × 01" % CATALOG.CATEGORIES[info.category]
	_detail_title.text = info.name
	_detail_image.texture = info.image
	_preview_frame.visible = _detail_image.texture != null
	_description.text = String(info.description).replace("。", "。\n").strip_edges()

func _resize_frame() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var width := minf(1040, viewport_size.x - 32)
	var height := minf(586, viewport_size.y - 32)
	_frame.custom_minimum_size = Vector2(width, height)
	_entries.columns = 3 if width >= 900 else (2 if width >= 730 else 1)
	_detail_image.custom_minimum_size = Vector2(minf(326, width * 0.33), clampf(height * 0.35, 110, 207))

func _panel(parent: Control, fill: Color, inset: int) -> PanelContainer:
	var panel := PanelContainer.new()
	var surface := _style(fill, Color.TRANSPARENT)
	surface.border_width_left = 0
	surface.border_width_right = 0
	surface.set_content_margin_all(inset)
	panel.add_theme_stylebox_override("panel", surface)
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
	_frame.decorate_button(button)
	parent.add_child(button)
	return button

func _style(fill: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	return style
