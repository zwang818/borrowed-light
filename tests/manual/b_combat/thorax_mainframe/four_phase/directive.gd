extends Node2D
## World-space cues sit over the map and below the damage plan, player and HUD.
const GOLD := Color("ffba53")
const MINT := Color("9effe6")
const HOT := Color("ff6332")
const DARK := Color("0b1123")
const B := preload("balance.gd")
const SPOT := "res://tests/manual/b_combat/thorax_mainframe/four_phase/grip/spot"
const SLIDE := preload("grip/spot_deploy.png")
const SLIDE_META := preload("grip/spot_deploy.json")
var boss
var _time := 0.0
var _dark := 0.0
var _halo := GradientTexture2D.new()
var _spot:Texture2D
var _meta: Dictionary
var _pressure := 0.0

func setup(owner_boss: Node2D) -> void:
	boss=owner_boss
	name="DirectiveArt"
	z_index=8
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	var ink:=CanvasItemMaterial.new()
	ink.light_mode=CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material=ink
	var g:=Gradient.new()
	g.offsets=PackedFloat32Array([0.0,.38,.76,1.0])
	g.colors=PackedColorArray([Color.WHITE,Color(1,1,1,.53),Color(1,1,1,.09),Color.TRANSPARENT])
	_halo.gradient=g
	_halo.fill=GradientTexture2D.FILL_RADIAL
	_halo.fill_from=Vector2(.5,.5)
	_halo.fill_to=Vector2(1,.5)
	_halo.width=128
	_halo.height=128
	if ResourceLoader.exists(SPOT+".png"):
		_spot=load(SPOT+".png")
		_meta=(load(SPOT+".json") as JSON).data
	reset()

func reset() -> void:
	hide()
	_dark=0.0
	_pressure=0.0
	if is_instance_valid(boss.rig):
		boss.rig._right.modulate=Color.WHITE

func _physics_process(delta:float) -> void:
	if boss==null or boss.phase in [boss.Phase.STANDBY,boss.Phase.PLAYER_DOWN]:
		return
	show()
	_time=boss.fight_clock
	var alert:bool=boss.phase in [boss.Phase.WINDUP,boss.Phase.LOCKED,boss.Phase.STRIKE]
	var transition:bool=boss.phase==boss.Phase.TRANSITION
	var dark_target:=0.0
	if boss.form==2:
		dark_target=.70 if boss.attack_name in [&"snatch",&"search",&"blackout"] or transition else .37
		if boss.phase in [boss.Phase.RETURNING,boss.Phase.PALM_LOCK,boss.Phase.CAPTURE]:dark_target=.15
	if boss.form==3 and transition:
		dark_target = 0.15 + smoothstep(1.55, 2.09, boss.elapsed) * 0.50 - 0.65 * smoothstep(2.48, 3.82, boss.elapsed)
	_dark=move_toward(_dark,dark_target,delta*1.8)
	var hide_hand:bool=boss.attack_name==&"snatch" and alert
	var opacity:=.12 if hide_hand else 1.0
	if hide_hand and boss.phase==boss.Phase.STRIKE:
		opacity=lerpf(.12,1.0,smoothstep(0.0,.33,boss.elapsed))
	boss.rig._right.modulate=Color(1,1,1,opacity)
	if boss.form==4 and (not transition or boss.elapsed >= 3.20):
		_pressure=move_toward(_pressure,1.0 if alert else .16,delta*1.7)
		var fold:=smoothstep(3.20,3.86,boss.elapsed) if transition else 1.0
		var down:=0.0
		if boss.phase==boss.Phase.SHUTDOWN:down=smoothstep(0.0,3.4,boss.elapsed)
		if boss.phase==boss.Phase.STOPPED:down=1.0
		boss.bellows.present({"form":4, "t":_time, "broken":3, "collapse":maxf(fold, 0.001), "shutdown":down})
	queue_redraw()

func _glow(at:Vector2,sz:Vector2,c:Color)->void:
	draw_texture_rect(_halo,Rect2(at-sz,sz*2),false,c)

func _draw()->void:
	if boss==null or not is_instance_valid(boss.player):return
	if _dark>.002:_night()
	if boss.form == boss.Form.MAINTENANCE:
		_service_lens()
	elif boss.form == boss.Form.OVERLOAD and boss.phase == boss.Phase.TRANSITION:
		_retract_lens()


func _lens(clip: String, t: float) -> void:
	var rec: Dictionary = _meta.clips[clip]
	var idx := int(rec.start) + roundi(clampf(t, 0, 1) * (int(rec.count) - 1))
	var size := Vector2(_meta.cell[0], _meta.cell[1])
	var pivot := Vector2(_meta.pivot[0], _meta.pivot[1])
	var start := Vector2(idx % int(_meta.columns), floori(idx / float(_meta.columns))) * size
	draw_set_transform(boss.rig.anchor(&"lens"), boss.rig._head.global_rotation, Vector2(2, 2))
	draw_texture_rect_region(_spot, Rect2(-pivot, size), Rect2(start, size))
	draw_set_transform(Vector2.ZERO)


func _retract_lens() -> void:
	# Run the same two physical shutters in reverse. Keep the original
	# compact optic in its housing until both halves of the ring are down.
	if not _spot or boss.elapsed >= 3.16:
		return
	if boss.elapsed < 2.60:
		_lens("off", smoothstep(0.10, 0.65, boss.elapsed))
		return
	var slide: Dictionary = SLIDE_META.data
	var frame := roundi((1.0 - smoothstep(2.60, 3.16, boss.elapsed)) * (int(slide.count) - 1))
	var cell := Vector2(slide.cell[0], slide.cell[1])
	var pivot := Vector2(slide.pivot[0], slide.pivot[1])
	var at := Vector2(frame % int(slide.columns), floori(frame / float(slide.columns))) * cell
	draw_set_transform(boss.rig.anchor(&"lens"), boss.rig._head.global_rotation, Vector2(2, 2))
	draw_texture_rect_region(SLIDE, Rect2(-pivot, cell), Rect2(at, cell))
	draw_set_transform(Vector2.ZERO)


func _service_lens() -> void:
	if _spot == null:
		return
	var t: float = boss.service.clock
	var laser = boss.service.laser
	if t < 3.72:
		# Keep the dark housing over the original eyes between the three flashes.
		var pulse := pow(sin(PI * 3.0 * clampf((t - 1.2) / 0.60, 0, 1)), 2)
		_lens("off", 1.0 - pulse)
		_glow(boss.rig.anchor(&"lens"), Vector2(94, 63), Color(1,0.58,0.13,pulse * 0.65))
	elif t < 4.22:
		_lens("on", (t - 3.72) / 0.50)
	elif laser.firing:
		_lens("fire", laser.time / laser.length)
	elif laser.locked:
		_lens("lock", laser.warm)
	else:
		_lens("scan", fposmod(t - 4.22, 1.0))


func _night()->void:
	draw_rect(Rect2(-4400,-4200,11500,10400),Color(.005,.009,.045,_dark))
	var pos:Vector2=boss.player.global_position
	var a=boss.attacks
	_glow(pos,Vector2(148,98),Color(.30,.54,.72,.18))
	var src:Vector2=boss.rig.anchor(&"lens")
	if boss.form!=2:return
	if a.name_id==&"search":
		var dest:Vector2=a.target
		if not a.locked:
			var offset:float=sin(a.warm*TAU)*640.0*(1-a.warm)
			dest.x+=offset
		var right:=src.direction_to(dest).orthogonal()
		var radius:=82.0 if a.locked else 207.0
		if not a.firing:
			draw_colored_polygon(PackedVector2Array([src-right*24,src+right*24,dest+right*radius,dest-right*radius]),Color(1,.8,.48,.14))
			_glow(dest,Vector2(radius*1.6,radius),Color(1,.82,.54,.52))
			draw_set_transform(dest,0,Vector2(1,.56))
			draw_arc(Vector2.ZERO,radius,0,TAU,60,GOLD,6)
			draw_set_transform(Vector2.ZERO)
		else:
			var direction:=src.direction_to(a.target)
			# Mark the entire hot strip, including diagonal shots to the far corners.
			for i in ceili((a.deck.size.length() + src.distance_to(a.deck.get_center())) / 55.0):
				var p:=src+direction*(i*55)
				if not a.deck.has_point(p):continue
				for j in 3:
					var q:=fposmod(_time*2.55+.79*j+.39*i,1)
					var pt:=p+right*sin(i*9+j*33)*27
					draw_line(pt,pt+Vector2(6,-53)*q,Color(1,.6,.15,1-q),6)
	if a.name_id==&"snatch":
		for i in a.finger_points.size():
			var tip:Vector2=a.finger_points[i]
			var delta:Vector2=tip.direction_to(src)
			draw_line(tip+delta*132,tip,Color(.012,.015,.043,.89),33)
			for j in 3:
				draw_line(tip+delta*(j*34),tip+delta*(j*34+19),Color(.39,.48,.64,.65),14)
			draw_circle(tip,8,GOLD)
	if a.name_id==&"blackout":
		var time:float=clampf(a.time/1.62,0,1)
		for side in [-1,1]:
			var x:=lerpf(a.deck.position.x,a.safe_lane.position.x,time) if side<0 else lerpf(a.deck.end.x,a.safe_lane.end.x,time)
			var at:=Vector2(x,a.deck.position.y)
			draw_line(src,at,Color(1,.40,.23,.25),13)
			draw_line(at,at+Vector2.DOWN*a.deck.size.y,GOLD,6)
	if _spot!=null:
		var clip:="scan"
		var u:=fposmod(_time,1.0)
		if boss.phase==boss.Phase.TRANSITION:
			# Use the existing transition clock. The opening shutters end on spot.on[0].
			var slide:Dictionary=SLIDE_META.data
			var cursor:float=clampf(boss.elapsed/boss.duration,0,1)*84.0
			if cursor<slide.count:
				var frame:=floori(cursor)
				var cell:=Vector2(slide.cell[0],slide.cell[1])
				var pivot:=Vector2(slide.pivot[0],slide.pivot[1])
				var start:=Vector2(frame%int(slide.columns),floori(frame/float(slide.columns)))*cell
				draw_texture_rect_region(SLIDE,Rect2(src-pivot*2,cell*2),Rect2(start,cell))
				return
			if cursor<slide.count+_meta.clips.on.count:
				clip="on"
				u=clampf((cursor-slide.count)/float(_meta.clips.on.count-1),0,1)
		elif a.name_id==&"search" and (a.locked or a.firing):
			clip="fire" if a.firing else "lock"
			u=clampf(boss.elapsed/(B.SEARCH_BEAM_TIME if a.firing else boss.duration),0,1)
		elif boss.phase in [boss.Phase.RETURNING,boss.Phase.PALM_LOCK]:
			clip="off"
			u=clampf(boss.elapsed/.55,0,1) if boss.phase==boss.Phase.RETURNING else 1.0
		_lens(clip, u)
