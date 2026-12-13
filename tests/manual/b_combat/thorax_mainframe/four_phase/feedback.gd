extends Node2D
## Physics-clocked bursts and short local cues. No tweens survive a reset.
const DATA := preload("effects/pose_fx.json")
const SHEETS := {
	&"palm_contact": preload("effects/palm_contact.png"),
	&"optic_charge": preload("effects/optic_charge.png"),
	&"wrist_vent": preload("effects/wrist_vent.png"),
	&"short_pulse": preload("effects/short_pulse.png"),
}
const SOUNDS := {
	&"warning": preload("res://assets/audio/mechanicals/01_servo_warning.wav"),
	&"impact": preload("res://assets/audio/mechanicals/02_shell_hit.wav"),
	&"vent": preload("res://assets/audio/mechanicals/07_duct_slide.wav"),
	&"unlock": preload("res://assets/audio/mechanicals/03_bulkhead_unlock.wav"),
	&"power": preload("res://assets/audio/mechanicals/06_terminal_power.wav"),
	&"lock": preload("res://assets/audio/mechanicals/08_duct_latch.wav"),
	&"pulse": preload("res://assets/audio/mechanicals/03_welder_pulse.wav"),
	&"arm": preload("res://assets/audio/mechanicals/02_gripper_extend.wav"),
	&"burst": preload("res://assets/audio/mechanicals/disconnect_chassis.wav"),
	&"shot": preload("res://assets/audio/mechanicals/01_connector_seat.wav"),
	&"deflect": preload("res://assets/audio/mechanicals/disconnect_contact.wav"),
}
var _flashes: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []
var _voices: Array[AudioStreamPlayer] = []
var _cooldown := 0.0
var _voice_index := 0
var _power := -1.0
var _paths: Array[Vector2] = []


func _ready() -> void:
	z_index = 15
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = ink
	for i in 6:
		var voice := AudioStreamPlayer.new()
		voice.name = "Actuator%d" % i
		add_child(voice)
		_voices.append(voice)


func reset() -> void:
	_flashes.clear()
	_sparks.clear()
	_paths.clear()
	_power = -1.0
	_cooldown = 0.0
	for voice in _voices:
		voice.stop()
	queue_redraw()


func sound(cue: StringName, pitch := 1.0, volume := -12.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var voice := _voices[_voice_index]
	_voice_index = (_voice_index + 1) % _voices.size()
	voice.stop()
	voice.stream = SOUNDS[cue]
	voice.pitch_scale = pitch
	voice.volume_db = volume
	voice.play()


func trigger(effect: StringName, at: Vector2, magnification := 1.7, angle := 0.0) -> void:
	_flashes.append({"key":effect, "at":at, "age":0.0, "scale":magnification, "angle":angle, "frame":0})
	queue_redraw()


func impact(at: Vector2, accepted: bool, major := false) -> void:
	var bright := Color("ffbc5a") if accepted else Color("dceefa")
	_sparks.append({"at":at, "age":0.0, "color":bright, "major":major})
	if _cooldown <= 0.0 or major:
		sound(&"impact" if major else (&"shot" if accepted else &"deflect"), 0.76 if major else (1.04 if accepted else 1.36), -9.0 if major else -13.0)
		_cooldown = 0.07
	queue_redraw()


func split_power(start: Vector2, left: Vector2, right: Vector2, progress: float) -> void:
	_paths.assign([start, left, right])
	_power = progress
	queue_redraw()


func _physics_process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	if _flashes.is_empty() and _sparks.is_empty():
		return
	for i in range(_flashes.size() - 1, -1, -1):
		var fx := _flashes[i]
		fx.age += delta
		var frames: Array = DATA.data[fx.key].frames
		while fx.frame < frames.size() and fx.age >= float(frames[fx.frame].duration_ms) * 0.001:
			fx.age -= float(frames[fx.frame].duration_ms) * 0.001
			fx.frame += 1
		if fx.frame >= frames.size():
			_flashes.remove_at(i)
	for i in range(_sparks.size() - 1, -1, -1):
		var spark := _sparks[i]
		spark.age += delta
		if spark.age > (0.67 if spark.major else 0.26):
			_sparks.remove_at(i)
	queue_redraw()


func _draw() -> void:
	for fx in _flashes:
		var meta: Dictionary = DATA.data[fx.key]
		var r: Array = meta.frames[fx.frame].rect
		var origin := Vector2(meta.origin[0],meta.origin[1])
		var size := Vector2(r[2],r[3])
		draw_set_transform(fx.at, fx.angle, Vector2.ONE * float(fx.scale))
		draw_texture_rect_region(SHEETS[fx.key], Rect2(-origin,size), Rect2(Vector2(r[0],r[1]),size))
	draw_set_transform(Vector2.ZERO)
	for spark in _sparks:
		var power: bool = spark.major
		var t := float(spark.age) / (0.67 if power else 0.26)
		var at: Vector2 = spark.at
		var color := Color(spark.color, (1.0 - t) * 0.97)
		var extent := 104.0 if power else 43.0
		draw_arc(at, 2.0 + extent * t, 0.0, TAU, 32, color, 6.0 * (1.0 - t) + 1.0)
		if power:
			for i in 8:
				var p := at + Vector2.from_angle(i * 2.40) * extent * t * 0.59
				draw_circle(p, 38.0 * (1.0 - t), Color(0.98, 0.31, 0.07, (1.0 - t) * 0.8))
				draw_circle(p, 23.0 * (1.0 - t), color)
		for i in (22 if power else 10):
			var axis := Vector2.from_angle(i * 2.40)
			var p := at + axis * (extent * (0.38 + 0.75 * absf(cos(i * 6.73))) * t) + Vector2.DOWN * (t * t * 26.0)
			draw_line(p, p + axis * 14.0, color, 3.0)
	if _power >= 0.0 and _power < 1.0:
		for side in [1, 2]:
			var p := _paths[0]
			for i in range(1, 33):
				var t := float(i) / 32.0 * _power
				var q := _paths[0].lerp(_paths[side],t) - Vector2(0, sin(t * PI) * 132.0)
				draw_line(p, q, Color("ffda77"), 3.0)
				p = q
			draw_circle(p, 25.0, Color(1, 0.78, 0.37, 0.32))
			draw_circle(p, 11.0, Color("fff2be"))
