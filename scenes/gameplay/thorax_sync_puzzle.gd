extends "res://scenes/gameplay/thorax_puzzle_panel.gd"

const TARGETS := [2, 5, 3]
var stage := 0
var clock := 0.0
var message := Label.new()
var trigger := Button.new()


func _build(layout: VBoxContainer) -> void:
	layout.theme = Theme.new()
	layout.theme.default_font = preload("res://scenes/gameplay/thorax_story_font.tres")
	_caption(layout, "双机同步", 24, GOLD)
	_caption(layout, "孪生机稳住上排，等下排的灯对齐时接通", 18, Color.WHITE)
	board.custom_minimum_size = Vector2(420, 120)
	layout.add_child(board)
	board.draw.connect(_draw_rows)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(message)
	trigger.text = "%s   接通" % BINDINGS.action_label(&"interact")
	trigger.pressed.connect(_sync)
	layout.add_child(trigger)


func reset() -> void:
	super.reset()
	stage = 0


func present() -> void:
	if visible or complete:
		return
	clock = 0
	get_tree().paused = true
	show()
	trigger.grab_focus()
	_feedback("等我的灯亮")
	board.queue_redraw()


func _process(delta: float) -> void:
	if visible and not complete:
		clock += delta
		board.queue_redraw()


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		_sync()


func _slot() -> int:
	return roundi(pingpong(clock * 2.1, 6.0))


func _feedback(line: String) -> void:
	message.text = "孪生机  ·  %s     %d / 3" % [line, stage]


func _sync() -> void:
	if complete or not visible:
		return
	if _slot() != TARGETS[stage]:
		_feedback("别急，再等一轮。")
		return
	stage += 1
	_feedback("接通了！" if stage == 3 else "对了，换下一组。")
	if stage == 3:
		_finish()
	else:
		clock = 0
	board.queue_redraw()


func _draw_rows() -> void:
	var target: int = TARGETS[mini(stage, 2)]
	var slot := target if complete else _slot()
	for row in 2:
		var y := 30 + row * 60
		var tint := FLOW if row == 0 else GOLD
		board.draw_string(preload("res://scenes/gameplay/thorax_story_font.tres"), Vector2(6, y+6),
			"孪生机" if row == 0 else "小一", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, tint)
		board.draw_line(Vector2(90,y), Vector2(390,y), Color("42525d"), 6)
		for i in 7:
			var pos := Vector2(90 + i*50, y)
			board.draw_circle(pos, 17, Color("44566b"))
			board.draw_circle(pos, 13, tint if i == (target if row == 0 else slot) else Color("091520"))
	var x := 90 + target * 50
	board.draw_rect(Rect2(x-22, 6, 44, 108), GOLD if slot == target else FLOW, false, 2)
