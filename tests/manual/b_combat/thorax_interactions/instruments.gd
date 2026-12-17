extends CanvasLayer
## Placed last to consume test keys even while the game tree is stopped.
var host
var debug := false
var clock := 0.0
var _readout := Label.new()
var _legend := Label.new()


func _ready() -> void:
	layer = 94
	process_mode = Node.PROCESS_MODE_ALWAYS
	for label in [_legend, _readout]:
		add_child(label)
		label.theme = preload("res://scenes/gameplay/spine_flow_theme.tres")
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_color_override(&"font_color", Color("e2f9f6"))
		label.add_theme_color_override(&"font_outline_color", Color("091321"))
		label.add_theme_constant_override(&"outline_size", 5)
	_legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_legend.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_legend.offset_top = -42
	_legend.text = "1  电闸     2  管路     3  双核心         R  重玩     P  重置     F2  数据     Esc  返回"
	_readout.position = Vector2(12, 84)
	_readout.hide()
	get_viewport().size_changed.connect(_fit)
	_fit()


func _fit() -> void:
	var s := get_viewport().get_visible_rect().size
	_legend.add_theme_font_size_override("font_size", clampi(roundi(s.x / 71), 10, 24))
	_readout.add_theme_font_size_override("font_size", clampi(roundi(s.x / 81), 10, 21))


func _input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
	if key not in [KEY_1, KEY_2, KEY_3, KEY_R, KEY_P, KEY_F2]:
		return
	get_viewport().set_input_as_handled()
	if not event.pressed or event.echo:
		return
	match key:
		KEY_F2:
			debug = not debug
			_readout.visible = debug
		KEY_P:
			clock = 0.0
			host.restart_trial(0)
		KEY_R: host.restart_trial(host.selected)
		_: host.restart_trial(key - KEY_1 + 1)


func _physics_process(_delta: float) -> void:
	clock += 1.0 / Engine.physics_ticks_per_second
	var pipe = host.left_rescue.puzzle
	var sync = host.left_rescue.sync_puzzle
	var power = host.calibrator
	_legend.visible = not (pipe.visible or sync.visible or power.is_open() or host.left_rescue.is_dialogue_open())
	if not debug:
		return
	var clip := "待机"
	var window := "—"
	var frame := 0
	if power.is_open():
		clip = power._track()
		frame = power._index + 1
		var index: int = power.current_reel()
		if index >= 0:
			frame = power.get_roll_frame(index)
			window = "滚轮 %d  %s" % [index + 1, "扣合" if power.is_lockable(index) else "等待"]
	elif pipe.visible:
		clip = pipe.phase
		frame = pipe.phase_frame()
		window = "可转" if pipe.phase == &"idle" else "等待"
	elif sync.visible:
		clip = sync.phase
		frame = sync.phase_frame()
		window = "%.2fs %s" % [sync.window_seconds(), "接通" if sync.can_sync() else "等待"]
	var distance := INF
	for enemy in host.night_encounter._actors_by_circuit.values():
		if enemy.get_encounter_state() != &"waiting":
			distance = minf(distance, host.player.global_position.distance_to(enemy.global_position))
	_readout.text = "\n".join([
		"世界 %.2f×   %.2fs" % [0.0 if get_tree().paused else Engine.time_scale, clock],
		"%s   F%d" % [clip, frame],
		"窗口  " + window,
		"管路 %d/16   同步 %d/3" % [pipe.connected.size(), sync.stage],
		"相位差 %.1f°" % sync.phase_gap(),
		"提交  %d / %d / %d" % host.commits,
		"生命 %d   麻痹 %s" % [host.player.health, "是" if host.player.is_paralyzed() else "否"],
		"清扫者  %d px" % roundi(minf(9999, distance))
	])
