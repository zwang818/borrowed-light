extends "res://scenes/gameplay/thorax_puzzle_panel.gd"

const CAPACITY := [5, 3]
const FONT := preload("res://scenes/gameplay/thorax_story_font.tres")
const BLUE := Color("65dcff")
var liters := [0, 0]
var controls: Array[Button] = []
var start := Button.new()


func _build(layout: VBoxContainer) -> void:
	layout.theme = Theme.new()
	layout.theme.default_font = FONT
	_caption(layout, "双罐冷却循环", 25, GOLD)
	_caption(layout, "让左罐恰好留有 4 格冷却液，再启动循环。", 18, Color.WHITE)
	board.custom_minimum_size = Vector2(448, 164)
	layout.add_child(board)
	board.draw.connect(_draw_tanks)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	layout.add_child(grid)
	for text in ["注满左罐", "注满右罐", "左罐  →  右罐", "右罐  →  左罐", "排空左罐", "排空右罐"]:
		var button := Button.new()
		button.text = text
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 32
		button.pressed.connect(_operate.bind(controls.size()))
		controls.append(button)
		grid.add_child(button)
	_caption(layout, "转移时，液体会流到一边空或另一边满为止。", 16, Color("b0cbd3"))
	start.text = "启动循环"
	start.pressed.connect(_activate)
	layout.add_child(start)


func present() -> void:
	if visible or complete:
		return
	show()
	get_tree().paused = true
	controls[0].grab_focus()
	_refresh()


func _input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("interact"):
		return
	get_viewport().set_input_as_handled()
	var focus := board.get_viewport().gui_get_focus_owner()
	if focus is Button and is_ancestor_of(focus) and not focus.disabled:
		focus.pressed.emit()


func _operate(index: int) -> void:
	if complete or not visible:
		return
	var side := index % 2
	var other := 1 - side
	if index < 2:
		liters[side] = CAPACITY[side]
	elif index < 4:
		var amount := mini(liters[side], CAPACITY[other] - liters[other])
		liters[side] -= amount
		liters[other] += amount
	else:
		liters[side] = 0
	_refresh()


func _refresh() -> void:
	start.disabled = liters[0] != 4
	start.text = "左罐已就位  ·  启动循环" if not start.disabled else "启动循环   %d / 4" % liters[0]
	if not start.disabled:
		start.grab_focus()
	board.queue_redraw()


func _activate() -> void:
	if visible and not complete and liters[0] == 4:
		start.text = "冷却液输送中…"
		_finish()


func _draw_tanks() -> void:
	var middle := board.size.x / 2
	board.draw_rect(Rect2(0, 0, board.size.x, 164), Color("081522"))
	board.draw_line(Vector2(middle-65, 95), Vector2(middle+65, 95), Color("495d71"), 12)
	board.draw_circle(Vector2(middle,95), 17, Color("96673c"))
	board.draw_circle(Vector2(middle,95), 13, Color("192937"))
	board.draw_circle(Vector2(middle,95), 7, FLOW if liters[0] == 4 else GOLD)
	for i in 2:
		var x := middle + (i * 2 - 1) * 114
		var top: int = 144 - 21 * CAPACITY[i]
		var title := "%s罐   %d / %d" % ["左" if i == 0 else "右", liters[i], CAPACITY[i]]
		board.draw_string(FONT, Vector2(x-64, 23), title, HORIZONTAL_ALIGNMENT_CENTER, 128, 18, BLUE)
		board.draw_rect(Rect2(x-54, top-4, 108, 152-top), Color("415568"))
		for y in [top-6,144]:
			board.draw_rect(Rect2(x-59,y,118,6), Color("b58a53"))
			board.draw_rect(Rect2(x-57,y,114,2), GOLD)
		for j in CAPACITY[i]:
			var cell := Rect2(x-48, 124-j*21, 96, 18)
			board.draw_rect(cell, Color("187eaa") if j < liters[i] else Color("0c1e2d"))
			if j < liters[i]:
				board.draw_rect(Rect2(cell.position, Vector2(96,3)), BLUE)
			if i == 0 and j == 3:
				board.draw_rect(cell, GOLD, false, 2)
				board.draw_string(FONT, Vector2(x-98, 76), "目标", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, GOLD)
