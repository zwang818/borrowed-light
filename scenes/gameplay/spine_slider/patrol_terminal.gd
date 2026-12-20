extends Node2D
## Child of MaintenanceDialog. The circuit owns all decisions, including the hold threshold.
## Artwork is authored at half the dialog's design size. Odd anchor coordinates stay exact.

const CASE := preload("res://assets/sprites/interactables/circuit/patrol_case.png")
const PARTS := preload("res://assets/sprites/interactables/circuit/patrol_parts.png")
const ARC := preload("res://power_calibrator/vfx/electric_arc.png")
const SPARKS := preload("res://power_calibrator/vfx/copper_sparks.png")
# PixelFX impacts/borrowed-light-pulse-wall, see the adjacent NOTICE.md and MIT LICENSE.
const IMPACT := preload("res://tests/manual/b_combat/pulse_vfx/art/borrowed-light-pulse-wall.png")

const PRESS := preload("res://assets/audio/mechanicals/disconnect_contact.wav")
const SEAT := preload("res://assets/audio/mechanicals/01_connector_seat.wav")
const LATCH := preload("res://assets/audio/mechanicals/08_duct_latch.wav")
const MOTOR := preload("res://assets/audio/mechanicals/07_duct_slide.wav")
const CURRENT := preload("res://assets/audio/mechanicals/06_terminal_power.wav")
const FAULT := preload("res://assets/audio/mechanicals/03_welder_pulse.wav")
const COMPLETE := preload("res://assets/audio/mechanicals/10_arm_assembly_complete.wav")

const FPS := 24.0
const OFF := -2.0
const REPLAY_AT := 11.0 / FPS
const RELAY_AT := REPLAY_AT + 0.60
const SWEEP_DURATION := 0.42
const MINT := Color("83ffba")
const HOT := Color("e1fff0")
const RED := Color("ef574c")

@onready var panel = get_parent()
var starts: Array[float] = [] # One timestamp per accepted edge. Rapid input may overlap several.
var hover := -1
var hover_at := OFF
var fault_at := OFF
var locked_at := OFF
var voices: Array[AudioStreamPlayer] = []
var motor := AudioStreamPlayer.new()

func _ready() -> void:
	texture_filter = TEXTURE_FILTER_NEAREST
	for i in 8:
		var player := AudioStreamPlayer.new()
		voices.append(player)
		add_child(player)
	add_child(motor)
	motor.stream = MOTOR
	motor.volume_db = -13
	motor.pitch_scale = 1.68

func _play(stream: AudioStream, volume: float, pitch := 1.0) -> void:
	# Several contacts crossed on the same tick use one shared sound.
	for voice in voices:
		if voice.playing and voice.stream == stream and voice.get_playback_position() < 0.02:
			return
	for voice in voices:
		if not voice.playing:
			voice.stream = stream
			voice.volume_db = volume
			voice.pitch_scale = pitch
			voice.play()
			return

func settle() -> void:
	# Undo, restore and reopen only display the retained prefix. No delayed latch can survive.
	motor.stop()
	for voice in voices:
		voice.stop()
	starts.resize(panel.step)
	starts.fill(OFF)
	hover = -1
	locked_at = OFF
	fault_at = OFF
	queue_redraw()

func activate() -> void:
	_play(CURRENT, -7)

func reverse(pitch: float) -> void:
	settle()
	if panel.visible:
		_play(LATCH, -14, pitch)

func point_at(index: int) -> void:
	if hover != index:
		hover = index
		hover_at = panel.clock

func engage() -> void:
	starts.append(panel.clock)
	_play(PRESS, -9, 1.0 + panel.step * 0.035)

func short_circuit() -> void:
	fault_at = panel.clock
	_play(LATCH, -13, 0.61)
	_play(FAULT, -9, 1.38)

func calibrate() -> void:
	locked_at = panel.clock
	motor.stop()
	_play(SEAT, -7)
	_play(CURRENT, -13, 1.45)

func _crossed(elapsed: float, at: float, delta: float) -> bool:
	return elapsed >= at and elapsed - delta < at

func advance(delta: float) -> void:
	if panel.holding and panel.charge > 0 and panel.charge <= delta:
		_play(PRESS, -11, 0.90)
	var turning: bool = panel._calibrating() and panel.holding and panel.charge >= 0.15
	if turning and not motor.playing:
		motor.play()
	elif not turning:
		motor.stop()
	for t in starts:
		var age: float = panel.clock - t
		if _crossed(age, 2.0 / FPS, delta):
			_play(CURRENT, -16, 1.32)
		if _crossed(age, 8.0 / FPS, delta):
			_play(LATCH, -13, 1.15)
	if panel.success > 0:
		var age: float = panel.clock - starts.back()
		if _crossed(age, REPLAY_AT, delta):
			_play(CURRENT, -11, 0.86)
		if _crossed(age, RELAY_AT, delta):
			_play(SEAT, -9, 0.91)
			_play(COMPLETE, -9)
	queue_redraw()

func _point(i: int) -> Vector2:
	return panel._point(i) * 0.5

func _region(p: Vector2, rect: Rect2, tint := Color.WHITE) -> void:
	draw_texture_rect_region(PARTS, Rect2(p - rect.size * 0.5, rect.size), rect, tint)

func _part(p: Vector2, column: int, row := 0, strength := 1.0) -> void:
	_region(p, Rect2(column * 64, row * 64, 64, 64), Color(Color.WHITE, strength))

func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * 2.0)
	draw_texture(CASE, Vector2.ZERO)
	var finish: float = panel.clock - starts.back() if panel.success > 0 else OFF
	_draw_relay(finish)
	_draw_keys()
	for i in 9:
		if i % 3 != 2: _region((_point(i) + _point(i + 1)) / 2, Rect2(444, 320, 103, 16))
		if i < 6: _region((_point(i) + _point(i + 3)) / 2, Rect2(558, 320, 16, 73))
	for i in starts.size():
		_draw_edge(i, finish)
	if panel.warning > 0:
		_trace(_point(panel.route[panel.step]), _point(panel.wrong), 0, 1, RED)
	for i in 9:
		_draw_contact(i)
	if panel.warning > 0:
		_draw_fault(_point(panel.wrong))
	var arc_frame := floori((panel.clock - locked_at) * FPS)
	if arc_frame >= 0 and arc_frame < 4:
		var anchor := _point(4)
		draw_texture_rect_region(ARC, Rect2(anchor - Vector2(32, 27), Vector2(64, 54)),
			Rect2(arc_frame * 64, 0, 64, 54))

func _draw_relay(finish: float) -> void:
	var lit := finish >= RELAY_AT
	var fault: bool = panel.warning > 0 and int(panel.warning * 10.0) % 2 == 0
	var state := 2 if fault else (1 if lit else 0)
	var push := smoothstep(RELAY_AT - 0.12, RELAY_AT, finish)
	for x in [122, 338]:
		_part(Vector2(x, 32), state, 4)
	for x in [19, 441]:
		_part(Vector2(x, 201 + roundf(push * 6)), 12 + state, 4)
	_part(Vector2(230, 79 + roundf(push * 7)), 8 + state, 4)
	var needle: float = panel.charge / panel.HOLD
	_part(Vector2(230, 332), roundi(needle * 15), 3)
	for i in 7:
		if finish >= REPLAY_AT + 0.26 + i * 0.039:
			_part(Vector2(395, 127 + i * 26), 5, 4)
		elif fault:
			_part(Vector2(395, 127 + i * 26), 6, 4)

func _draw_keys() -> void:
	for i in panel.buttons.size():
		var button: Button = panel.buttons[i]
		var mode := button.get_draw_mode()
		if mode == BaseButton.DRAW_HOVER_PRESSED:
			mode = BaseButton.DRAW_PRESSED
		var p := button.get_rect().get_center() * 0.5
		if i == 0:
			_region(p, Rect2(74 * mode, 361, 74, 30))
		else:
			_region(p, Rect2(110 * mode, 320, 110, 40))

# The conductor is under the contacts. Clip the visible pulse to its two ends.
func _trace(a: Vector2, b: Vector2, head: float, tail: float, tint: Color) -> void:
	if head >= tail: return
	var p := a.lerp(b, clampf(head, 0.0, 1.0))
	var q := a.lerp(b, clampf(tail, 0.0, 1.0))
	if p == q: return
	var axis := Vector2.RIGHT if a.x == b.x else Vector2.DOWN
	var span := Rect2(p.min(q), (p - q).abs())
	draw_rect(Rect2(span.position - axis * 2, span.size + axis * 4), Color(tint, 0.40))
	draw_rect(Rect2(span.position - axis, span.size + axis * 2), tint)

func _draw_edge(i: int, finish: float) -> void:
	var a := _point(panel.route[i])
	var b := _point(panel.route[i + 1])
	var frame: float = (panel.clock - starts[i]) * FPS
	if frame < 2: return
	var reached := clampf((frame - 2) * 0.2, 0, 1)
	var replay := finish >= REPLAY_AT + i * 0.031
	var tint := MINT if replay or frame < 11 else Color("43d699")
	_trace(a, b, 0, reached, tint)
	if frame < 8:
		_trace(a, b, reached - 0.23, reached, HOT)
	if finish >= RELAY_AT:
		var pulse := (finish - RELAY_AT) / SWEEP_DURATION * starts.size() - i
		_trace(a, b, pulse - 0.86, pulse, HOT)

func _adjacent(i: int, current: int) -> bool:
	return absi(i % 3 - current % 3) + absi(i / 3 - current / 3) == 1

func _draw_contact(i: int) -> void:
	var p := _point(i)
	var current: int = panel.route[panel.step]
	var index: int = panel.route.find(i)
	var enabled: bool = index >= 0 and index <= panel.step
	var failed: bool = panel.warning > 0 and panel.wrong == i
	var pointing: bool = hover == i and panel.success <= 0 and not failed
	var press: float = panel.clock - starts[index] if index >= 0 and index < starts.size() else 2.0
	var arrival: float = (panel.clock - starts[index - 1]) * FPS if enabled and index > 0 else 12.0
	var is_start: bool = i == 0 and panel.step == 0
	var seated := enabled and arrival >= 8.0
	var active := seated and not is_start
	_part(p, 1 if i == 4 else 0)
	if pointing:
		_part(p, 14 if i == 4 else 10, 0, 0.54 + 0.46 * maxf(0, 1 - (panel.clock - hover_at) * 3))
	var offset := -1.0 if pointing else 0.0
	if press < 2.0 / FPS: offset += 2
	if failed:
		var jump: float = panel.clock - fault_at
		offset += 3.0 if jump < 0.08 else minf(0, (jump - 0.26) * 25)
	if i == 4:
		_draw_clutch(p, offset)
	else:
		offset -= clampf(10 - arrival, 0, 2) if active else 3.0
		var plunger := 5 if failed else (4 if is_start else (3 if active else 2))
		_part(p + Vector2(0, roundf(offset)), plunger)
		if active and arrival >= 10: _part(p, 8)
		if not enabled and _adjacent(i, current) and not panel._calibrating():
			_part(p, 11, 0, 0.74 + sin(panel.clock * 5.5) * 0.2)
	if not failed and panel.success <= 0 and i == current and not panel._calibrating():
		_part(p, 7, 0, 0.84 + sin(panel.clock * 6.0) * 0.16)
	if active and arrival < 12: _part(p, 15)
	if panel.success > 0 and enabled:
		var pulse: float = (panel.clock - starts.back() - RELAY_AT) / SWEEP_DURATION * starts.size()
		if absf(pulse - index) < 0.75 or (i == 0 and absf(pulse - starts.size()) < 0.75):
			_part(p, 15)

func _draw_clutch(p: Vector2, offset: float) -> void:
	var held: float = panel.charge
	var on: bool = held >= panel.HOLD
	var angle := smoothstep(0.15, 0.45, held)
	_part(p, roundi(angle * 8), 1)
	_part(p, 9 + roundi(smoothstep(0.0, 0.15, held) * 5), 1)
	if panel._calibrating(): _part(p, 13)
	if held > 0.15:
		_part(p, clampi(ceili(angle * 16) - 1, 0, 15), 2)
	var center := p + Vector2(0, roundf(offset))
	var alignment := smoothstep(0.45, panel.HOLD, held)
	_part(center, 6)
	_region(center, Rect2(roundi(alignment * 5) * 64, 392, 48, 48))
	if held > 0.45:
		_part(center, 12, 0, 1.0 if on else alignment)

func _draw_fault(p: Vector2) -> void:
	_part(p, 9, 0, 0.80 + sin(panel.warning * 35.0) * 0.2)
	var elapsed: float = panel.clock - fault_at
	var frame := floori(elapsed * 24.0)
	if frame >= 0 and frame < 6:
		draw_texture_rect_region(SPARKS, Rect2(p - Vector2(32, 21), Vector2(64, 68)),
			Rect2(frame % 3 * 64, frame / 3 * 68, 64, 68))
	frame = floori(elapsed * 30.0)
	if frame >= 0 and frame < 10:
		draw_texture_rect_region(IMPACT, Rect2(p - Vector2(35, 21), Vector2(52, 42)),
			Rect2(frame % 3 * 52, frame / 3 * 42, 52, 42))
