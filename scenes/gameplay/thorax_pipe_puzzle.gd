extends "res://scenes/gameplay/thorax_puzzle_panel.gd"

const TILE := 86
const START := [6, 3, 9, 9, 12, 6]
var pipes := START.duplicate()
var buttons: Array[Button] = []
var connected := {}


func _build(layout: VBoxContainer) -> void:
	_caption(layout, "管路校准", 24, GOLD)
	_caption(layout, "点击管路旋转，接通左右两端", 16, Color("dfebec"))
	board.custom_minimum_size = Vector2(390, TILE * 2)
	layout.add_child(board)
	board.draw.connect(_draw_pipes)
	for i in pipes.size():
		var button := Button.new()
		button.flat = true
		button.position = _center(i) - Vector2.ONE * 41
		button.size = Vector2(82, 82)
		button.pressed.connect(rotate_pipe.bind(i))
		button.focus_entered.connect(board.queue_redraw)
		button.focus_exited.connect(board.queue_redraw)
		board.add_child(button)
		buttons.append(button)
	_caption(layout, "方向键选择     %s  旋转" % BINDINGS.action_label(&"interact"), 14, Color("abc5cd"))


func reset() -> void:
	super.reset()
	pipes = START.duplicate()


func present() -> void:
	if visible or complete:
		return
	get_tree().paused = true
	show()
	buttons[0].grab_focus()
	_trace()


func _input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("interact"):
		return
	get_viewport().set_input_as_handled()
	for i in buttons.size():
		if buttons[i].has_focus():
			rotate_pipe(i)
			return


func rotate_pipe(index: int) -> void:
	if not visible or complete:
		return
	var mask: int = pipes[index]
	pipes[index] = ((mask << 1) & 15) | (mask >> 3)
	_trace()


func _trace() -> void:
	# The four bits represent north, east, south and west. Follow the inlet.
	connected.clear()
	board.queue_redraw()
	var index := 0
	var incoming := 8
	while not connected.has(index):
		var mask: int = pipes[index]
		if not (mask & incoming):
			return
		connected[index] = true
		var out := mask ^ incoming
		if index == 5 and out == 2:
			_finish()
			return
		match out:
			1, 4: index += -3 if out == 1 else 3
			2, 8:
				if (out == 2 and index % 3 == 2) or (out == 8 and index % 3 == 0):
					return
				index += 1 if out == 2 else -1
		if index < 0 or index >= pipes.size():
			return
		incoming = ((out << 2) | (out >> 2)) & 15


func _center(i: int) -> Vector2:
	return Vector2(109 + i % 3 * TILE, 43 + floori(i / 3.0) * TILE)


func _draw_pipes() -> void:
	for i in pipes.size():
		var c := _center(i)
		var tile := Rect2(c - Vector2.ONE * 40, Vector2.ONE * 80)
		board.draw_rect(tile, Color("0a1621"))
		board.draw_rect(tile, GOLD if buttons[i].has_focus() else Color("344b57"), false, 2)
		var tint := FLOW if connected.has(i) else Color("8295a3")
		for d in 4:
			if pipes[i] & (1 << d):
				var end: Vector2 = c + [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT][d] * 43
				board.draw_line(c, end, Color("384855"), 21)
				board.draw_line(c, end, tint, 11)
		board.draw_circle(c, 13, Color("42525d"))
		board.draw_circle(c, 10, tint)
		board.draw_circle(c, 4, Color("1b303a"))
	for i in [0, 5]:
		var port := _center(i) + Vector2.LEFT * (43 if i == 0 else -43)
		var edge := port + Vector2.LEFT * (42 if i == 0 else -42)
		var tint := FLOW if i == 0 or complete else GOLD
		board.draw_line(edge, port, tint, 11)
		board.draw_circle(edge, 15, Color("384855"))
		board.draw_circle(edge, 10, tint)
