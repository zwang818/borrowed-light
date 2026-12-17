extends "res://scenes/gameplay/thorax_level.gd"
## F6 only. This scene deliberately never receives a player save path.

var _debug_layer: TrialKeys


func _ready() -> void:
	transfer_payload = {"state": {"assembled": true, "ammo": 4, "hauler_parts_collected": true}}
	await super._ready()
	_debug_layer = TrialKeys.new()
	_debug_layer.host = self
	add_child(_debug_layer)
	restart_trial()


func restart_trial(stage := 0) -> void:
	gantry_session.abort()
	_reset_breaker()
	menus.close_and_resume()
	for panel in [item_acquisition, item_submission, inventory]:
		if panel.visible:
			panel.dismiss()
	lighting.reset_lighting()
	night_encounter.reset_encounter()
	_calibrated.clear()
	_locked_reels.clear()
	save_data.thorax_flow = {"phase": SALVAGE.RUNNING}
	left_rescue.restore_snapshot({"phase": "COMPLETE", "rescue_version": 2})
	player.restore_player(gantry_check.global_position, player.max_health, [&"pulse_gun"])
	player.pressure = 4
	player.pressure_changed.emit(player.pressure)
	player.clear_paralysis()
	player.velocity = Vector2.ZERO
	player.controls_enabled = true
	player.reset_physics_interpolation()
	gantry.set_gantry_state(false, true)
	gantry.puzzle.restore_snapshot({}, false)
	_refresh_salvage_points()
	$HUD.show()
	_update_camera()
	camera.reset_smoothing()
	camera.force_update_scroll()
	status.hide()
	arrival_notice_left = 0
	_save_journey()
	if stage > 0:
		_use_objective()
		gantry.puzzle.debug_stage(stage)


class TrialKeys extends CanvasLayer:
	const LABELS := ["启动解锁", "普通抓取", "超重提升失败", "压力台解锁", "导电板旋转", "重载模式变形", "重型挡板搬运", "完整空间解谜"]
	var host
	var card := PanelContainer.new()
	var legend := Label.new()
	var pause_owner := false

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		layer = 115
		add_child(legend)
		legend.theme = preload("res://scenes/gameplay/spine_flow_theme.tres")
		legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
		legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		legend.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		legend.offset_top = 12
		legend.add_theme_color_override(&"font_outline_color", Color("071221"))
		legend.add_theme_constant_override(&"outline_size", 5)
		legend.text = "F1  阶段    F2  挂点    F3  重载预览    F4  变形    P  重新试玩"
		var center := CenterContainer.new()
		add_child(center)
		center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		center.add_child(card)
		card.theme = legend.theme
		var style := StyleBoxFlat.new()
		style.set_content_margin_all(18.0)
		style.bg_color = Color("111d31fa")
		style.set_border_width_all(2)
		style.border_color = Color("c58745")
		card.add_theme_stylebox_override("panel", style)
		var list := VBoxContainer.new()
		card.add_child(list)
		var title := Label.new()
		title.text = "  检修吊臂     /     选择练习阶段  "
		title.add_theme_color_override("font_color", Color("ffc377"))
		list.add_child(title)
		for i in LABELS.size():
			var button := Button.new()
			button.text = "%d     %s" % [i+1, LABELS[i]]
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			button.pressed.connect(_select.bind(i+1))
			list.add_child(button)
		card.hide()

	func _select(index: int) -> void:
		card.hide()
		host.gantry.puzzle.process_mode = Node.PROCESS_MODE_ALWAYS
		if pause_owner:
			get_tree().paused = false
			pause_owner = false
		host.restart_trial(index)

	func _toggle() -> void:
		if card.visible:
			card.hide()
			if pause_owner:
				get_tree().paused = false
				pause_owner = false
			else:
				host.gantry.puzzle.process_mode = Node.PROCESS_MODE_ALWAYS
			return
		if host.gantry_session.active:
			if not host.gantry.puzzle.active:
				return
			host.gantry.puzzle.process_mode = Node.PROCESS_MODE_DISABLED
		elif not get_tree().paused:
			pause_owner = true
			get_tree().paused = true
		else:
			return
		card.show()

	func _process(_delta: float) -> void:
		legend.visible = not get_tree().paused

	func _input(event: InputEvent) -> void:
		if not event is InputEventKey:
			return
		var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
		if not card.visible and key not in [KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_P]:
			return
		get_viewport().set_input_as_handled()
		if not event.pressed or event.echo:
			return
		if key == KEY_P:
			host.gantry.puzzle.debug_draw = false
			_select(0)
		elif key == KEY_F1 or (key == KEY_ESCAPE and card.visible):
			_toggle()
		elif card.visible:
			if key >= KEY_1 and key <= KEY_8:
				_select(key - KEY_1 + 1)
		elif key == KEY_F2:
			host.gantry.puzzle.debug_draw = not host.gantry.puzzle.debug_draw
		elif host.gantry.puzzle.active or not get_tree().paused:
			if not host.gantry.puzzle.active:
				host.restart_trial(8)
			if key == KEY_F3:
				host.gantry.puzzle.debug_toggle_heavy()
			elif key == KEY_F4:
				host.gantry.puzzle.debug_transform()
