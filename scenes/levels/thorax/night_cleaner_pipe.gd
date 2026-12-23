extends Node2D
## The visible pipe mouth shares its origin with the cleaner's spawn and retreat.

const CLOCK := preload("res://scenes/levels/thorax/timed_lighting.gd")
const KNOCK := preload("res://assets/audio/mechanicals/02_shell_hit.wav")
const RELAY := preload("res://assets/audio/mechanicals/08_duct_latch.wav")
# Resolve the sheet on scene instantiation. The outer room and the rescue
# layout both reference this script during the threaded Spine hand-off.
var _sheet: Texture2D = load("res://assets/sprites/enemies/night_cleaner/hunt/pipe/pipe.png")
var _meta: JSON = load("res://assets/sprites/enemies/night_cleaner/hunt/pipe/pipe_frames.json")

const MOUTH: Array[Vector2] = [
	Vector2(-35, -11), Vector2(25, -14), Vector2(35, -8), Vector2(35, 7),
	Vector2(24, 12), Vector2(-28, 15), Vector2(-36, 8),
]
const FLANGE: Array[Vector2] = [
	Vector2(-29, -10), Vector2(23, -12), Vector2(29, -7), Vector2(28, 6),
	Vector2(20, 9), Vector2(-25, 11), Vector2(-31, 6),
]

var warning := false
var clip: StringName = &""
var frame := 0
var _clock: CLOCK
var _circuit: StringName
var _resident: Node2D
var _source_at: Callable
var _muted := false
var _audio := AudioStreamPlayer2D.new()
var _overlay := Sprite2D.new()
var _release_time := 0.0
var _shake := 0


func _ready() -> void:
	_audio.name = "VentAudio"
	_audio.max_distance = 585.0
	_audio.attenuation = 1.4
	add_child(_audio)
	_overlay.name = "CleanerBehindLid"
	_overlay.texture_filter = TEXTURE_FILTER_NEAREST
	_overlay.region_enabled = true
	_overlay.region_filter_clip_enabled = true
	_overlay.centered = false
	_overlay.hide()
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_overlay.material = ink
	add_child(_overlay)
	_overlay.texture = _sheet


func bind_circuit(clock: CLOCK, circuit: StringName, actor: Node2D, source_at: Callable) -> void:
	_clock = clock
	_circuit = circuit
	_resident = actor
	_source_at = source_at
	reset_warning()
	_muted = false


func reset_warning() -> void:
	warning = false
	_release_time = 0.0
	_shake = 0
	clip = &""
	frame = 0
	_muted = _clock != null and _clock.phase(_source_at.call(_circuit, global_position)) in [CLOCK.Phase.LIT,CLOCK.Phase.WARNING]
	_overlay.hide()
	_audio.stop()
	queue_redraw()


func set_warning(active: bool) -> void:
	if warning == active:
		return
	warning = active
	_release_time = 0.0
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _clock == null:
		return
	var source: StringName = _source_at.call(_circuit, global_position)
	var phase := _clock.phase(source)
	if phase in [CLOCK.Phase.READY,CLOCK.Phase.COOLDOWN]:
		_muted = false
	var occupied: bool = _resident == null or _resident.get_encounter_state() == &"waiting"
	if phase == CLOCK.Phase.WARNING and not _muted and occupied:
		# Sample the real circuit, including a partial warning restored from a save.
		var time := clampf(CLOCK.WARNING_SECONDS - _clock.seconds_remaining(source) + 0.00001,0.0,2.99999)
		var stage := floori(time)
		var next: StringName = [&"pipe_red_eyes",&"pipe_warning",&"pipe_ready"][stage]
		_present(next, time - stage)
	elif warning and phase in [CLOCK.Phase.READY,CLOCK.Phase.COOLDOWN]:
		_present(&"pipe_emerge_fast", _release_time)
		_release_time += delta
		queue_redraw()
	elif clip != &"":
		reset_warning()
		_muted = false


func _present(next: StringName, seconds: float) -> void:
	var entry: Dictionary = _meta.data.clips[next]
	var n := mini(floori(seconds * float(entry.fps)), entry.frames.size() - 1)
	if clip == next and frame == n + 1:
		return
	if clip != next and DisplayServer.get_name() != "headless":
		if next == &"pipe_red_eyes" or next == &"pipe_ready":
			var knock := next == &"pipe_red_eyes"
			_audio.stream = KNOCK if knock else RELAY
			_audio.pitch_scale = 0.61 if knock else 0.92
			_audio.volume_db = -9.0 if knock else -10.0
			_audio.play()
	clip = next
	frame = n + 1
	var data: Dictionary = entry.frames[n]
	var r: Array = data.rect
	_shake = int(data.lid_dx)
	_overlay.region_rect = Rect2(r[0], r[1], r[2], r[3])
	_overlay.position = Vector2(-entry.pivot[0], -entry.pivot[1])
	_overlay.show()
	queue_redraw()


func _draw() -> void:
	draw_set_transform(Vector2(_shake, 0))
	draw_colored_polygon(PackedVector2Array(MOUTH), Color("131e2b"))
	draw_colored_polygon(PackedVector2Array(FLANGE), Color("364452"))
	draw_rect(Rect2(-25, -6, 48, 14), Color("080e18"))
	draw_line(Vector2(-25, -6), Vector2(22, -6), Color("576370"), 2.0)
	draw_line(Vector2(-24, 8), Vector2(22, 8), Color("202832"), 2.0)
	var indicator := Color("f3ac75") if warning else (Color("b52b1d") if clip != &"" else Color("6c574e"))
	draw_rect(Rect2(-30, -3, 3, 5), indicator)
	draw_rect(Rect2(25, -3, 3, 5), indicator)
	if clip == &"pipe_emerge_fast":
		# The hatch remains open for the extra close-range warning, even after
		# the last displacement frame of the cover has played.
		var t := fposmod(_release_time, 0.42) / 0.42
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.55))
		for quadrant in 4:
			var a := quadrant * PI * 0.5
			draw_arc(Vector2.ZERO, 37.0 + t * 23.0, a + 0.06, a + PI * 0.46, 12,
				Color(1.0,0.30,0.14,1.0 - t), 3.0)
		draw_set_transform(Vector2.ZERO)
	else:
		for x in range(-20,23,6):
			draw_line(Vector2(x,-4),Vector2(x-3,5),Color("22324b"),2)
			draw_line(Vector2(x+1,-4),Vector2(x-2,3),Color("405470"),1)
	for side in [-1,1]:
		for y in [-7,7]:
			var point := Vector2(side*26,y)
			draw_circle(point,2.3,Color("0c1423"))
			draw_circle(point,1.3,Color("cea36b"))
		for i in 3:
			var p := Vector2(side*(9+i*5),10)
			draw_line(p,p+Vector2(2,-3),Color("bf9053"),2)
	draw_line(Vector2(-21,-9),Vector2(19,-10),Color("8193ac"),1.5)
