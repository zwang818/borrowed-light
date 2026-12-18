extends RefCounted
## Small cast fittings on the original Blender renders. For the yaw atlases,
## local depth projects to half a pixel per world unit (30° orthographic).
const INK := Color("0a1120")
const STEEL := Color("445472")
const LIGHT := Color("96aaba")
const RUST := Color("793f24")
const COPPER := Color("b97540")
const BRASS := Color("e9aa59")
const EDGE := Color("ffe3a1")
const LIVE := Color("72f5ef")
const COLD := Color("295262")
const STAMP := {
	"1":[2,6,2,2,7], "5":[7,4,7,1,7], "T":[7,2,2,2,2],
	"7":[7,1,2,2,2], "9":[7,5,7,1,6],
}


static func stud(layer: Node2D, p: Vector2, tone := BRASS) -> void:
	layer.draw_circle(p,3,INK)
	layer.draw_circle(p,2,tone)
	layer.draw_rect(Rect2(p-Vector2.ONE,Vector2(2,1)),EDGE)


static func _stamp(layer: Node2D, p: Vector2, stamp: String, scale: int, color: Color) -> void:
	for letter in stamp:
		for row in 5:
			for col in 3:
				if STAMP[letter][row] & (4 >> col):
					layer.draw_rect(Rect2(p+Vector2(col,row)*scale,Vector2.ONE*scale),color)
		p.x += scale*4


static func _eye(layer: Node2D, p: Vector2, width: int) -> void:
	var loop := PackedVector2Array([p+Vector2(-width,1),p+Vector2(-width,-6),
		p+Vector2(2-width,-8),p+Vector2(width-2,-8),p+Vector2(width,-6),p+Vector2(width,1)])
	layer.draw_polyline(loop,INK,6)
	layer.draw_polyline(loop,COPPER,3)
	layer.draw_line(loop[2],loop[3],EDGE,2)
	for sign_x: int in [-1,1]:
		layer.draw_rect(Rect2(p+Vector2(width*sign_x-3,-1),Vector2(6,3)),STEEL)


static func _weight(layer: Node2D, top: Vector2, mass: int) -> void:
	# Vertical ribs and rating repeat on each cast face.
	for x: int in [-15,-11,11,15]:
		var base := top+Vector2(x,11)
		layer.draw_rect(Rect2(base,Vector2(3,14)),INK)
		layer.draw_rect(Rect2(base,Vector2(2,12)),COPPER)
		layer.draw_rect(Rect2(base,Vector2(2,3)),EDGE)
	layer.draw_rect(Rect2(top+Vector2(-10,10),Vector2(20,16)),INK)
	layer.draw_rect(Rect2(top+Vector2(-9,11),Vector2(18,14)),Color("634733"))
	_stamp(layer,top+Vector2(-7,13),str(mass)+"T",2,EDGE)
	layer.draw_line(top+Vector2(-12,27),top+Vector2(7,27),Color("957f63"),1)
	_eye(layer,top,7)


static func _baffle(layer: Node2D, center: Vector2, mass: int) -> void:
	for side: int in [-1,1]:
		var p := center+Vector2(42*side,0)
		layer.draw_rect(Rect2(p+Vector2(-4,-23),Vector2(8,34)),INK)
		layer.draw_rect(Rect2(p+Vector2(-3,-22),Vector2(6,32)),STEEL)
		layer.draw_rect(Rect2(p+Vector2(-3,-22),Vector2(1,31)),LIGHT)
		for y in [-20,10]: _eye(layer,p+Vector2(0,y),5)
		for i in 9:
			layer.draw_rect(Rect2(p+Vector2((i*5)%12-6,35+i%3),Vector2(3,2)),Color("ad885356"))
	var tag := center+Vector2(-17,-14)
	layer.draw_rect(Rect2(tag,Vector2(34,23)),INK)
	layer.draw_rect(Rect2(tag+Vector2.ONE,Vector2(32,21)),BRASS)
	layer.draw_rect(Rect2(tag+Vector2(2,2),Vector2(30,19)),Color("211e22"))
	_stamp(layer,tag+Vector2(6,4),str(mass)+"T",3,EDGE)


static func _terminal(layer: Node2D, p: Vector2, plug: bool, energized: bool) -> void:
	# Raised two-stage male pin and a separate insulated female well.
	if plug:
		layer.draw_ellipse(p+Vector2(0,2),9,5,INK)
		layer.draw_ellipse(p,8,5,COPPER)
		layer.draw_ellipse(p-Vector2(0,1),7,4,BRASS)
		layer.draw_ellipse(p-Vector2(0,2),5,3,INK)
		layer.draw_rect(Rect2(p-Vector2(3,7),Vector2(6,6)),RUST)
		layer.draw_rect(Rect2(p-Vector2(3,7),Vector2(3,5)),COPPER)
		layer.draw_ellipse(p-Vector2(0,7),3,2,LIVE if energized else EDGE)
	else:
		layer.draw_rect(Rect2(p-Vector2(8,5),Vector2(16,12)),INK)
		layer.draw_rect(Rect2(p-Vector2(7,5),Vector2(14,10)),STEEL)
		layer.draw_rect(Rect2(p-Vector2(6,4),Vector2(12,8)),LIGHT)
		layer.draw_rect(Rect2(p-Vector2(5,3),Vector2(10,6)),INK)
		layer.draw_rect(Rect2(p-Vector2(3,-1),Vector2(6,2)),LIVE if energized else COPPER)


static func _conductor(layer: Node2D, top: Vector2, u: Vector2, live: bool) -> void:
	for sign_x: int in [-1,1]:
		var axis := u*sign_x
		var p := (top+axis*13).round()
		var q := (top+axis*35).round()
		layer.draw_line(p,q,INK,8)
		layer.draw_line(p,q,COPPER,5)
		layer.draw_line(p,q,LIVE if live else COLD,3)
		layer.draw_line(p-Vector2.UP,q-Vector2.UP,Color("d9ffffa5"),1)
		stud(layer,(top+axis*29).round())
		_terminal(layer,(top+axis*41).round(),sign_x>0,live)


static func _scrap(layer: Node2D, top: Vector2, u: Vector2, v: Vector2) -> void:
	for i in 33:
		var x := (i*27)%77-38
		var y := (i*i*13)%23-11
		var p := (top+u*x+v*y).round()
		layer.draw_rect(Rect2(p,Vector2(1+i%4,1+i%3)),RUST if i%3 else Color("cd924b"))
	for side: int in [-1,1]:
		var p := (top+u*side*29).round()
		layer.draw_ellipse(p,7,4,COPPER)
		layer.draw_ellipse(p,5,3,INK)
		var end := (top+u*side*8+v*9).round()
		var start := (top+u*side*22+v*10).round()
		layer.draw_line(start,end,INK,3)
		layer.draw_line(end,end+u*4,BRASS,1)
	for i in 8:
		layer.draw_rect(Rect2((top+u*(i*4-17)-v*11).round(),Vector2(2,1)),LIGHT)
	_stamp(layer,(top+u*15-v*8).round(),"79",1,Color("dbc7a59f"))


static func payload(layer: Node2D, id: String, center: Vector2, motion, index: int) -> void:
	var top := (center-Vector2(0,motion.HEIGHT[id])).round()
	var yaw := index*PI/24.0
	var u := Vector2(cos(yaw),sin(yaw)*0.5)
	var v := Vector2(-sin(yaw),cos(yaw)*0.5)
	match id:
		"A": _weight(layer,top,int(motion.MASS[id]))
		"B": _conductor(layer,top,u,motion.power)
		"C": _baffle(layer,center.round(),int(motion.MASS[id]))
		"D": _scrap(layer,top,u,v)


static func cradle(layer: Node2D, p: Vector2, size: Vector2) -> void:
	var half := size*0.5
	for side: int in [-1,1]:
		var a := p+Vector2(-half.x+4,(half.y-4)*side)
		var b := a+Vector2(size.x-8,0)
		layer.draw_line(a,b,INK,6)
		layer.draw_line(a,b,STEEL,4)
		layer.draw_dashed_line(a,b,LIGHT,1,6)
		for corner in [a,b]:
			layer.draw_rect(Rect2(corner-Vector2(6,4),Vector2(12,9)),INK)
			layer.draw_rect(Rect2(corner-Vector2(5,3),Vector2(10,6)),COPPER)
			layer.draw_line(corner-Vector2(5,3),corner+Vector2(4,-3),EDGE,1)
			stud(layer,corner,STEEL)
	for i in 24:
		var q := p+Vector2((i*37)%int(size.x-14)+7-half.x,(i*17)%int(size.y-18)+9-half.y)
		layer.draw_rect(Rect2(q,Vector2(2+i%4,1)),Color("d7bc8a47"))


static func pressure(layer: Node2D, p: Vector2, travel: float) -> void:
	var stroke := roundf(travel*10)
	for side: int in [-1,1]:
		var foot := p+Vector2(39*side,15)
		var cap := foot+Vector2(0,-23+stroke)
		layer.draw_rect(Rect2(foot+Vector2(-10,-25),Vector2(20,28)),INK)
		layer.draw_line(foot,cap,STEEL,7)
		layer.draw_line(foot,cap,LIGHT,2)
		for i in 5:
			var y := foot.lerp(cap,i*0.2).round()
			layer.draw_line(y-Vector2(7,2),y+Vector2(7,0),RUST,3)
			layer.draw_line(y-Vector2(7,3),y+Vector2(7,-1),BRASS,1)
		layer.draw_rect(Rect2(cap+Vector2(-10,-4),Vector2(20,5)),STEEL)
		layer.draw_rect(Rect2(cap+Vector2(-10,-4),Vector2(20,1)),LIGHT)
	# Gauge is bolted to the base frame, so it stays visible under a load.
	var pivot := p+Vector2(0,22)
	layer.draw_circle(pivot,12,INK)
	layer.draw_arc(pivot,10,PI,TAU,16,BRASS,2)
	for i in 7:
		var radial := Vector2.from_angle(PI+i*PI/6)
		layer.draw_line(pivot+radial*6,pivot+radial*9,LIGHT,1)
	layer.draw_line(pivot,pivot+Vector2.from_angle(PI+travel*PI)*9,EDGE,2)
	stud(layer,pivot,LIVE if travel>=1 else COPPER)


static func socket(layer: Node2D, p: Vector2, current: float, clock: float, exposed := true) -> void:
	for side: int in [-1,1]:
		var port := p+Vector2(41*side,-13)
		layer.draw_line(port,p+Vector2(41*side,4),INK,8)
		layer.draw_line(port,p+Vector2(41*side,4),COPPER,3)
		layer.draw_line(p+Vector2(41*side,4),p+Vector2(12*side,4),COLD,4)
		_terminal(layer,port,side>0,current>0)
		if exposed and current<=0 and fposmod(clock+side,2.31)<0.09:
			layer.draw_polyline(PackedVector2Array([port,port+Vector2(-5,-5),port+Vector2(-2,-7),port+Vector2(-8,-12)]),EDGE,1.5)
	layer.draw_rect(Rect2(p+Vector2(-15,10),Vector2(30,15)),STEEL)
	for i in 3:
		var relay := p+Vector2(i*9-9,17)
		var connected := current > i*0.14
		layer.draw_rect(Rect2(relay-Vector2(4,6),Vector2(8,14)),INK)
		layer.draw_rect(Rect2(relay+Vector2(-2,1 if connected else -4),Vector2(4,4)),LIVE if connected else COPPER)
