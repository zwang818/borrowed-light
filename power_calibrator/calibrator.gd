extends CanvasLayer
## Standalone screen-space overlay. The host owns interaction range, light circuits and enemies.
## Reel indices and roll poses are zero-based. One-shot frames and cues are one-based.

signal powered
signal interrupted
signal closed(success: bool)
signal attempted(reel: int, success: bool)
signal cue(event: StringName, reel: int)

const REELS := 3
const EPS := 0.0000001
const CLOCK := preload("res://scenes/gameplay/interaction_time_controller.gd")
const HOLD_SECONDS := 0.2
const TRACKS := ["background", "reel_roll", "reel_locked", "lock_success", "lock_fail",
	"mechanism_idle", "open", "power_on", "close", "cancel"]

class Reel:
	var center: Vector2
	var period: float
	var initial: int
	var cursor: float
	var state: StringName = &"roll"

@onready var _art: Node2D = $Artwork
var phase: StringName = &"hidden"
## The live hunt allows an escape until electrical contact, even mid-lever.
## The standalone animation bench retains its atomic final playback.
var allow_emergency_release := false
var interaction_time: CLOCK
var focus := 0.0
var _pulse := 1.0
var _focus_shader: ShaderMaterial
var _reels: Array[Reel] = []
var _clips: Dictionary
var _sheets: Dictionary[String, Texture2D] = {}
var _lock_frames: Array[int] = []
var _fps: float
var _count: int
var _design: Vector2
var _origin: Vector2
var _feedback := -1
var _index := 0
var _frame_age := 0.0
var _idle_cursor := 0.0
var _committed := false
var _generation := 0
var _session := 0
var _loaded := false


func _ready() -> void:
	hide()
	set_physics_process(false)
	_loaded = _load_art()
	if not _loaded:
		push_error("Power calibrator needs its frames.json and imported RGBA sheets beside calibrator.gd.")
		return
	_art.draw.connect(_paint)
	get_viewport().size_changed.connect(_fit)
	_fit()


## Animation-only users retain seekable delta and do not change world time.
func enable_interaction_time() -> void:
	if interaction_time != null:
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = 100
	interaction_time = CLOCK.new()
	add_child(interaction_time)
	_focus_shader = ShaderMaterial.new()
	_focus_shader.shader = preload("res://power_calibrator/time_focus.gdshader")
	$Shade.material = _focus_shader


func _update_focus(delta: float) -> void:
	var released := _committed or phase == &"cancel"
	focus = clampf(focus + (-delta / CLOCK.EASE_OUT if released else delta / 0.15), 0.0, 1.0)
	_pulse = minf(1.0, _pulse + delta / CLOCK.EASE_OUT)
	_focus_shader.set_shader_parameter(&"focus", smoothstep(0.0, 1.0, focus))
	_focus_shader.set_shader_parameter(&"pulse", _pulse)


func _load_art() -> bool:
	var folder: String = get_script().resource_path.get_base_dir()
	var atlas := load(folder.path_join("frames.json")) as JSON
	if atlas == null or not atlas.data is Dictionary:
		return false
	var info: Dictionary = atlas.data
	_design = _point(info.canvas)
	_origin = _point(info.panel_origin)
	_fps = float(info.fps)
	_clips = info.clips
	for track in TRACKS:
		if not _clips.has(track) or _clips[track].frames.is_empty():
			return false
		var sheet := load(folder.path_join(_clips[track].file)) as Texture2D
		if sheet == null:
			return false
		_sheets[track] = sheet
	_count = _length(&"reel_roll")
	for frame in info.lock_frames:
		_lock_frames.append(int(frame))
	for i in REELS:
		var wheel := Reel.new()
		wheel.center = _point(info.reel_centers[i])
		wheel.period = float(info.reel_periods[i])
		wheel.initial = int(info.initial_frames[i])
		wheel.cursor = wheel.initial
		_reels.append(wheel)
	return true


func _fit() -> void:
	var size := get_viewport().get_visible_rect().size
	var ratio := minf(size.x / _design.x, size.y / _design.y)
	_art.scale = Vector2.ONE * ratio
	_art.position = (size - _design * ratio) * 0.5 + _origin * ratio


func is_open() -> bool:
	return phase != &"hidden"


func can_cancel() -> bool:
	return phase in [&"open", &"roll"] or (allow_emergency_release and phase == &"power_on" and not _committed)


func phase_frame() -> int:
	return 0 if phase in [&"hidden", &"roll"] else _index + 1


func current_reel() -> int:
	if phase == &"roll" and _feedback == -1:
		for i in REELS:
			if _reels[i].state in [&"roll", &"stopped"]:
				return i
	return -1


func get_reel_state(i: int) -> StringName:
	return _reels[i].state if _valid(i) else &""


func get_roll_frame(i: int) -> int:
	return floori(_reels[i].cursor) % _count if _valid(i) else -1


func is_lockable(i: int) -> bool:
	return phase == &"roll" and _feedback == -1 and get_reel_state(i) in [&"roll", &"stopped"] \
		and get_roll_frame(i) in _lock_frames


func _valid(i: int) -> bool:
	return _loaded and i >= 0 and i < REELS


## A period override persists across openings. The current position stays unchanged.
func set_reel_period(i: int, seconds: float) -> bool:
	if not _valid(i) or not is_finite(seconds) or seconds <= 0.0:
		return false
	_reels[i].period = seconds
	return true


## Hidden sets the initial pose. While running this seeks only the selected free reel.
func set_roll_frame(i: int, frame_index: int) -> bool:
	if not _valid(i) or frame_index < 0 or frame_index >= _count:
		return false
	if phase == &"hidden":
		_reels[i].initial = frame_index
	elif not can_cancel() or _reels[i].state not in [&"roll", &"stopped"]:
		return false
	_reels[i].cursor = frame_index
	_art.queue_redraw()
	return true


func stop_reel(i: int) -> bool:
	if phase != &"roll" or get_reel_state(i) != &"roll":
		return false
	_reels[i].state = &"stopped"
	return true


## Explicitly restart a free, stopped, or previously locked reel without touching its peers.
func restart_reel(i: int, frame_index := -1) -> bool:
	if phase != &"roll" or not _valid(i) or i == _feedback or frame_index < -1 or frame_index >= _count:
		return false
	if frame_index >= 0:
		_reels[i].cursor = frame_index
	_reels[i].state = &"roll"
	_art.queue_redraw()
	return true


func open_panel(locked_count := 0) -> bool:
	if not _loaded or is_open():
		return false
	reset_panel()
	if interaction_time != null and not interaction_time.begin_breaker(self):
		return false
	for i in clampi(locked_count, 0, REELS):
		_reels[i].state = &"reel_locked"
		_reels[i].cursor = 0.0
	show()
	set_physics_process(true)
	_begin(&"open")
	return true


## Forced teardown for checkpoint resets. No delayed closed or powered signals survive it.
func reset_panel() -> void:
	if interaction_time != null:
		interaction_time.release()
		focus = 0.0
		_pulse = 1.0
		_update_focus(0.0)
	_session += 1
	_generation += 1
	phase = &"hidden"
	_index = 0
	_feedback = -1
	_idle_cursor = 0.0
	_frame_age = 0.0
	_committed = false
	for wheel in _reels:
		wheel.state = &"roll"
		wheel.cursor = wheel.initial
	set_physics_process(false)
	hide()


func attempt_lock(i := -1) -> bool:
	if i == -1:
		i = current_reel()
	if phase != &"roll" or _feedback != -1 or get_reel_state(i) not in [&"roll", &"stopped"]:
		return false
	var success := is_lockable(i)
	if success:
		_reels[i].cursor = 0.0
	_reels[i].state = &"lock_success" if success else &"lock_fail"
	_feedback = i
	_index = 0
	_frame_age = 0.0
	if success and interaction_time != null:
		interaction_time.latch()
	var generation := _generation
	attempted.emit(i, success)
	if generation == _generation:
		_enter_frame()
	return true


func cancel_panel() -> bool:
	if not can_cancel():
		return false
	var first := 0
	if phase == &"open":
		# Match the actual rail opening even during the initial bounce.
		var gap := float(_clips.open.frames[_index].openness)
		var best := INF
		for i in _length(&"cancel"):
			var error := absf(float(_clips.cancel.frames[i].openness) - gap)
			if error < best:
				best = error
				first = i
	if _feedback != -1:
		var accepted := _reels[_feedback].state == &"lock_success"
		_reels[_feedback].state = &"reel_locked" if accepted else &"stopped"
		_feedback = -1
	if interaction_time != null:
		interaction_time.release()
	_begin(&"cancel", first)
	interrupted.emit()
	return true


func _input(event: InputEvent) -> void:
	if not is_open() or (allow_emergency_release and (_committed or phase == &"cancel")):
		return
	if allow_emergency_release and can_cancel() and not event.is_echo():
		for action in [&"move_left", &"move_right", &"move_up", &"move_down"]:
			if event.is_action_pressed(action):
				cancel_panel()
				return
	var lock := false
	var cancel := false
	if event is InputEventKey:
		var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
		lock = key == KEY_SPACE
		cancel = key == KEY_ESCAPE
	elif event is InputEventMouseButton:
		lock = event.button_index == MOUSE_BUTTON_LEFT
		cancel = event.button_index == MOUSE_BUTTON_RIGHT
	if not lock and not cancel:
		return
	get_viewport().set_input_as_handled()
	if event.is_pressed() and not event.is_echo():
		if cancel:
			cancel_panel()
		else:
			attempt_lock()


func _length(track: StringName) -> int:
	return _clips[track].frames.size()


func _begin(next: StringName, index := 0) -> void:
	_generation += 1
	phase = next
	if next == &"power_on" and interaction_time != null:
		interaction_time.hold_lever()
	_index = index
	_frame_age = 0.0
	_enter_frame()


func _track() -> StringName:
	return _reels[_feedback].state if _feedback >= 0 else phase


func _enter_frame() -> void:
	_art.queue_redraw()
	var track := _track()
	if track == &"roll":
		return
	var generation := _generation
	for item in _clips[track].events:
		if int(item.frame) != _index + 1:
			continue
		var event := StringName(item.event)
		if track == &"power_on" and event == &"power_on" and not _committed:
			_committed = true
			if interaction_time != null:
				interaction_time.powered()
				_pulse = 0.0
				var stop := _art.get_global_transform_with_canvas() * Vector2(269, 129)
				_focus_shader.set_shader_parameter(&"source", stop / get_viewport().get_visible_rect().size)
			powered.emit()
			if generation != _generation:
				return
		cue.emit(event, _feedback)
		if generation != _generation:
			return


func _physics_process(delta: float) -> void:
	if interaction_time != null:
		delta = CLOCK.real_delta()
		_update_focus(delta)
	# Consume each crossed frame edge, including multiple cue frames on a slow tick.
	var session := _session
	while delta > EPS and is_open() and _session == session:
		var track := _track()
		if track == &"roll":
			_spin(delta)
			break
		var duration := 1.0 / float(_clips[track].fps)
		if phase in [&"close", &"cancel"] and _index == _length(phase) - 1:
			duration += HOLD_SECONDS
		var step := minf(delta, duration - _frame_age)
		if phase == &"roll" or (phase == &"open" and _index >= 4):
			_spin(step)
		_frame_age += step
		delta -= step
		if _frame_age + EPS < duration:
			break
		_frame_age = 0.0
		_index += 1
		if _index < _length(track):
			_enter_frame()
		elif track in [&"close", &"cancel"]:
			var success := _committed
			reset_panel()
			closed.emit(success)
			return
		elif track == &"open":
			_begin(&"roll")
			if current_reel() < 0:
				_begin(&"power_on")
		elif track == &"power_on":
			_begin(&"close")
		else:
			_reels[_feedback].state = &"reel_locked" if track == &"lock_success" else &"roll"
			_feedback = -1
			_index = 0
			if current_reel() < 0:
				_begin(&"power_on")
			_art.queue_redraw()


func _spin(delta: float) -> void:
	var last_idle := floori(_idle_cursor)
	_idle_cursor = _wrapped(_idle_cursor + delta * _fps, _length(&"mechanism_idle"))
	var changed := floori(_idle_cursor) != last_idle
	if phase == &"roll":
		for wheel in _reels:
			if wheel.state == &"roll":
				var last := floori(wheel.cursor)
				wheel.cursor = _wrapped(wheel.cursor + delta * _count / wheel.period, _count)
				changed = changed or floori(wheel.cursor) != last
	if changed:
		_art.queue_redraw()


func _wrapped(pose: float, total: int) -> float:
	# Preserve the exact seam after e.g. 126 physics steps at 2.1 seconds per turn.
	return fposmod(roundf(pose) if absf(pose - roundf(pose)) < EPS else pose, total)


func _paint() -> void:
	if not is_open():
		return
	_stamp(&"background", 0)
	for i in REELS:
		var wheel := _reels[i]
		match wheel.state:
			&"lock_success":
				_stamp(wheel.state, _index, wheel.center)
			&"reel_locked":
				_stamp(wheel.state, 0, wheel.center)
			&"lock_fail":
				var jitter := _point(_clips.lock_fail.frames[_index].reel_offset)
				_stamp(&"reel_roll", get_roll_frame(i), wheel.center + jitter)
				_stamp(wheel.state, _index, wheel.center)
			_:
				_stamp(&"reel_roll", get_roll_frame(i), wheel.center)
	if phase in [&"power_on", &"close"]:
		_stamp(&"power_on", _index if phase == &"power_on" else _length(&"power_on") - 1)
	else:
		_stamp(&"mechanism_idle", floori(_idle_cursor))
	if phase in [&"open", &"close", &"cancel"]:
		_stamp(phase, _index)
	else:
		_stamp(&"open", _length(&"open") - 1)
	var i := current_reel()
	if i >= 0:
		var x := _reels[i].center.x
		for j in 6:
			var width := 5.0 - j
			_art.draw_rect(Rect2(x - width - 1, 13 + j, 2 * width + 3, 2), Color("321d18"))
			_art.draw_rect(Rect2(x - width, 13 + j, 2 * width + 1, 1), Color("ffe196" if j < 2 else "ffb34b"))


func _stamp(track: StringName, index: int, at := Vector2.ZERO) -> void:
	var clip: Dictionary = _clips[track]
	var frame: Dictionary = clip.frames[index]
	var size := _point(frame.rect, 2)
	var origin := _point(frame.get("pivot", clip.pivot))
	_art.draw_texture_rect_region(_sheets[String(track)], Rect2(at - origin, size), Rect2(_point(frame.rect), size))


func _point(coordinates: Array, start := 0) -> Vector2:
	return Vector2(coordinates[start], coordinates[start + 1])
