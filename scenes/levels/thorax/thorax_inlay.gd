extends Node2D
## Engraved metal, wear plates and mounting hardware. All marks are lit by the room.
const INK := Color("080f20")
const NAVY := Color("172439")
const BLUE := Color("394f70")
const EDGE := Color("8ea5b9")
const COPPER := Color("97683c")
const GOLD := Color("e3b573")
const GLINT := Color("ffe5ac")

func rivet(p: Vector2, radius := 3.0) -> void:
	draw_circle(p + Vector2.DOWN, radius + 1.0, INK)
	draw_circle(p, radius, COPPER)
	draw_circle(p, radius * 0.55, NAVY)
	draw_line(p - Vector2(radius * 0.6, radius * 0.7), p + Vector2(0, -radius * 0.7), GLINT, 1.0)

func groove(a: Vector2, b: Vector2, width := 3.0) -> void:
	draw_line(a + Vector2.DOWN, b + Vector2.DOWN, Color(EDGE,0.65), width + 1.0)
	draw_line(a, b, INK, width)
	draw_line(a, b, BLUE, width * 0.42)

func dial(p: Vector2, radius: float, flat := 1.0) -> void:
	draw_set_transform(p,0,Vector2(1,flat))
	for band in [[1.0,INK],[0.95,Color("70869a")],[0.91,NAVY],[0.78,COPPER],[0.73,Color("be9767")],[0.69,INK],[0.58,BLUE],[0.52,NAVY]]:
		draw_circle(Vector2.ZERO, radius * band[0],band[1])
	for index in 32:
		var axis := Vector2.from_angle(index * TAU / 32)
		draw_line(axis * radius * 0.81,axis * radius * 0.91,GOLD if index % 4 == 0 else BLUE, radius * 0.047)
	for index in 6:
		var axis := Vector2.from_angle(index * TAU / 6)
		draw_line(axis * radius * 0.25,axis * radius * 0.54,INK, radius * 0.065)
	draw_circle(Vector2.ZERO,radius*0.25,INK)
	draw_circle(Vector2.ZERO,radius*0.18,COPPER)
	draw_arc(Vector2.ZERO,radius*0.18,PI,TAU,12,GLINT,1.5)
	draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	match name:
		&"ChamberInlay":
			chamber()
		&"DrumInlay":
			drum(Vector2(415,399),179,0.380)
			drum(Vector2(560,223),88,0.30)
		&"GateInlay":
			gate()
		&"GantryInlay":
			gantry()
		&"Mounts":
			mounts()
		&"Fascia":
			fascia()

func drum(p: Vector2, radius: float, flat: float) -> void:
	draw_set_transform(p,0,Vector2(1,flat))
	for band in [[1.025,INK,4],[1.0,EDGE,2],[0.97,NAVY,5],[0.88,COPPER,3],[0.855,NAVY,4],[0.54,NAVY,5],[0.515,EDGE,2]]:
		draw_arc(Vector2.ZERO,radius*band[0],0,TAU,128,band[1],band[2])
	for i in 48:
		var v := Vector2.from_angle(i * TAU / 48)
		draw_line(v * radius * 0.90,v * radius * 0.96,GOLD if i % 6 == 0 else INK,3)
		if i % 6 == 0:
			draw_line(v * radius * 0.54,v * radius * 0.85,NAVY,6)
			draw_line(v * radius * 0.57,v * radius * 0.69,EDGE,2)
		if i % 6 == 3:
			draw_circle(v * radius * 0.76,6,INK)
			draw_circle(v * radius * 0.76,3.5,GOLD)
	draw_set_transform(Vector2.ZERO)
	dial(p,radius*0.404,flat)
	if radius < 120:
		return
	for x in [226,431,589]:
		var top := 575.0 if x == 431 else 550.0
		var a := Vector2(x,top)
		for i in 6:
			groove(a+Vector2(-10,i*10),a+Vector2(10,i*10),5)
		rivet(a+Vector2(0,-12),4)
	for x in [182,259,331,477,557,637]:
		var y := 535.0 - pow(absf(x-410.0)/222.0,2.0)*47.0
		rivet(Vector2(x,y),3.5)

func gate() -> void:
	var center := Vector2(1425,322)
	for side: int in [-1,1]:
		var hinge := Vector2(1425+side*387,282)
		dial(hinge,25)
		for band in [[181,INK,4],[178,EDGE,1],[167,COPPER,2],[163,NAVY,3]]:
			var start := -1.43 if side == 1 else PI-1.26
			draw_set_transform(center,0,Vector2(1,0.93))
			draw_arc(Vector2.ZERO,band[0],start,start+2.69,88,band[1],band[2])
			draw_set_transform(Vector2.ZERO)
		for i in 23:
			var angle := -1.39+i*0.116
			var axis := Vector2(side*cos(angle),0.93*sin(angle))
			draw_line(center+axis*168,center+axis*176,GOLD if i%4==0 else NAVY,2.5)
		var path := PackedVector2Array()
		for offset in [Vector2(5,-142),Vector2(78,-79),Vector2(78,120),Vector2(60,137),Vector2(60,174)]:
			path.append(center+Vector2(offset.x*side,offset.y))
		draw_polyline(path,INK,5)
		draw_polyline(path,Color("947052"),1.6)
		for y in [-58,74]:
			rivet(center+Vector2(90*side,y),3)
		for i in 4:
			var p := center + Vector2(112*side,i*9-12)
			groove(p,p+Vector2(22*side,-9))
		for i in 3:
			var a := center+Vector2(side*7,-154+i*8)
			draw_line(a,a+Vector2(side*9,7),GOLD,2)
	dial(center,43)
	draw_line(center+Vector2.UP*46,center+Vector2.DOWN*46,INK,3)
	for side: int in [-1,1]:
		draw_line(center+Vector2(side*6,47),center+Vector2(side*6,158),COPPER,2)

func gantry() -> void:
	dial(Vector2(2598,211),21)
	rivet(Vector2(2428,232))
	groove(Vector2(2436,232),Vector2(2478,232),3)
	for i in 4:
		var a := Vector2(2395+i*7,235)
		draw_line(a,a+Vector2(5,-8),INK,6)
		draw_line(a,a+Vector2(5,-8),Color("bd9252"),3)
	for p in [Vector2(2550,265),Vector2(2495,448)]:
		rivet(p,4)
	groove(Vector2(2556,280),Vector2(2517,413),7)
	for i in 8:
		var a := Vector2(2553-i*4,288+i*14)
		draw_line(a,a+Vector2(6,2),COPPER,2)
	for x in [2482,2641]:
		for i in 4:
			var p := Vector2(x+9*i,568)
			draw_line(p,p+Vector2(4,-7),GOLD,3)
		rivet(Vector2(x-11,564))

func mounts() -> void:
	landing()
	for body in $"../../Facilities".get_children():
		var poly: PackedVector2Array = body.polygon
		for i in poly.size():
			poly[i] = to_local(body.to_global(poly[i]))
		for width in [32,21,12,6]:
			draw_polyline(poly,Color(0.008,0.02,0.055,0.12),width)
	for x in [1068,1674]:
		for y in [726,1169]:
			for side: int in [-1,1]:
				var p := Vector2(x+54+side*62,y+19)
				draw_line(p+Vector2.UP*12,p+Vector2.DOWN*12,INK,8)
				for j in 3:
					var v := p+Vector2(-3,j*7-6)
					draw_line(v,v+Vector2(6,-3),COPPER,2)
	recess(Vector2(710,1450))
	for p in [Vector2(502,801),Vector2(2116,510),Vector2(2489,653),Vector2(913,682)]:
		draw_line(p+Vector2(-31,0),p+Vector2(31,0),Color(INK,0.65),8)
		for side: int in [-1,1]:
			for i in 3:
				var a: Vector2 = p+Vector2(side*(15+i*5),2)
				draw_line(a,a+Vector2(3,-5),Color("b89058"),2)
	for x in [1216,1634]:
		for i in 4:
			var p := Vector2(x,751+i*152)
			draw_line(p,p+Vector2.DOWN*42,Color("151f32"),5)
			draw_line(p,p+Vector2.DOWN*40,Color("857457"),2)
			draw_line(p+Vector2.DOWN*45,p+Vector2.DOWN*50,Color("baa178"),3)
	for marker in $"../../Markers".get_children():
		if marker.get_meta("role","") == "light_switch":
			recess(marker.position)

func recess(p: Vector2) -> void:
	var rim := PackedVector2Array()
	for v in [Vector2(-37,-15),Vector2(-29,-23),Vector2(27,-23),Vector2(36,-14),Vector2(36,15),Vector2(28,23),Vector2(-29,23),Vector2(-37,15),Vector2(-37,-15)]:
		rim.append(p+v)
	draw_colored_polygon(rim,NAVY)
	draw_polyline(rim,INK,5)
	draw_line(p+Vector2(-19,17),p+Vector2(19,17),INK,5)
	for i in 9:
		var rib := p+Vector2(-16+i*4,15)
		draw_line(rib,rib+Vector2.DOWN*4,BLUE,2)
	draw_polyline(rim,Color("617589"),2)
	for side: int in [-1,1]:
		for i in 3:
			var a := p+Vector2(side*31,i*7-6)
			draw_line(a,a+Vector2(side*4,-3),GOLD,3)
		rivet(p+Vector2(side*25,18),2)

func fascia() -> void:
	for cx in [1224,1626]:
		for side: int in [-1,1]:
			for i in 4:
				var p := Vector2(cx+side*53,496+i*7)
				groove(p,p+Vector2(side*6,-3),2)
		for i in (1 if cx == 1224 else 2):
			var x: int = cx + i*7 - (3 if cx>1400 else 0)
			draw_line(Vector2(x-2,546),Vector2(x+2,539),GOLD,3)
	for i in 5:
		var p := Vector2(1033+i*10,699)
		groove(p,p+Vector2(4,-7),4)
	for i in 7:
		var p := Vector2(1111+i*4,672)
		draw_line(p,p+Vector2(2,-5),GOLD if i%3==0 else BLUE,2)

	for side: int in [-1,1]:
		var p := Vector2(1075+side*10,601)
		draw_line(p,p+Vector2(16,0),Color("7c91a5"),1.4)
	for x in [1214,1616]:
		for i in 5:
			var a := Vector2(x+i*5,490)
			draw_line(a,a+Vector2(0,3),Color("856343"),2)

func landing() -> void:
	for side: int in [-1,1]:
		var x := 1425.0 + side*51.0
		for section in 4:
			var start := Vector2(x,1613+section*72)
			groove(start,start+Vector2.DOWN*66,8)
			draw_line(start+Vector2.DOWN*7,start+Vector2.DOWN*59,COPPER,2)
			rivet(start+Vector2.DOWN*3,2)
		var line := PackedVector2Array([Vector2(x,1608),Vector2(1425+side*113,1548),Vector2(1425+side*113,1519)])
		draw_polyline(line,INK,6)
		draw_polyline(line,Color("957b54"),2)
		for i in 3:
			var p := Vector2(1425+side*93,1527+i*9)
			draw_line(p,p+Vector2(side*9,-6),Color("bf975f"),3)
	for i in 13:
		var y := 1621+i*22
		for side: int in [-1,1]:
			var p := Vector2(1425+side*4,y)
			groove(p,p+Vector2(side*32,5),4)
	for i in 3:
		var p := Vector2(1425,1472+i*14)
		for side: int in [-1,1]:
			draw_line(p,p+Vector2(side*19,8),Color("0c162a"),5)
			draw_line(p,p+Vector2(side*19,8),Color("a68b60"),2)

func chamber() -> void:
	for side: int in [-1,1]:
		var p := Vector2(764+side*94,530)
		for i in 4:
			var a := p+Vector2(0,i*6)
			groove(a,a+Vector2(side*11,-5),3)
		var flange := Vector2(764+side*82,630)
		for i in 3:
			var a := flange+Vector2(0,6*i)
			draw_line(a,a+Vector2(side*10,-4),INK,4)
			draw_line(a,a+Vector2(side*10,-4),Color("ab8859"),2)
		rivet(Vector2(764+side*102,487),3)
		rivet(Vector2(764+side*61,592),2)
	for i in 3:
		var a := Vector2(895,616+i*6)
		groove(a,a+Vector2(8,3),2)
	for x: int in [502,2116]:
		var y: int = 732 if x==502 else 442
		for side: int in [-1,1]:
			for i in range(4):
				var p := Vector2(x+side*36,y+27+i*5)
				draw_line(p,p+Vector2(side*4,-2),Color("977647"),1.5)
