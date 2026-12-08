extends Node2D
## Frame-sampled Valve2 intake dressing. Positions and momentum are world-space.
## setup() accepts {intake: Vector2, deck: Node2D, piles: Array[Dictionary]}.
## Queue piece_entered() before sample() to stamp contacts on the rendered frame.

signal pressure_released(at: Vector2, clip_time: float)

const INTAKE_END := 5.0
const RELEASE_LIFE := 0.31
const MAX_ACTIVE_CONTACTS := 12
const DUST_EDGE := Color("#4e3b36")
const DUST_ASH := Color("#ad8a74")
const DUST_WARM := Color("#d3ae8a")
const SMOKE := Color("#8c7367")
const COPPER := Color("#b7653c")
const FIRE_GOLD := Color("#efa560")
const HOT_TIP := Color("#ffd69a")

var _room: Node2D
var _intake := Vector2.ZERO
var _deck_axis := Vector2.RIGHT
var _streams: Array[Dictionary] = []
var _pending: Array[Dictionary] = []
var _contacts: Array[Dictionary] = []
var _time := 0.0
var _latest_contact := -INF
var _latest_direction := Vector2.RIGHT
var _release_at := INF
var _release_sent := false
var _serial := 0
var _expected_contacts := 0
var _received_contacts := 0


func setup(context: Dictionary) -> void:
	_intake = context["intake"]
	_room = context.get("room") as Node2D
	var deck := context.get("deck") as Node2D
	_deck_axis = deck.global_transform.x.normalized() if is_instance_valid(deck) else Vector2.RIGHT
	_streams.clear()
	_reset_contacts()
	var piles: Variant = context.get("piles", [])
	_expected_contacts = int(context.get("piece_count", piles.size() * 7))
	if piles is Array or piles is PackedVector2Array:
		for record in piles:
			if record is Dictionary and record.get("at") is Vector2:
				_add_stream(record.at)
			elif record is Vector2:
				_add_stream(record)
	queue_redraw()


func reset() -> void:
	_streams.clear()
	_expected_contacts = 0
	_reset_contacts()
	_room = null
	queue_redraw()


func _add_stream(at: Vector2) -> void:
	if at.distance_squared_to(_intake) < 20.0 * 20.0:
		return
	var toward := at.direction_to(_intake)
	_streams.append({
		"at": at,
		"toward": toward,
		"across": toward.orthogonal(),
		"length": at.distance_to(_intake),
		"seed": float(_streams.size()) * 0.788 + 0.64,
	})


func _reset_contacts() -> void:
	_pending.clear()
	_contacts.clear()
	_time = 0.0
	_serial = 0
	_latest_contact = -INF
	_latest_direction = _deck_axis
	_release_at = INF
	_release_sent = false
	_received_contacts = 0


func piece_entered(at: Vector2, inbound: Vector2, mass: float) -> void:
	var direction := inbound.normalized()
	if direction.is_zero_approx():
		direction = at.direction_to(_intake)
	if direction.is_zero_approx():
		direction = _deck_axis
	_pending.append({
		"at": at,
		"direction": direction,
		"mass": clampf(mass, 0.10, 1.0),
	})


func sample(seconds: float) -> void:
	if seconds + 0.0001 < _time:
		_reset_contacts()
	_time = seconds
	for event in _pending:
		event.time = _time
		event.serial = _serial
		_serial += 1
		_received_contacts += 1
		_contacts.append(event)
		_latest_contact = _time
		if event.mass >= 0.65 or _time < 4.55:
			_latest_direction = event.direction
	_pending.clear()
	while _contacts.size() > MAX_ACTIVE_CONTACTS:
		_contacts.pop_front()
	while not _contacts.is_empty() and _time - float(_contacts.front().time) > 0.28:
		_contacts.pop_front()

	if not is_finite(_release_at) and _expected_contacts > 0 and _received_contacts >= _expected_contacts:
		_release_at = _latest_contact + 0.10
	elif not is_finite(_release_at) and _time >= INTAKE_END and _latest_contact >= 4.50:
		_release_at = maxf(_time, _latest_contact + 0.10)
	if not _release_sent and _time + 0.000001 >= _release_at:
		_release_sent = true
		pressure_released.emit(_intake, _release_at)
	queue_redraw()


func _draw() -> void:
	var wind := smoothstep(0.20, 0.80, _time) * (1.0 - smoothstep(4.66, 5.00, _time))
	if wind > 0.016:
		for stream in _streams:
			_draw_dust_track(stream, wind)
	for event in _contacts:
		_draw_contact(event)
	if _time >= _release_at and _time < _release_at + RELEASE_LIFE:
		_draw_pressure_release(_time - _release_at)


func _draw_dust_track(stream: Dictionary, wind: float) -> void:
	var start: Vector2 = stream.at
	var toward: Vector2 = stream.toward
	var across: Vector2 = stream.across
	var length: float = stream.length
	var seed: float = stream.seed
	for lane in 2:
		var side := -1.0 if lane == 0 else 1.0
		var spread := minf(length * 0.15, 30.0) * side
		var offset_start := start + across * spread * 0.29 + Vector2(0.0, 3.0)
		for piece in 3:
			var phase := fposmod(_time * (1.17 + float(lane) * 0.19) + seed
				+ float(lane) * 0.17 + float(piece) * 0.347, 1.0)
			var travel := pow(phase, 1.74)
			var fade_at_edges := smoothstep(0.06, 0.20, phase) * (1.0 - smoothstep(0.93, 1.0, phase))
			var weight := fade_at_edges * wind
			if weight < 0.04:
				continue
			var bend := sin(travel * PI) * spread * (0.43 + 0.14 * sin(seed + float(piece)))
			var at := offset_start.lerp(_intake, travel) + across * bend
			var pos := to_local(at).round()
			var draught := toward.lerp(at.direction_to(_intake), 0.46)
			var length_px := lerpf(4.0, 20.0, phase) * minf(1.0, length / 145.0)
			var trail := at - draught * length_px
			if is_instance_valid(_room) and (_room._cover_blocks(at, _intake) or _room._cover_blocks(trail, at)):
				continue
			var tip := to_local(trail).round()
			# Broken, low streaks read as grit across the metal deck.
			draw_line(tip, pos, Color(DUST_EDGE, weight * 0.62), 1.7)
			var rim := DUST_ASH.lerp(DUST_WARM, smoothstep(0.53, 0.98, phase) * 0.64)
			draw_line(tip.lerp(pos, 0.45), pos, Color(rim, weight * 0.96), 1.25)
			if piece == lane:
				draw_rect(Rect2(pos, Vector2(2, 1)), Color(DUST_WARM, weight * 0.86))
			elif phase < 0.70:
				draw_rect(Rect2(pos + Vector2(0, 1), Vector2(1, 1)), Color(DUST_ASH, weight * 0.58))


func _draw_contact(event: Dictionary) -> void:
	var age := maxf(0.0, _time - float(event.time))
	var mass: float = event.mass
	var life := lerpf(0.085, 0.265, mass)
	if age > life:
		return
	var number: int = event.serial
	var at: Vector2 = event.at
	var travel: Vector2 = event.direction
	var across := travel.orthogonal()
	var strength := lerpf(0.42, 0.98, mass)
	var flash := (1.0 - smoothstep(0.0, lerpf(0.035, 0.075, mass), age)) * strength
	if flash > 0.035:
		var edge := lerpf(1.0, 4.2, mass)
		var point := to_local(at).round()
		draw_line((point - across * edge).round(), (point + across * edge).round(),
			Color(FIRE_GOLD, flash), 1.8 if mass >= 0.65 else 1.0)
		if mass >= 0.62:
			draw_line((point - travel * edge * 0.69).round(),
				(point + travel * edge * 0.62).round(), Color(HOT_TIP, flash), 1.0)
	var count := 2 + roundi(mass * 6.0)
	for index in count:
		var seed := float(number * 9 + index)
		var side := -1.0 if (index + number) % 2 == 0 else 1.0
		var push := 18.0 + _unit(seed + 11.0) * 26.0
		var scatter := 29.0 + _unit(seed + 3.0) * 145.0 * mass
		var velocity := -travel * push + across * side * scatter
		var point := to_local(at + velocity * age + Vector2(0.0, 102.0 * age * age)).round()
		var trail := to_local(at + velocity * maxf(0.0, age - 0.034)
			+ Vector2(0.0, 102.0 * pow(maxf(0.0, age - 0.034), 2.0))).round()
		var fading := (1.0 - smoothstep(life * 0.30, life, age)) * strength
		var heat := 1.0 - smoothstep(0.016, life * 0.62, age)
		var color := COPPER.lerp(FIRE_GOLD if index % 3 != 1 else HOT_TIP, heat)
		draw_line(trail, point, Color(color, fading), 1.3 if mass >= 0.8 else 1.0)
		if mass >= 0.58 and index % 3 == 0:
			draw_rect(Rect2(point, Vector2(2, 1)), Color(color, fading))


func _draw_pressure_release(age: float) -> void:
	var p := clampf(age / RELEASE_LIFE, 0.0, 1.0)
	var fade := (1.0 - smoothstep(0.22, 1.0, p)) * (0.57 + 0.43 * smoothstep(0.0, 0.10, p))
	var out := -_latest_direction
	var across := out.orthogonal()
	var push := smoothstep(0.0, 0.89, p)
	for index in 8:
		var seed := float(index + 101)
		var side := _unit(seed + 5.0) - 0.5
		var drift := lerpf(12.0, 43.0, _unit(seed + 8.0)) * push
		var lift := lerpf(2.0, 11.0, _unit(seed + 4.0)) * push
		var at := _intake + out * drift + across * side * (7.0 + 9.0 * push) - Vector2(0.0, lift)
		var pos := to_local(at).round()
		var width := 2.0 + floorf(_unit(seed + 3.0) * 4.0)
		var opacity := fade * (0.51 + 0.37 * _unit(seed + 12.0))
		var tone := SMOKE.lerp(DUST_WARM, _unit(seed + 16.0) * 0.66)
		draw_rect(Rect2(pos, Vector2(width, 2.0)), Color(tone, opacity))
		if index % 2 == 0:
			draw_rect(Rect2(pos + Vector2(2.0, -1.0), Vector2(width - 1.0, 1.0)),
				Color(DUST_ASH, opacity * 0.79))
	for index in 4:
		var side := float(index) - 1.5
		var at := _intake + out * p * 23.0 + across * side * (1.8 + p * 3.0)
		var trail := at - out * minf(7.0, p * 20.0)
		draw_line(to_local(trail).round(), to_local(at).round(),
			Color(DUST_WARM, fade * (1.0 - p) * 0.66), 1.0)


func _unit(value: float) -> float:
	return fposmod(sin(value * 91.423 + 8.17) * 47612.362, 1.0)
