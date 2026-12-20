extends CanvasLayer
## Run-time starting points. The underlying room is paused, never reloaded.
const STARTS := preload("start_points.gd")
const FONT := preload("res://scenes/gameplay/spine_flow_theme.tres")
const GOLD := Color("efbf78")
const MINT := Color("8ed6d6")
const WHITE := Color("f6efe3")
const STEEL := Color("a4bbcc")

var room
var launcher := Button.new()
var screen := ColorRect.new()
var buttons: Dictionary[int, Button] = {}
var _paused_before := false


func setup(host: Node2D) -> void:
	room = host
	name = "StartSelector"
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 98
	add_child(launcher)
	launcher.theme = FONT
	launcher.name = "ChooseStart"
	launcher.text = "F1   战斗起点"
	launcher.focus_mode = Control.FOCUS_NONE
	launcher.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	launcher.offset_left = -153
	launcher.offset_right = -16
	launcher.offset_top = 16
	launcher.offset_bottom = 54
	_style_button(launcher, GOLD)
	launcher.add_theme_color_override("font_color", GOLD)
	launcher.pressed.connect(toggle)
	screen.name = "StartMenu"
	screen.color = Color(0.01, 0.025, 0.06, 0.8)
	screen.theme = FONT
	add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.hide()
	var center := CenterContainer.new()
	screen.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var background := _frame(Color("0c1623"), Color("576d82"))
	background.content_margin_left = 26
	background.content_margin_right = 26
	background.content_margin_top = 19
	background.content_margin_bottom = 19
	panel.add_theme_stylebox_override("panel", background)
	var body := VBoxContainer.new()
	panel.add_child(body)
	body.add_theme_constant_override("separation", 12)
	var top := HBoxContainer.new()
	body.add_child(top)
	var title := _label(top, "胸腔维护总机  /  战斗起点", WHITE, 24)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cancel := Button.new()
	cancel.text = "  Esc   返回  "
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.pressed.connect(close)
	_style_button(cancel, STEEL)
	top.add_child(cancel)
	_card(body, STARTS.Start.BOSS)
	_label(body, "分形态练习", GOLD, 15)
	var grid := GridContainer.new()
	body.add_child(grid)
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 9)
	for id in range(STARTS.Start.PALMS, STARTS.TITLES.size()):
		_card(grid, id)
	_label(body, "按数字键或点击选项重置战斗，回到门左按 E 开战。F2 查看判定。", STEEL, 15)


func _frame(fill: Color, stroke: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = stroke
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	return style


func _style_button(button: Button, accent: Color) -> void:
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_stylebox_override("normal", _frame(Color("101f2e"), Color("354c60")))
	button.add_theme_stylebox_override("focus", _frame(Color.TRANSPARENT, accent))
	button.add_theme_stylebox_override("hover", _frame(Color("1e3547"), accent))
	button.add_theme_stylebox_override("pressed", _frame(Color("2d4657"), accent))


func _label(parent: Control, text: String, color: Color, size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _card(parent: Control, id: int) -> void:
	var accent := GOLD if STARTS.is_practice(id) else MINT
	var button := Button.new()
	button.name = "Start%d" % id
	button.custom_minimum_size = Vector2(331, 73)
	button.pressed.connect(choose.bind(id))
	_style_button(button, accent)
	parent.add_child(button)
	buttons[id] = button
	var number := _label(button, str(id), accent, 24)
	number.position = Vector2(16, 17)
	var heading := _label(button, STARTS.TITLES[id], WHITE, 18)
	heading.position = Vector2(52, 9)
	var subtitle := _label(button, STARTS.NOTES[id], STEEL, 14)
	subtitle.position = Vector2(52, 39)


func toggle() -> void:
	if screen.visible:
		close()
		return
	_paused_before = get_tree().paused
	get_tree().paused = true
	launcher.hide()
	screen.show()
	buttons[room.start_point].grab_focus()


func close() -> void:
	if not screen.visible:
		return
	screen.hide()
	launcher.visible = not room._encounter_started or room.contacts.visible
	get_tree().paused = _paused_before


func choose(id: int) -> void:
	close()
	room.select_start(id)


func _input(event: InputEvent) -> void:
	if not room.entry_ready:
		return
	if screen.visible and event.is_action_released(room.player.shoot_action):
		# Forward the release while the player is paused so a flame cannot
		# remain latched when the menu closes.
		room.player._input(event)
		room.player.pulse_gun.cancel()
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var code: int = event.physical_keycode if event.physical_keycode else event.keycode
	match code:
		KEY_F1: toggle()
		KEY_F2: room.contacts.toggle()
		KEY_ESCAPE:
			if not screen.visible:
				return
			close()
		_:
			if not screen.visible:
				return
			if code >= KEY_0 and code <= KEY_4:
				choose(code - KEY_0)
			elif code >= KEY_KP_0 and code <= KEY_KP_4:
				choose(code - KEY_KP_0)
			else:
				return
	get_viewport().set_input_as_handled()
