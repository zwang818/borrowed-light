extends Node2D
## Transparent render pass. All emitters and tile polygons come from the active physics plan.
const PH := preload("../four_phase/encounter.gd").Phase
const B := preload("../four_phase/balance.gd")
const GOLD := Color("ffcb72")
const WHITE := Color("fff4cf")
const HOT := Color("ff6d32")
const ICE := Color("9dffe3")
var bank
var boss
var clock:=0.0

func _draw() -> void:
	if not is_instance_valid(boss) or boss.phase in [PH.STANDBY,PH.PLAYER_DOWN]:return
	var rig=boss.rig
	var t:float=boss.elapsed
	var phase:int=boss.phase
	var a=boss.attacks
	var id:StringName=a.name_id
	if phase == PH.MAINTAIN:
		_single_laser(boss.service.laser, B.SERVICE_HALF_WIDTH, B.SERVICE_BEAM_TIME)
		return
	if phase==PH.INTRO:
		_intro(t)
	elif phase==PH.RETURNING:
		var pad=boss.room.right_seat
		var start:Vector2=pad.to_global(pad._return_from)
		var dest:Vector2=boss.motion.return_origin
		var u:float=t/maxf(.001,boss.motion.return_travel())
		if u<1.4:
			_return_stream(start,dest,t,u)
	elif phase in [PH.STOPPED,PH.SHUTDOWN]:
		var k:float=1.0 if phase==PH.STOPPED else smoothstep(4.75,6.90,t)
		if k>.01:
			var gate:Vector2=rig.anchor(&"gate_top")+Vector2(0,427)
			bank.halo(self,gate,Vector2(195,234),Color(1,.77,.38,k*.72))
			bank.halo(self,gate,Vector2(99,139),Color(1,.99,.82,k*.96))
			bank.halo(self,gate+Vector2(0,268),Vector2(204,284),Color(1,.77,.34,k*.38))
			for i in range(32):
				var f:=fposmod(clock*.37+float(i)*.832,1)
				var at:=gate+Vector2(cos(i*56.135)*(81+141*f),115+f*435)
				draw_rect(Rect2(at,Vector2(3,6)),Color(1,.87,.52,k*sin(f*PI)))
		return
	if phase not in [PH.WINDUP,PH.LOCKED,PH.STRIKE]:return
	if id == &"search":
		_single_laser(a, B.SEARCH_HALF_WIDTH, B.SEARCH_BEAM_TIME)
		return
	var active:bool=phase==PH.STRIKE
	if not active:
		var fixed:bool=phase==PH.LOCKED
		if id in [&"slam",&"hammer",&"bait",&"heavy",&"cannon"]:
			var p:Vector2=a.target
			var r:float=B.IMPACT_RADII[id]
			var d:=r+9+7*(1.0-float(a.warm)) if fixed else r+16.0
			for j in 4:
				var th:=TAU*j/4+(0.0 if fixed else clock*2)
				draw_arc(p,d,th+.14,th+1.43,22,GOLD if fixed else HOT,4.0,true)
			if fixed:
				draw_line(p-Vector2(15,0),p+Vector2(15,0),WHITE,3)
				draw_line(p-Vector2(0,15),p+Vector2(0,15),WHITE,3)
		if id in [&"eyes",&"cannon",&"fan",&"head_fan",&"heavy"]:
			for src in ([a.source,a.second_source] if id==&"eyes" else [a.source]):
				_charge(src,float(a.warm) if fixed else float(a.warm)*.4,1.0 if id!=&"eyes" else .66)
		if id in [&"sweep",&"clamp"]:
			for p in a._plan:
				draw_colored_polygon(p,Color(1,.20,.06,.10))
		return
	match id:
		&"eyes":
			for i in a._ends.size():
				_beam(a._lines[i],a._ends[i],B.EYE_WIDTH*2.0,i)
		&"cannon":
			_beam(a.source,a.target,52.0,3)
			bank.halo(self,a.target,Vector2(154,123),Color(1,.50,.17,.47))
		&"fan",&"head_fan":
			for p in a._centres:
				if a.deck.grow(22).has_point(p) or p.y<a.deck.position.y:
					var dist:float=p.distance_to(a.source)
					if dist>20:
						bank.stamp(self,"energy","pulse",p,clock,1.78,a.source.direction_to(p).angle())
		&"heavy":
			if not a.landed:
				var p:Vector2=a.source.lerp(a.target,clampf(t/a.flight_time,0,1))
				bank.stamp(self,"energy","sphere",p,clock,2.18,a.source.direction_to(p).angle())
		&"bands",&"rows",&"columns":
			for slice in a.slices:
				if t<slice.start or t>slice.end:continue
				var polygon:PackedVector2Array=slice.polygon
				var bounds:=Rect2(polygon[0],Vector2.ZERO)
				for p in polygon:bounds=bounds.expand(p)
				var nx:=maxi(1,roundi(bounds.size.x/64.0))
				var ny:=maxi(1,roundi(bounds.size.y/94.0))
				var u:float=clampf((t-slice.start)/maxf(.0001,slice.end-slice.start),0.,1.)
				for j in ny:
					for i in nx:
						var x:=bounds.position.x+(float(i)+.5)*bounds.size.x/nx
						var y:=bounds.position.y+(float(j)+.66)*bounds.size.y/ny
						bank.stamp(self,"energy","plate",Vector2(x,y),u*8/24,1.66,0,.94)

func _single_laser(plan: Node2D, half_width: float, beam_time: float) -> void:
	if not plan.is_displaying():
		return
	if not plan.firing:
		var power: float = 0.35 + 0.65 * plan.warm if plan.locked else 0.35 * plan.warm
		_charge(plan.source, power, 0.8)
	elif plan.time < beam_time:
		_beam(plan.source, plan._ends[0], half_width * 2.0, 2)


func _beam(start:Vector2,end:Vector2,width:float,seed:int)->void:
	var dir:=start.direction_to(end)
	if dir.is_zero_approx():return
	draw_line(start,end,Color(1,.22,.07,.25),width*1.68)
	draw_line(start,end,Color("ff6133"),width*.94)
	draw_line(start,end,GOLD,width*.63)
	draw_line(start,end,WHITE,width*.26)
	for i in range(14):
		var u:=fposmod(i*.072+clock*3.7,1)
		bank.halo(self,start.lerp(end,u),Vector2.ONE*width*1.23,Color(1,.51,.19,.24))
	for sign_x:int in [-1,1]:
		var last:=start
		for i in range(1,31):
			var pt:=start.lerp(end,float(i)/30.0)
			pt+=dir.orthogonal()*(sign_x*width*(.33+.15*sin(i*13.55+seed+floor(clock*24))))
			draw_line(last,pt,Color("ffe397"),2.4,true)
			last=pt
	bank.halo(self,start,Vector2.ONE*114,Color(1,.72,.29,.9))

func _charge(start:Vector2,level:float,size:float) -> void:
	if level<.02:return
	var center:Vector2=start
	var energy:=.38+.55*level
	bank.halo(self,center,Vector2.ONE*(64+58*level)*size,Color(1,.47,.09,energy*.86))
	for i in range(19):
		var q:=1.-fposmod(clock*(.7+i*.058)+i*.42,1)
		var d:Vector2=Vector2.from_angle(i*2.4+clock)
		var pt:=center+d*(27+q*109)*size
		draw_line(pt,pt+d*16*size,Color(1,.78,.37,energy),3.7,true)
	draw_circle(center,lerpf(4,19,level)*size,WHITE)

func _return_stream(start:Vector2,end:Vector2,t:float,u:float)->void:
	var pos:=start.lerp(end,minf(u,1))
	var f:=1.0-smoothstep(1.0,1.40,u)
	var n:=start.direction_to(end).orthogonal()
	draw_line(start,pos,Color(1,.77,.31,.38*f),20)
	draw_line(start,pos,Color(1,.93,.65,f),5)
	for sign_x:int in [-1,1]:
		var last:=start
		for j in range(1,28):
			var q:=j/27.0
			var pt:=start.lerp(pos,q)+n*(sin(q*PI)*sin(q*14-t*23)*sign_x*23)
			var co:=ICE if sign_x==1 else GOLD
			co.a=f
			draw_line(last,pt,co,4.3,true)
			last=pt
	bank.stamp(self,"energy","surge",pos,clock,2.15,start.direction_to(end).angle(),f)

func _intro(t:float)->void:
	var age:=t-B.LIGHT_SPLIT
	if age<-.2 or age>2.32:return
	var actor:Vector2=boss.room.player.global_position
	var y:=actor.y-119*smoothstep(-.16,.29,age)
	var strength:=smoothstep(-.20,.11,age)*(1.0-smoothstep(.44,1.41,age))
	bank.halo(self,actor,Vector2(160,76),Color(1,.76,.26,.46*strength))
	bank.halo(self,Vector2(actor.x,y),Vector2(70,65),Color(1,.89,.61,.74*strength))
	for i in 2:
		var end:Vector2=boss.room.left_seat.global_position if i==0 else boss.room.right_seat.global_position
		var u:=clampf((age-.13-.08*i)/.76,0.,1.)
		if u<=0:continue
		var pt:=Vector2(actor.x,actor.y-117)
		var start:=pt
		for j in range(1,43):
			var q:=u*float(j)/42
			var tip:=start.lerp(end,q)+Vector2.UP*(149*sin(PI*q))
			var f:=smoothstep(0,.32,q+.18)*(1.-smoothstep(.87,1.58,age))
			draw_line(pt,tip,Color(1,.68,.24,f*.27),12,true)
			draw_line(pt,tip,Color(1,.93,.72,f),3.9,true)
			if j%3==0:
				draw_circle(tip+Vector2(sin(j*12+age*5)*8,cos(j*3.3+age*7)*21),3,Color(1,.88,.4,f))
			pt=tip
		var flash:=1.-smoothstep(1.16,1.65,age)
		bank.halo(self,pt,Vector2(108,102),Color(1,.75,.3,flash*.77))
		bank.halo(self,pt,Vector2(54,36),Color(1,1,.82,flash))
		draw_circle(pt,9,Color(1,.98,.72,flash))
