extends RefCounted
## Project the authored baton samples onto the walkable deck. A lock freezes the
## pose, travel and tip path together. One shared contact budget covers all samples.
const B := preload("hunt_balance.gd")
const ART := preload("hunt_visual.gd")
var actor
var kind: StringName
var config: Dictionary
var axis := Vector2.RIGHT
var origin := Vector2.ZERO
var start_axis := Vector2.RIGHT
var locked := false
var spent := false
var travel := 0.0
var tips := PackedVector2Array()
var regions: Array[PackedVector2Array] = []
var cooldown := {}
var _last_player := Vector2.ZERO
var _previous := 0.0
var _first := 0
var _count := 0
var _total := 0
var _blocked := false
var _exact_axis := Vector2.INF
var _turn_sign := 1.0

func _init(host):
	actor = host

func elapse(delta: float) -> void:
	for key in cooldown:
		cooldown[key] = maxf(0.0, cooldown[key] - delta)

func ready(key: StringName) -> bool:
	return cooldown.get(key,0.0) <= 0.0

func cancel() -> void:
	var release := locked
	locked = false
	kind = &""
	regions.clear()
	tips.clear()
	_exact_axis = Vector2.INF
	if release:
		actor.escort_attack_ended.emit()

func start(move: StringName, aim: Vector2) -> void:
	kind = move
	config = B.STRIKES[kind]
	origin = actor.global_position
	start_axis = actor._facing
	axis = aim if not aim.is_zero_approx() else start_axis
	_turn_sign = -1.0 if start_axis.angle_to(axis) < -0.0001 else 1.0
	locked = false
	spent = false
	_blocked = false
	_previous = 0.0
	_exact_axis = Vector2.INF
	var data: Array = ART.CONTACT[config.anim]
	_total = data[0]
	_first = data[1]
	_count = data[2].size()
	actor._clear_route()
	_plan()
	actor._transition(actor.WINDUP)
	actor.hunt.sound(&"charge")

func _plan() -> void:
	# Intermediate yaw samples are baked every 9 degrees.
	var snapped := Vector2.from_angle(roundf(axis.angle() * 40.0 / TAU) * TAU / 40.0)
	if snapped.is_equal_approx(_exact_axis):
		return
	_exact_axis = snapped
	regions.clear()
	tips.clear()
	travel = 0.0
	if kind == &"lunge":
		for i in range(1,31):
			if not actor._can_travel(origin, origin + snapped * i * 4.0):
				break
			travel = i * 4.0
	var mask := PackedVector2Array()
	for i in 96:
		var ray := Vector2.from_angle(float(i)*TAU/96.0)
		var d: float = actor._clear_reach(origin, ray, travel + 137.0)
		mask.append(origin + ray * maxf(0.0, d - 0.5))
	for j in _count:
		var pose := float(_first+j)/_total
		var root := origin + snapped * minf(travel, B.DASH * pose)
		var local := ART.sample(config.anim, snapped, pose, &"ground_tip")
		var reach: float = actor._clear_reach(root,local.normalized(),local.length())
		tips.append(root + local.limit_length(reach))
	# Union overlapping capsules instead of filling the gaps between a curved swing
	# and its chord. The same closed polygons are also the player eligibility mask.
	for i in range(1,tips.size()):
		var capsule := PackedVector2Array()
		for j in 24:
			var normal := Vector2.from_angle(TAU*j/24.0)
			var p := tips[i] if (tips[i]-tips[i-1]).dot(normal)>0 else tips[i-1]
			capsule.append(p + normal * B.TIP_RADIUS)
		if not regions.is_empty():
			var union := Geometry2D.merge_polygons(regions[-1],capsule)
			if union.size() == 1:
				regions[-1] = union[0]
				continue
		regions.append(capsule)
	var cut: Array[PackedVector2Array] = []
	for shape in regions:
		for polygon in Geometry2D.intersect_polygons(shape, mask):
			if polygon.size() >= 3 and not Geometry2D.triangulate_polygon(polygon).is_empty():
				cut.append(polygon)
	regions = cut

func tick(delta: float) -> void:
	var t: float = actor._state_time
	if actor._state == actor.WINDUP:
		if not locked:
			var toward: Vector2 = origin.direction_to(actor._target.global_position)
			if not toward.is_zero_approx():
				axis = axis.rotated(clampf(axis.angle_to(toward), -delta*3.6,delta*3.6))
			_plan()
			if t+0.00001 >= config.lock:
				if regions.is_empty() or not actor.request_escort_attack(regions[0]):
					cancel()
					actor.hunt.pause_attack = 0.24
					actor._transition(actor.STALK)
					return
				axis = _exact_axis
				locked = true
				actor.escort_attack_locked.emit(regions[0])
				if not locked:
					return
		if kind == &"rear":
			# Stick to the original supporting side across the +/-PI wrap at lock.
			var yaw := _turn_sign * fposmod(_turn_sign * start_axis.angle_to(axis), TAU)
			actor._facing = start_axis.rotated(yaw * smoothstep(0.03,0.46,t))
		else:
			actor.hunt.turn(axis,delta)
		if t+0.00001 >= config.wind:
			actor._transition(actor.STRIKE)
			_last_player = actor._target.global_position
			actor.hunt.sound(&"swing")
			_strike(0.0,delta)
	elif actor._state == actor.STRIKE:
		_strike(clampf(t/config.active,0,1),delta)
	elif t+0.00001 >= config.recover:
		cancel()
		actor._transition(actor.STALK)

func _tip(at: float) -> Vector2:
	var idx := clampf(at,0.0,tips.size()-1)
	return tips[floori(idx)].lerp(tips[ceili(idx)],idx-floorf(idx))

func _strike(p: float,delta:float) -> void:
	if kind == &"lunge" and not _blocked:
		var distance := minf(travel, B.DASH*p)
		_blocked = actor._step(origin + axis*distance - actor.global_position,delta)
		if _blocked or (travel < B.DASH and distance >= travel):
			_finish()
			return
	var start := float(_first)/_total if kind == &"lunge" else 0.0
	var foot: Vector2 = actor._target.global_position
	if not spent and p >= start and actor._target_inside():
		var a := maxf(_previous,start)
		var scale := float(_total if kind == &"lunge" else _count)
		var last := _tip((a-start)*scale)
		var from := _last_player.lerp(foot,(a-_previous)/maxf(0.00001,p-_previous))
		# Even a long physics step visits each intervening frame in order.
		while a <= p:
			var b := minf(p,start+(floorf((a-start)*scale+0.00001)+1.0)/scale)
			var tip := _tip((b-start)*scale)
			var to := _last_player.lerp(foot,(b-_previous)/maxf(0.00001,p-_previous))
			var nearest := Geometry2D.get_closest_point_to_segment(Vector2.ZERO,last-from,tip-to)
			if nearest.length() <= B.TIP_RADIUS:
				var rel := (tip-to)-(last-from)
				var u := clampf((nearest-last+from).dot(rel)/maxf(rel.length_squared(),0.0001),0,1)
				var point := from.lerp(to,u)
				if contains(point) and actor.PATHFINDER.has_clear_line(actor,actor.global_position,point):
					spent = true
					actor._contact_at = last.lerp(tip,u)
					actor.hunt.sound(&"impact")
					actor.attack_contact.emit(actor._contact_at)
					if actor._state != actor.STRIKE:
						return
					break
			if b>=p or b<=a:
				break
			last=tip
			from=to
			a=b
	_previous=p
	_last_player=foot
	if p>=0.99999:
		_finish()

func contains(at:Vector2) -> bool:
	for part in regions:
		if Geometry2D.is_point_in_polygon(at,part):
			return true
	return false

func _finish() -> void:
	cooldown[kind]=config.rest
	actor.hunt.pause_attack = config.recover + 0.15
	locked=false
	regions.clear()
	actor.escort_attack_ended.emit()
	if actor._state == actor.STRIKE:
		actor._transition(actor.RECOVERY)

func pose() -> Array:
	var t:float=actor._state_time
	var clip:StringName=config.anim
	if actor._state==actor.WINDUP:
		var p := minf(0.9999,t/config.wind)
		return [&"lunge_prepare",p] if kind==&"lunge" else [clip,p*_first/_total]
	if actor._state==actor.STRIKE:
		var p := minf(0.9999,t/config.active)
		return [clip,p if kind==&"lunge" else (_first+p*_count)/_total]
	var p := clampf(t/config.recover,0.0,1.0)
	return [&"lunge_recover",p] if kind==&"lunge" else [clip,lerpf(float(_first+_count)/_total,1.0,p)]

func draw(canvas:Node2D) -> void:
	var colour := Color("ff8761") if locked else Color("e69654")
	if actor._state==actor.STRIKE:
		colour=Color("a5f6ff")
	for area in regions:
		var poly:PackedVector2Array=canvas.global_transform.affine_inverse()*area
		canvas.draw_colored_polygon(poly,Color(colour,0.27 if locked else 0.11))
		poly.append(poly[0])
		canvas.draw_polyline(poly,Color("290e1e"),4.0)
		canvas.draw_polyline(poly,colour,1.7)
	if kind==&"lunge" and actor._state==actor.WINDUP:
		for j in range(22,int(travel)+1,25):
			var q := canvas.to_local(origin+axis*j)
			var side := axis.orthogonal()*5.0
			canvas.draw_polyline(PackedVector2Array([q+side-axis*6,q,q-side-axis*6]),colour,2.0)
