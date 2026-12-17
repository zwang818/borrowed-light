extends Panel

signal closed(solved: bool)

const POWER := preload("res://assets/audio/mechanicals/06_terminal_power.wav")
const SEAT := preload("res://assets/audio/mechanicals/01_connector_seat.wav")
const CLICK := preload("res://assets/audio/mechanicals/08_duct_latch.wav")
const GOLD := Color("ffb336")
const GREEN := Color("83ffba")
const RED := Color("ff6549")
const HOLD := 0.65
const PANEL_SIZE := Vector2(920, 844)
const CREAM := Color("ffe9ba")
const BRASS := Color("ba7847")
const WINE := Color("702838")
const INK := Color("160f17")

var shade := ColorRect.new()
var counter := Label.new()
var hint := Label.new()
var buttons: Array[Button] = []
var route: Array
var step := 0
var clock := 0.0
var charge := 0.0
var holding := false
var dragging := false
var mistakes := 0
var wrong := -1
var warning := 0.0
var success := 0.0
var font := FontVariation.new()
var audio := AudioStreamPlayer.new()

func setup(path: Array) -> void:
	route = path
	process_mode = PROCESS_MODE_WHEN_PAUSED
	texture_filter = TEXTURE_FILTER_LINEAR
	var base := SystemFont.new()
	base.font_names = ["PingFang SC","Microsoft YaHei","Noto Sans CJK SC"]
	base.font_weight = 700
	font.base_font = base
	font.variation_embolden = 0.43
	name = "MaintenanceDialog"
	size = PANEL_SIZE
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	shade.color = Color("0d0710bc")
	shade.show_behind_parent = true
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	_label(Label.new(), "维护回路", Rect2(291,23,338,81), 46, Color("361b1b"))
	_label(Label.new(), "回路校验", Rect2(281,147,358,54), 34, CREAM)
	_label(counter, "", Rect2(635,147,129,54), 30, CREAM)
	_label(hint, "", Rect2(93,747,734,66), 28, CREAM)
	_button("退出   Esc", Rect2(704,39,146,55), 24, _close)
	_button("撤 销", Rect2(209,627,218,76), 32, _undo)
	_button("重 置", Rect2(493,627,218,76), 32, _restart)
	add_child(audio)
	reset()

func _label(node: Label, caption: String, bounds: Rect2, pixels: int, tint: Color) -> void:
	node.text = caption
	node.position = bounds.position
	node.size = bounds.size
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_font_override("font", font)
	node.add_theme_font_size_override("font_size", pixels)
	node.add_theme_color_override("font_color", tint)
	add_child(node)

func _button(caption: String, bounds: Rect2, pixels: int, callback: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.position = bounds.position
	button.size = bounds.size
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", font)
	button.add_theme_font_size_override("font_size", pixels)
	button.add_theme_color_override("font_color", CREAM)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_outline_color", INK)
	button.add_theme_constant_override("outline_size", 4)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(9)
		style.set_border_width_all(3)
		style.border_width_bottom = 6 if state != "pressed" else 2
		style.border_color = Color("ffcb79") if state == "hover" else BRASS
		style.bg_color = Color("813e29") if state == "hover" else Color("542d24")
		if state == "pressed" or state == "disabled": style.bg_color = Color("291921")
		style.shadow_color = Color("090709cf")
		style.shadow_size = 4
		style.shadow_offset = Vector2(0, 3)
		button.add_theme_stylebox_override(state, style)
	button.pressed.connect(callback)
	buttons.append(button)
	add_child(button)

func reset() -> void:
	if visible and is_processing_input() and get_tree().paused:
		get_tree().paused = false
	hide()
	set_process_input(false)
	set_process(false)
	step = 0
	charge = 0.0
	mistakes = 0
	warning = 0.0
	success = 0.0

func open() -> void:
	clock = 0.0
	dragging = false
	holding = false
	get_tree().paused = true
	show()
	set_process(true)
	set_process_input(true)
	_fit()
	_refresh()
	_sound(POWER)

func _close() -> void:
	hide()
	set_process_input(false)
	set_process(false)
	get_tree().paused = false
	closed.emit(step == route.size()-1)

func _sound(stream: AudioStream, pitch := 1.0) -> void:
	audio.stream = stream
	audio.volume_db = -16 if stream == CLICK else -7
	audio.pitch_scale = pitch
	audio.play()

func _fit() -> void:
	var viewport_size := get_viewport_rect().size
	var ratio := viewport_size / PANEL_SIZE
	scale = Vector2.ONE * minf(ratio.x,ratio.y) * 0.92
	position = (viewport_size - PANEL_SIZE * scale) * 0.5
	shade.position = -position / scale
	shade.size = viewport_size / scale

func _calibrating() -> bool:
	return route[step] == 4 and charge < HOLD

func _process(delta: float) -> void:
	_fit()
	queue_redraw()
	clock += delta
	warning = maxf(0.0,warning-delta)
	if success > 0:
		success -= delta
		if success <= 0:
			_close()
	elif _calibrating():
		charge = minf(HOLD,charge+delta) if holding else 0.0
		if charge == HOLD:
			_sound(SEAT)
	_refresh()

func _undo() -> void:
	if success > 0: return
	step = maxi(0, step-1)
	if step < route.find(4): charge = 0.0
	holding = false
	warning = 0.0
	_sound(CLICK,0.82)

func _select(index: int) -> void:
	if index < 0 or index > 8 or success > 0 or warning > 0: return
	var current: int = route[step]
	if index == current or _calibrating(): return
	# Adjacency belongs to the grid, independent of how the art is scaled.
	if absi(index - current) != 3 and (absi(index - current) != 1 or index / 3 != current / 3):
		return
	if index != route[step+1]:
		mistakes += 1
		wrong = index
		warning = 0.65
		dragging = false
		_sound(CLICK,0.56)
		return
	step += 1
	if step == route.size()-1:
		success = 1.65
		_sound(SEAT)
	else:
		_sound(CLICK,1.0+step*0.055)

func _input(event: InputEvent) -> void:
	if success > 0:
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey: return
	get_viewport().set_input_as_handled()
	if event.is_echo(): return
	if event.keycode in [KEY_SPACE,KEY_E]:
		holding = event.pressed and _calibrating()
	if not event.pressed: return
	var current: int = route[step]
	match event.keycode:
		KEY_ESCAPE: _close()
		KEY_BACKSPACE, KEY_Z: _undo()
		KEY_R: _restart()
		KEY_UP, KEY_W: _select(current-3)
		KEY_DOWN, KEY_S: _select(current+3)
		KEY_LEFT, KEY_A: _select(current-1)
		KEY_RIGHT, KEY_D: _select(current+1)

func _gui_input(event: InputEvent) -> void:
	if success > 0: return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_undo()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			var hit := _hit(event.position)
			dragging = event.pressed and hit >= 0
			if dragging: _select(hit)
			holding = dragging and hit == 4 and _calibrating()
	elif event is InputEventMouseMotion and dragging:
		var hit := _hit(event.position)
		if hit >= 0: _select(hit)
		holding = hit == 4 and _calibrating()

func _restart() -> void:
	step = 0
	charge = 0.0
	warning = 0.0
	clock = 0.0
	_sound(CLICK,0.72)

func _hit(pos: Vector2) -> int:
	for i in 9:
		if pos.distance_to(_point(i)) < 49: return i
	return -1

func _point(i: int) -> Vector2:
	var cell := Vector2(i%3,floori(i/3.0))
	return Vector2(254,270) + cell * Vector2(206,145)

func _wire(a: Vector2,b: Vector2,tint: Color) -> void:
	draw_line(a,b,Color(tint,0.12),24,true)
	draw_line(a,b,Color(tint,0.42),13,true)
	draw_line(a,b,tint,7,true)
	draw_line(a,b,Color("fff7ce"),3,true)

func _refresh() -> void:
	counter.text = "%d / %d" % [step, route.size()-1]
	counter.modulate = GREEN if success > 0 else Color.WHITE
	for button in buttons:
		button.disabled = success > 0
	hint.modulate = Color.WHITE
	if success > 0:
		hint.text = "回路校验通过 · 正在接入维护协议"
		hint.modulate = GREEN
	elif warning > 0:
		hint.text = "线路偏离 · 已保留正确接点" if mistakes < 2 else "按 Esc 回甲板观察蜘蛛 · 进度保留"
		hint.modulate = RED
	elif _calibrating():
		hint.text = "按住中心接点或空格，完成校准"
	elif step > 0:
		hint.text = "沿巡检路线回到起点，闭合回路" if charge == HOLD else "点击相邻接点，或用方向键连接线路"
	else:
		hint.text = "按巡检顺序连接接点 · Esc 返回甲板观察"

# Chamfered plates share a top-left light and a recessed lower edge.
func _plate(rect: Rect2, cut: float, metal: Color, fill: Color) -> void:
	var a := rect.position
	var b := rect.end
	var x := Vector2(cut,0)
	var y := Vector2(0,cut)
	var tr := Vector2(b.x,a.y)
	var bl := Vector2(a.x,b.y)
	var outline := PackedVector2Array([a+y,a+x,tr-x,tr+y,b-y,b-x,bl+x,bl-y,a+y])
	draw_colored_polygon(outline,fill)
	draw_polyline(outline,INK,10,true)
	draw_polyline(outline,metal,5,true)
	draw_polyline(outline.slice(0,4),metal.lightened(0.48),2,true)
	draw_polyline(outline.slice(4,8),metal.darkened(0.55),3,true)

func _bolt(p: Vector2) -> void:
	draw_circle(p+Vector2.DOWN,8,INK)
	draw_circle(p,6,BRASS)
	draw_arc(p,5,PI,TAU,10,CREAM,2,true)
	draw_line(p-Vector2(3,-3),p+Vector2(3,-3),INK,2)

func _glow(p: Vector2, radius: float, tint: Color) -> void:
	for i in range(12,0,-1):
		draw_circle(p, radius + i * 2.5, Color(tint,0.052*(13-i)/12.0))

func _draw_case(tint: Color) -> void:
	_plate(Rect2(7,17,906,823),44,Color("321922"),INK)
	_plate(Rect2(7,6,906,820),44,Color("ad5d4d"),WINE)
	_plate(Rect2(20,19,880,794),36,Color("471b24"),Color("511e2b"))
	_plate(Rect2(64,121,792,606),26,BRASS,Color("38232a"))
	_plate(Rect2(78,135,764,578),20,Color("754733"),Color("142124"))
	_plate(Rect2(138,149,644,50),9,Color("985036"),Color("562029"))
	_plate(Rect2(635,149,129,50),6,BRASS,INK)
	_plate(Rect2(81,748,758,64),15,BRASS,Color("231b1f"))
	_plate(Rect2(295,25,330,78),19,BRASS,Color("e6b780"))
	# Engraved alignment ticks and corner fasteners on the inset board.
	for side in [-1,1]:
		for j in 25:
			var y := 235 + j * 15
			var mark := Vector2(460 + side * 330, y)
			var length := 17 if j % 4 == 0 else 8
			draw_line(mark, mark - Vector2(side * length,0), Color("907458"), 2)
		for x in [115, 805]:
			var edge := Vector2(x,415 + side * 126)
			draw_line(edge - Vector2(0,100),edge + Vector2(0,100),Color("916846"),2)
		for k in 12:
			var rib := Vector2(460+side*418,297+k*8)
			draw_line(rib-Vector2(9,0),rib+Vector2(9,0),Color("391425"),4)
			draw_line(rib-Vector2(9,-2),rib+Vector2(9,2),Color("955149"),1)

		var rim: float = 460 + side*418
		for y in [54,116,426,727,782]:
			_bolt(Vector2(rim,y))
		for y in [211,565]:
			_plate(Rect2(rim-16,y-40,32,80),6,BRASS,Color("74432d"))
			draw_line(Vector2(rim-6,y-33),Vector2(rim-6,y+33),Color("f0af64"),4)
			for dy in [-21,21]:
				draw_line(Vector2(rim-14,y+dy),Vector2(rim+14,y+dy),INK,4)
		for y in [169,606]:
			_bolt(Vector2(460+side*352,y))
		_bolt(Vector2(460+side*141,64))
		_bolt(Vector2(460+side*356,780))
		var light := Vector2(460+side*198,65)
		_plate(Rect2(light-Vector2(22,17),Vector2(44,34)),6,BRASS,INK)
		_glow(light,10,tint)
		draw_rect(Rect2(light-Vector2(16,10),Vector2(32,20)),tint)
		draw_line(light-Vector2(14,0),light+Vector2(14,0),CREAM,5)
		for dx in [-9,9]:
			draw_line(light+Vector2(dx,-13),light+Vector2(dx,13),Color("8d492c"),3)
		for i in 4:
			var vent := Vector2(460+side*331,642+i*16)
			draw_line(vent-Vector2(23,0),vent+Vector2(23,0),BRASS,7)
			draw_line(vent-Vector2(23,1),vent+Vector2(23,1),INK,6)
	_plate(Rect2(77,35,135,64),10,BRASS,Color("e6b780"))
	var pivot := Vector2(145,92)
	draw_arc(pivot,48,-2.56,-0.58,32,INK,2,true)
	for i in 9:
		var axis := Vector2.RIGHT.rotated(-2.56+i*0.2475)
		draw_line(pivot+axis*48,pivot+axis*(38 if i%2==0 else 43),INK,2,true)
	draw_line(pivot,pivot+Vector2.RIGHT.rotated(-2.56+step*0.2475)*44,Color("a42023"),4,true)
	draw_circle(pivot,6,INK)

func _contact(i: int, tint: Color) -> void:
	var p := _point(i)
	if i == 4:
		draw_circle(p,57,INK)
		draw_circle(p,53,BRASS)
		draw_arc(p,49,0,TAU,64,CREAM,2,true)
		draw_circle(p,45,Color("603422"))
		for j in 4:
			_bolt(p+Vector2.RIGHT.rotated(PI/4+j*PI/2)*49)
	draw_circle(p+Vector2(0,4),40,Color("08090ccb"))
	draw_circle(p,38,INK)
	draw_circle(p,35,BRASS)
	draw_arc(p,33,-PI,-0.25,40,CREAM,3,true)
	draw_arc(p,31,0,PI,40,Color("69341e"),4,true)
	draw_circle(p,27,INK)
	draw_circle(p,24,Color("542e24"))
	draw_circle(p-Vector2(0,4),20,Color("905337"))
	draw_arc(p,20,-2.8,-1.5,18,Color("edaa69"),3,true)
	var activation := route.find(i)
	if activation >= 0 and activation <= step:
		_glow(p,30,tint)
		draw_circle(p,25,tint.darkened(0.24))
		draw_circle(p,21,tint)
		draw_circle(p,13,Color("fffada"))
		draw_circle(p,8,Color.WHITE)

func _draw() -> void:
	var tint := GREEN if success > 0 else GOLD
	_draw_case(RED if warning > 0 else tint)
	for i in 3:
		for ends in [[i,i+6],[i*3,i*3+2]]:
			var a := _point(ends[0])
			var b := _point(ends[1])
			draw_line(a,b,INK,22)
			draw_line(a,b,BRASS,16)
			draw_line(a,b,Color("f2bd82"),12)
			draw_line(a,b,Color("4b302c"),9)
	for i in step:
		_wire(_point(route[i]),_point(route[i+1]),tint)
	var current := _point(route[step])
	if warning > 0:
		_wire(current,_point(wrong),RED)
	for i in 9:
		_contact(i,tint)
	if warning > 0:
		var p := _point(wrong)
		for d in [Vector2(17,17),Vector2(17,-17)]:
			draw_line(p-d,p+d,RED,8,true)
	elif _calibrating():
		draw_arc(current,62,0,TAU,64,INK,9,true)
		draw_arc(current,62,-PI/2,-PI/2+TAU*charge/HOLD,64,GREEN,8,true)
	else:
		draw_arc(current,46+sin(clock*6)*3,0,TAU,64,tint,3,true)
