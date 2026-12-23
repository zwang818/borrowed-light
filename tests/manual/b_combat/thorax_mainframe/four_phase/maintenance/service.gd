extends Node2D
## Form III. Clear the revealed pair, interrupt alternating repairs, then
## counter any rebooted arms. A single physics clock owns all three beats.
const TRACK := preload("attack_track.gd")
const LASER := preload("head_laser.gd")
const RIG := preload("service_rig.gd")
const PAIR := preload("revealed_pair.gd")
const B := preload("../balance.gd")
const IDS := [&"relay_left", &"relay_right"]
const REPAIR := 4.5
const INTERRUPT := 3.5
const HOT_WINDOW := 2.6
const SHUTTER := RIG.SHUTTER
const ARM_START := 0.60
const REARM_TIME := 0.22
# Surviving cleaners keep pursuing the player while the tools deploy and repair.
const CLEAR_SECONDS := 8.0
const DEPLOY_SECONDS := 0.70
const SWITCH_PAUSE := 0.65
const FX := preload("../../combat_art/repair_fx.gd")

var art := RIG.new()
var fx := FX.new()
var pair := PAIR.new()
var tracks: Array[TRACK] = []
var laser := LASER.new()
var sides: Array[Dictionary] = []
var boss
var clock := 0.0
var active := false
const PAIR_RELEASE_TIME := 3.2
var _voice := AudioStreamPlayer.new()
var _screen := Node2D.new()
var _wiring := Node2D.new()
var clearing := false
var clear_left := 0.0
var deployment := 0.0
var _next := 0
var _handoff := 0.0
var _sync_arms := false
var _shutdown := -1.0


func setup(owner_boss: Node2D) -> void:
	boss = owner_boss
	name = "Maintenance"
	add_child(art)
	art.setup(boss)
	add_child(fx)
	add_child(pair)
	pair.setup(boss)
	for i in 2:
		var track := TRACK.new()
		track.service_palette = true
		add_child(track)
		track.bind(boss, i * 2 - 1)
		tracks.append(track)
	laser.name = "HeadLaser"
	laser.service_palette = true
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
	_voice.volume_db = 1.4
	add_child(_voice)
	reset()


func reset() -> void:
	active = false
	clock = 0
	_shutdown = -1
	clearing = false
	clear_left = 0.0
	deployment = 0.0
	_next = 0
	_handoff = 0.0
	_sync_arms = false
	fx.reset()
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
			"hp":B.RELAY_HP, "seal":2, "hit":0.0, "revived":false, "lift":0.0, "sequence":0, "round":0,
			"wait":0.0, "power":[0.0, 0.0], "last":&"",
			"panel_rise":0.0, "tool_extension":0.0, "weld_frame":-1,
			"tips":[_rest_tip(dir,0), _rest_tip(dir,1)]})


func begin() -> void:
	reset()
	active = true
	clearing = true
	clear_left = CLEAR_SECONDS
	boss.player.controls_enabled = false
	boss.player.velocity = Vector2.ZERO
	boss.core.hide()
	boss.core.set_operating(false)
	boss.room.left_seat.capture_wrist()
	boss.room.right_seat.capture_wrist()
	boss.room.show_intro_line("双臂失效。申请维护权限。", 2.2)
	boss.room.play_system_voice(_voice)
	art.present(0, -1, sides)
	art.burst("blast", boss.rig.anchor(&"right_muzzle"), 1.2)
	boss.effects.sound(&"burst", 1.08, -14)


func transition(before: float, now: float) -> void:
	clock = now
	fx.advance(now - before)
	for i in 2:
		sides[i].tool_extension = 0.30 * smoothstep(2.85 + i * 0.18, 3.75 + i * 0.18, now)
	var right: Vector2 = boss.room.right_seat.global_position
	if before < 0.28 and now >= 0.28:
		art.burst("blast", right + Vector2(38,-114), 0.88)
		art.burst("arc", right + Vector2(-38,-114))
	if before < 0.58 and now >= 0.58:
		boss.room.right_seat.release_wrist()
		boss.effects.sound(&"arm", 0.66)
	if before < 1.1 and now >= 1.1:
		boss.effects.sound(&"impact", 0.76, -9.0)
		boss.room.request_shake(5.5)
		art.burst("steam", right + Vector2(124,0), 0.87)
	if before < 1.82 and now >= 1.82:
		boss.effects.sound(&"vent", 0.72, -17)
	if before < 2.27 and now >= 2.27:
		boss.room.show_intro_line("授权通过。开始抢修。", 2.1)
		boss.effects.sound(&"unlock", 0.86, -15)
	if before < PAIR_RELEASE_TIME and now >= PAIR_RELEASE_TIME:
		pair.release_pair()
		fx.z_index = 12
		_screen.show()
		boss.effects.sound(&"power", 1.19)
	if before < 3.8 and now >= 3.8:
		pair.reveal()
		for unit in pair.units:
			fx.play(&"reveal", unit.get_node("BurnAnchor").global_position, 1.25)
		boss.effects.sound(&"pulse", 0.74, -10)
	_screen.queue_redraw()
	art.present(clock, -1, sides)


func engage() -> void:
	_screen.hide()
	fx.z_index = 8
	_wiring.show()
	boss.player.controls_enabled = true
	boss.room.show_intro_line("它们现形了！小一，趁现在！", 2.35)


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
	fx.advance(delta)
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
	# Cleaner windups, tools, revived hands and the lens share two attack slots.
	# A committed strike finishes, but no new tell may begin during a counter.
	pair.attacks_allowed = not _counter_open() and _threats() < 2 and not _sync_arms
	pair.tick(delta)
	if not active:
		return
	if clearing:
		clear_left = maxf(0.0, clear_left - delta)
		if pair.living() == 0 or clear_left <= 0.00001:
			_begin_deployment()
	else:
		deployment = minf(1.0, deployment + delta / DEPLOY_SECONDS)
		_handoff = maxf(0.0, _handoff - delta)
		if deployment >= 1.0:
			_assign_repair()
			for i in 2:
				_step_side(i, delta)
				if not active:
					return
			_start_joint_volley()
	for i in 2:
		_pose_tools(i, delta)
	art.present(clock, -1, sides)
	fx.advance(delta)
	_wiring.queue_redraw()


func _begin_deployment() -> void:
	clearing = false
	clear_left = 0.0
	_next = 0 if boss.player.global_position.x < boss.room.arena_bounds.get_center().x else 1
	laser.cancel(1.50)
	boss.effects.sound(&"power", 0.94, -14.0)
	boss.room.show_intro_line("抢修开始！打掉金色锁扣，阻止手臂重启。", 2.6)


func _counter_open() -> bool:
	return sides[0].state == "open" or sides[1].state == "open"


func _threats() -> int:
	return (int(pair.attacking()) + int(laser.name_id != &"")
		+ int(tracks[0].name_id != &"") + int(tracks[1].name_id != &""))


func _both_revived() -> bool:
	return sides[0].revived and sides[1].revived


func _assign_repair() -> void:
	if _handoff > 0 or _counter_open() or sides[0].state == "repair" or sides[1].state == "repair":
		return
	var i := _next if sides[_next].state == "guard" else 1 - _next
	if sides[i].state == "guard" and tracks[i].name_id == &"":
		_start_repair(i)


func _start_joint_volley() -> void:
	if not _sync_arms or not _both_revived() or _counter_open() or _threats() > 0:
		return
	for side in sides:
		if side.wait > 0.00001 or side.sequence >= 2:
			return
	# Both hands get the opening beat. Arm the lamp now, so it can use
	# the first free channel as soon as one of the strikes has finished.
	_sync_arms = false
	laser.cancel(0.0)
	_begin_track(0, &"sweep")
	_begin_track(1, &"fan")


func _begin_track(i: int, kind: StringName) -> void:
	var side := sides[i]
	side.last = kind
	tracks[i].begin(kind, side.tips[_tool_index(kind)])


func after_pose(delta: float) -> void:
	# Wait for the actual lamp pose before sampling a ray.
	if deployment >= 1.0 and not _counter_open() and not _sync_arms:
		laser.step(boss, delta, _threats() >= 2)
	boss.room._refresh_hud()


func _reserve_lens() -> bool:
	return _both_revived() and not _sync_arms and laser.ready_to_track()


func _can_vent() -> bool:
	# Finish the linked shot before exposing a controller. The window
	# then starts at full length, with the lens disabled as usual.
	return not _reserve_lens() and not (_both_revived() and laser.is_displaying())


func _step_side(i: int, delta: float) -> void:
	var side := sides[i]
	var track := tracks[i]
	side.hit = maxf(0.0, side.hit - delta)
	var counter := _counter_open()
	if side.state != "repair" or not counter:
		side.age += delta
	track.recoil = maxf(0.0, track.recoil - delta)
	side.lift = move_toward(side.lift, float(side.revived), delta / ARM_START)
	match side.state:
		"broken":
			return
		"open":
			if side.age >= SHUTTER + _window(side):
				_reset_track(i, side.revived)
				_handoff = SWITCH_PAUSE
			return
		"repair":
			side.progress = minf(1.0, side.age / REPAIR)
			if side.progress >= 1.0:
				_revive(i)
			return
	if track.name_id != &"":
		if track.step(delta) and active:
			side.sequence += 1
			side.wait = TRACK.RETURN_TIME if side.revived else 0.68
			# On the second shot, vent during the wrist's return. The 0.4 s
			# shutter animation already outlasts the recoil. If the other cover
			# is open, leave this window queued instead of exposing both.
			if side.revived and side.sequence >= 2 and not counter and _can_vent():
				_open(i)
		return
	# Let a hand finish recovering behind its partner's open cover. Do not
	# spend an extra recovery interval after the counter window has closed.
	side.wait = maxf(0.0, side.wait - delta)
	if counter:
		return
	if side.wait > 0.00001:
		return
	if side.revived and side.sequence >= 2:
		if _can_vent():
			_open(i)
		return
	if _sync_arms or _reserve_lens() or _threats() >= 2:
		return
	# If the second wrist is about to come online, use the next strike
	# for the pair. Starting a solo follow-up here would immediately
	# overheat this hand and stall the first volley for a whole window.
	var partner := sides[1 - i]
	if side.revived and partner.state == "repair" and REPAIR - partner.age <= TRACK.RETURN_TIME:
		return
	if not side.revived:
		# A guard only covers its partner's repair. It cannot keep its own turn waiting.
		if sides[1 - i].state != "repair" or sides[1 - i].age >= REPAIR - 1.6:
			return
	_begin_track(i, _choose(i))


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
	if side.state != "guard" or sides[1-i].state == "repair" or _counter_open():
		return
	_next = 1 - i
	if sides[_next].state == "guard":
		sides[_next].wait = 0.52
	side.weld_frame = -1
	side.state = "repair"
	side.seal = 2
	side.progress = 0.0
	side.age = 0.0
	boss.effects.sound(&"power", 0.84)
	fx.route(art.lamp_world(i), side.controller, i)


func _open(i: int) -> void:
	pair.link.break_link()
	laser.cancel(0.55)
	boss.room.show_intro_line("")
	var side := sides[i]
	side.state = "open"
	side.age = 0.0
	side.progress = 0.0
	boss.effects.sound(&"unlock")
	fx.play(&"cut" if not side.revived else &"shutdown", side.controller, 1.35)
	art.burst("steam", side.controller + Vector2(60, -24), 0.66)


func _reset_track(i: int, revived: bool) -> void:
	var side := sides[i]
	side.state = "revived" if revived else "guard"
	side.age = 0.0
	side.round += 1
	side.sequence = 0
	side.wait = REARM_TIME if revived else 0.0
	boss.effects.sound(&"lock", 0.76)


func _revive(i: int) -> void:
	var side := sides[i]
	side.revived = true
	_reset_track(i, true)
	side.wait = ARM_START
	_handoff = SWITCH_PAUSE
	var seat = boss.room.left_seat if i == 0 else boss.room.right_seat
	seat.release_wrist()
	boss.effects.sound(&"power", 0.68)
	boss.room.request_shake(3.2)
	fx.play(&"restart", seat.global_position + Vector2.UP * 116, 1.65)
	var line := "左掌重启 · 留意重拍和横扫" if i == 0 else "右掌重启 · 留意扇射和重脉冲"
	if sides[1-i].revived:
		_sync_arms = true
		laser.cancel(1.5)
		line = "双臂重启！躲过合击，趁过热反击。"
	boss.room.show_intro_line(line, 1.85)


func _window(side: Dictionary) -> float:
	return HOT_WINDOW if side.revived else INTERRUPT


func panel_present(i: int) -> bool:
	return deployment >= 1.0 and sides[i].state != "broken"


func vulnerable(i: int) -> bool:
	var side := sides[i]
	if not active or boss.phase != boss.Phase.MAINTAIN or not panel_present(i):
		return false
	if side.state == "repair":
		return not _counter_open()
	return side.state == "open" and side.age >= SHUTTER and side.hp > 0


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
		fx.play(&"shutdown", side.controller, 1.6)
		_handoff = SWITCH_PAUSE
		_sync_arms = false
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
	side.panel_rise = smoothstep(0.0, 1.0, deployment)
	var parked: bool = side.revived or side.state == "broken"
	var target_extension: float = 0.0 if parked else 0.30 + 0.70 * side.panel_rise
	side.tool_extension = move_toward(side.tool_extension, target_extension, delta * 1.9)
	for k in 2:
		var endpoint := _rest_tip(dir, k)
		var heat := 0.0
		endpoint.y += sin(clock * 2.0 + i * 4 + k) * 8.0
		if side.state == "repair" and not _counter_open():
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
	# A spot weld lands at the real contact, never on a moving or idle tool.
	if side.state == "repair" and side.age > 0.56 and not _counter_open():
		var strike := floori((side.age - 0.56) / 0.56)
		if strike != side.weld_frame:
			side.weld_frame = strike
			fx.play(&"weld", side.tips[(strike + 1) % 2], 1.12)


func danger() -> Array[PackedVector2Array]:
	var regions: Array[PackedVector2Array] = []
	if pair.link.locked:
		regions.append_array(pair.link.warning_regions())
	if laser.locked:
		regions.append_array(laser.warning_regions())
	for track in tracks:
		if track.locked:
			regions.append_array(track.warning_regions())
	return regions


func hud() -> Dictionary:
	if boss.phase == boss.Phase.TRANSITION:
		return {"form":"Ⅲ  紧急维护协议", "parts":"", "threat":"",
			"objective":"检修强光 · 清扫者显形" if clock >= 3.8 else "维护系统接管中"}
	if clearing:
		var task := "击败显形的清扫者　剩 %d 台" % pair.living()
		if pair.link.is_displaying():
			task = "击倒一台，切断电场" if not pair.link.locked else "离开红圈，或击倒任意一台"
		return {"form":"Ⅲ  强光反击", "parts":"抢修前  %.1f 秒" % clear_left,
			"objective":task, "threat":pair.link.prompt(),
			"progress":clear_left / CLEAR_SECONDS}
	if deployment < 1.0:
		return {"form":"Ⅲ  紧急抢修", "parts":"", "threat":"", "objective":"维修臂展开中"}
	var goal := "寻找亮起的金锁"
	var names := PackedStringArray()
	if pair.link.is_displaying():
		names.append(pair.link.prompt())
	var parts := PackedStringArray()
	var mask := 0
	var target := -1
	for i in 2:
		var side := sides[i]
		if side.revived:
			mask |= 1 << i
		var status := "%d/%d" % [side.hp, B.RELAY_HP]
		if side.state == "broken":
			status = "断电"
		elif side.state == "repair" and not _counter_open():
			target = i
			status = "锁%d  %.1fs" % [side.seal, REPAIR - side.age]
		elif side.state == "repair":
			status = "暂停"
		elif side.state == "open":
			target = i
			status = "%d格  %.1fs" % [side.hp, minf(_window(side), SHUTTER + _window(side) - side.age)]
		parts.append(("左 " if i == 0 else "右 ") + status)
		if tracks[i].name_id != &"":
			names.append(TRACK.LABEL[tracks[i].name_id])
	var title: String = ["Ⅲ  紧急抢修", "Ⅲ  左掌重启", "Ⅲ  右炮重启", "Ⅲ  双臂复机"][mask]
	if mask:
		goal = "躲开合击，等过热开盖" if mask == 3 else "躲避攻击，等过热开盖"
	if target >= 0:
		var location := "左侧" if target == 0 else "右侧"
		goal = "击破%s金锁，阻止复机" % location
		if _counter_open():
			goal = "%s开盖中" % location if sides[target].age < SHUTTER else "反击 · 攻击%s控制器" % location
	if laser.is_displaying():
		names.append("横移躲激光" if laser.locked else "激光跟踪")
	return {"form":title, "parts":"    ".join(parts), "objective":goal, "threat":"  +  ".join(names),
		"progress":float(boss.health - B.OVERLOAD_AT) / (2 * B.RELAY_HP)}


func _draw_reveal() -> void:
	if clock < 3.2 or clock >= 4.5:
		return
	if clock < 3.8:
		for i in 2:
			var unit := pair.units[i]
			var sprite: Sprite2D = unit.get_node("BodySprite")
			var eyes := sprite.to_global(sprite.offset + Vector2(74 if sprite.flip_h else 54, 59))
			var light := smoothstep(3.2 + i * 0.065, 3.40, clock) * (1.0 - smoothstep(3.64, 3.8, clock))
			for dx in [-6, 6]:
				var eye := eyes + Vector2(dx, 0)
				_screen.draw_circle(eye, 18.0, Color(1, 0.02, 0.01, light * 0.15))
				_screen.draw_rect(Rect2(eye - Vector2(5, 4), Vector2(10, 8)), Color(1, 0.05, 0.03, light))
				_screen.draw_rect(Rect2(eye - Vector2(3, 2), Vector2(6, 4)), Color(1, 0.82, 0.55, light))
	var beam := smoothstep(3.52, 3.8, clock) * (1.0 - smoothstep(3.96, 4.48, clock))
	if beam <= 0.0:
		return
	for i in 2:
		var at: Vector2 = pair.units[i].global_position
		var start := art.lamp_world(i)
		var width := 158 * beam
		var offset := Vector2(width, 0)
		_screen.draw_colored_polygon(PackedVector2Array([start-Vector2(12,0),start+Vector2(12,0),at+offset,at-offset]),
			Color(0.69, 0.87, 1, 0.27 * beam))
		_screen.draw_set_transform(at, 0.0, Vector2(1,0.46))
		_screen.draw_circle(Vector2.ZERO, width, Color(0.77, 0.94, 1, 0.34 * beam))
		_screen.draw_arc(Vector2.ZERO, width, 0, TAU, 52, Color(0.72,0.97,1,beam), 4)
		_screen.draw_set_transform(Vector2.ZERO)
	var flash := smoothstep(3.72, 3.8, clock) * (1.0 - smoothstep(3.8, 4.07, clock))
	_screen.draw_rect(Rect2(-3500,-2900,9200,7000),Color(0.81,0.93,1.0,0.13*flash))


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
