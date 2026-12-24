extends VBoxContainer
## Unified in-game Settings & Controls page inside the pause optical frame.

signal back_requested

const UI_FX := preload("res://scenes/ui/projection_audio.gd")
const PREFS := preload("res://scenes/ui/user_settings.gd")
const BINDINGS := preload("res://scenes/gameplay/input_bindings.gd")
const OPTICAL := preload("res://scenes/gameplay/optical_ui.gd")
const PROJECTION := preload("res://scenes/gameplay/projection_menu.gd")

var save_path := PREFS.DEFAULT_PATH
var values: Dictionary = {}
var active_tab := 0
var dirty := false
var refreshing := false
var waiting_action: StringName = &""
var waiting_slot := -1

var tab_buttons: Array[Button] = []
var hint_label: Label
var back_button: Button
var controls_page: HBoxContainer
var audio_page: VBoxContainer
var keys_page: VBoxContainer
var keys_scroll: ScrollContainer
var keys_list: VBoxContainer
var volume_sliders: Dictionary = {}
var volume_labels: Dictionary = {}
var mode_option: OptionButton
var size_option: OptionButton
var vsync_toggle: CheckButton
var binding_buttons: Dictionary = {}


func setup(path: String, initial_tab := 0) -> void:
	save_path = path
	active_tab = clampi(initial_tab, 0, 2)
	BINDINGS.ensure_actions()
	values = PREFS.read_preferences(save_path)
	dirty = false
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 11)
	_build_header()
	_build_toolbar()
	var rule := ColorRect.new()
	rule.custom_minimum_size.y = 1
	rule.color = Color("63f6e940")
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rule)
	_build_controls_page()
	_build_audio_display_page()
	_build_keys_page()
	_refresh_controls_values()
	show_tab(active_tab)


func _build_header() -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	add_child(header)
	var emblem := Control.new()
	emblem.custom_minimum_size = Vector2(30, 30)
	emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	emblem.draw.connect(func():
		var c := OPTICAL.LIGHT
		for pair in [[7.0, 11.0], [15.0, 20.0], [23.0, 14.0]]:
			var y: float = pair[0]
			var kx: float = pair[1]
			emblem.draw_line(Vector2(3, y), Vector2(27, y), c, 2.0)
			emblem.draw_rect(Rect2(kx - 2.5, y - 3.0, 5.0, 6.0), c, true))
	header.add_child(emblem)
	var title := _txt("设置与操作", 30, OPTICAL.WHITE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(spacer)
	back_button = _make_compact_button("Esc  回到菜单", 154)
	back_button.pressed.connect(save_and_request_back)
	header.add_child(back_button)


func _build_toolbar() -> void:
	var toolbar := HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 14)
	add_child(toolbar)
	var group := ButtonGroup.new()
	var labels := ["操作说明", "声音与画面", "按键设置"]
	for i in labels.size():
		var tab := Button.new()
		tab.text = labels[i]
		tab.toggle_mode = true
		tab.button_group = group
		tab.button_pressed = active_tab == i
		tab.custom_minimum_size = Vector2(104, 34)
		tab.add_theme_font_size_override("font_size", 16)
		tab.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		tab.add_theme_stylebox_override("hover", _strip(Color("14323c")))
		for state in ["pressed", "hover_pressed", "focus"]:
			tab.add_theme_stylebox_override(state, _underline())
		tab.add_theme_color_override("font_color", OPTICAL.MUTED)
		tab.add_theme_color_override("font_hover_color", OPTICAL.WHITE)
		tab.add_theme_color_override("font_pressed_color", PROJECTION.CYAN)
		tab.add_theme_color_override("font_hover_pressed_color", PROJECTION.CYAN)
		tab.pressed.connect(show_tab.bind(i))
		toolbar.add_child(tab)
		tab_buttons.append(tab)
	hint_label = _txt("", 14, Color("8fb2bc"))
	hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	toolbar.add_child(hint_label)


func show_tab(index: int) -> void:
	if not waiting_action.is_empty():
		cancel_capture()
	active_tab = clampi(index, 0, 2)
	for i in tab_buttons.size():
		tab_buttons[i].set_pressed_no_signal(i == active_tab)
	controls_page.visible = active_tab == 0
	audio_page.visible = active_tab == 1
	keys_page.visible = active_tab == 2
	if active_tab == 0:
		_rebuild_controls_overview()
		hint_label.text = "当前键位方案  ·  可在按键设置中修改"
	elif active_tab == 1:
		hint_label.text = "调整即时生效，返回时自动保存"
	else:
		keys_scroll.scroll_vertical = 0
		_refresh_binding_labels()
		hint_label.text = "点选按键后输入；Esc 取消，Backspace 清除"


func _build_controls_page() -> void:
	controls_page = HBoxContainer.new()
	controls_page.add_theme_constant_override("separation", 26)
	add_child(controls_page)


func _rebuild_controls_overview() -> void:
	for child in controls_page.get_children():
		controls_page.remove_child(child)
		child.queue_free()
	var left_col := VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.add_theme_constant_override("separation", 6)
	controls_page.add_child(left_col)
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 6)
	controls_page.add_child(right_col)
	var move_info := _movement_key_labels()
	_section_header(left_col, "01", "移动")
	_controls_row(left_col, "移动", "上下左右移动", move_info.keys, move_info.alt)
	_controls_row(left_col, "加速移动", "按住冲刺", _action_key_labels(&"b_sprint"))
	var left_gap := Control.new()
	left_gap.custom_minimum_size.y = 4
	left_col.add_child(left_gap)
	_section_header(left_col, "02", "交互与探索")
	_controls_row(left_col, "交互", "终端 / 开关 / 管道 / 接口", _action_key_labels(&"interact"))
	_controls_row(left_col, "继续对话", "对话下一步", _action_key_labels(&"dialogue_next"))
	_controls_row(left_col, "打开背包", "查看图纸与关键物品", _action_key_labels(BINDINGS.INVENTORY))
	_section_header(right_col, "03", "战斗与武器")
	_controls_row(right_col, "瞄准", "移动光标调整方向", ["鼠标移动"])
	_controls_row(right_col, "射击", "发射脉冲 / 散射攻击", _action_key_labels(&"shoot"))
	_controls_row(right_col, "切换攻击手臂", "脉冲臂 / 散射臂切换", _action_key_labels(BINDINGS.SWITCH_ARM))
	var right_gap := Control.new()
	right_gap.custom_minimum_size.y = 4
	right_col.add_child(right_gap)
	_section_header(right_col, "04", "协议与系统")
	_controls_row(right_col, "退出维护协议", "退出第二关维护协议", _action_key_labels(&"protocol_exit"))
	_controls_row(right_col, "暂停 / 返回", "打开菜单或返回", _action_key_labels(&"pause"))


func _build_audio_display_page() -> void:
	audio_page = VBoxContainer.new()
	audio_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	audio_page.custom_minimum_size.y = 390
	audio_page.add_theme_constant_override("separation", 14)
	add_child(audio_page)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 26)
	audio_page.add_child(cols)
	var left_col := VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.add_theme_constant_override("separation", 10)
	cols.add_child(left_col)
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 10)
	cols.add_child(right_col)

	_section_header(left_col, "01", "声音")
	_add_slider_row(left_col, "总音量", "master")
	_add_slider_row(left_col, "背景音乐", "music")
	_add_slider_row(left_col, "界面音效", "ui")

	_section_header(right_col, "02", "画面")
	mode_option = OptionButton.new()
	mode_option.add_item("窗口")
	mode_option.add_item("全屏")
	_style_option_button(mode_option)
	_add_choice_row(right_col, "显示模式", mode_option)
	mode_option.item_selected.connect(func(index: int):
		if refreshing:
			return
		values.fullscreen = index == 1
		dirty = true
		PREFS.apply_display(values, get_window())
		_refresh_display_state())

	size_option = OptionButton.new()
	for dims in PREFS.WINDOW_SIZES:
		size_option.add_item("%d × %d" % [dims.x, dims.y])
	_style_option_button(size_option)
	_add_choice_row(right_col, "窗口分辨率", size_option)
	size_option.item_selected.connect(func(index: int):
		if refreshing:
			return
		values["size"] = PREFS.WINDOW_SIZES[index]
		dirty = true
		PREFS.apply_display(values, get_window()))

	vsync_toggle = CheckButton.new()
	vsync_toggle.text = "开启"
	_style_check_button(vsync_toggle)
	_add_choice_row(right_col, "垂直同步", vsync_toggle)
	vsync_toggle.toggled.connect(func(enabled: bool):
		if refreshing:
			return
		values.vsync = enabled
		vsync_toggle.text = "开启" if enabled else "关闭"
		dirty = true
		PREFS.apply_display(values, get_window()))

	var audio_spacer := Control.new()
	audio_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	audio_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	audio_page.add_child(audio_spacer)
	var footer := HBoxContainer.new()
	audio_page.add_child(footer)
	var note := _txt("所有声音与画面选项与首页设置同步", 14, Color("8fb2bc"))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(note)
	var reset_btn := _make_compact_button("恢复默认", 136)
	reset_btn.pressed.connect(_reset_audio_display)
	footer.add_child(reset_btn)


func _build_keys_page() -> void:
	keys_page = VBoxContainer.new()
	keys_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	keys_page.add_theme_constant_override("separation", 8)
	add_child(keys_page)

	var col_headers := HBoxContainer.new()
	col_headers.add_theme_constant_override("separation", 12)
	var header_margin := MarginContainer.new()
	header_margin.add_theme_constant_override("margin_left", 14)
	header_margin.add_theme_constant_override("margin_right", 22)
	header_margin.add_child(col_headers)
	keys_page.add_child(header_margin)
	for entry in [["操作", 0, true], ["主按键", 190, false], ["备用按键", 190, false]]:
		var lbl := _txt(entry[0], 14, Color("8fb2bc"))
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if entry[2] else HORIZONTAL_ALIGNMENT_CENTER
		if entry[2]:
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			lbl.custom_minimum_size.x = entry[1]
		col_headers.add_child(lbl)

	keys_scroll = ScrollContainer.new()
	keys_scroll.custom_minimum_size.y = 310
	keys_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	keys_scroll.follow_focus = true
	var rail := keys_scroll.get_v_scroll_bar()
	rail.add_theme_stylebox_override("scroll", _strip(Color("132933"), 2))
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		rail.add_theme_stylebox_override(state, _strip(Color("578d90") if state == "grabber" else PROJECTION.CYAN, 2))
	keys_page.add_child(keys_scroll)

	keys_list = VBoxContainer.new()
	keys_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	keys_list.add_theme_constant_override("separation", 5)
	keys_scroll.add_child(keys_list)

	for i in BINDINGS.ACTIONS.size():
		var action: StringName = BINDINGS.ACTIONS[i]
		var box := _row_card(keys_list, 5)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		box.add_child(row)
		var name_lbl := _txt(BINDINGS.LABELS[i], 16, OPTICAL.WHITE)
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_lbl)
		var slots: Array[Button] = []
		for slot in 2:
			var btn := _make_compact_button("", 190)
			btn.custom_minimum_size = Vector2(190, 34)
			btn.pressed.connect(_start_capture.bind(action, slot))
			row.add_child(btn)
			slots.append(btn)
			if action == &"pause" and slot == 1:
				btn.disabled = true
				btn.focus_mode = Control.FOCUS_NONE
		binding_buttons[String(action)] = slots

	var footer := HBoxContainer.new()
	keys_page.add_child(footer)
	var note := _txt("Esc 始终保留为暂停 / 返回", 14, Color("8fb2bc"))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(note)
	var reset_btn := _make_compact_button("恢复默认", 136)
	reset_btn.pressed.connect(_reset_bindings)
	footer.add_child(reset_btn)


func _refresh_controls_values() -> void:
	refreshing = true
	for key in volume_sliders:
		volume_sliders[key].value = values[key] * 100.0
		volume_labels[key].text = "%d%%" % roundi(values[key] * 100.0)
	mode_option.select(1 if values.fullscreen else 0)
	var idx := PREFS.WINDOW_SIZES.find(values["size"])
	size_option.select(idx if idx >= 0 else 0)
	vsync_toggle.set_pressed_no_signal(values.vsync)
	vsync_toggle.text = "开启" if values.vsync else "关闭"
	_refresh_display_state()
	_refresh_binding_labels()
	refreshing = false


func _refresh_display_state() -> void:
	size_option.disabled = values.fullscreen
	size_option.tooltip_text = "全屏使用显示器分辨率" if values.fullscreen else "仅影响窗口大小"


func _refresh_binding_labels() -> void:
	if values.is_empty():
		return
	for action in BINDINGS.ACTIONS:
		var slots: Array = binding_buttons[String(action)]
		for i in 2:
			slots[i].text = "Esc（保留）" if action == &"pause" and i == 1 else BINDINGS.label(values.bindings[String(action)][i])


func _reset_audio_display() -> void:
	var kept_bindings: Dictionary = values.bindings
	values = PREFS.defaults()
	values.bindings = kept_bindings
	dirty = true
	PREFS.apply_audio(values)
	PREFS.apply_display(values, get_window())
	_refresh_controls_values()
	hint_label.text = "声音与画面已恢复默认"


func _reset_bindings() -> void:
	if not waiting_action.is_empty():
		cancel_capture()
	values.bindings = BINDINGS.defaults()
	dirty = true
	BINDINGS.apply(values.bindings)
	_refresh_binding_labels()
	hint_label.text = "按键已恢复默认"


func _start_capture(action: StringName, slot: int) -> void:
	if not waiting_action.is_empty():
		cancel_capture()
	waiting_action = action
	waiting_slot = slot
	binding_buttons[String(action)][slot].text = "等待输入…"
	hint_label.text = "请按单个键或鼠标键；Esc 取消，Backspace 清除"


func cancel_capture(message: String = "已取消修改") -> void:
	if waiting_action.is_empty():
		return
	var focus_btn: Button = binding_buttons[String(waiting_action)][waiting_slot]
	waiting_action = &""
	waiting_slot = -1
	_refresh_binding_labels()
	hint_label.text = message
	focus_btn.grab_focus()


func capture_event(event: InputEvent) -> bool:
	if waiting_action.is_empty():
		return false
	if not event is InputEventKey and not event is InputEventMouseButton:
		return false
	if not event.is_pressed() or event.is_echo():
		return true
	if event is InputEventKey:
		var code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if code == KEY_ESCAPE:
			cancel_capture()
			return true
		if code == KEY_BACKSPACE:
			var slots: Array = values.bindings[String(waiting_action)]
			if slots[1 - waiting_slot] == null and waiting_action != &"pause":
				UI_FX.reject(self)
				hint_label.text = "至少保留一个按键，请重新输入"
				return true
			slots[waiting_slot] = null
			dirty = true
			BINDINGS.apply(values.bindings)
			cancel_capture("按键已清除")
			return true
		if (event.ctrl_pressed or event.alt_pressed or event.meta_pressed or event.shift_pressed) and code not in [KEY_SHIFT, KEY_CTRL, KEY_ALT]:
			UI_FX.reject(self)
			hint_label.text = "请按单个键，不使用组合键"
			return true
	var binding := BINDINGS.encode(event)
	if not BINDINGS.valid(binding, waiting_action):
		UI_FX.reject(self)
		hint_label.text = "该按键已保留或不支持，请换一个"
		return true
	var used := BINDINGS.conflict(values.bindings, waiting_action, waiting_slot, binding)
	if not used.is_empty():
		UI_FX.reject(self)
		hint_label.text = "已用于“%s”，请换一个按键" % used
		return true
	values.bindings[String(waiting_action)][waiting_slot] = binding
	dirty = true
	BINDINGS.apply(values.bindings)
	cancel_capture("按键已更新：" + BINDINGS.label(binding))
	return true


func popup_visible() -> bool:
	return (is_instance_valid(mode_option) and mode_option.get_popup().visible) \
		or (is_instance_valid(size_option) and size_option.get_popup().visible)


func handle_scroll(event: InputEvent) -> bool:
	if active_tab != 2 or not is_instance_valid(keys_scroll):
		return false
	var amount: float
	if event is InputEventPanGesture:
		amount = event.delta.y
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		amount = event.factor * (-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
	else:
		return false
	if keys_scroll.get_global_rect().has_point(event.position):
		keys_scroll.get_v_scroll_bar().value += amount * 24.0
		return true
	return false


func save_if_dirty() -> bool:
	if not waiting_action.is_empty():
		cancel_capture()
	if not dirty:
		return true
	if PREFS.save_preferences(values, save_path) != OK:
		UI_FX.reject(self)
		hint_label.text = "保存失败，请重试"
		return false
	dirty = false
	return true


func save_and_request_back() -> void:
	if save_if_dirty():
		back_requested.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and not waiting_action.is_empty():
		cancel_capture()


func _section_header(parent: VBoxContainer, number: String, heading: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(3, 16)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.color = OPTICAL.LIGHT
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(bar)
	var num_label := _txt(number, 14, OPTICAL.LIGHT)
	num_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(num_label)
	var heading_label := _txt(heading, 15, Color("bed5d5"))
	heading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(heading_label)


func _row_card(parent: VBoxContainer, pad_y := 7) -> PanelContainer:
	var box := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("14344088")
	style.border_width_bottom = 1
	style.border_color = Color("578d9038")
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = pad_y
	style.content_margin_bottom = pad_y
	box.add_theme_stylebox_override("panel", style)
	parent.add_child(box)
	return box


func _controls_row(parent: VBoxContainer, title_text: String, desc_text: String, keys: Array, alt_text: String = "") -> void:
	var box := _row_card(parent, 7)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_col.add_theme_constant_override("separation", 1)
	row.add_child(text_col)
	var name_label := _txt(title_text, 17, OPTICAL.WHITE)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	text_col.add_child(name_label)
	var desc_label := _txt(desc_text, 13, Color("8fb2bc"))
	desc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	text_col.add_child(desc_label)
	var keys_box := HBoxContainer.new()
	keys_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	keys_box.add_theme_constant_override("separation", 6)
	row.add_child(keys_box)
	for key_text in keys:
		keys_box.add_child(_keycap(String(key_text)))
	if not alt_text.is_empty():
		var alt_label := _txt(alt_text, 13, Color("8fb2bc"))
		alt_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		keys_box.add_child(alt_label)


func _keycap(key_text: String) -> PanelContainer:
	var cap := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("0c2632e0")
	style.border_color = Color("6bffed99")
	style.set_border_width_all(1)
	style.border_width_bottom = 2
	style.set_corner_radius_all(3)
	style.content_margin_left = 9 if key_text.length() > 1 else 8
	style.content_margin_right = 9 if key_text.length() > 1 else 8
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	cap.add_theme_stylebox_override("panel", style)
	var lbl := _txt(key_text, 14, OPTICAL.LIGHT)
	lbl.custom_minimum_size.x = 14
	cap.add_child(lbl)
	return cap


func _add_slider_row(parent: VBoxContainer, label_text: String, key: String) -> void:
	var box := _row_card(parent, 12)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	var lbl := _txt(label_text, 17, OPTICAL.WHITE)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	lbl.custom_minimum_size.x = 96
	row.add_child(lbl)
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 1
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size.y = 26
	var track := StyleBoxFlat.new()
	track.bg_color = Color("203941")
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	track.set_corner_radius_all(2)
	slider.add_theme_stylebox_override("slider", track)
	var fill: StyleBoxFlat = track.duplicate()
	fill.bg_color = OPTICAL.LIGHT
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)
	row.add_child(slider)
	volume_sliders[key] = slider
	var num := _txt("100%", 15, OPTICAL.LIGHT)
	num.custom_minimum_size.x = 50
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(num)
	volume_labels[key] = num
	slider.value_changed.connect(func(value: float):
		num.text = "%d%%" % roundi(value)
		if refreshing:
			return
		values[key] = value / 100.0
		dirty = true
		PREFS.apply_audio(values))


func _add_choice_row(parent: VBoxContainer, label_text: String, control: Control) -> void:
	var box := _row_card(parent, 10)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	var lbl := _txt(label_text, 17, OPTICAL.WHITE)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	lbl.custom_minimum_size.x = 112
	row.add_child(lbl)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)


func _make_compact_button(caption: String, width: float) -> Button:
	var btn := Button.new()
	btn.text = caption
	btn.custom_minimum_size = Vector2(width, 36)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.add_theme_font_size_override("font_size", 15)
	btn.add_theme_color_override("font_color", OPTICAL.WHITE)
	btn.add_theme_color_override("font_hover_color", OPTICAL.LIGHT)
	btn.add_theme_color_override("font_focus_color", OPTICAL.LIGHT)
	btn.add_theme_color_override("font_pressed_color", OPTICAL.WHITE)
	btn.add_theme_color_override("font_disabled_color", Color("6f8d96"))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("0c2632cc")
	normal.border_color = Color("6bffed66")
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(3)
	normal.content_margin_left = 12
	normal.content_margin_right = 12
	normal.content_margin_top = 5
	normal.content_margin_bottom = 5
	var active: StyleBoxFlat = normal.duplicate()
	active.bg_color = Color("165a66dd")
	active.border_color = OPTICAL.LIGHT
	var disabled_style: StyleBoxFlat = normal.duplicate()
	disabled_style.bg_color = Color("0a1e2888")
	disabled_style.border_color = Color("4a6e7744")
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("disabled", disabled_style)
	for state in ["hover", "focus", "pressed", "hover_pressed"]:
		btn.add_theme_stylebox_override(state, active)
	btn.mouse_entered.connect(func():
		if not btn.disabled:
			btn.grab_focus())
	return btn


func _style_option_button(btn: OptionButton) -> void:
	btn.custom_minimum_size.y = 34
	btn.add_theme_font_size_override("font_size", 15)
	btn.add_theme_color_override("font_color", OPTICAL.WHITE)
	btn.add_theme_color_override("font_hover_color", OPTICAL.LIGHT)
	btn.add_theme_color_override("font_focus_color", OPTICAL.LIGHT)
	btn.add_theme_color_override("font_disabled_color", Color("6f8d96"))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("0c2632e0")
	normal.border_color = Color("6bffed66")
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(3)
	normal.content_margin_left = 12
	normal.content_margin_right = 12
	normal.content_margin_top = 5
	normal.content_margin_bottom = 5
	var active: StyleBoxFlat = normal.duplicate()
	active.bg_color = Color("165a66dd")
	active.border_color = OPTICAL.LIGHT
	var disabled_style: StyleBoxFlat = normal.duplicate()
	disabled_style.bg_color = Color("0a1e2888")
	disabled_style.border_color = Color("4a6e7744")
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("disabled", disabled_style)
	for state in ["hover", "focus", "pressed", "hover_pressed"]:
		btn.add_theme_stylebox_override(state, active)


func _style_check_button(btn: CheckButton) -> void:
	btn.custom_minimum_size.y = 34
	btn.add_theme_font_size_override("font_size", 15)
	btn.add_theme_color_override("font_color", OPTICAL.WHITE)
	btn.add_theme_color_override("font_hover_color", OPTICAL.LIGHT)
	btn.add_theme_color_override("font_focus_color", OPTICAL.LIGHT)
	btn.add_theme_color_override("font_pressed_color", OPTICAL.LIGHT)
	btn.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	btn.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	btn.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	btn.add_theme_stylebox_override("focus", _underline())


func _action_key_labels(action: StringName) -> Array[String]:
	var result: Array[String] = []
	if InputMap.has_action(action):
		for event in InputMap.action_get_events(action):
			var binding := BINDINGS.encode(event)
			if binding.is_empty():
				continue
			var text := BINDINGS.label(binding)
			if text == "Escape":
				text = "Esc"
			if text not in result:
				result.append(text)
			if result.size() == 2:
				break
	if action == &"pause" and "Esc" not in result:
		result.append("Esc")
	if result.is_empty():
		result.append("Esc" if action == &"pause" else "未设置")
	return result


func _movement_key_labels() -> Dictionary:
	var actions: Array[StringName] = [&"move_up", &"move_left", &"move_down", &"move_right"]
	var arrows: Array[int] = [KEY_UP, KEY_LEFT, KEY_DOWN, KEY_RIGHT]
	var primaries: Array[String] = []
	var has_all_arrows := true
	for i in actions.size():
		var action := actions[i]
		var found_primary := ""
		var found_arrow := false
		if InputMap.has_action(action):
			for event in InputMap.action_get_events(action):
				var binding := BINDINGS.encode(event)
				if binding.is_empty():
					continue
				if binding.type == "key" and binding.code == arrows[i]:
					found_arrow = true
				if found_primary.is_empty():
					found_primary = BINDINGS.label(binding)
		if not found_arrow:
			has_all_arrows = false
		primaries.append(found_primary if not found_primary.is_empty() else "?")
	if primaries == ["Up", "Left", "Down", "Right"]:
		return {"keys": ["方向键"], "alt": ""}
	return {"keys": primaries, "alt": "或 方向键" if has_all_arrows else ""}


func _txt(value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _strip(background: Color, margin := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.set_content_margin_all(margin)
	return style


func _underline() -> StyleBoxFlat:
	var style := _strip(Color.TRANSPARENT)
	style.border_width_bottom = 2
	style.border_color = PROJECTION.CYAN
	return style
