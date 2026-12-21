extends CanvasLayer

const FONT := preload("res://assets/fonts/lxgw_wenkai.ttf")
const LIGHT := Color("f4e4c4")
const AMBER := Color("f6b357")
const TEAL := Color("79e6df")
const RED := Color("ff7652")
const BRASS := Color("ba9260")
const ITEMS := {"A":"黄铜配重块","B":"导电装甲板","C":"重型封锁板","D":"废旧钢板"}
var _transmission := preload("res://scenes/gameplay/thorax_transmission.gd").new()
var _display := Control.new()
var _note := ""
var _idle := 0.0
var _test := false
var _reset := 0.0
var _m


func _ready() -> void:
	layer = 72
	add_child(_display)
	_display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_display.draw.connect(_paint)
	_display.add_child(_transmission)
	_transmission.set_anchors_preset(Control.PRESET_CENTER_TOP)


func refresh(m, note: String, idle: float, resetting: float, preview: bool) -> void:
	_m = m
	_note = note
	if resetting <= 0 and note.begins_with("小一    "):
		_transmission.present("小一", note.trim_prefix("小一    "))
		_transmission.size = _transmission.custom_minimum_size
		_transmission.position = Vector2((_display.size.x - _transmission.size.x) / 2, 14)
	else:
		_transmission.hide()
	_idle = idle
	_reset = resetting
	_test = preview
	_display.queue_redraw()


func _label(pos: Vector2, s: String, c := LIGHT, size := 18, centered := false) -> void:
	if centered: pos.x -= FONT.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x / 2
	_display.draw_string(FONT,pos.round(),s,HORIZONTAL_ALIGNMENT_LEFT,-1,size,c)


func _panel(r: Rect2) -> void:
	var p := r.position
	var e := r.end
	var h := Vector2(8,0)
	var v := Vector2(0,8)
	var points := PackedVector2Array([p+h,Vector2(e.x,p.y)-h,Vector2(e.x,p.y)+v,e-v,
		e-h,Vector2(p.x,e.y)+h,Vector2(p.x,e.y)-v,p+v,p+h])
	_display.draw_colored_polygon(points.slice(0,8),Color("0b1523f5"))
	_display.draw_polyline(points,Color("70614b"),2.0)
	_display.draw_line(p+h,Vector2(e.x,p.y)-h,Color("a8916e"),1)
	for x in [p.x+9,e.x-9]:
		_display.draw_circle(Vector2(x,p.y+9),2.4,BRASS)
		_display.draw_circle(Vector2(x,p.y+8),1, LIGHT)


func _title(x: float, title: String, width: float) -> void:
	_label(Vector2(x+width/2,39),title, LIGHT,19,true)
	_display.draw_line(Vector2(x+14,47),Vector2(x+width-14,47),Color("615747"))


func _tons(id: String) -> String:
	return "%.1f" % _m.MASS[id] if id == "D" else str(int(_m.MASS.get(id,0)))


func _paint() -> void:
	if not _m: return
	var s := _display.size
	var pad := not Input.get_connected_joypads().is_empty()
	var capacity := 5 if _m.heavy else 2
	var load_color := RED if _m.MASS.get(_m.held,0.0) > capacity else TEAL
	_panel(Rect2(14,13,188,117))
	_title(14,"重型检修吊臂",188)
	for i in 3:
		_label(Vector2(32,69+25*i),["模式","负载","吊装"][i],Color("cdbfa5"),17)
	_label(Vector2(133,69),"重载" if _m.heavy else "常规",TEAL if _m.heavy else LIGHT,17,true)
	_label(Vector2(133,94),_tons(_m.held)+" / %dT"%capacity,load_color,17,true)
	_label(Vector2(133,119),ITEMS.get(_m.held,"空载"),LIGHT,17,true)

	var x := s.x-206
	_panel(Rect2(x,13,192,147))
	_title(x,"重载系统",192)
	for i in 3:
		var online: bool = [_m.pressure,_m.power,_m.heavy][i]
		var pos := Vector2(x+19,69+25*i)
		_label(pos,["机械限位","辅助供电","重载模式"][i],LIGHT,17)
		var color := TEAL if online else AMBER
		_display.draw_circle(pos+Vector2(86,-6),4,color,online,-1.0 if online else 1.5)
		_label(pos+Vector2(100,0),["已解除","已接通","在线"][i] if online else ["锁定","断开","离线"][i],color,17)
	var blink := sin(PI*clampf((_idle-15.0)/1.1,0,1))
	_display.draw_rect(Rect2(x+11,126,170,25),Color("503e29").lerp(AMBER,blink))
	_label(Vector2(x+96,145),("[Back]" if pad else "[H]")+" 查看维修图纸",LIGHT.lerp(Color("152237"),blink),16,true)

	var center := s.x/2
	var note := _note
	if _reset > 0: note = "吊装区复位    %d%%" % roundi(_reset*125)
	elif note.is_empty(): note = "演练预览    不记录进度" if _test else "恢复重载能力，移开封锁板。"
	var width := FONT.get_string_size(note,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x + 46
	if not _transmission.visible:
		_panel(Rect2(center-width/2,14,width,39))
		_label(Vector2(center,40),note,LIGHT if _note.is_empty() else AMBER,18,true)
	if _reset > 0: _display.draw_rect(Rect2(center-width/2+8,49,(width-16)*_reset/0.8,3),AMBER)

	var held: bool = _m.held != ""
	var hint := "A/D 横移    W/S 换轨    空格 "+("放置    Q/E 旋转" if held else "抓取")+"    H 图纸    长按 R 复位    Esc 离开"
	if pad:
		hint = "左摇杆 横移 / 换轨    A "+("放置    LB/RB 旋转" if held else "抓取")+"    Back 图纸    长按 X 复位    B 离开"
	if _m.action != "":
		hint = {"gantry_boot":"卷扬机自检","heavy_mode_transform":"重载机构展开","heavy_mode_fold":"辅助爪收回",
			"auto_lower":"吊爪下降","auto_raise":"卷扬回升","claw_grab":"吊耳锁紧","switch_row":"轨道切换",
			"swivel_rotate":"回转中","overload_fail":"超出当前负载上限。","load_lift":"钢索收紧",
			"heavy_lift":"重载起吊","pressure_activate":"传动杆动作","circuit_connect":"继电器吸合",
			"heavy_land":"封锁板落位","land":"吊爪松开","reject":"接头回弹","claw_miss":"吊耳未对准。"}.get(_m.action,"机械作业中")
		hint += "       Back 图纸    B 离开" if pad else "       H 图纸    Esc 离开"
	else:
		var id: String = _m.held if held else _m.pickup_candidate()
		if not id.is_empty():
			var action := ""
			if not held or _m.can_release():
				action = ("     [A] " if pad else "     [空格] ") + ("放置" if held else "抓取")
			var detail: String = ITEMS[id]+"  ·  "+_tons(id)+"T"+action
			_panel(Rect2(center-148,s.y-94,296,34))
			_label(Vector2(center,s.y-70),detail,AMBER,18,true)
	var w := FONT.get_string_size(hint,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x+48
	_panel(Rect2(center-w/2,s.y-54,w,41))
	_label(Vector2(center,s.y-27),hint,LIGHT,19,true)
