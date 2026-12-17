extends "res://scenes/gameplay/thorax_puzzle_panel.gd"
## Signal order: committed at the relay event, then solved after the two shutters close.
## This device has no access to life, world lighting or the chamber state.

const ROOT := "res://core_synchronizer/"
const AUDIO := "res://assets/audio/mechanicals/"
const FONT := preload("res://assets/fonts/lxgw_wenkai.ttf")
const SIDES := ["left", "right"]
const SFX := {
	"unbolt": ["03_bulkhead_unlock", 1.31, -16],
	"rail": ["07_duct_slide", 1.39, -17],
	"join": ["01_connector_seat", 1.24, -17],
	"stop": ["08_duct_latch", 1.14, -13],
	"left_pulse": ["06_terminal_power", 1.32, -17],
	"right_pulse": ["06_terminal_power", 0.93, -18],
	"drive": ["04_compressor_spinup", 1.15, -22],
	"ready": ["01_servo_warning", 1.58, -22],
	"clutch": ["08_duct_latch", 1.26, -13],
	"pulse": ["03_welder_pulse", 1.53, -18],
	"conduct": ["06_terminal_power", 1.53, -21],
	"lamp": ["01_connector_seat", 1.46, -14],
	"slip": ["scatter_dry_fire", 0.91, -10],
	"resonate": ["10_arm_assembly_complete", 1.24, -14],
	"valve": ["02_gripper_extend", 1.34, -19],
	"relay": ["disconnect_contact", 1.36, -18],
	"measure": ["06_terminal_power", 1.14, -19],
	"transfer": ["02_shell_hit", 0.91, -13],
	"brownout": ["disconnect_chassis", 0.82, -10],
	"shut": ["08_duct_latch", 0.82, -11]
}

signal attempted(round_number: int, success: bool)
signal cue(key: StringName, frame: int)

var show_labels := true
var phase := &"hidden"
var stage := 0
var logic := preload("sync_logic.gd").new()
var _frame := 0
var _age := 0.0
var _elapsed := 0.0
var _clips: Dictionary
var _mount: Dictionary
var _sheets := {}
var _start_angle: Vector2
var _next_angle: Vector2
var _missed := [false, false]
var _ready_lit := false
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _drive: AudioStreamPlayer


func _ready() -> void:
	super._ready()
	board.draw.connect(_paint)
	closed.connect(_silence)
	set_physics_process(false)
	if get_tree().current_scene == self:
		present()


func _load_parts() -> void:
	if not _clips.is_empty():
		return
	var table: Dictionary = (load(ROOT + "frames.json") as JSON).data
	_mount = (load(ROOT + table.anchors) as JSON).data
	_clips = table.clips
	logic.configure(table.timing)
	for key in _clips:
		_sheets[key] = load(ROOT + _clips[key].path)
	for i in 6:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
	_drive = AudioStreamPlayer.new()
	_drive.volume_db = -34
	_drive.pitch_scale = 0.71
	_drive.stream = load(AUDIO + "07_duct_slide.wav")
	_drive.finished.connect(_repeat_drive)
	add_child(_drive)


func present() -> void:
	if not _open():
		return
	_load_parts()
	stage = 0
	logic.start_round(0)
	_elapsed = 0.0
	_next_voice = 0
	_ready_lit = false
	set_physics_process(true)
	_begin(&"sync_open")


func reset() -> void:
	super.reset()
	stage = 0


func _silence(_success: bool) -> void:
	phase = &"hidden"
	_frame = 0
	set_physics_process(false)
	for voice in _voices:
		voice.stop()
	if is_instance_valid(_drive):
		_drive.stop()


func _exit_tree() -> void:
	for voice in _voices:
		if is_instance_valid(voice):
			voice.stop()
			voice.stream = null
	if is_instance_valid(_drive):
		_drive.stop()
		_drive.stream = null


func _repeat_drive() -> void:
	if visible and phase == &"core_idle":
		_drive.play()


func phase_frame() -> int:
	return _frame


func phase_gap() -> float:
	return absf(rad_to_deg(angle_difference(_bearing(0), _bearing(1))))


func window_seconds() -> float:
	return logic.window_seconds() if visible else 0.0


func can_sync() -> bool:
	return visible and phase == &"core_idle" and logic.aligned()


func _slot() -> int:
	# Compatibility with the former three-row timing probes.
	return [2, 5, 3][logic.round_index] if can_sync() else -1


func _input(event: InputEvent) -> void:
	if not visible:
		if get_tree().current_scene == self and event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_R, KEY_E, KEY_SPACE]:
			reset()
			present()
		return
	if event.is_echo():
		return
	if event.is_action_pressed(&"pause") or event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		dismiss()
		return
	var click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
	var key: bool = event is InputEventKey and event.pressed and (event.keycode in [KEY_SPACE, KEY_E] or event.physical_keycode in [KEY_SPACE, KEY_E])
	if click or key or event.is_action_pressed(&"interact"):
		get_viewport().set_input_as_handled()
		if phase == &"core_idle":
			_attempt()


func _attempt() -> void:
	var ok := can_sync()
	var turn := stage + 1
	_drive.stop()
	_start_angle = logic.angle
	if ok:
		stage += 1
		if stage < 3:
			var next := preload("sync_logic.gd").new()
			next.configure(logic.timing)
			next.start_round(stage)
			_next_angle = next.angle
		else:
			_next_angle = Vector2.ZERO
		_begin(&"sync_success")
	else:
		_missed = [not logic.in_slot(0), not logic.in_slot(1)]
		logic.misses += 1
		_begin(&"sync_fail")
	attempted.emit(turn, ok)


func _begin(track: StringName) -> void:
	phase = track
	_age = 0.0
	_frame = 1
	_event(track, 1)
	board.queue_redraw()


func _event(track: StringName, at: int) -> void:
	var events: Dictionary = _clips[track].events
	if not events.has(str(at)):
		return
	var entry: Dictionary = events[str(at)]
	if entry.logic == "committed":
		_commit()
	if entry.sound != "":
		var sample: Array = SFX[entry.sound]
		if DisplayServer.get_name() != "headless":
			var voice := _voices[_next_voice]
			_next_voice = (_next_voice + 1) % _voices.size()
			voice.stream = load(AUDIO + sample[0] + ".wav")
			voice.pitch_scale = sample[1]
			voice.volume_db = sample[2]
			voice.play()
		cue.emit(entry.sound, at)


func _operate() -> void:
	_ready_lit = false
	_begin(&"core_idle")
	if DisplayServer.get_name() != "headless":
		_repeat_drive()


func _next() -> void:
	match phase:
		&"sync_open":
			_begin(&"core_boot")
		&"core_boot", &"sync_fail":
			_operate()
		&"core_idle":
			_begin(&"core_idle")
		&"sync_success":
			if stage == 3:
				_begin(&"sync_complete")
			else:
				logic.start_round(stage)
				_operate()
		&"sync_complete":
			_begin(&"sync_close")
		&"sync_close":
			_finish()


func _physics_process(_delta: float) -> void:
	if not visible:
		return
	var dt := 1.0 / Engine.physics_ticks_per_second
	_elapsed += dt
	var remaining := dt
	# Carry residual time across short clips and dispatch every crossed event.
	while remaining > 0.0000001 and visible:
		var clip: Dictionary = _clips[phase]
		var limit := 1.0 / float(clip.fps)
		var step := minf(remaining, limit - _age)
		remaining -= step
		_age += step
		if phase == &"core_idle":
			logic.advance(step)
			if logic.aligned() and not _ready_lit:
				_event(&"sync_ready", 1)
			_ready_lit = logic.aligned()
		if _age + 0.0000001 >= limit:
			_age = 0.0
			if _frame >= clip.frames.size():
				_next()
			else:
				_frame += 1
				_event(phase, _frame)
	board.queue_redraw()


func _point(pair: Array) -> Vector2:
	return Vector2(pair[0], pair[1])


func _stamp(key: String, index := 0, position := Vector2.INF) -> void:
	var clip: Dictionary = _clips[key]
	var r: Array = clip.frames[index]
	var at: Vector2 = position if position.is_finite() else _point(clip.position)
	var size := Vector2(r[2], r[3])
	board.draw_texture_rect_region(_sheets[key], Rect2((at - _point(clip.pivot)).round(), size), Rect2(r[0], r[1], r[2], r[3]))


func _dim_right() -> bool:
	return (phase == &"sync_complete" and _frame in [26, 27, 29, 32]) or (phase == &"sync_close" and _frame == 3) or (phase == &"core_idle" and stage > 0 and _frame in ([11, 20] if stage == 2 else [20]))


func _level(side: int) -> int:
	if phase == &"sync_open":
		return 0
	if phase == &"core_boot":
		return clampi((_frame - 5 * side) * 2, 0, 18)
	if side == 1:
		if phase == &"sync_complete" and _frame >= 26:
			return [16, 11, 7, 4, 2, 2, 4, 6, 8, 10, 11][_frame - 26]
		if phase == &"sync_close":
			return 11
		if stage > 0 and _frame % 8 < 3:
			return 16
	return 19


func _brush_zone(center: Vector2, side: int, lit: bool) -> void:
	var half := logic.half_angle()
	var tint := Color("f5b548") if side else Color("49e7cf")
	var c := tint if lit else tint.darkened(0.27)
	for r in [56, 57]:
		var last: Vector2 = center + Vector2.UP.rotated(-half) * r
		for i in range(1, 81):
			var p: Vector2 = center + Vector2.UP.rotated(half * (i / 40.0 - 1.0)) * r
			board.draw_line(last.round(), p.round(), c, 1.0)
			last = p
	for sign_x in [-1, 1]:
		var ray := Vector2.UP.rotated(half * sign_x)
		board.draw_line((center + ray * 52).round(), (center + ray * 61).round(), c, 2.0)


func _bearing(side: int) -> float:
	var theta: float = logic.angle[side]
	if phase == &"sync_success":
		theta = _start_angle[side] * [0.72, 0.23, -0.04, 0.025, 0.0][mini(4, _frame - 1)]
		theta += _next_angle[side] * smoothstep(12.0, 17.0, _frame + _age * 24.0)
	elif phase in [&"sync_complete", &"sync_close"]:
		theta = 0.0
	elif phase == &"sync_open":
		theta -= (1.0 if side == 0 else -1.0) * 0.55 * (1.0 - _frame / 20.0)
	return theta


func _rotor(side: int, idle: int) -> void:
	var n: String = SIDES[side]
	var centre := _point(_mount.centers[side])
	if phase == &"sync_open":
		centre.y += maxf(0, 7 - _frame * 0.42)
	var theta := _bearing(side)
	var j := posmod(roundi(theta * 120.0 / TAU), 120)
	var tip := centre + Vector2.UP.rotated(theta) * float(_mount.radius)
	var aligned := phase == &"core_idle" and logic.in_slot(side)
	var stable := phase in [&"sync_success", &"sync_complete", &"sync_close"] and not (phase == &"sync_success" and _frame > 12 and stage < 3)
	var powered := phase != &"sync_open" and not (phase == &"core_boot" and _frame <= side * 5)
	var dark := not powered or (side == 1 and _dim_right())
	_stamp("ring_" + n, j, centre)
	if dark:
		_stamp("off_" + n, 0, centre)
	else:
		_stamp(n + "_core", idle, centre)
	_stamp("glass_" + n, 0, centre)
	_stamp("contact_" + n, int(aligned or stable), tip)
	if powered:
		_brush_zone(centre, side, aligned or stable)
	var brush := clampi(roundi((logic.half_angle() + 0.34 - absf(theta)) * 21), 0, 7)
	var spring := 0.0
	if phase == &"sync_fail" and _missed[side]:
		spring = [-3, -3, -1, 1, 2, 1, 0, 0][_frame - 1]
	_stamp("socket_" + n, brush, _point(_mount.socket_pivots[side]) + Vector2.DOWN * spring)
	if phase == &"sync_success" and _frame >= 4 and _frame < 12:
		_stamp("flash_" + n, _frame - 4)
	elif phase == &"sync_fail" and _missed[side]:
		_stamp("contact_failure", _frame - 1, _point(_mount.contact_slots[side]))
	_stamp("tube_" + n, _level(side))
	if stable:
		_stamp("lock_pin", mini(4, _frame * 2) if phase == &"sync_success" else 4, centre + Vector2.UP * 72)


func _paint() -> void:
	if not visible or phase == &"hidden":
		return
	var idle := floori(_elapsed * 24.0) % 24
	var jitter := Vector2.ZERO
	if phase == &"sync_fail":
		jitter.x = [2, -2, 1, -1, 1, 0, 0, 0][_frame - 1]
	elif phase == &"sync_success" and stage == 3 and _frame < 6:
		jitter.y = _frame % 2
	board.draw_set_transform(Vector2(144, 75) + jitter)
	_stamp("background")
	_stamp("bearings", idle)
	_stamp("bridge", clampi(_frame - 4, 0, 11) if phase == &"sync_open" else 11)
	if phase == &"core_boot":
		_stamp("core_boot", _frame - 1)
	elif phase not in [&"sync_open", &"sync_close"]:
		_stamp("core_idle", idle)
	for side in 2:
		_rotor(side, idle)
	for i in 3:
		var on := i < stage and not (phase == &"sync_success" and i == stage - 1 and _frame < 13)
		_stamp("success" if on else "idle", 0, _point(_mount.lamps[i]))
		var lift := clampi(_frame - 8 - i * 2, 0, 4) if phase == &"sync_complete" else 0
		_stamp("relay", 4 if phase == &"sync_close" else lift, _point(_mount.relays[i]))
	_stamp("idle", 0, Vector2(294, 170))
	if stage > 0 and phase != &"sync_success":
		_stamp("resonance", 4 if stage == 1 else 6)
	if can_sync():
		_stamp("sync_ready", idle % 8)
	elif phase in [&"sync_complete", &"sync_success", &"sync_fail"]:
		_stamp(phase, _frame - 1)
	_stamp("sync_close" if phase == &"sync_close" else "sync_open", _frame - 1 if phase in [&"sync_open", &"sync_close"] else 19)
	board.draw_set_transform(Vector2.ZERO)
	if show_labels:
		_labels()


func _labels() -> void:
	var assist: bool = logic.misses >= logic.timing.assist_after
	var hint := "两枚菱形同时转入顶部亮槽时，按 E、空格或左键"
	var tint := Color("ebe7db")
	if phase == &"sync_fail":
		hint = "触点错位，请再试一次"
		tint = Color("ff9269")
	elif can_sync():
		hint = "触点已对齐    按 E、空格或左键接通"
		tint = Color("99fff0")
	elif phase in [&"sync_complete", &"sync_close"]:
		hint = "正在检测隔离舱供能需求"
	elif phase == &"sync_success":
		hint = "同步成功"
	elif assist:
		hint = "接触槽已放宽    两侧同时亮起时按 E、空格或左键"
	_line("双核心同步    %d / 3" % stage, 40, 16, Color("efc37b"))
	_line(hint, 319, 13, tint)
	if not complete:
		_line("Esc  退出", 339, 10, Color("c1cfd3"))


func _line(text: String, baseline: int, size: int, tint: Color) -> void:
	var start := Vector2(0, baseline)
	board.draw_string_outline(FONT, start, text, HORIZONTAL_ALIGNMENT_CENTER, 640, size, 3, Color("050a12"))
	board.draw_string(FONT, start, text, HORIZONTAL_ALIGNMENT_CENTER, 640, size, tint)
