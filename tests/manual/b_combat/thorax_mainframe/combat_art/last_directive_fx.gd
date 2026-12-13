extends Node2D
## The final directive's emitters use actual rig sockets and the same shot
## plan as the hit test. All particles advance on the arena physics clock.
const PH := preload("../four_phase/encounter.gd").Phase
const B := preload("../four_phase/balance.gd")
const SHEET := "last_directive/particles"
const VOICE := preload("atlas/last_directive/shutdown_zh.wav")
const INK := Color("0a0e1c")
const COPPER := Color("96532c")
const GOLD := Color("ffcc5e")
const WHITE := Color("fff3c4")

var boss
var bank
var _voice := AudioStreamPlayer.new()
var _bursts: Array[Dictionary] = []
var _clock := 0.0


func setup(host: Node2D) -> void:
	name = "LastDirectiveFX"
	boss = host.boss
	bank = host.bank
	z_as_relative = false
	z_index = 8
	material = bank.unlit
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_voice)
	_voice.stream = VOICE
	_voice.volume_db = -6.0
	reset()


func reset() -> void:
	_bursts.clear()
	_clock = 0.0
	_voice.stop()
	hide()


func _emit(clip: String, point: Vector2, size := 1.0, angle := 0.0) -> void:
	var rec: Dictionary = bank.records[SHEET].clips[clip]
	_bursts.append({"id":clip, "at":point, "size":size, "angle":angle, "born":_clock,
		"end":_clock + float(rec.count) / float(rec.fps)})


func step(delta: float, before: float) -> void:
	if boss.form != boss.Form.OVERLOAD or boss.phase in [PH.STANDBY, PH.PLAYER_DOWN, PH.STOPPED]:
		if visible:
			reset()
		return
	show()
	_clock += delta
	for i in range(_bursts.size() - 1, -1, -1):
		if _clock >= _bursts[i].end:
			_bursts.remove_at(i)
	var t: float = boss.elapsed
	var core: Vector2 = boss.room.core_marker.global_position
	match boss.phase:
		PH.TRANSITION:
			_transfer(before, t)
		PH.UNLOCK:
			if before < 0.0:
				_emit("counter", boss.gate_focus_position(), 2.20)
				_emit("sparks", boss.gate_focus_position(), 1.40)
		PH.LOCKED:
			if before < 0.0:
				_charge_sockets()
		PH.STRIKE:
			_fire(before, t)
		PH.OPENING:
			if before < 0.0:
				for side: int in [-1, 1]:
					_emit("vent", core + Vector2(101 * side, -32), 1.72, side * 0.78)
		PH.SHUTDOWN:
			if before < 0.0:
				_emit("arc", core, 2.85)
			if before < 1.61 and t >= 1.61:
				_emit("sparks", boss.rig.anchor(&"lens"), 2.3)
	queue_redraw()


func _transfer(before: float, t: float) -> void:
	var rig = boss.rig
	if before < 0.0 and DisplayServer.get_name() != "headless":
		_voice.play()
	for i in 2:
		var side := i * 2 - 1
		var lane: Dictionary = boss.service.sides[i]
		var pad: Vector2 = (boss.room.left_seat if i == 0 else boss.room.right_seat).global_position
		var shoulder: Vector2 = rig.anchor(&"left_shoulder" if i == 0 else &"right_shoulder")
		var landing := 1.04 if i == 0 else 1.20
		if before < 0.08 + i * 0.16 and t >= 0.08 + i * 0.16:
			_emit("arc", lane.controller, 2.22)
		if lane.lift > 0.05 and before < landing and t >= landing:
			_emit("impact", pad, 3.15)
			_emit("sparks", pad + Vector2(side * 96, -39), 1.60)
		if before < 1.20 + i * 0.18 and t >= 1.20 + i * 0.18:
			_emit("arc", shoulder, 2.36)
		for n in 3:
			var fuse := 2.0 + (n * 2 + i) * 0.061
			if before < fuse and t >= fuse:
				_emit("sparks", boss.service.art.lamp_world(i, n), 1.75)
		var break_at := 3.20 + 0.07 * i
		if before < break_at and t >= break_at:
			_emit("vent", shoulder, 2.40, side * 0.63)
			_emit("sparks", shoulder + Vector2(side * 72, -54), 2.07)
		if before < B.CARRIAGE_LOCK and t >= B.CARRIAGE_LOCK:
			_emit("sparks", boss.room.core_marker.global_position + Vector2(106 * side, 25), 1.26)
	if before < 2.65 and t >= 2.65:
		_emit("arc", rig.anchor(&"lens"), 1.18)
	if before < 3.20 and t >= 3.20:
		boss.effects.sound(&"burst", 1.12, -13.0)
		boss.room.request_shake(3.8, 0.16)
	if before < 3.31 and t >= 3.31:
		_emit("charge", rig.anchor(&"head_muzzle"), 1.75)


func _charge_sockets() -> void:
	match boss.attack_name:
		&"eyes":
			for i in 2:
				_emit("charge", boss.rig.anchor(&"eye", i), 0.94)
		&"cannon", &"head_fan":
			_emit("charge", boss.rig.anchor(&"head_muzzle"), 2.15)


func _fire(before: float, t: float) -> void:
	var plan = boss.attacks
	if boss.attack_name == &"rows":
		for stripe in plan.slices:
			if before >= stripe.start or t < stripe.start:
				continue
			var region: PackedVector2Array = stripe.polygon
			var bounds := Rect2(region[0], Vector2.ZERO)
			for v in region:
				bounds = bounds.expand(v)
			for i in 8:
				var nozzle := bounds.position + Vector2((i + 0.5) * bounds.size.x / 8.0, bounds.size.y * 0.79)
				_emit("sparks", nozzle, 1.18, 0.0)
		return
	if before >= 0.0:
		return
	match boss.attack_name:
		&"head_fan", &"eyes":
			for i in plan._ends.size():
				var start: Vector2 = plan._lines[i]
				var end: Vector2 = plan._ends[i]
				_emit("muzzle", start, 1.36, start.angle_to_point(end))
				if boss.attack_name == &"eyes":
					# The collision ray extends one half-width beyond the edge.
					_emit("sparks", end.move_toward(start, B.EYE_WIDTH), 1.2)
		&"cannon":
			_emit("muzzle", plan.source, 2.35, plan.source.angle_to_point(plan.target))
			_emit("impact", plan.target, 3.05)
			_emit("sparks", plan.target, 1.95)


func _draw() -> void:
	if not visible or boss.form != boss.Form.OVERLOAD:
		return
	var phase: int = boss.phase
	if phase in [PH.DOCK, PH.FOCUS, PH.UNLOCK, PH.FOCUS_MISSED]:
		_gate_focus()
	if phase != PH.TRANSITION or boss.elapsed >= 3.10:
		_eyes()
	for b in _bursts:
		bank.stamp(self, SHEET, b.id, b.at, _clock - b.born, b.size, b.angle)


func _eyes() -> void:
	var intensity := 1.0
	if boss.phase == PH.TRANSITION:
		intensity = smoothstep(3.10, 3.30, boss.elapsed)
	elif boss.phase == PH.SHUTDOWN:
		intensity = 1.0 - smoothstep(0.3, 1.62, boss.elapsed)
	if intensity < 0.01:
		return
	for i in 2:
		var at: Vector2 = boss.rig.anchor(&"eye", i)
		var red := Color("ff381b", intensity * 0.76)
		bank.halo(self, at, Vector2(75, 52), red)
		draw_set_transform(at, boss.rig._head.global_rotation)
		draw_rect(Rect2(-22, -9, 44, 18), Color("ca2819", intensity))
		draw_rect(Rect2(-19, -6, 38, 12), Color("ff6330", intensity))
		draw_rect(Rect2(-15, -3, 30, 6), Color("ffde95", intensity))
		draw_set_transform(Vector2.ZERO)


func _gate_focus() -> void:
	# A pair of conductors feeds the lens from the two sides of the original
	# door ring. The center of the light and its hurtbox use the same carriage.
	var at: Vector2 = boss.core.global_position
	var socket: Vector2 = boss.gate_focus_position()
	var lit: bool = boss.phase == PH.FOCUS
	var tripped: bool = boss.phase == PH.UNLOCK
	var progress: float = clampf(boss.elapsed / boss.duration, 0.0, 1.0)
	var strength := 1.0
	if not lit:
		strength = smoothstep(0.0, 1.0, progress) if boss.phase == PH.DOCK else 1.0 - smoothstep(0.0, 0.85, progress)
	if strength <= 0.0:
		return
	var tone := Color("8bfff1") if tripped else GOLD
	var pulse := 0.5 + 0.5 * sin(_clock * 9.0)
	var ink := Color(INK, strength)
	for side: int in [-1, 1]:
		var wire := PackedVector2Array([socket + Vector2(side * 205, -160),
			socket + Vector2(side * 145, -160), socket + Vector2(side * 56, -71), at + Vector2(side * 29, -31)])
		draw_polyline(wire, ink, 13.0)
		draw_polyline(wire, Color(COPPER, strength), 8.0)
		draw_polyline(wire, Color(tone, strength * 0.85), 3.0)
		var travel := fposmod(_clock * 1.45, 1.0)
		var spark := wire[1].lerp(wire[2], 1.0 - travel if tripped else travel).round()
		bank.halo(self, spark, Vector2(31, 31), Color(tone, strength * 0.83))
		draw_rect(Rect2(spark - Vector2(4, 4), Vector2(8, 8)), Color(WHITE, strength))
	# Recessed glass with a brass collar. Only the live aperture gets a
	# white center, four inward chevrons and an expiring ring.
	var radius: float = B.FOCUS_RADIUS
	draw_circle(at, radius + 6.0, ink)
	draw_circle(at, radius + 2.0, Color(COPPER, strength))
	draw_circle(at, radius - 4.0, ink)
	draw_circle(at, radius - 10.0, Color("674125", strength))
	if not lit:
		draw_arc(at, radius, 0.0, TAU, 32, Color(tone, strength), 3.0)
		return
	bank.halo(self, at, Vector2.ONE * (104.0 + 18.0 * pulse), Color(1.0, 0.59, 0.14, 0.66))
	draw_circle(at, 24.0, Color("ffa327"))
	draw_circle(at, 17.0 + 3.0 * pulse, WHITE)
	draw_arc(at, radius, -PI * 0.5, TAU * (1.0 - progress) - PI * 0.5, 48, WHITE, 5.0)
	for i in 4:
		var axis := Vector2.RIGHT.rotated(PI * 0.5 * i)
		var cross := axis.orthogonal() * 12.0
		var tip := (at + axis * (54.0 + roundf(7.0 * pulse))).round()
		var bracket := PackedVector2Array([tip + axis * 13.0 - cross, tip, tip + axis * 13.0 + cross])
		draw_polyline(bracket, INK, 11.0)
		draw_polyline(bracket, GOLD, 6.0)
