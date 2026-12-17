extends Node2D
## Optional art pass. Hit tests, aim snapshots, player inputs and rule timers remain with the F6 host.
const PH := preload("../four_phase/encounter.gd").Phase
const B := preload("../four_phase/balance.gd")
const SEAT := preload("../four_phase/seat.gd")
const SHEETS := preload("atlas_player.gd")
const TRAILS := preload("energy_layer.gd")
const SCAN := preload("deck_scan.gd")
const DIRECTIVE_FX := preload("last_directive_fx.gd")
const PALM_FX := preload("palm_impact.gd")
const GOLD := Color("ffbf56")
const ICE := Color("aaffed")

var bank := SHEETS.new()
var room
var boss
var rig
var arms: Array
var palms: Array[Sprite2D]=[]
var pads: Array[Sprite2D]=[]
var teeth: Array[Sprite2D]=[]
var places: Array
var helmet: Sprite2D
var trails: Node2D
var directive_fx: DIRECTIVE_FX
var deck_scan := SCAN.new()
var palm_fx := PALM_FX.new()
var clock := 0.0
var phase_time := -1.0
var phase_id := -1
var sparks: Array[Dictionary]=[]
var pressure := 0.0
var latch_times := Vector2(-100,-100)
var last_latches := 3
var wrist_hit := Vector2(-1, -1)

func bind(host: Node2D) -> void:
	room=host
	boss=host.boss
	rig=boss.rig
	arms=[rig._left,rig._right]
	places=[room.left_seat,room.right_seat]
	z_index=11
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	material=bank.unlit
	palm_fx.name = "PalmContact"
	room.add_child(palm_fx)
	palm_fx.setup(boss, bank)
	trails=TRAILS.new()
	trails.name="EmitterPass"
	trails.z_index=8
	trails.bank=bank
	trails.boss=boss
	trails.material=bank.unlit
	trails.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	room.add_child(trails)
	for plan in [boss.attacks, boss.service.tracks[1]]:
		plan.palm_rendered = true
		plan.heavy_landed.connect(_on_heavy_landed)
	room.add_child(deck_scan)
	deck_scan.bind(boss, bank)
	directive_fx = DIRECTIVE_FX.new()
	add_child(directive_fx)
	directive_fx.setup(self)
	for i in 2:
		var arm=arms[i]
		var sprite:Sprite2D=bank.attach(arm.wrist,"hands")
		arm.wrist.move_child(sprite,1)
		palms.append(sprite)
		var pad := bank.attach(room,"seats",1,2.0)
		var tooth := bank.attach(room,"seats",7,2.0)
		pad.global_position=places[i].global_position
		tooth.global_position=pad.global_position
		pads.append(pad)
		teeth.append(tooth)
	helmet=bank.attach(rig._head,"overload",1)
	for part in rig._body.find_children("*","Sprite2D",true,false):
		if part.material==null:
			part.material=bank.unlit
	for part in [boss.core._bay,boss.core._shutters]:
		part.material=bank.unlit
	boss.weapon_contact.connect(_contact)
	room.encounter_reset.connect(_reset)
	_reset()

func _reset() -> void:
	palm_fx.reset()
	deck_scan.reset()
	directive_fx.reset()
	phase_time=-1.0
	phase_id=-1
	clock=0.0
	pressure=0
	sparks.clear()
	last_latches=3
	wrist_hit = Vector2(-1, -1)
	for arm in arms:
		arm.wrist.modulate = Color.WHITE
	latch_times=Vector2(-100,-100)
	for s in palms+pads+teeth+[helmet]:
		s.hide()
	for place in places:
		place.show()
	trails.queue_redraw()
	queue_redraw()

func _on_heavy_landed(at: Vector2) -> void:
	_burst("impacts", "slam", at, 1.71)


func _contact(part:StringName,_weapon:StringName,amount:int,at:Vector2)->void:
	if amount<=0:return
	if part in boss.PINS:
		wrist_hit.x = clock
	elif part in boss.LATCHES or part == &"palm":
		wrist_hit.y = clock
	if part==&"latch0":latch_times.x=clock
	if part==&"latch1":latch_times.y=clock
	if part==&"palm" and boss.palm_health<=0:
		_burst("rupture","burst",at,.95)

func _burst(sheet:String,clip:String,at:Vector2,scale_factor:float,theta:=0.0)->void:
	var rec:Dictionary=bank.records[sheet].clips[clip]
	sparks.append({"sheet":sheet,"clip":clip,"at":at,"size":scale_factor,"angle":theta,
	"start":clock,"end":clock+float(rec.count)/float(rec.fps)})

func _cross(at:float) -> bool:
	return phase_time<at and boss.elapsed>=at

func _physics_process(delta:float) -> void:
	if not is_instance_valid(boss):return
	deck_scan.step(delta)
	if boss.phase==PH.STANDBY:return
	if boss.phase==PH.PLAYER_DOWN:
		if palm_fx.visible:
			palm_fx.reset()
			palm_fx.hide()
			queue_redraw()
		if directive_fx.visible:
			directive_fx.reset()
		if not sparks.is_empty():
			sparks.clear()
			queue_redraw()
		trails.queue_redraw()
		return
	clock+=delta
	if boss.form == 1:
		palm_fx.show()
		palm_fx.advance(delta)
	elif palm_fx.visible:
		palm_fx.reset()
		palm_fx.hide()
	if phase_id!=boss.phase:
		phase_id=boss.phase
		phase_time=-1.0
	for j in range(sparks.size()-1,-1,-1):
		if clock>sparks[j].end:sparks.remove_at(j)
	_machines()
	_events()
	directive_fx.step(delta,phase_time)
	phase_time=boss.elapsed
	trails.clock=clock
	trails.queue_redraw()
	queue_redraw()

func _events()->void:
	match boss.phase:
		PH.STRIKE:
			var id:StringName=boss.attack_name
			if _cross(0) and boss.form == 1 and id in B.PALM_DROPS:
				palm_fx.hit(boss.target, boss.palm_weight(), boss.catches_left_palm())
			elif _cross(0) and id==&"cannon":
				_burst("impacts","slam",boss.target,1.95)
			if id in [&"cage",&"snatch"]:
				for i in boss.attacks.finger_points.size():
					if _cross(i*B.FINGER_INTERVAL):
						_burst("impacts","slam",boss.attacks.finger_points[i],.65)
						if id == &"cage":
							room.request_shake(2.3, 0.10, Vector2(0.42, 1.0))
			if id==&"clamp" and _cross(boss.duration*.89):
				_burst("impacts","clap",boss.target,2.08)
				room.request_shake(8.2, 0.21, Vector2(1.0, 0.28))
				boss.effects.sound(&"steel", 0.78, -14.0)
			if id==&"sweep" or id==&"clamp":
				for tick in 7:
					if not _cross(.015+tick*.115):continue
					for side in [-1,1]:
						if id==&"sweep" and side!=boss.hand_side:continue
						_burst("impacts","skid",boss.attacks.moving_hand(side,boss.elapsed),.92)
		PH.WRIST_LOCK,PH.PALM_LOCK:
			for i in 2:
				if _cross(.11+.13*i):
					var pad=places[0 if boss.phase==PH.WRIST_LOCK else 1]
					_burst("impacts","spark",pad.global_position+Vector2((i*2-1)*91,-103),.98)
		PH.RETURNING:
			if _cross(boss.motion.return_travel()):
				_burst("impacts","feedback",boss.motion.return_origin,2.37)
			if _cross(boss.duration-.19):
				_burst("impacts","slam",places[1].global_position,1.78)
		PH.OPENING:
			if _cross(.06):
				for i in 2:
					var s:=float(2*i-1)
					_burst("impacts","vent",boss.core.global_position+Vector2(s*86,-26),1.93,s*.79)
		PH.SHUTDOWN:
			if _cross(0.0):_burst("rupture","burst",boss.core.global_position,2.22)
			for i in 2:
				if _cross(.62 if i==0 else 1.25):
					_burst("rupture","burst",rig.anchor(&"left_shoulder" if i==0 else &"right_shoulder"),1.70)
			if _cross(1.61):_burst("rupture","burst",rig.anchor(&"head_muzzle"),1.18)
			if _cross(4.48):
				for i in [-1,1]:
					_burst("impacts","vent",rig.anchor(&"gate_top")+Vector2(131*i,611),2.3,.67*i)

func _machines()->void:
	var dying:float=1.0 if boss.phase==PH.STOPPED else smoothstep(0.42,3.62,boss.elapsed) if boss.phase==PH.SHUTDOWN else 0.0
	if rig._wake>=.99:
		var light:float=lerpf(1.12,.54,dying)
		rig._body.modulate=Color(light,light,light)
	else:
		rig._body.modulate=Color(.88,.90,.95)
	var raising:bool=boss.phase==PH.INTRO and boss.elapsed<B.INTRO_ASSEMBLY
	for i in 2:
		var seat=places[i]
		var pad:=pads[i]
		var jaw:=teeth[i]
		pad.hide()
		jaw.hide()
		# Keep the active seat and its masks in the original scene. Only replace its paint.
		seat.visible=seat.state in [SEAT.State.EQUIPMENT,SEAT.State.BROKEN]
		if seat.state==SEAT.State.RISING:
			bank.show_clip(pad,"seats","rise",seat._rise_age/SEAT.RISE_SECONDS,true)
		elif seat.state==SEAT.State.READY:
			bank.show_clip(pad,"seats","armed" if seat.highlighted else "idle",clock)
			bank.show_clip(jaw,"seats","jaws",seat._jaw,true)
			var dim:float=.94 if boss.form<3 else .68
			pad.self_modulate=Color(dim,dim,dim)
			jaw.self_modulate=pad.self_modulate
		_hand(i,raising)
		var flash := 1.0 - smoothstep(0.015, 0.14, clock - wrist_hit[i])
		arms[i].wrist.modulate = Color.WHITE.lerp(Color(1.95, 1.58, 1.18), flash)
	_helmet(raising)
	# Keep the hit tint on self_modulate independent of the shutdown fade.
	if boss.core.visible:
		var tint := Color.WHITE.lerp(Color("3f4861"),dying)
		boss.core._bay.modulate = tint
		boss.core._shutters.modulate = tint

func _helmet(waking:bool)->void:
	var original=rig._head
	for child in original.get_children():
		if child is CanvasItem and child!=helmet: child.visible=waking
	helmet.visible=not waking
	if waking:return
	var clip:="watch"
	var time:=0.0
	var q:float=clampf(boss.elapsed/maxf(.01,boss.duration),0,1)
	if boss.form==4:
		clip="armed"
		time=fposmod(clock,1.0)
		var eye:bool=boss.attack_name==&"eyes"
		match boss.phase:
			PH.TRANSITION:
				clip="watch" if boss.elapsed < 3.12 else "deploy"
				time=smoothstep(3.12,3.86,boss.elapsed)
			PH.WINDUP,PH.LOCKED:
				if boss.attack_name in [&"eyes",&"cannon",&"head_fan"]:
					clip="eyes" if eye else "crown"
					time=.38*q if boss.phase==PH.WINDUP else .38+.62*q
			PH.STRIKE:
				if boss.attack_name in [&"eyes",&"cannon",&"head_fan"]:
					clip="eyes_fire" if eye else "crown_fire"
					time=q
			PH.OPENING,PH.EXPOSED,PH.CLOSING:
				clip="vent"
				time=q if boss.phase==PH.OPENING else 1-q if boss.phase==PH.CLOSING else 1.0
			PH.SHUTDOWN,PH.STOPPED:
				clip="power_off"
				time=1.0 if boss.phase==PH.STOPPED else clampf(boss.elapsed/3.60,0,1)
	bank.show_clip(helmet,"overload",clip,time,true)

func _hand(i:int,waking:bool)->void:
	var arm=arms[i]
	var s:=palms[i]
	s.hide()
	if waking or arm.palm_frame>=0:return
	var phase:int=boss.phase
	var t:float=boss.elapsed
	var q:float=clampf(t/maxf(.01,boss.duration),0,1)
	var id:StringName=boss.attack_name
	var f:="lift"
	var factor:=0.0
	var active:=false
	var a:float=0
	var owner_hand:bool = (i==0) == (boss.hand_side<0)
	if owner_hand and (phase==PH.CAPTURE or id in [&"cage",&"snatch"]):
		return
	if phase==PH.INTRO:
		var age:float=t-(B.SMASH_LEFT if i==0 else B.SMASH_RIGHT)
		if age<-.23:
			factor=smoothstep(-1.20,-.36,age)
		elif age<0:
			f="drop"
			factor=(age+.23)/.23
		elif age<.39:
			f="hit"
			factor=age/.39
		else:factor=.16*(1.0-smoothstep(.39,.98,age))
	elif boss.form == 4 and i == 0:
		if phase == PH.TRANSITION and boss.service.sides[0].lift >= 0.05 and t < 1.04:
			f = "drop"
			factor = smoothstep(0.48, 1.04, t)
		else:
			bank.show_clip(s, "hands", "trap_l", clock)
			arm._hand_art.hide()
			return
	elif boss.form == 3 and i == 0:
		var lane: Dictionary = boss.service.sides[0]
		var track = boss.service.tracks[0]
		if lane.lift < 0.05:
			bank.show_clip(s, "hands", "trap_l", clock)
			arm._hand_art.hide()
			return
		if track.tool or track.name_id == &"":
			factor = 0.24 * lane.lift
		elif track.name_id == &"sweep":
			f = "sweep"
			factor = minf(1.0,track.age / track.tell)
		elif track.firing:
			f = "hit"
			factor = track.time / track.length
		elif track.locked and track.warm >= 0.73:
			f = "drop"
			factor = (track.warm - 0.73) / 0.27
		else:
			factor = minf(1.0, track.age / track.tell)
	elif boss.form==3:
		f="brace"
		factor=fposmod(clock,1.0)
	elif i==0 and (phase==PH.WRIST_LOCK or boss.form==2):
		bank.show_clip(s,"hands","trap_l",clock)
		arm._hand_art.hide()
		return
	elif boss.form==1:
		active=id==&"clamp" or (owner_hand and id in [&"sweep",&"hammer",&"slam",&"bait"])
		var sweeping:bool=id in [&"sweep",&"clamp"]
		if active:
			match phase:
				PH.WINDUP:
					f="sweep" if sweeping else "lift"
					factor=clampf(t/float(B.TELL[id]),0,1)
				PH.LOCKED:
					f="sweep" if sweeping else "lift"
					factor=1
					if not sweeping and q>=.73:
						f="drop"
						factor=(q-.73)/.27
				PH.STRIKE:
					f="clap" if sweeping and id==&"clamp" and q>.68 else "sweep" if sweeping else "hit"
					factor=(q-.68)/.32 if f=="clap" else 1.0 if sweeping else q
				PH.RECOVERY:
					f="sweep" if sweeping else "lift"
					factor=(1.0-q) if sweeping else (1.0-q)*.27
	arm._hand_art.hide()
	bank.show_clip(s,"hands",f+("_l" if i==0 else "_r"),factor,true)


func _draw_cabinet_blast(seat: SEAT) -> void:
	if seat.state != SEAT.State.BROKEN or seat._break_age >= 0.62:
		return
	# Start on the first fire-and-sparks frame, past the full-size death rings.
	# The cabinet's own clock keeps the flash on the same beat as its steel shards.
	var t := seat._break_age
	var at := seat.global_position + Vector2.DOWN * 26.0
	var flare := 1.0 - smoothstep(0.0, 0.16, t)
	var opacity := 1.0 - smoothstep(0.21, 0.62, t)
	var size := lerpf(0.66, 1.08, smoothstep(0.0, 0.10, t))
	bank.halo(self, at, Vector2(225, 94), Color("ff882c", flare * 0.72))
	bank.stamp(self, "rupture", "burst", at, 0.50 + t * 1.35, size, 0.0, opacity)


func _draw()->void:
	if not is_instance_valid(boss) or not rig.visible or boss.phase in [PH.STANDBY,PH.PLAYER_DOWN]:return
	if boss.phase == PH.INTRO:
		for seat in places:
			_draw_cabinet_blast(seat)
	for event in sparks:
		bank.stamp(self,event.sheet,event.clip,event.at,clock-event.start,event.size,event.angle)
	if boss.form == 1:
		palm_fx.draw_debris(self)
	if boss.phase in [PH.WRIST_LOCK,PH.PALM_LOCK,PH.EXPOSED]:
		for part in boss.weak_points():
			var p:Vector2=part.global_position
			var beat:=.5+.5*sin(clock*11.6)
			var radius:=26+beat*5 if boss.phase!=PH.EXPOSED else 45+beat*6
			bank.halo(self,p,Vector2.ONE*radius*1.53,Color(1,.62,.14,.29+.1*beat))
			for k in 4:
				var angle:=clock*1.63+k*PI*.5
				draw_arc(p,radius,angle,angle+.59,9,Color("ffe5a3"),3.0,true)
	for i in 2:
		var t:float=clock-latch_times[i]
		if t>=0 and t<.55:
			var origin:Vector2=rig.anchor(&"right_latch",i)
			var pt:=origin+Vector2((i*2-1)*240.0*t,760*t*t-265*t)
			draw_circle(pt,11,Color("132238"))
			draw_circle(pt,8,Color("c98940"))
			draw_circle(pt+Vector2(0,-2),5,Color("efd28e"))
