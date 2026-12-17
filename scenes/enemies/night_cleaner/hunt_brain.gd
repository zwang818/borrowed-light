extends RefCounted
## A hunt belongs to one actor. Patrol/search are locomotion modes; only sustained
## circuit exposure may start an actual retreat to the pipe.
const B := preload("hunt_balance.gd")
const Attack := preload("hunt_attack.gd")
const Art := preload("hunt_visual.gd")
const FX := preload("hunt_effects.gd")
var actor
var attack: Attack
var art := Art.new()
var fx: FX
var mode := &"patrol"
var circuit: StringName
var light_test: Callable
var leash: Rect2
var initial := 0
var age := 0.0
var memory := 0.0
var last_known := Vector2.INF
var pause_attack := 0.0
var exposure := 0.0
var illuminated := false
var protected := false
var travel := 0.0
var _arrivals := 0
var _scan := 0.0
var _search_point := Vector2.INF
var _investigate := 0.0
var _confirm := 0.0
var _rear := 0.0
var _lost_time := 0.0
var _corner := false
var _hidden := false
var _probe := Vector2.ZERO
var _probe_age := 0.0
var _strikes := 0
var _detour := Vector2.INF
var _avoid := Vector2.INF
var _avoid_for := 0.0
var _walk_distance := 0.0
var _turn_left := 0.0
var _next_heading := Vector2.RIGHT
var _escape_delay := 0.0

func setup(host, id:StringName, points:PackedVector2Array, zone:Rect2, index:int, light:Callable) -> void:
	actor=host
	circuit=id
	leash=zone
	light_test=light
	initial=index % points.size()
	actor._patrol=points
	actor.stalk_speed=B.PURSUE
	actor.retreat_speed=B.BACK
	actor.activation_distance=B.EYES
	attack=Attack.new(host)
	fx=FX.new()
	fx.name="HuntEffects"
	actor.add_child(fx)
	fx.setup(host,index)
	reset(false)

func reset(hidden:bool) -> void:
	attack.cancel()
	attack.cooldown.clear()
	fx.reset()
	actor._zone_lit=false
	actor._light_exposure=0.0
	actor._clear_route()
	actor.hold_corner=false
	if actor._escort:
		actor._escort.cancel()
		actor._escort.enabled=true
	actor._waypoint=(initial+1)%actor._patrol.size()
	actor.global_position=actor._pipe if hidden else actor._patrol[initial]
	actor._facing=actor.global_position.direction_to(actor._patrol[actor._waypoint])
	actor.reset_physics_interpolation()
	actor._audio.stop()
	actor._hit_emitted=false
	actor._contact_at=Vector2.ZERO
	actor._contact_arc_left=0.0
	actor._baton_trail.clear()
	mode=&"patrol"
	age=0
	_arrivals=initial
	_confirm=0
	_rear=0
	_lost_time=0
	memory=0
	last_known=Vector2.INF
	_scan=0
	_search_point=Vector2.INF
	_investigate=0
	_walk_distance=initial*15.0
	travel=0
	exposure=0
	illuminated=false
	pause_attack=0
	_corner=false
	_turn_left=0
	_detour=Vector2.INF
	_avoid=Vector2.INF
	_avoid_for=0
	_probe_age=0
	_strikes=0
	_hidden=hidden
	_escape_delay=0
	protected=false
	actor._transition(actor.WAITING if hidden else actor.STALK)

func sound(key:StringName) -> void:
	fx.play(key)

func set_protected(value:bool) -> void:
	if protected==value:
		return
	protected=value
	if value:
		clear_combat()
		actor._clear_route()
		if actor._state in [actor.WINDUP,actor.STRIKE,actor.RECOVERY]:
			actor._transition(actor.STALK)
		actor.velocity=Vector2.ZERO
		fx.reset()
	else:
		pause_attack=0.6

func clear_combat() -> void:
	attack.cancel()
	if actor._escort:
		actor._escort.cancel()
	_corner=false
	_detour=Vector2.INF
	_rear=0
	actor._audio.stop()
	actor._clear_route()

func set_mode(value:StringName) -> void:
	if mode==value:
		return
	mode=value
	age=0.0
	_scan=0.0
	_search_point=Vector2.INF
	actor._clear_route()
	_probe_age=0.0
	_detour=Vector2.INF

func turn(direction:Vector2,delta:float,patrol:=false) -> void:
	if direction.length_squared()<0.001:
		return
	if actor._facing.is_zero_approx():
		actor._facing=direction.normalized()
	var limit:=delta*deg_to_rad(B.PATROL_TURN if patrol else B.CHASE_TURN)
	var diff:float=actor._facing.angle_to(direction)
	if absf(diff)>1.15 and not patrol and _turn_left<=0.0:
		_turn_left=0.33
	actor._facing=actor._facing.rotated(clampf(diff,-limit,limit)).normalized()

func target_valid() -> bool:
	var p=actor._target
	return is_instance_valid(p) and not p.is_queued_for_deletion() and not p.is_dead and not protected

func in_range(at: Vector2) -> bool:
	return leash.has_point(at) and actor._can_stand_at(at)

func hear(at:Vector2) -> void:
	if not target_valid() or actor._state!=actor.STALK or mode in [&"chase",&"detect"] or not in_range(at):
		return
	if actor.global_position.distance_to(at)>B.HEARING:
		return
	last_known=at
	_investigate=2.6
	_scan=0
	set_mode(&"listen")

func near_light() -> bool:
	return light_test.call(circuit,actor.global_position)

func _check_exposure(delta:float) -> void:
	illuminated=near_light()
	if actor._state in [actor.WAITING,actor.RETREAT,actor.ENTERING_PIPE]:
		return
	exposure=clampf(exposure+(delta if illuminated else -delta*1.5),0.0,B.EXPOSURE)
	actor._light_exposure=exposure
	if exposure+0.000001<B.EXPOSURE:
		return
	clear_combat()
	actor._zone_lit=true
	memory=0
	last_known=Vector2.INF
	_investigate=0
	_confirm=0
	actor._transition(actor.RETREAT)
	set_mode(&"recoil")
	sound(&"short")

func tick(delta:float) -> void:
	if not is_instance_valid(actor._target) or actor._target.is_dead or protected:
		return
	var before:Vector2=actor.global_position
	if _hidden:
		# A death is cleared explicitly by reset_encounter; never spawn on the death menu.
		return
	age+=delta
	actor._state_time+=delta
	actor._path_retry=maxf(0,actor._path_retry-delta)
	_avoid_for=maxf(0.0,_avoid_for-delta)
	pause_attack=maxf(0.0,pause_attack-delta)
	_turn_left=maxf(0.0,_turn_left-delta)
	attack.elapse(delta)
	_check_exposure(delta)
	if actor._escort:
		actor._escort.advance_ambient(delta)
		if not target_valid():
			return
	var t:float=actor._state_time
	match actor._state:
		actor.RETREAT:
			if t>=0.52:
				set_mode(&"return")
				if before.distance_to(actor._pipe)<=2.0:
					actor._transition(actor.ENTERING_PIPE)
					sound(&"pipe")
				else:
					walk(actor._pipe,B.BACK,delta)
		actor.ENTERING_PIPE:
			if t>=actor.ENTER_TIME:
				actor._transition(actor.WAITING)
				set_mode(&"shelter")
				exposure=0
		actor.WAITING:
			if not light_test.call(circuit,actor._pipe):
				actor._zone_lit=false
				_escape_delay=0.95 if before.distance_to(actor._target.global_position)<125.0 else 0.46
				actor._transition(actor.EMERGING)
				sound(&"detect")
		actor.EMERGING:
			if t>=_escape_delay:
				pause_attack=0.48
				actor._transition(actor.STALK)
				set_mode(&"patrol")
		actor.STALK:
			if exposure>=B.SHIELD:
				actor.velocity=Vector2.ZERO
			else:
				advance(delta)
		_:
			if _corner:
				match actor._state:
					actor.WINDUP: actor._escort.advance_windup(delta)
					actor.STRIKE: actor._escort.advance_strike(delta)
					actor.RECOVERY: actor._escort.advance_recovery()
				if actor._state==actor.STALK:
					_corner=false
			elif not attack.kind.is_empty():
				attack.tick(delta)
	if not target_valid():
		return
	var step:float=before.distance_to(actor.global_position)
	travel+=step
	_walk_distance+=step
	present()
	fx.advance(delta, step, art, mode, exposure, attack.kind)

func advance(delta:float) -> void:
	var pos:Vector2=actor.global_position
	var player=actor._target
	var foot:Vector2=player.global_position
	var aim:=pos.direction_to(foot)
	var distance:=pos.distance_to(foot)
	var angle:float=absf(actor._facing.angle_to(aim))
	var locked:=mode in [&"chase",&"detect"]
	var inside:=in_range(foot)
	var see:bool=inside and distance<=B.EYES and (locked or distance<=B.PROXIMITY or angle<=deg_to_rad(B.FOV*0.5)) and actor.PATHFINDER.has_clear_line(actor,pos,foot)
	var blocker:bool=actor._escort!=null and actor._escort.role==&"blocker"
	var guarding:bool=blocker and (actor.hold_corner or actor._escort._yielding or actor._escort.arc_remaining()>0.0)
	actor.velocity=Vector2.ZERO
	if guarding:
		if mode!=&"guard":
			set_mode(&"guard")
		if actor._escort._yielding:
			actor._escort.advance_stalk(delta)
		elif pos.distance_to(actor._escort.guard)>1.0:
			walk(actor._escort.guard,B.PURSUE,delta)
		elif pause_attack<=0.0 and distance<=(82.0 if player.velocity.y < -10.0 else 115.0):
			actor._escort.advance_stalk(delta)
			_corner=actor._state==actor.WINDUP
		return
	if mode==&"guard":
		set_mode(&"patrol")
	if see:
		_confirm+=delta
		if not locked and mode!=&"search":
			turn(aim,delta)
			# A glimpse interrupted by a solid should never seed pursuit memory.
			if _confirm+0.00001<B.CONFIRM:
				return
			set_mode(&"detect")
			sound(&"detect")
		last_known=foot
		_search_point=Vector2.INF
		_scan=0.0
		_next_heading=aim if not aim.is_zero_approx() else actor._facing
		memory=B.MEMORY
		_lost_time=0.0
		if mode==&"search":
			set_mode(&"chase")
		elif not locked:
			return
	else:
		_confirm=0.0
		memory=maxf(0.0,memory-delta)
		_lost_time+=delta
	if mode==&"detect":
		turn(pos.direction_to(last_known),delta)
		if age>=B.DETECT:
			set_mode(&"chase")
			sound(&"drive")
		return
	if mode==&"chase" and memory<=0:
		set_mode(&"search")
		_next_heading=actor._facing
	if mode==&"chase":
		if not see:
			if pos.distance_to(last_known)>12.0 and _lost_time<3.0 and not _search_point.is_finite():
				walk(last_known,B.PURSUE,delta)
			else:
				scan_exit(delta,_lost_time)
			return
		if distance<90 and angle>1.74:
			_rear+=delta
			if _rear>=B.REAR_DWELL and attack.ready(&"rear") and pause_attack<=0:
				_rear=0.0
				attack.start(&"rear",aim)
				return
			if _rear<0.46:
				return
		else:
			_rear=0.0
		var motion:Vector2=player.velocity
		var speed:=B.PURSUE
		if distance>250 and fmod(age,3.2)<0.88:
			speed=B.CATCH_UP
		speed*=lerpf(0.36,1.0,clampf(age/B.ACCEL,0,1))
		if angle<0.58 and pause_attack<=0.0:
			if distance<=110 and attack.ready(&"sweep"):
				attack.start(&"sweep",aim)
				return
			if distance>=130.0 and distance<=220.0 and attack.ready(&"lunge") and not blocker and (motion.dot(aim)<100.0 or distance<144.0):
				if actor._can_travel(pos,pos+aim*minf(120.0,distance)):
					attack.start(&"lunge",aim)
					return
		if distance<59.0:
			turn(aim,delta)
			return
		var predicted:=foot+motion.limit_length(210.0)*0.20
		if blocker and motion.length()>22.0:
			for d in [145.0,100.0]:
				var ahead:Vector2=foot+motion.normalized()*d
				if in_range(ahead) and actor._can_travel(foot,ahead) and actor._can_travel(pos,ahead):
					predicted=ahead
					break
		if not in_range(predicted) or not actor._can_travel(foot,predicted):
			predicted=foot
		walk(predicted,speed,delta)
	elif mode==&"listen":
		_investigate-=delta
		walk(last_known,B.PURSUE*0.82,delta)
		if pos.distance_to(last_known)<15.0 or _investigate<=0:
			set_mode(&"search")
			_next_heading=actor._facing
	elif mode==&"search":
		if age>=B.SEARCH:
			last_known=Vector2.INF
			set_mode(&"patrol")
			_waypoint_near()
		else:
			scan_exit(delta,age)
	else:
		if _scan>0:
			_scan-=delta
			turn(_next_heading.rotated(sin(age*5.0)*0.87),delta,true)
			return
		var goal:Vector2=actor._patrol[actor._waypoint]
		if pos.distance_to(goal)<3.0:
			_arrivals+=1
			actor._waypoint=(actor._waypoint+1)%actor._patrol.size()
			if _arrivals%3==1:
				_scan=0.4+0.2*(_arrivals%5)
				_next_heading=actor._facing
			return
		walk(goal,B.PATROL,delta)

func _waypoint_near() -> void:
	var best:=INF
	for i in actor._patrol.size():
		var distance:float=actor.global_position.distance_to(actor._patrol[i])
		if distance<best:
			actor._waypoint=i
			best=distance

func scan_exit(delta:float,t:float) -> void:
	if _scan<=0 or actor.global_position.distance_to(_search_point)<4.0:
		_scan=0.93
		_search_point=Vector2.INF
		var sign_x:=1 if int(t/0.65)%2==0 else -1
		var best:=-INF
		for j in 16:
			var direction:=_next_heading.rotated(sign_x*j*TAU/16.0)
			var at:Vector2=actor.global_position+direction*62
			if not in_range(at) or not actor._can_travel(actor.global_position,at):
				continue
			var score:float=direction.dot(actor._facing)+direction.dot(_next_heading.rotated(sign_x*1.12))
			if last_known.is_finite(): score-=at.distance_to(last_known)/80.0
			if score>best:
				best=score
				_search_point=at
	_scan-=delta
	if _search_point.is_finite():
		walk(_search_point,B.PATROL,delta)
	else:
		turn(_next_heading.rotated(sin(t*3.0)),delta,true)

func walk(goal:Vector2,speed:float,delta:float) -> void:
	var pos:Vector2=actor.global_position
	if not goal.is_finite() or pos.distance_to(goal)<1.0:
		return
	if exposure>=0.25 and actor._state!=actor.RETREAT:
		speed*=0.8
	_probe_age+=delta
	if _probe_age>=B.STUCK:
		if pos.distance_to(_probe)<5 and pos.distance_to(goal)>10:
			actor._clear_route()
			_strikes+=1
			if _strikes>=2:
				_avoid=_detour
				_avoid_for=1.2
				_detour=alternate(goal)
				if not _detour.is_finite() and mode==&"patrol":
					actor._waypoint=(actor._waypoint+1)%actor._patrol.size()
		else:
			_strikes=0
		_probe=pos
		_probe_age=0
	if _detour.is_finite() and mode!=&"search" and _scan<=0.0:
		if pos.distance_to(_detour)<4 or actor._can_travel(pos,goal):
			_detour=Vector2.INF
		else:
			goal=_detour
	if actor._can_travel(pos,goal):
		actor._path.clear()
	else:
		if actor._path_retry<=0 or actor._path_goal.distance_to(goal)>40.0:
			actor._path=actor.PATHFINDER.find_route(actor,goal,0.0)
			actor._path_goal=goal
			actor._path_retry=B.REPLAN
		while not actor._path.is_empty() and pos.distance_to(actor._path[0])<2.0:
			actor._path.remove_at(0)
		if actor._path.is_empty() or not actor._can_travel(pos,actor._path[0]):
			return
		goal=actor._path[0]
	var direction:=pos.direction_to(goal)
	turn(direction,delta,mode==&"patrol")
	if absf(actor._facing.angle_to(direction))>1.55:
		return
	actor._step((goal-pos).limit_length(speed*delta),delta)

func alternate(goal:Vector2) -> Vector2:
	var pos:Vector2=actor.global_position
	var best:=INF
	var result:=Vector2.INF
	for side in [-1,1]:
		for degrees in [40,68,95,120]:
			var to:=pos+pos.direction_to(goal).rotated(deg_to_rad(degrees*side))*70.0
			if not in_range(to) or (_avoid_for>0 and to.distance_to(_avoid)<36):
				continue
			if not actor._can_travel(pos,to):
				continue
			var score:=to.distance_to(goal)+(0 if actor._can_travel(to,goal) else 160)
			if score<best:
				best=score
				result=to
	return result

func present() -> void:
	var action:=&"patrol_drag"
	var progress:=fposmod(_walk_distance/Art.PATROL_CYCLE,1.0)
	var opacity:=1.0
	var facing:Vector2=actor._facing
	var t:float=actor._state_time
	var state:StringName=actor._state
	if state==actor.WAITING:
		opacity=0
	elif state==actor.EMERGING:
		opacity=smoothstep(0.16,_escape_delay,t)
		action=&"chase_start"
		progress=opacity
	elif state==actor.ENTERING_PIPE:
		opacity=1.0-smoothstep(0.0,actor.ENTER_TIME,t)
	elif state==actor.RETREAT and t<0.52:
		action=&"light_retreat"
		progress=t/0.52
	elif _corner:
		action=&"melee_sweep"
		var arm=actor._escort
		arm.frame=3 if arm.locked else 2
		if state==actor.STRIKE:
			arm.frame=5 if arm._contact_cue else 4
			progress=(13.0+6.0*t/arm._strike_time)/30.0
			facing=actor.global_position.direction_to(arm.lane_start.lerp(arm.lane_end,minf(1.0,t/arm._contact_time)))
		elif state==actor.RECOVERY:
			arm.frame=6
			progress=(19.0+11.0*t/arm._recovery_time)/30.0
		else:
			progress=13.0*t/arm._windup_time/30.0
	elif not attack.kind.is_empty():
		var pose:=attack.pose()
		action=pose[0]
		progress=pose[1]
		facing=attack.axis if attack.kind==&"rear" or attack.locked else actor._facing
	elif exposure>=0.25 and state!=actor.RETREAT:
		action=&"light_resist"
		progress=exposure
	elif mode==&"detect":
		action=&"detect_player"
		progress=age/B.DETECT
	elif mode==&"search" or (mode==&"chase" and _lost_time>=0.65):
		action=&"search_lost"
		progress=fposmod(age/1.8,1.0)
	elif mode==&"chase" and age<B.ACCEL:
		action=&"chase_start"
		progress=age/B.ACCEL
	elif _turn_left>0 and mode!=&"patrol":
		action=&"chase_turn"
		progress=1.0-_turn_left/0.33
	elif mode in [&"chase",&"return",&"listen",&"guard"]:
		action=&"chase_run"
		progress=fposmod(_walk_distance/Art.CHASE_CYCLE,1.0)
	elif _scan>0:
		action=&"patrol_scan"
		progress=fposmod(age/1.6,1.0)
	# Keep the advertised tip path through contact. A completed strike can
	# lower its baton and shield its eyes even if its cooldown is still active.
	if state==actor.RECOVERY and exposure>=B.SHIELD:
		action=&"light_resist"
		progress=exposure
		facing=actor._facing
	actor._sprite.visible=opacity>0
	actor._sprite.modulate.a=opacity
	if Art.available():
		art.present(actor._sprite,action,facing,progress)
	else:
		actor._sprite.frame=int(progress*3.0)%4+16
	actor._ground_warning.visible=not attack.regions.is_empty() or (_corner and actor._escort.ground_visible()) or (actor._escort and actor._escort.arc_remaining()>0)
	actor._ground_warning.queue_redraw()
	actor.queue_redraw()
