extends "../attacks.gd"
## One clock per side. Repaired wrists replay the same swept attacks and impact
## geometry as the earlier forms. The four maintenance tools have shorter reach.
const RETURN_TIME := 0.25
const LABEL := {&"gripper":"夹爪", &"weld":"焊线", &"disc":"切割", &"magnet":"磁吸",
	&"sweep":"横扫", &"slam":"重拍", &"hammer":"连捶", &"fan":"扇射", &"heavy":"重脉冲"}
const AIM := {&"gripper":0.52, &"weld":0.44, &"disc":0.50, &"magnet":1.36}
const FIX := {&"gripper":0.71, &"weld":0.83, &"disc":0.81, &"magnet":0.74}

var host
var side: int
var age := 0.0
var tell := 0.0
var hold := 0.0
var fired := false
var hit_once := false
var tool := false
var previous := Vector2.ZERO
var origin := Vector2.ZERO
var tip := Vector2.ZERO
var muzzle := Vector2.ZERO
var recoil := 0.0
var prior_kind: StringName
var last_pos := Vector2.ZERO
var last_angle := 0.0


func bind(owner_boss: Node2D, dir: int) -> void:
	host = owner_boss
	side = dir
	setup(host.room.arena_bounds)
	name = "LeftTrack" if side < 0 else "RightTrack"


func cancel() -> void:
	clear()
	age = 0.0
	recoil = 0.0
	fired = false
	hit_once = false
	tool = false


func begin(kind: StringName, from: Vector2) -> void:
	cancel()
	prior_kind = kind
	origin = from
	tool = AIM.has(kind)
	tell = AIM[kind] if tool else B.TELL[kind]
	hold = FIX[kind] if tool else B.LOCK[kind]
	previous = host.player.global_position
	_aim(previous)
	host.effects.sound(&"warning", 0.78 if side < 0 else 1.22, -17.0)


func _aim(foot: Vector2) -> void:
	var pos := foot
	var center := deck.get_center().x
	# Only the cannon can aim across the centreline. The off-side tools
	# intercept a retreat without stretching either physical arm through the door.
	if side < 0:
		pos.x = minf(pos.x, center - 28.0)
	elif tool:
		pos.x = maxf(pos.x, center + 28.0)
	if not tool:
		muzzle = Vector2(center + 492.0, deck.position.y - 92.0)
		prepare(prior_kind, pos, muzzle, Vector2.ZERO, 0, side)
		return
	clear()
	name_id = prior_kind
	target = pos
	hand_side = side
	source = origin
	match name_id:
		&"gripper":
			length = 0.32
			_schedule(_disk(pos, 71.0), 0, 0.20)
		&"magnet":
			length = 0.44
			_schedule(_disk(pos, 73.0), 0.14, length)
		&"weld":
			length = 1.80
			var x := clampf(pos.x, deck.position.x + 70, center - 70)
			var y := clampf(pos.y - 155, deck.position.y + 65, deck.end.y - 375)
			sweep_from = y
			sweep_to = y + 310.0
			target.x = x
			_schedule(_box(Rect2(x - 39, y, 78, 310)), 0, length)
		&"disc":
			length = 1.18
			sweep_from = minf(deck.end.x - 42, pos.x + 317)
			sweep_to = maxf(center + 36, pos.x - 317)
			_schedule(_box(Rect2(sweep_to - 46, pos.y - 56, sweep_from - sweep_to + 92, 112)), 0, length)


func follow_muzzle() -> void:
	# Before lock the wrist is still travelling from its rest position.
	# Only reproject the moving tell. Locked trajectories never follow recoil.
	if locked or name_id not in [&"fan", &"heavy"]:
		return
	var socket: Vector2 = host.rig.anchor(&"right_muzzle")
	var progress := warm
	prepare(name_id, target, socket, Vector2.ZERO, 0, side)
	warn(false, progress)


func step(delta: float) -> bool:
	if name_id == &"":
		return true
	age += delta
	var foot: Vector2 = host.player.global_position
	if not locked:
		_aim(foot)
		if age >= tell:
			warn(true, 0.0)
			host.effects.sound(&"lock", 1.0, -17.0)
			host.effects.windup(name_id, hold)
			if name_id in [&"fan", &"heavy"]:
				host.effects.trigger(&"optic_charge", source)
		else:
			warn(false, age / tell)
	if not firing and locked:
		warn(true, (age - tell) / hold)
	var after := age - tell - hold
	if after >= 0.0:
		if not fired:
			fired = true
			_on_fire()
		var last := time
		strike(last, after)
		if name_id == &"disc":
			_live.clear()
			var a := lerpf(sweep_from, sweep_to, last / length)
			var b := lerpf(sweep_from, sweep_to, time / length)
			_append_clipped(_live, _box(Rect2(b-46.0, target.y-56.0, a-b+92.0, 112.0)))
		if name_id == &"heavy" and last < flight_time and landed:
			host._heavy_impact(target)
		if name_id == &"magnet" and last < 0.14 and time >= 0.14:
			host.service.art.burst("impact", target)
		if not hit_once and crosses(previous, foot):
			hit_once = true
			host.player.apply_damage(B.skill_damage(name_id))
			if host.player.is_dead:
				return true
			if name_id == &"gripper":
				host.player.move_and_collide(Vector2(84, 12))
	previous = foot
	if tool:
		_track_tool(delta)
	if after >= length:
		last_pos = host.rig.anchor(&"left_wrist" if side < 0 else &"right_wrist")
		last_angle = host.rig._left.wrist.rotation if side < 0 else host.rig._right.wrist.rotation
		cancel()
		recoil = RETURN_TIME
		return true
	return false


func _track_tool(delta: float) -> void:
	var t := smoothstep(0, tell + hold * 0.70, age)
	var lift := 1.0 - smoothstep(tell + hold * 0.66, tell + hold, age)
	var end := target + Vector2.UP * 174.0 * lift
	match name_id:
		&"magnet":
			end = Vector2(deck.get_center().x + 551, target.y - 255)
			if not locked and age > 0.52 and host.player.global_position.x > deck.get_center().x - 150:
				host.player.move_and_collide(host.player.global_position.direction_to(end) * 85.0 * delta)
		&"weld":
			end.y = lerpf(sweep_from, sweep_to, minf(1, time / 0.44)) - 124.0 * lift
		&"disc":
			end.x = lerpf(sweep_from, sweep_to, time / length)
	tip = origin.lerp(end, t)


func _on_fire() -> void:
	match name_id:
		&"slam", &"hammer": host._heavy_impact(target)
		&"heavy", &"fan":
			host.effects.trigger(&"short_pulse", source, 1.05, source.direction_to(target).angle())
			host.effects.sound(&"pulse" if name_id == &"heavy" else &"fan")
		&"sweep", &"disc": host.effects.sound(&"sweep")
		&"magnet": host.effects.sound(&"coil")
		&"weld": host.effects.sound(&"discharge", 1.0, -15.0)
		&"gripper":
			host.service.art.burst("impact", target, 0.82)
			host.effects.sound(&"impact", 1.23)
		_: host.effects.sound(&"arm", 0.84)


func pose_wrist(pose: Dictionary, motion, lift: float) -> void:
	var key := "left" if side < 0 else "right"
	var idle: Vector2 = motion._rest[key + "_wrist"]
	var angle: float = motion._rest[key + "_angle"]
	var at := idle
	var kind := name_id
	var progress := clampf((age - tell) / maxf(hold, 0.01), 0, 1)
	var prepare_blend := smoothstep(0.0, maxf(tell, 0.01), age)
	pose[key + "_heat"] = 0.45 + 0.55 * progress
	if side == -1:
		pose.left_lock = 1.0 - lift
		pose.left_locked = false
		pose.left_hand = &"fist"
		if kind != &"" and not tool:
			var sweep := kind == &"sweep"
			var goal := moving_hand(-1, time) if sweep else target
			var fall := smoothstep(0.64, 1.0, progress)
			goal.y -= (1.0 - fall) * (158.0 if sweep else 256.0)
			var turn := -0.85 * smoothstep(30, 182, deck.get_center().x - goal.x) if sweep else 0.0
			at = idle.lerp(host.rig.wrist_for_palm(&"left", goal, turn), prepare_blend)
			angle = lerp_angle(angle, turn, prepare_blend)
			pose.left_hand = &"sweep" if sweep else &"slam"
	else:
		pose.palm_broken = lift < 0.42
		pose.right_palm_frame = motion._cue("palm_ready_R")
		if kind != &"" and not tool:
			var start: int = motion._cue("tell_start_" + String(kind))
			var fixed: int = motion._cue("target_lock_" + String(kind))
			var fire: int = motion._cue("fire_R_" + String(kind))
			var index := roundi(lerpf(start, fixed, prepare_blend))
			if locked:
				index = roundi(lerpf(fixed, fire - 1, progress))
			if firing:
				index = motion.palm_fire_frame(String(kind), fire, time, flight_time)
			pose.right_palm_frame = index
			var dir := muzzle.direction_to(target)
			var aim_angle := clampf(dir.angle() - PI * 0.5, -1.12, 1.12)
			var emitter: Vector2 = muzzle - dir * motion.palm_recoil(kind, time)
			at = idle.lerp(host.rig.wrist_for_palm(&"right", emitter, aim_angle, index), prepare_blend)
			angle = lerp_angle(angle, aim_angle, prepare_blend)
	if recoil > 0:
		var back := smoothstep(0, RETURN_TIME, recoil)
		at = idle.lerp(last_pos, back)
		angle = lerp_angle(angle, last_angle, back)
	pose[key + "_wrist"] = pose[key + "_wrist"].lerp(at, lift)
	pose[key + "_angle"] = lerp_angle(pose[key + "_angle"], angle, lift)


func _draw() -> void:
	super._draw()
	if not tool or name_id == &"":
		return
	if name_id == &"magnet":
		draw_dashed_line(tip, target, Color("ffc071"), 3.0, 9.0)
		var heading := target.direction_to(tip)
		for j in 11:
			var q := fposmod(j * 0.37 + age * 1.6, 1)
			var point := target.lerp(tip, q) + heading.orthogonal() * sin(j * 1.4) * 53 * (1 - q)
			draw_line(point, point + 16.0 * heading, Color("bcfcff"), 4.0)
	elif name_id == &"weld" and firing:
		for j in 15:
			var h := 20.0 + 28.0 * sin(j + time * 13.0)
			var p := Vector2(target.x, sweep_from + j * 22.0)
			draw_line(p, p + Vector2(6, -h), HOT, 9.0)
			draw_rect(Rect2(p - Vector2(0,h), Vector2(5,5)), WHITE)
