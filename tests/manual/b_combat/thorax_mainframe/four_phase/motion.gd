extends RefCounted
## Converts combat phases into local clip intervals and world-space joint goals.

const B := preload("balance.gd")
const PALM := preload("rig_art/right_pulse.json")
const ART := preload("rig_art.gd")
const RIGHT_FALL := Vector2(57, -98)
const RIGHT_DROOP := -0.24

var return_origin := Vector2.ZERO
var boss
var rig
var _left: Vector2
var _right: Vector2
var _root: Vector2
var _clips: Dictionary = {}
var _rest: Dictionary
var _prior_hand := Vector2.ZERO
var _prior_left := Vector2.ZERO
var _prior_angle := 0.0
var _prior_left_angle := 0.0
var _last_right_angle := 0.0
var _last_left_angle := 0.0
var _cage_tips: Array[Vector2] = []
var _last_phase := -1


func setup(host: Node2D) -> void:
	boss = host
	rig = boss.rig
	_root = rig.anchor(&"gate_top")
	_left = boss.room.left_seat.global_position
	_right = boss.room.right_seat.global_position
	_rest = rig.default_pose()
	for event in PALM.data.events:
		var key := String(event.key)
		if event.has("type"):
			key += "_" + String(event.type)
		if not _clips.has(key):
			_clips[key] = []
		_clips[key].append(int(event.frame))


func reset() -> void:
	_last_phase = -1
	_cage_tips.clear()
	return_origin = Vector2.ZERO
	boss.core.modulate.a = 1.0
	rig.present({"wake": -1.0})


func _cue(key: String, which := 0) -> int:
	return _clips[key][which]


func return_travel() -> float:
	return float(_cue("return_hit_R") - _cue("return_start")) / float(PALM.data.fps)


func return_duration() -> float:
	return float(_cue("latches_exposed") - _cue("return_start")) / float(PALM.data.fps)


func _palms_locked(pose: Dictionary) -> void:
	pose.left_wrist = rig.wrist_for_palm(&"left", _left, 0.0)
	pose.left_angle = 0.0
	pose.left_hand = &"trap"
	pose.left_locked = true


func _right_captured(pose: Dictionary) -> void:
	pose.right_wrist = _right + Vector2.UP * 196.0
	pose.right_angle = 0.0
	pose.right_clamped = true
	pose.right_palm_frame = _cue("latches_exposed") + 6


func present() -> void:
	var phase: int = boss.phase
	if phase == boss.Phase.STANDBY:
		return
	var time: float = boss.elapsed
	var p := clampf(time / maxf(boss.duration, 0.0001), 0.0, 1.0)
	var pose := _rest.duplicate()
	pose.left_pins = boss.pins
	pose.right_latches = boss.latches
	pose.palm_broken = boss.palm_health == 0
	pose.head_target = boss.target
	if phase != _last_phase:
		_prior_hand = rig.anchor(&"right_wrist")
		_prior_left = rig.anchor(&"left_wrist")
		_prior_angle = _last_right_angle
		_prior_left_angle = _last_left_angle
		_cage_tips.clear()
		if phase == boss.Phase.RECOVERY and boss.attack_name in [&"cage",&"snatch"]:
			for i in 5:
				_cage_tips.append(rig.anchor(&"left_finger" if boss.hand_side<0 else &"right_finger", i))
		_last_phase = phase
	if phase == boss.Phase.INTRO:
		_wake(pose, time)
	elif phase == boss.Phase.CAPTURE:
		if boss.form == boss.Form.PULSE:_palms_locked(pose)
		var grip_side := "left" if boss.hand_side < 0 else "right"
		pose[grip_side+"_angle"] = 0.0
		pose[grip_side+"_wrist"] = boss.grab_center + Vector2.UP*188.0
	elif boss.form == boss.Form.PALMS:
		_palms(pose, p)
	elif boss.form == boss.Form.PULSE:
		_palms_locked(pose)
		if boss.attack_name==&"snatch":
			_palms(pose,p)
			_palms_locked(pose)
		else:
			_cannon_hand(pose, p)
	elif boss.form == boss.Form.MAINTENANCE:
		_service(pose)
	else:
		_last_directive(pose, p)
		_carriage(time)
	_last_right_angle = pose.right_angle
	_last_left_angle = pose.left_angle
	# The two rails overlap at the gate axis only. No cross-deck stretch.
	if phase not in [boss.Phase.INTRO,boss.Phase.CAPTURE]:
		var center:float=boss.room.arena_bounds.get_center().x
		pose.left_wrist.x = minf(center,pose.left_wrist.x)
		pose.right_wrist.x = maxf(center,pose.right_wrist.x)
	rig.present(pose)
	if phase == boss.Phase.MAINTAIN:
		boss.service.tracks[1].follow_muzzle()
	if phase == boss.Phase.CAPTURE:
		boss.grip.present(p,boss.hand_side,boss.grab_center)


func _wake(pose: Dictionary, time: float) -> void:
	pose.wake = minf(1.0, time / B.INTRO_ASSEMBLY)
	if time < B.INTRO_ASSEMBLY:
		return
	for side in [&"left", &"right"]:
		var left: bool = side == &"left"
		var impact := B.SMASH_LEFT if left else B.SMASH_RIGHT
		var amount := smoothstep(impact - 1.22, impact - 0.46, time)
		var down := smoothstep(impact - 0.46, impact, time)
		var up := smoothstep(impact + 0.18, impact + 0.94, time)
		var start: Vector2 = _rest[String(side) + "_wrist"]
		var high := start + Vector2(-53 if left else 53, -126)
		var at := start.lerp(high, amount)
		var landing: Vector2 = rig.wrist_for_palm(side, _left if left else _right, 0.0)
		pose[String(side) + "_wrist"] = at.lerp(landing, down).lerp(start, up)
		pose[String(side) + "_angle"] = lerpf(float(_rest[String(side) + "_angle"]), 0.0, amount * (1.0 - up))
		pose[String(side) + "_heat"] = amount * (1.0 - up)


func _palms(pose: Dictionary, p: float) -> void:
	var phase: int = boss.phase
	if phase == boss.Phase.WRIST_LOCK:
		_palms_locked(pose)
		pose.left_heat = 1.0
		return
	if phase == boss.Phase.RECOVERY:
		_retract(pose, p)
		return
	if phase not in [boss.Phase.WINDUP, boss.Phase.LOCKED, boss.Phase.STRIKE]:
		return
	var attack: StringName = boss.attack_name
	var right: bool = boss.hand_side > 0
	var side := &"right" if right else &"left"
	var tracking: bool = phase == boss.Phase.WINDUP
	var active: bool = phase == boss.Phase.STRIKE
	var aim: Vector2 = boss.target
	var raise := smoothstep(0.0, minf(0.38,B.TELL[attack]), boss.elapsed) if tracking else 1.0
	var fall := smoothstep(0.64, 1.0, p) if phase == boss.Phase.LOCKED else float(active)
	if attack == &"sweep" or attack == &"clamp":
		for sign_x in [-1,1]:
			if attack == &"sweep" and sign_x != boss.hand_side:
				continue
			side = &"left" if sign_x < 0 else &"right"
			var point:Vector2 = boss.attacks.moving_hand(sign_x, boss.elapsed if active else 0.0)
			var angle: float = sign_x * (0.85 if attack == &"sweep" else 0.46)
			var mid:float=boss.room.arena_bounds.get_center().x
			angle*=smoothstep(30,182,absf(point.x-mid))
			var raised := point + Vector2.UP * (1.0 - fall) * 158.0
			_lift(pose, side, raised, angle, raise, &"sweep")
	elif attack in [&"cage",&"snatch"]:
		var close := smoothstep(B.CAPTURE_CUE-.14,B.CAPTURE_CUE,boss.elapsed) if active else 0.0
		_lift(pose,side,aim+Vector2.UP*(34.0*(1.0-close)+116.0*(1.0-fall)),boss.hand_side*.11*(1.0-close),raise,&"cage")
		if active:
			var fingers: Array[float] = []
			for i in 5:
				fingers.append(smoothstep(i * B.FINGER_INTERVAL - 0.13, i * B.FINGER_INTERVAL, boss.elapsed))
			pose[String(side)+"_fingers"] = fingers
			pose[String(side)+"_finger_targets"] = boss.attacks.finger_points
	else:
		# The blow lands on the snapshot. Only the teeth then draw it into the cradle.
		if active and attack == &"bait" and boss.catches_left_palm():
			aim = aim.lerp(_left, smoothstep(0.16, 0.96, p))
		_lift(pose, side, aim + Vector2.UP * (1.0 - fall) * 256.0, 0.0, raise, &"slam")


func _lift(pose: Dictionary, side: StringName, aim: Vector2, angle: float, weight: float, action: StringName) -> void:
	var prefix := String(side)
	var start: Vector2 = _rest[prefix + "_wrist"]
	var finish: Vector2 = rig.wrist_for_palm(side, aim, angle)
	pose[prefix + "_wrist"] = start.lerp(finish, weight)
	pose[prefix + "_angle"] = lerp_angle(_rest[prefix + "_angle"], angle, weight)
	pose[prefix + "_hand"] = action
	pose[prefix + "_heat"] = weight


func _retract(pose: Dictionary, p: float) -> void:
	var t := smoothstep(0.0, 1.0, p)
	pose.left_wrist = _prior_left.lerp(_rest.left_wrist, t)
	pose.right_wrist = _prior_hand.lerp(_rest.right_wrist, t)
	pose.left_angle = lerp_angle(_prior_left_angle, _rest.left_angle, t)
	pose.right_angle = lerp_angle(_prior_angle, _rest.right_angle, t)
	if not _cage_tips.is_empty():
		var fingers: Array[float] = []
		for i in 5:
			fingers.append(1.0 - smoothstep(0.0, 0.46, p))
		var prefix := "left" if boss.hand_side<0 else "right"
		pose[prefix+"_finger_targets"] = _cage_tips
		pose[prefix+"_fingers"] = fingers


func palm_fire_frame(kind: String, shot: int, time: float, travel: float) -> int:
	if kind == "heavy":
		var flight := minf(1.0, time / maxf(0.01, travel))
		return roundi(lerpf(shot, _cue("socket_hit_R"), flight))
	var last := _cue("row_active", 5) if kind == "floor" else shot + 18
	return mini(last, shot + floori(time * PALM.data.fps))


func palm_recoil(kind: StringName, time: float) -> float:
	# The heavy pulse holds its socket for the entire flight.
	return 0.0 if kind == &"heavy" else sin(PI * clampf(time / 0.29, 0, 1)) * 32.0


func _palm_clip(p: float) -> int:
	var phase: int = boss.phase
	if phase == boss.Phase.TRANSITION:
		return roundi(p * _cue("palm_ready_R"))
	if phase == boss.Phase.RETURNING:
		return mini(_cue("latches_exposed"), _cue("return_start") + floori(boss.elapsed * PALM.data.fps))
	if boss.attack_name in [&"",&"blackout",&"search"]:
		return _cue("palm_ready_R")
	var which := int(boss.attack_name == &"fan" and boss.variant > 0)
	var kind: String = "floor" if boss.attack_name == &"bands" else String(boss.attack_name)
	var start := _cue("tell_start_" + kind, which)
	var shot := _cue("fire_R_" + kind, which)
	var lock := shot - 1 if kind == "floor" else _cue("target_lock_" + kind, which)
	match phase:
		boss.Phase.WINDUP:
			var track := clampf(boss.elapsed / float(B.TELL[boss.attack_name]), 0, 1)
			return roundi(lerpf(start,lock,track))
		boss.Phase.LOCKED:
			return roundi(lerpf(lock, shot - 1, p))
		boss.Phase.STRIKE:
			return palm_fire_frame(kind, shot, boss.elapsed, boss.attacks.flight_time)
		boss.Phase.RECOVERY:
			# Follow each fan into the next hold. Never rewind through prior fire events.
			if kind == "fan":
				var next := _cue("tell_start_fan", 1) if which == 0 else _cue("tell_start_floor")
				return roundi(lerpf(shot + 18, next - 1, p))
			if kind == "floor":
				return roundi(lerpf(_cue("row_active", 5), _cue("tell_start_heavy") - 1, p))
			return _cue("palm_ready_R")
	return _cue("palm_ready_R")


func _cannon_hand(pose: Dictionary, p: float) -> void:
	if boss.phase == boss.Phase.PALM_LOCK:
		_right_captured(pose)
		return
	var index := _palm_clip(p)
	if boss.attack_name in [&"search",&"blackout"]:
		pose.right_palm_frame = index
		return
	var frame: Dictionary = PALM.data.frames[index]
	var at := _root + (ART.point(frame.wrist) - Vector2(600,310)) * 2.0
	var angle := deg_to_rad(float(frame.rotation_deg))
	match boss.phase:
		boss.Phase.WINDUP:
			var transfer := smoothstep(0.0, 0.36, boss.elapsed)
			at = _prior_hand.lerp(at, transfer)
			var aim: Vector2 = at.direction_to(boss.target)
			angle = lerp_angle(_prior_angle, clampf(aim.angle() - PI / 2.0, -1.04, 1.04), transfer)
		boss.Phase.LOCKED, boss.Phase.STRIKE:
			var kind: String = "floor" if boss.attack_name == &"bands" else String(boss.attack_name)
			var which := int(boss.attack_name == &"fan" and boss.variant > 0)
			var held: Dictionary = PALM.data.frames[_cue("target_lock_" + kind, which) if kind != "floor" else _cue("fire_R_floor")]
			var stable := _root + (ART.point(held.wrist) - Vector2(600,310)) * 2.0
			var aim: Vector2 = stable.direction_to(boss.target)
			angle = clampf(aim.angle() - PI / 2.0, -1.04, 1.04)
			var muzzle := stable + Vector2(0.0, 72.0).rotated(angle)
			if boss.phase == boss.Phase.STRIKE:
				muzzle -= aim * palm_recoil(boss.attack_name, boss.elapsed)
			at = rig.wrist_for_palm(&"right", muzzle, angle, index)
			pose.right_heat = 1.0
		boss.Phase.RETURNING:
			if boss.elapsed < return_travel():
				angle = _prior_angle
				at = rig.wrist_for_palm(&"right", return_origin, angle, index)
			else:
				var landing := smoothstep(return_travel(), return_duration() - 0.19, boss.elapsed)
				at = _prior_hand.lerp(_right + Vector2.UP * 196.0, landing)
				at.y -= sin(landing * PI) * 92.0
				angle = lerp_angle(_prior_angle, 0.0, landing)
		boss.Phase.RECOVERY:
			var blend := smoothstep(0.0, 1.0, p)
			at = _prior_hand.lerp(at, blend)
			angle = lerp_angle(_prior_angle, angle, blend)
	pose.right_wrist = at
	pose.right_angle = angle
	pose.right_palm_frame = index


func _service(pose: Dictionary) -> void:
	var service = boss.service
	var t: float = service.clock
	var wake := smoothstep(0.04, 0.97, service.deployment)
	pose.head_dip = smoothstep(1.18, 1.87, t) * (1.0 - wake)
	if boss.phase == boss.Phase.MAINTAIN and wake > 0.0:
		pose.head_target = service.laser.target if service.laser.locked else boss.player.global_position
	pose.power = 1.0 - 0.86 * smoothstep(1.46, 1.97, t) + 0.5 * wake
	_palms_locked(pose)
	pose.left_lock = 1.0
	var drop := smoothstep(0.58, 1.11, t)
	var swing := sin(maxf(0, t - 1.11) * 12.0) * exp(-maxf(0, t - 1.11) * 3.2)
	pose.right_wrist = _right + Vector2(0, -196).lerp(RIGHT_FALL, drop) + Vector2.UP * 19.0 * swing
	pose.right_angle = RIGHT_DROOP * drop + 0.12 * swing
	pose.right_palm_frame = mini(_cue("recovery_end"), _cue("palm_disabled_R") + floori(t * PALM.data.fps))
	for i in 2:
		var lane: Dictionary = service.sides[i]
		if lane.lift > 0:
			service.tracks[i].pose_wrist(pose, self, smoothstep(0, 1, lane.lift))


func _last_directive(pose: Dictionary, p: float) -> void:
	# Once the last repaired arm has dropped, both wrists remain at their
	# service-deck anchors through every core cycle and the final shutdown.
	_palms_locked(pose)
	pose.left_drive = 0.0
	pose.right_drive = 0.0
	pose.right_wrist = _right + RIGHT_FALL
	pose.right_angle = RIGHT_DROOP
	pose.right_palm_frame = _cue("recovery_end")
	pose.palm_broken = true
	pose.overload = 1.0
	pose.shell_loss = boss.elapsed - 3.20 if boss.phase == boss.Phase.TRANSITION else 2.0
	if boss.phase == boss.Phase.TRANSITION:
		_drop_wrist(pose, "left", _prior_left, _prior_left_angle, 0.48, 1.04)
		_drop_wrist(pose, "right", _prior_hand, _prior_angle, 0.62, 1.20)
		pose.overload = smoothstep(2.60, 3.80, boss.elapsed)
		pose.power = lerpf(0.64, 1.0, pose.overload)

	if boss.attack_name in [&"eyes", &"cannon", &"head_fan"]:
		var key := "eye" if boss.attack_name == &"eyes" else "head"
		if boss.phase == boss.Phase.WINDUP:
			pose[key + "_charge"] = p * 0.4
		elif boss.phase == boss.Phase.LOCKED:
			pose[key + "_charge"] = 0.4 + p * 0.6
		elif boss.phase == boss.Phase.STRIKE:
			pose[key + "_charge"] = 1.0 - p
			# The eye beam must stay on its locked world line for the full shot.
			if key != "eye":
				pose.head_recoil = sin(PI * p)
	if boss.phase in [boss.Phase.SHUTDOWN, boss.Phase.STOPPED]:
		var fall := 1.0 if boss.phase == boss.Phase.STOPPED else smoothstep(0.20, 3.62, boss.elapsed)
		pose.breakdown = fall
		pose.gate_open = 1.0 if boss.phase == boss.Phase.STOPPED else smoothstep(4.48, B.SHUTDOWN_LENGTH, boss.elapsed)


func _drop_wrist(pose: Dictionary, side: String, origin: Vector2, angle: float, delay: float, impact: float) -> void:
	var seat: Vector2 = pose[side + "_wrist"]
	var height := maxf(0.0, seat.y - origin.y)
	var t := clampf((boss.elapsed - delay) / (impact - delay), 0.0, 1.0)
	var landing := origin.lerp(seat, smoothstep(0.0, 1.0, t))
	# Gravity takes over after the brake gives way. The rebound is proportional
	# to the distance fallen, so an arm already at rest stays absolutely still.
	var rebound := clampf((boss.elapsed - impact) / 0.19, 0.0, 1.0)
	var bounce := 4.0 * rebound * (1.0 - rebound)
	landing.y = lerpf(origin.y, seat.y, t * t) - minf(19.0, height * 0.053) * bounce
	pose[side + "_wrist"] = landing
	pose[side + "_angle"] = lerp_angle(angle, pose[side + "_angle"], t * (2.0 - t))
	pose[side + "_drive"] = 1.0 - smoothstep(0.0, delay, boss.elapsed)
	if side == "left":
		pose.left_lock = 1.0 - smoothstep(0.0, 60.0, height) * (1.0 - smoothstep(0.78, 1.0, t))


func _carriage(time: float) -> void:
	var core = boss.core
	var base: Vector2 = boss.room.core_marker.global_position
	var clip := &"closed"
	var extension := 1.0
	match boss.phase:
		boss.Phase.DOCK:
			base = base.lerp(boss.gate_focus_position(), smoothstep(0.0, B.DOCK_TIME, time))
		boss.Phase.FOCUS:
			base = boss.gate_focus_position()
		boss.Phase.UNLOCK, boss.Phase.FOCUS_MISSED:
			base = base.lerp(boss.gate_focus_position(), 1.0 - smoothstep(0.0, B.RELEASE_TIME, time))
		boss.Phase.OPENING: clip = &"opening"
		boss.Phase.EXPOSED: clip = &"exposed"
		boss.Phase.CLOSING: clip = &"closing"
		boss.Phase.TRANSITION:
			# Deploy the sealed carriage, then take up the slack at the end stop.
			extension = smoothstep(3.80, 4.36, time) - 0.025 * sin(PI * smoothstep(4.36, 4.43, time))
		boss.Phase.SHUTDOWN:
			clip = &"shutdown"
			extension = 1.0 - smoothstep(2.0,3.62,time)
		boss.Phase.STOPPED:
			extension = 0.0
	core.visible = extension > 0.001
	core.modulate.a = smoothstep(3.80, 4.04, time) if boss.phase == boss.Phase.TRANSITION else smoothstep(0.0, 0.18, extension)
	core.global_position = base - Vector2.DOWN * ((1.0 - extension) * 158.0)
	core.present(clip, time)
