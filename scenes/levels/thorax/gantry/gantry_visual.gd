extends Node2D
## All anchors are in deck coordinates. The rail and the cabinet stay in the
## original map layers. Only the bearing below the cable guide turns.
const ATLAS := preload("res://assets/sprites/environment/thorax/gantry/frames.json")
const JOINTS := preload("res://assets/sprites/environment/thorax/gantry/anchors.json")
const FONT := preload("res://assets/fonts/lxgw_wenkai.ttf")
const TAG := {"pressure":"压力台","store":"储物","temp":"暂存","socket":"供电台","drop":"卸货","origin":"封锁板"}
const PLATE := preload("res://assets/sprites/environment/thorax/parts/right_baffle_plate.png")
const CYAN := Color("77f1ed")
const BRASS := Color("ffbf5a")
const RED := Color("ff6d38")
const INK := Color("0d1422")
const STEEL := Color("455572")
var WIRE := PackedVector2Array([Vector2(2052,612),Vector2(2064,612),Vector2(2064,666),Vector2(2322,666),Vector2(2351,637),Vector2(2351,552),Vector2(2390,552)])
var cabinet_glow := 0.0
var _bar := 0.0
var controller
var m
var _parts := {}
var _ground := Node2D.new()
var _cargo := Node2D.new()
var _guides := Node2D.new()
var _spin := 0.0
var _was := Vector2(2116,92)
var _time := 0.0
var _hint := false
var _release := 0.0
var _pressure_return := 0.0
var _socket_return := 0.0
var _prev := ""
var _last_frame := 0
var _bad_rotation := 0.0


func _ready() -> void:
	m = controller.motion
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for key in ATLAS.data.atlases:
		_parts[key] = load(ATLAS.data.atlases[key].file)
	z_index = 12
	for layer in [_ground,_cargo,_guides]:
		layer.z_as_relative = false
		add_child(layer)
	_ground.z_index = 0
	_cargo.z_index = 3
	_guides.z_index = 14
	_ground.draw.connect(_draw_worksite)
	_cargo.draw.connect(_draw_loads)
	_guides.draw.connect(_draw_guides)


func redraw() -> void:
	queue_redraw()
	_ground.queue_redraw()
	_cargo.queue_redraw()
	_guides.queue_redraw()


func advance(dt: float, hint: bool) -> void:
	_hint = hint
	_time += dt
	cabinet_glow = maxf(0,cabinet_glow-dt)
	_release = maxf(0,_release-dt)
	_pressure_return = maxf(0,_pressure_return-38*dt)
	_socket_return = maxf(0,_socket_return-42*dt)
	_bar = move_toward(_bar,1.0 if m.pressure else 0.0,dt*3)
	_bad_rotation -= dt
	var pos := Vector2(m.x,m.z)
	_spin += (pos.x-_was.x + pos.y-_was.y) * 0.37
	_was = pos
	if m.action != _prev or _last_frame != m.frame:
		_prev = m.action
		_last_frame = m.frame
		if m.action == "heavy_mode_transform":
			match m.frame:
				7: controller.feedback.sound("switch_row",0.82)
				16: controller.feedback.sound("lock",0.74)
				23: controller.feedback.sound("claw_grab",0.75)
				34: controller.feedback.sound("pressure_on",1.3)
				39: controller.feedback.sound("lock",1.15)
		if m.action == "gantry_boot" and m.frame == 12: controller.feedback.sound("pressure_on")
		if m.action == "swivel_rotate" and m.frame == 11: controller.feedback.sound("lock",1.36)
	redraw()


func on_event(event: String) -> void:
	if event == "landed": _release = 0.28
	if event == "pressure_off": _pressure_return = 23.0
	if event == "power_off": _socket_return = 29.0
	if event == "blocked" and m.reason == "rotation": _bad_rotation = 0.65


func _blit(layer: Node2D, key: String, pos: Vector2, index: int) -> void:
	var spec: Dictionary = ATLAS.data.atlases[key]
	var rect: Array = spec.rects[index]
	var size := Vector2(rect[2],rect[3])
	var pivot := Vector2(spec.pivot[0],spec.pivot[1])
	layer.draw_texture_rect_region(_parts[key],Rect2((pos-pivot).round(),size),Rect2(Vector2(rect[0],rect[1]),size))


func _work_pad(key: String, frame: int) -> void:
	var p: Vector2 = m.PADS[key]
	_blit(_ground,{"pressure":"P","socket":"E"}.get(key,"T"),p,frame)



func _draw_worksite() -> void:
	_ground.draw_polyline(WIRE,INK,7)
	_ground.draw_polyline(WIRE,STEEL,3)
	if m.power:
		var path := Curve2D.new()
		for p in WIRE: path.add_point(p)
		var amount := 1.0
		if m.action == "circuit_connect": amount = clampf((m.frame-13)/17.0,0,1)
		var line := PackedVector2Array()
		for i in 61: line.append(path.sample_baked(path.get_baked_length()*amount*i/60.0))
		_ground.draw_polyline(line,CYAN,2)
		_ground.draw_circle(line[-1],3,Color.WHITE)
	_work_pad("temp",0)
	_work_pad("store",0)
	_work_pad("pressure",m.frame-1 if m.action == "pressure_activate" else (23 if m.pressure else (int(_pressure_return) if controller.active else 0)))
	_work_pad("socket",m.frame-1 if m.action == "circuit_connect" else (29 if m.power else (int(_socket_return) if controller.active else 0)))
	var d := _bar if controller.active else (1.0 if m.pressure else 0.0)
	var rod := PackedVector2Array([Vector2(2248,577), Vector2(2248,564), Vector2(2060,564), Vector2(2052,550)])
	_ground.draw_polyline(rod,INK,5)
	_ground.draw_polyline(rod,STEEL,2)
	_ground.draw_line(Vector2(2248,564),Vector2(lerpf(2248,2060,d),564),CYAN if d > 0 else STEEL,2)
	for shape: Rect2 in m.COLLISION.STOPPERS:
		_ground.draw_rect(shape.grow(2),INK)
		_ground.draw_rect(shape,STEEL)
		for stripe in 3:
			var p := shape.position+Vector2(3+stripe*10,7)
			_ground.draw_line(p,p+Vector2(4,-6),BRASS.lerp(INK,d),3)
		_ground.draw_line(shape.position,shape.position+Vector2(shape.size.x,0),CYAN if m.pressure else BRASS,1.5)


func _corners(layer: Node2D, rect: Rect2, color: Color) -> void:
	for sx in [-1,1]:
		for sy in [-1,1]:
			var p := rect.get_center()+rect.size*Vector2(sx,sy)/2
			var points := PackedVector2Array([p-Vector2(sx*10,0),p,p-Vector2(0,sy*10)])
			layer.draw_polyline(points,INK,5)
			layer.draw_polyline(points,color,2.5)


func _draw_loads() -> void:
	var ids := ["C","D","B","A"]
	if m.airborne:
		ids.erase(m.held)
		ids.append(m.held)
	for id in ids:
		var pose: Vector3 = m.pose(id)
		var pos := Vector2(pose.x,pose.y)
		var center := pos - Vector2(0,pose.z)
		var size: Vector2 = m.SIZE[id]
		_cargo.draw_ellipse(pos+Vector2(0,6),size.x*0.54,size.y*0.45,Color(0.01,0.02,0.07,0.44))
		if id == "C":
			var dims: Vector2 = controller.get_parent().BAFFLE_SIZE
			_cargo.draw_texture_rect(PLATE,Rect2(center-dims*0.5,dims),false)
		else:
			var index := posmod(roundi(m.rotation_of(id)*24/PI),48)
			_blit(_cargo,id,center-Vector2(0,m.HEIGHT[id]*0.5),index)


func _frame(hook_part: bool) -> int:
	var f: int = m.frame
	var quarter := posmod(roundi(m.turn),4)
	var variants: Dictionary = ATLAS.data.variants
	var deployed: int = variants.heavy_mode_transform[quarter]
	if m.action == "heavy_mode_transform": return deployed + f-1
	if m.action == "heavy_mode_fold": return deployed + clampi(roundi((24-f)*47.0/23.0),0,47)
	var phase := posmod(roundi(_spin),16)
	if m.action == "overload_fail": phase = posmod(roundi(f*0.44),16)
	var moving := int(variants.heavy_drive if m.heavy else variants.normal_drive) + phase
	if not hook_part: return moving
	var close: int = (variants.heavy_grab if m.heavy else variants.normal_grab)[quarter]
	if m.action == "claw_grab":
		if f < 5 and not is_equal_approx(float(m.turn),float(m.turns[m.candidate])):
			return (256 if m.heavy else 208)+posmod(roundi(m.turn*12),48)
		return close + f - 1
	if m.action == "gantry_boot" or m.action == "claw_miss":
		return close + int(ATLAS.data.actions[m.action].samples[f-1])-80
	if m.action == "overload_fail" and f>25: return close + roundi(15*(1-smoothstep(25,33,f)))
	if m.held == "" and m.action in ["land","pressure_activate","circuit_connect","heavy_land"]:
		var stop: int = {"land":9,"pressure_activate":16,"circuit_connect":13,"heavy_land":13}[m.action]
		return close+roundi(15*(1-smoothstep(stop,stop+7,f)))
	if m.action == "swivel_rotate" or not is_zero_approx(m.turn):
		return (112 if m.held else 208)+(48 if m.heavy else 0)+posmod(roundi(m.turn*12),48)
	return close + 15 if m.held else moving


func _cable(a: Vector2,b: Vector2,aux: bool) -> void:
	var slack := (0.4 if m.held else 2.0)+_release*10
	var line := PackedVector2Array([a,(a+b)*0.5+Vector2(slack,0),b])
	draw_polyline(line,INK,4)
	draw_polyline(line,Color("99bacb") if aux else Color("b8a286"),1.5)
	for p in [a,b]:
		draw_circle(p,3.5,INK)
		draw_circle(p,2,CYAN if aux else BRASS)


func _draw() -> void:
	if m == null: return
	var hook: Vector3 = m.hook()
	var p := Vector2(hook.x,hook.y-hook.z)
	var depth: float = (m.y-481)*0.30
	var t := Vector2(m.x,274+depth)
	var active: bool = controller.active
	if depth > 0:
		for sx in [-1,1]:
			var a := Vector2(m.x+sx*28,274)
			draw_line(a,a+Vector2(0,depth+12),INK,11)
			draw_line(a,a+Vector2(0,depth+12),STEEL,7)
			draw_line(a,a+Vector2(0,depth+12),Color("9daebc"),2)
	var d := 1.0 if m.heavy else 0.0
	if m.action == "heavy_mode_transform": d = smoothstep(22,28,m.frame)
	if m.action == "heavy_mode_fold": d = 1-smoothstep(10,14,m.frame)
	var drive := _frame(false)
	var grip := _frame(true)
	var upper: Array = JOINTS.data.frames[drive].cable_top
	var lower: Array = JOINTS.data.frames[grip].cable_bottom
	t = t.round()
	p = p.round()
	for i in 4:
		if i >= 2 and d <= 0: continue
		var start := t + Vector2(upper[i][0],upper[i][1])
		var end := p + Vector2(lower[i][0],lower[i][1])
		_cable(start,start.lerp(end,d) if i >= 2 else end,i>=2)
	_blit(self,"drive",t,drive)
	_blit(self,"hook",p,grip)
	var on := CYAN if m.heavy else BRASS
	if m.action == "overload_fail" and m.frame >= 17: on = RED
	var count := int(smoothstep(22,30,m.frame)*15) if m.action=="gantry_boot" else (15 if active or m.done else 0)
	for splice in 4:
		var x := 2019.12+(100-64*splice)*1.4808
		var pos := Vector2(x,201).round()
		draw_rect(Rect2(pos,Vector2(6,35)),INK)
		draw_rect(Rect2(pos+Vector2(1,1),Vector2(4,32)),STEEL)
		for y in [4,29]:
			draw_circle(pos+Vector2(3,y),1.3,Color("bd9875"))
	for i in count:
		draw_rect(Rect2(1790+i*35,278,9,3),on)
	if active:
		if m.action == "gantry_boot":
			for i in 2:
				var pin := Vector2(2391+36*i,249)+Vector2(0,-14)*smoothstep(6+i*2,12+i*2,m.frame)
				draw_rect(Rect2(pin,Vector2(9,15)),INK)
				draw_rect(Rect2(pin+Vector2(2,1),Vector2(5,10)),BRASS)
		if m.action == "overload_fail" and m.frame in range(15,26):
			draw_circle(t+Vector2(0,14),6,RED if m.frame%4 < 2 else BRASS)
		draw_circle(p+Vector2(0,-42),4,INK)
		draw_circle(p+Vector2(0,-42),3,CYAN if m.target() or m.held else on)


func _draw_guides() -> void:
	if cabinet_glow > 0:
		_corners(_guides,Rect2(2070,442,92,78).grow((0.45-cabinet_glow)*20), Color(CYAN,cabinet_glow*2.2))
	if not controller.active: return
	var h: Vector3 = m.hook()
	var xy := Vector2(h.x,h.y)
	var mark := xy-Vector2(0,h.z)
	var pad: String = m.destination()
	var available: bool = m.can_release() if m.held else false
	for name in m.PADS:
		var p: Vector2 = m.PADS[name]
		var size: Vector2 = m.PAD_SIZE[name]
		var at := Rect2(p-size*0.5,size)
		var spotlight: bool = _hint and name == ("pressure" if not m.pressure else ("socket" if not m.power else "drop"))
		if controller.debug_draw: _guides.draw_rect(at,CYAN,false,1)
		if name == pad or (spotlight and name != pad):
			var label: String = TAG[name]
			if name == "origin" and m.pads.C != name: label = "桥片柜"
			var place := p+Vector2(0,57 if p.y < 520 else 48)
			var w := FONT.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x
			_guides.draw_rect(Rect2(place-Vector2(w/2+6,16),Vector2(w+12,23)),INK)
			_guides.draw_string(FONT,place-Vector2(w/2,0),label,HORIZONTAL_ALIGNMENT_LEFT,-1,17,CYAN if available else BRASS)
		if spotlight: _corners(_guides,at.grow(4+sin(_time*8)*3),BRASS)
		if m.held and m.airborne:
			var busy: bool = not m.top_item(m.pads,name).is_empty()
			if busy: _guides.draw_rect(at,Color(1,0.4,0.1,0.55),false,1.2)
			if pad == name: _corners(_guides,at,CYAN if available else RED)
		elif not m.held and absf(xy.x-p.x)<12 and absf(xy.y-p.y)<2:
			var id: String = m.top_item(m.pads,name)
			if id:
				var center := p-Vector2(0,m.pose(id).z+m.HEIGHT[id])
				_corners(_guides,Rect2(center-Vector2(17,8),Vector2(34,16)),CYAN if m.target() else BRASS)
	if controller.debug_draw or m.airborne or m.z>42:
		_guides.draw_dashed_line(mark,xy,Color(1,0.82,0.46,0.64),1.5,4)
		_guides.draw_arc(xy,6,0,TAU,12,BRASS,2)
	if m.airborne and (m.action=="swivel_rotate" or _bad_rotation>0 or controller.debug_draw):
		var yaw: float = m.rotation_of(m.held)
		var points := PackedVector2Array()
		for q in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1),Vector2(-1,-1)]:
			points.append(xy+(q*m.SIZE[m.held]*0.5).rotated(yaw))
		_guides.draw_polyline(points,RED if _bad_rotation>0 else CYAN,2)
	if controller.debug_draw:
		_guides.draw_circle(mark,4,RED)
		for id in m.pads:
			var v: Vector3 = m.pose(id)
			var sz: Vector2 = m.oriented_size(id,m.turns[id])
			_guides.draw_rect(Rect2(Vector2(v.x,v.y-v.z)-sz*0.5,sz),BRASS,false,1)
