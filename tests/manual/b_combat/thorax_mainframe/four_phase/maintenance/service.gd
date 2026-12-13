extends Node2D
## Form III. A controller can be interrupted, repaired or permanently destroyed
## without stalling its neighbour. Cues, hazards and counters use physics time.
const TRACK := preload("attack_track.gd")
const LASER := preload("head_laser.gd")
const RIG := preload("service_rig.gd")
const PAIR := preload("revealed_pair.gd")
const B := preload("../balance.gd")
const IDS := [&"relay_left", &"relay_right"]
const REPAIR := 5.0
const INTERRUPT := 3.5
const HOT_WINDOW := 2.6
const SHUTTER := RIG.SHUTTER
const ARM_START := 0.92
const LEFT := -1
const RIGHT := 1

var art := RIG.new()
var pair := PAIR.new()
var tracks: Array[TRACK] = []
var laser := LASER.new()
var sides: Array[Dictionary] = []
var boss
var clock := 0.0
var active := false
var _voice := AudioStreamPlayer.new()
var _screen := Node2D.new()
var _wiring := Node2D.new()
var _announced := false
var _shutdown := -1.0


func setup(owner_boss: Node2D) -> void:
	boss = owner_boss
	name = "Maintenance"
	add_child(art)
	art.setup(boss)
	add_child(pair)
	pair.setup(boss)
	for i in 2:
		var track := TRACK.new()
		add_child(track)
		track.bind(boss, i * 2 - 1)
		tracks.append(track)
	laser.name = "HeadLaser"
	add_child(laser)
	laser.setup(boss.room.arena_bounds)
	add_child(_screen)
	_screen.z_index = 11
	_screen.draw.connect(_draw_reveal)
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_screen.material = unlit
	add_child(_wiring)
	_wiring.z_index = 4
	_wiring.material = unlit
	_wiring.draw.connect(_draw_power)
	_voice.stream = preload("protocol_zh.wav")
	_voice.volume_db = -4.5
	add_child(_voice)
	reset()


func reset() -> void:
	active = false
	clock = 0
	_shutdown = -1
	_announced = false
	laser.cancel()
	_voice.stop()
	_screen.hide()
	_wiring.hide()
	art.reset()
	pair.reset()
	sides.clear()
	for i in 2:
		tracks[i].cancel()
		var dir := i * 2 - 1
		var point: Vector2 = boss.room.core_marker.global_position + Vector2(dir * 320, 187)
		sides.append({"state":"guard", "age":0.0, "controller":point, "progress":0.0,
			"hp":B.RELAY_HP, "seal":2, "revived":false, "lift":0.0, "sequence":0, "round":0,
			"wait":0.0, "budget":0, "power":[0.0, 0.0], "last":&"",
			"tips":[_rest_tip(dir,0), _rest_tip(dir,1)]})


func begin() -> void:
	reset()
	active = true
	boss.player.controls_enabled = false
	boss.player.velocity = Vector2.ZERO
	boss.core.hide()
	boss.core.set_operating(false)
	boss.room.left_seat.capture_wrist()
	boss.room.right_seat.capture_wrist()
	boss.room.show_intro_line("双臂失效。申请维护权限。", 2.2)
	if DisplayServer.get_name() != "headless":
		_voice.play()
	art.present(0, -1, sides)
	art.burst("blast", boss.rig.anchor(&"right_muzzle"), 1.2)
	boss.effects.sound(&"burst", 1.08, -14)


func transition(before: float, now: float) -> void:
	clock = now
	var right: Vector2 = boss.room.right_seat.global_position
	if before < 0.28 and now >= 0.28:
		art.burst("blast", right + Vector2(38,-114), 0.88)
		art.burst("arc", right + Vector2(-38,-114))
	if before < 0.58 and now >= 0.58:
		boss.room.right_seat.release_wrist()
		boss.effects.sound(&"arm", 0.66)
	if before < 1.1 and now >= 1.1:
		boss._heavy_impact(right + Vector2(57,79))
		art.burst("steam", right + Vector2(124,0), 0.87)
	if before < 1.82 and now >= 1.82:
		boss.effects.sound(&"vent", 0.72, -17)
	if before < 2.27 and now >= 2.27:
		boss.room.show_intro_line("授权通过。启动紧急维护协议。", 2.1)
		boss.effects.sound(&"unlock", 0.86, -15)
	if before < 3.2 and now >= 3.2:
		pair.release_pair()
		_screen.show()
		boss.effects.sound(&"power", 1.19)
	if before < 3.8 and now >= 3.8:
		pair.reveal()
		boss.effects.sound(&"pulse", 0.74, -10)
	_screen.queue_redraw()
	art.present(clock, -1, sides)


func engage() -> void:
	_screen.hide()
	_wiring.show()
	boss.player.controls_enabled = true
	# The nearest side starts work first. The other side threatens the escape lane
	# while the sealing contacts are live. Their windows can overlap.
	var nearest := 0 if boss.player.global_position.x < boss.room.arena_bounds.get_center().x else 1
	for i in 2:
		sides[i].wait = 1.15 if i == nearest else 1.54
		sides[i].budget = 2 if i == nearest else 3
	boss.room.show_intro_line("强光烧穿了伪装。小一，现在能打中它们了！", 2.35)


func shutdown() -> void:
	if not active or _shutdown >= 0.0:
		return
	laser.cancel()
	pair.power_down()
	_voice.stop()
	_screen.hide()
	_wiring.hide()
	# The old seat locks and the real wrist heights belong to the next pose.
	for track in tracks:
		track.cancel()
	_shutdown = 0.0
	art.present(clock, _shutdown, sides)


func collapse(delta: float) -> void:
	if not active or _shutdown < 0:
		return
	var before := _shutdown
	clock += delta
	_shutdown += delta
	for side in sides:
		side.age += delta
	pair.collapse(_shutdown, delta)
	if before < 0.74 and _shutdown >= 0.74:
		boss.effects.sound(&"vent", 0.82, -17)
	if before < RIG.SHEAR_AT and _shutdown >= RIG.SHEAR_AT:
		boss.effects.sound(&"burst", 1.35, -15)
	if before < RIG.TRIP_AT and _shutdown >= RIG.TRIP_AT:
		boss.effects.sound(&"pulse", 0.78, -16)
	if before < RIG.RING_IMPACT and _shutdown >= RIG.RING_IMPACT:
		boss.effects.sound(&"impact", 0.68, -11)
		boss.room.request_shake(4.1, 0.16)
	art.present(clock, _shutdown, sides)
	if _shutdown >= RIG.OFFLINE_AT:
		art.reset()
		active = false


func tick(delta: float) -> void:
	clock += delta
	pair.tick(delta)
	if not active:
		return
	for i in 2:
		_step_side(i, delta)
		if not active:
			return
		_pose_tools(i, delta)
	art.present(clock, -1, sides)
	_wiring.queue_redraw()


func after_pose(delta: float) -> void:
	# Open controllers are a deliberate counter window. Do not start a third
	# warning while both hands already have active plans.
	if sides[0].state != "open" and sides[1].state != "open":
		var busy := tracks[0].is_displaying() and tracks[1].is_displaying()
		laser.step(boss, delta, busy)
	boss.room._refresh_hud()


func _step_side(i: int, delta: float) -> void:
	var side := sides[i]
	var track := tracks[i]
	side.age += delta
	track.recoil = maxf(0.0, track.recoil - delta)
	side.lift = move_toward(side.lift, float(side.revived), delta / ARM_START)
	match side.state:
		"broken":
			return
		"open":
			if side.age >= SHUTTER + _window(side):
				_reset_track(i, side.revived)
			return
		"repair":
			side.progress = minf(1.0, side.age / REPAIR)
			if side.progress >= 1.0:
				_revive(i)
			return
	if track.name_id != &"":
		if track.step(delta) and active:
			side.sequence += 1
			side.wait = 0.53 if side.revived else 0.68
		return
	side.wait -= delta
	if side.wait > 0:
		return
	if side.sequence >= side.budget:
		if side.revived:
			_open(i)
		else:
			_start_repair(i)
		return
	var attack := _choose(i)
	side.last = attack
	track.begin(attack, side.tips[_tool_index(attack)])


func _choose(i: int) -> StringName:
	var side := sides[i]
	var foot: Vector2 = boss.player.global_position
	var center: Vector2 = boss.room.arena_bounds.get_center()
	var close := foot.distance_to(side.controller) < 280.0
	var advancing: bool = boss.player.velocity.y < -24.0
	var next: StringName
	var other: StringName
	if not side.revived:
		if i == 0:
			next = &"gripper" if close or advancing else &"weld"
			other = &"weld" if next == &"gripper" else &"gripper"
		else:
			next = &"disc" if close or foot.x < center.x else &"magnet"
			other = &"disc" if next == &"magnet" else &"magnet"
	elif i == 0:
		if side.last == &"slam" and foot.x < center.x and absf(boss.player.velocity.y) > 65.0:
			return &"hammer"
		next = &"sweep" if absf(boss.player.velocity.x) > 55.0 else &"slam"
		other = &"slam" if next == &"sweep" else &"sweep"
	else:
		next = &"heavy" if close or foot.x < center.x else &"fan"
		other = &"fan" if next == &"heavy" else &"heavy"
	return other if next == side.last else next


func _start_repair(i: int) -> void:
	var side := sides[i]
	side.state = "repair"
	side.seal = 2
	side.progress = 0.0
	side.age = 0.0
	boss.effects.sound(&"power", 0.84)
	if not _announced:
		_announced = true
		boss.room.show_intro_line("它在抢修！打掉金色锁扣，再打里面的控制器。", 2.4)


func _open(i: int) -> void:
	laser.cancel(0.55)
	var side := sides[i]
	side.state = "open"
	side.age = 0.0
	side.progress = 0.0
	boss.effects.sound(&"unlock")
	art.burst("arc", side.controller, 0.72)
	art.burst("steam", side.controller + Vector2(60, -24), 0.66)


func _reset_track(i: int, revived: bool) -> void:
	var side := sides[i]
	side.state = "revived" if revived else "guard"
	side.age = 0.0
	side.round += 1
	side.sequence = 0
	side.wait = 0.56
	side.budget = 2 if revived or sides[1-i].state == "broken" else 1
	boss.effects.sound(&"lock", 0.76)


func _revive(i: int) -> void:
	var side := sides[i]
	side.revived = true
	_reset_track(i, true)
	side.wait = ARM_START + 0.15
	var seat = boss.room.left_seat if i == 0 else boss.room.right_seat
	seat.release_wrist()
	boss.effects.sound(&"power", 0.68)
	boss.room.request_shake(3.2)
	art.burst("arc", seat.global_position + Vector2.UP * 116, 1.3)
	var line := "左掌重启 · 留意重拍和横扫" if i == 0 else "右掌重启 · 留意扇射和重脉冲"
	if sides[1-i].revived:
		line = "双臂重启！躲过合击，趁过热反击。"
	boss.room.show_intro_line(line, 1.85)


func _window(side: Dictionary) -> float:
	return HOT_WINDOW if side.revived else INTERRUPT


func vulnerable(i: int) -> bool:
	var side := sides[i]
	return active and boss.phase == boss.Phase.MAINTAIN and (side.state == "repair" or (
		side.state == "open" and side.age >= SHUTTER and side.hp > 0))


func contact(i: int, amount: int) -> int:
	if not vulnerable(i):
		return 0
	var side := sides[i]
	if side.state == "repair":
		var spent := mini(amount, side.seal)
		side.seal -= spent
		if side.seal == 0:
			_open(i)
		return spent
	var damage := mini(amount, side.hp)
	side.hp -= damage
	boss.health -= damage
	if side.hp == 0:
		side.state = "broken"
		side.age = 0.0
		side.revived = false
		tracks[i].cancel()
		art.burst("blast", side.controller, 1.06)
		boss.effects.sound(&"burst")
		boss.room.request_shake(4.8)
		if boss.health == B.OVERLOAD_AT:
			boss._transition_pending = true
		else:
			boss.room.show_intro_line("左侧永久断电" if i == 0 else "右侧永久断电", 1.45)
	boss.health_changed.emit(boss.health, boss.max_health)
	return damage


func _tool_index(kind: StringName) -> int:
	return 0 if kind in [&"gripper", &"magnet"] else 1


func _rest_tip(dir: int, which: int) -> Vector2:
	var top: Vector2 = boss.rig.anchor(&"gate_top")
	return top + (Vector2(dir * 842, 478) if which == 0 else Vector2(dir * 292, 304))


func _pose_tools(i: int, delta: float) -> void:
	var side := sides[i]
	var track := tracks[i]
	var dir := i * 2 - 1
	for k in 2:
		var endpoint := _rest_tip(dir, k)
		var heat := 0.33 if i == 0 and k == 0 else 0.0
		endpoint.y += sin(clock * 2.0 + i * 4 + k) * 8.0
		if side.state == "repair":
			var seat: Vector2 = (boss.room.left_seat if i == 0 else boss.room.right_seat).global_position
			endpoint = seat + Vector2(dir * (92 if k == 0 else -102), -108 + sin(side.age * 11) * 15)
			heat = 0.1 if i == 0 and k == 0 else smoothstep(0, 0.54, side.age)
		elif side.state == "broken":
			endpoint += Vector2(dir * 52, 98)
			heat = 0
		elif track.tool and k == _tool_index(track.name_id):
			side.tips[k] = track.tip if track.age > 0 else track.origin
			side.power[k] = 1.0 if track.name_id != &"gripper" or not track.firing else 0.0
			continue
		side.tips[k] = side.tips[k].move_toward(endpoint, delta * 1150.0)
		side.power[k] = move_toward(side.power[k], heat, delta * 5)


func danger() -> Array[PackedVector2Array]:
	var regions: Array[PackedVector2Array] = []
	if laser.locked:
		regions.append_array(laser.warning_regions())
	for track in tracks:
		if track.locked:
			regions.append_array(track.warning_regions())
	return regions


func hud() -> Dictionary:
	var title := "Ⅲ  紧急维护协议"
	var goal := "左右夹攻 · 躲开锁线"
	var names := PackedStringArray()
	var parts := PackedStringArray()
	var mask := 0
	var repairing := false
	var opening := false
	for i in 2:
		var side := sides[i]
		if side.revived:
			mask |= 1 << i
		var status := "%d/4" % side.hp
		if side.state == "broken":
			status = "断电"
		elif side.state == "repair":
			repairing = true
			status = "锁%d %.1fs" % [side.seal, REPAIR - side.age]
		elif side.state == "open":
			opening = true
			status = "%d格 %.1fs" % [side.hp, minf(_window(side), SHUTTER + _window(side) - side.age)]
		parts.append(("左 " if i == 0 else "右 ") + status)
		if tracks[i].name_id != &"":
			names.append(TRACK.LABEL[tracks[i].name_id])
	if mask:
		title = ["", "Ⅲ  左掌重启", "Ⅲ  右炮重启", "Ⅲ  双臂复机"][mask]
		goal = "避开复机攻击 · 等过热开盖"
	if pair.living():
		goal = "强光已破隐 · 清扫者剩 %d 台" % pair.living()
	if repairing:
		goal = "射击金锁 · 阻止巨臂复机"
	if opening:
		goal = "趁开盖攻击青框内的控制器"
	if laser.is_displaying():
		names.append("激光" if laser.firing else "激光锁定" if laser.locked else "激光跟踪")
		if laser.locked:
			goal = "横移离开光束" if laser.firing else "激光已锁定 · 横移躲避"
	if boss.phase == boss.Phase.TRANSITION:
		goal = "检修强光 · 清扫者显形" if clock >= 3.8 else "维护系统接管中"
	return {"form":title, "parts":"    ".join(parts), "objective":goal, "threat":"  +  ".join(names),
		"progress":float(boss.health - B.OVERLOAD_AT) / (2 * B.RELAY_HP)}


func _draw_reveal() -> void:
	if clock < 3.2 or clock >= 4.5:
		return
	var beam := smoothstep(3.52, 3.8, clock) * (1.0 - smoothstep(3.96, 4.48, clock))
	if beam <= 0.0:
		return
	for i in 2:
		var at: Vector2 = pair.units[i].global_position
		var start := art.lamp_world(i)
		var width := 158 * beam
		var offset := Vector2(width, 0)
		_screen.draw_colored_polygon(PackedVector2Array([start-Vector2(12,0),start+Vector2(12,0),at+offset,at-offset]),
			Color(0.98, 0.87, 0.57, 0.25 * beam))
		_screen.draw_set_transform(at, 0.0, Vector2(1,0.46))
		_screen.draw_circle(Vector2.ZERO, width, Color(1, 0.95, 0.69, 0.34 * beam))
		_screen.draw_arc(Vector2.ZERO, width, 0, TAU, 52, Color(1,0.83,0.54,beam), 4)
		_screen.draw_set_transform(Vector2.ZERO)
	var flash := smoothstep(3.72, 3.8, clock) * (1.0 - smoothstep(3.8, 4.07, clock))
	_screen.draw_rect(Rect2(-3500,-2900,9200,7000),Color(1.0,0.92,0.72,0.22*flash))


func _draw_power() -> void:
	# Conductors follow actual shoulder and elbow pivots in the repaired pose.
	for i in 2:
		var side := sides[i]
		if not side.revived:
			continue
		var arm = boss.rig._left if i == 0 else boss.rig._right
		var hot: bool = side.state == "open"
		var light := Color("7ae5ea") if hot else Color("ff7545")
		var charge := smoothstep(0.05, 0.94, side.lift)
		var a: Vector2 = arm.to_global(arm.shoulder)
		var b: Vector2 = arm.to_global(arm.elbow)
		var c: Vector2 = arm.wrist.global_position
		for pt: Vector2 in [a,b]:
			var size := 28.0 if pt == a else 16.0
			_wiring.draw_circle(pt, size + 5, Color("091124",0.80))
			_wiring.draw_arc(pt, size, 0, TAU * charge, 36, light, 5)
			_wiring.draw_circle(pt, size * 0.53, Color(light, 0.75 + 0.22 * sin(12 * clock)))
		for link in [[a,b],[b,c]]:
			var line: Vector2 = link[1] - link[0]
			if line.length() < 93.0:
				continue
			var direction := line.normalized()
			var start: Vector2 = link[0] + direction * 36
			var end: Vector2 = link[1] - direction * 39
			_wiring.draw_line(start, end, Color("10162b"), 12.0)
			_wiring.draw_line(start, end, Color(light, 0.43), 5.0)
			for notch in 4:
				var t := fposmod(clock * 0.95 + 0.25 * notch, 1.0)
				if t <= charge:
					var p := start.lerp(end, t)
					_wiring.draw_line(p, p + direction * 18, light, 5.0)
