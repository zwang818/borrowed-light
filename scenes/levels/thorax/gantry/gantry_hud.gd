extends CanvasLayer

const FONT := preload("res://assets/fonts/lxgw_wenkai.ttf")
const LIGHT := Color("f4e4c4")
const AMBER := Color("f6b357")
const TEAL := Color("79e6df")
const DARK := Color("0b1321f5")
const RED := Color("ff7652")
const ITEMS := {"A":"配重块","B":"导电板","C":"封锁板","D":"废钢板"}
var _display := Control.new()
var _note := ""
var _timeout := false
var _test := false
var _reset := 0.0
var _m


func _ready() -> void:
	layer = 72
	add_child(_display)
	_display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_display.draw.connect(_paint)


func refresh(m, note: String, idle: float, resetting: float, preview: bool) -> void:
	_m = m
	_note = note
	_timeout = idle >= 40
	_reset = resetting
	_test = preview
	_display.queue_redraw()


func _label(pos: Vector2, s: String, c := LIGHT, size := 18, centered := false) -> void:
	if centered: pos.x -= FONT.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x / 2
	_display.draw_string(FONT,pos,s,HORIZONTAL_ALIGNMENT_LEFT,-1,size,c)


func _panel(r: Rect2) -> void:
	_display.draw_rect(r,DARK)
	_display.draw_rect(r,Color("526079"),false,1)
	_display.draw_rect(Rect2(r.position,Vector2(3,r.size.y)),AMBER)


func _paint() -> void:
	if not _m: return
	var s := _display.size
	var active: String = _m.held if _m.held else _m.target()
	var mass: float = _m.MASS.get(active,0.0)
	var cap := 5 if _m.heavy else 2
	var color := RED if mass > cap else (TEAL if _m.heavy else AMBER)
	_panel(Rect2(14,14,234,79))
	var center := Vector2(58,70)
	_display.draw_arc(center,30,PI,TAU,30,Color("36425b"),7)
	_display.draw_arc(center,30,PI+PI*cap/6.0,TAU,26,RED,6)
	for i in 7:
		var v := Vector2.from_angle(PI+i*PI/6)
		_display.draw_line(center+v*26,center+v*32,LIGHT,1)
	_display.draw_line(center,center+Vector2.from_angle(PI+mass*PI/6)*25,color,3)
	_display.draw_circle(center,4,AMBER)
	_label(Vector2(106,43),("重载" if cap == 5 else "常规")+"   %s / %d t"%[str(mass),cap],color)
	_label(Vector2(106,73),ITEMS.get(active,"空钩")+"   ↑%02d"%roundi(_m.z),LIGHT,17)
	_panel(Rect2(s.x-191,14,176,79))
	for i in 2:
		var connected: bool = _m.pressure if i == 0 else _m.power
		var pos := Vector2(s.x-169,37+30*i)
		_display.draw_circle(pos,6,TEAL if connected else AMBER)
		_label(pos+Vector2(18,7),("限位已解除" if connected else "限位锁定") if i == 0 else ("供电已接通" if connected else "供电断开"),TEAL if connected else LIGHT)
	var hint := "A/D 横移    W/S 升降    空格 抓放    Q/E 旋转    Tab 换轨    长按 R 复位    Esc 离开"
	if not Input.get_connected_joypads().is_empty():
		hint = "左摇杆 移动升降    A 抓放    LB/RB 旋转    Y 换轨    长按 X 复位    B 离开"
	var width := minf(944,s.x-20)
	_panel(Rect2((s.x-width)*0.5,s.y-55,width,43))
	_label(Vector2(s.x/2,s.y-27),hint,LIGHT,mini(19,floori(width/45)),true)
	var line := _note
	if _reset > 0:
		line = "复位中   %d%%"%roundi(_reset*125)
	elif line == "" and _timeout:
		line = "按 H 查看检修提示" if Input.get_connected_joypads().is_empty() else "按 Back 查看检修提示"
	elif line == "" and _test:
		line = "演练预览    不记录进度"
	if line != "":
		var w := FONT.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x+40
		_panel(Rect2((s.x-w)/2,15,w,39))
		_label(Vector2(s.x/2,41),line,TEAL,18,true)
