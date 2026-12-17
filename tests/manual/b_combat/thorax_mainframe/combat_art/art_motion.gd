extends "../four_phase/motion.gd"
## Retarget the lifted arm, preserving the locked contact, times and all rule decisions.
const TRACK := preload("atlas/palm_tracks.json")
const PH := preload("../four_phase/encounter.gd").Phase

func _palms(pose: Dictionary, p: float) -> void:
	super._palms(pose,p)
	var phase: int = boss.phase
	var kind: StringName = boss.attack_name
	var is_right: bool = boss.hand_side>0
	if kind not in B.PALM_DROPS:
		return
	var prefix := "right" if is_right else "left"
	if phase == PH.STRIKE:
		# The chassis keeps travelling after the fingers hit the floor. The
		# wrist stays on the live hit location, including the pull into the seat.
		var sec: float = boss.elapsed
		var load_in := smoothstep(0.0, 0.058, sec) - smoothstep(0.058, 0.149, sec)
		var settle := sin(PI * clampf((sec - 0.12) / 0.12, 0.0, 1.0))
		pose[prefix + "_load"] = (load_in - 0.24 * settle) * boss.palm_weight()
		return
	if phase not in [PH.WINDUP,PH.LOCKED]:
		return
	var clip := String(kind)
	if kind == &"hammer":
		clip += str(boss.variant + 1)
	var record: Dictionary = TRACK.data.clips[clip]
	var wait := phase == PH.WINDUP
	var part := clampf(float(boss.elapsed) / float(B.TELL[kind]),0.0,1.0) if wait else p
	# Preserve the film's hang and accelerating dive. Do not ease the last
	# third of the downward stroke to a stop before it hits the floor.
	var dive := 1.0 - (0.175 if kind == &"hammer" else 0.225) / float(B.LOCK[kind])
	var frame := lerpf(record.start, record.lock, part)
	if not wait:
		if part < dive:
			frame = lerpf(record.lock, record.dive, part / dive)
		else:
			frame = lerpf(record.dive, record.hit, (part - dive) / (1.0 - dive))
	var prev := floori(frame)
	var after := mini(575,prev+1)
	var authored_right := clip in ["hammer1","hammer3"]
	var key := "r" if authored_right else "l"
	var a: Array = TRACK.data.frames[prev][key]
	var b: Array = TRACK.data.frames[after][key]
	var authored := Vector2(a[0],a[1]).lerp(Vector2(b[0],b[1]),frame-prev)
	var target: Vector2 = boss.target
	var hit: Array = TRACK.data.frames[int(record.hit)][key]
	var local := (authored - Vector2(hit[0], hit[1])) * 2.0
	if is_right!=authored_right:local.x=-local.x
	var result: Vector2 = rig.wrist_for_palm(StringName(prefix), target, 0.0) + local
	var start:Vector2 = _rest[prefix+"_wrist"]
	if wait:
		result = start.lerp(result,smoothstep(0.0,0.72,part))
	var mid:float=boss.room.arena_bounds.get_center().x
	result.x=clampf(result.x,mid if is_right else mid-900,mid+900 if is_right else mid)
	pose[prefix+"_wrist"] = result
	var angle:=deg_to_rad(lerpf(a[2],b[2],frame-prev)) * (-1.0 if is_right!=authored_right else 1.0)
	var weight:=smoothstep(0.0,.72,part) if wait else 1.0
	var initial_angle: float = _rest[prefix + "_angle"]
	pose[prefix+"_angle"] = lerp_angle(initial_angle if wait else 0.0, angle, weight)
	pose[prefix+"_heat"] = lerpf(a[6],b[6],frame-prev)

func _retract(pose: Dictionary,p: float) -> void:
	if boss.attack_name in B.PALM_DROPS:
		# Break the seal before lifting the arm back out of the dent.
		p = clampf(inverse_lerp(0.12, 1.0, p), 0.0, 1.0)
	super._retract(pose,p)
	if boss.attack_name in [&"slam",&"hammer",&"bait",&"sweep",&"clamp"]:
		for key in ["left_wrist","right_wrist"]:
			var amplitude := minf(148.0,(pose[key] as Vector2).distance_to(_rest[key])*.45)
			pose[key] += Vector2.UP*amplitude*sin(PI*p)
