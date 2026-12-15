extends Node2D
## Physics-clocked bursts and short local cues. No tweens survive a reset.
const DATA := preload("effects/pose_fx.json")
const SHEETS := {
	&"palm_contact": preload("effects/palm_contact.png"),
	&"optic_charge": preload("effects/optic_charge.png"),
	&"wrist_vent": preload("effects/wrist_vent.png"),
	&"short_pulse": preload("effects/short_pulse.png"),
}
signal sounded(cue: StringName)

const SOUNDS := {
	&"power": preload("../score/sfx/power.wav"),
	&"arm": preload("../score/sfx/arm.wav"),
	&"servo": preload("../score/sfx/servo.wav"),
	&"warning": preload("../score/sfx/warning.wav"),
	&"lock": preload("../score/sfx/lock.wav"),
	&"unlock": preload("../score/sfx/unlock.wav"),
	&"vent": preload("../score/sfx/vent.wav"),
	&"clamp": preload("../score/sfx/clamp.wav"),
	&"sweep": preload("../score/sfx/sweep.wav"),
	&"rush": preload("../score/sfx/rush.wav"),
	&"breach": preload("../score/sfx/breach.wav"),
	&"puncture": preload("../score/sfx/puncture.wav"),
	&"flyby": preload("../score/sfx/flyby.wav"),
	&"impact": preload("../score/sfx/impact.wav"),
	&"burst": preload("../score/sfx/burst.wav"),
	&"shot": preload("../score/sfx/shot.wav"),
	&"deflect": preload("../score/sfx/deflect.wav"),
	&"steel": preload("../score/sfx/steel.wav"),
	&"fracture": preload("../score/sfx/fracture.wav"),
	&"pulse": preload("../score/sfx/pulse.wav"),
	&"fan": preload("../score/sfx/fan.wav"),
	&"beam": preload("../score/sfx/beam.wav"),
	&"coil": preload("../score/sfx/coil.wav"),
	&"discharge": preload("../score/sfx/discharge.wav"),
	&"cannon": preload("../score/sfx/cannon.wav"),
	&"coda": preload("../score/sfx/coda.wav"),
}
const GAIN_DB := {
	&"power": -13.0,
	&"arm": -13.0,
	&"servo": -13.0,
	&"warning": -14.5,
	&"lock": -11.5,
	&"unlock": -11.0,
	&"vent": -14.0,
	&"clamp": -9.0,
	&"sweep": -11.0,
	&"rush": -15.0,
	&"breach": -8.0,
	&"puncture": -8.5,
	&"flyby": -14.0,
	&"impact": -9.0,
	&"burst": -11.0,
	&"shot": -13.0,
	&"deflect": -13.0,
	&"steel": -8.5,
	&"fracture": -8.5,
	&"pulse": -9.0,
	&"fan": -9.5,
	&"beam": -10.0,
	&"coil": -14.0,
	&"discharge": -11.0,
	&"cannon": -10.5,
	&"coda": -12.0,
}
enum Strike { BLOCK, EMBER, HIT, HEAVY, BREAK }
const STRIKE_LIFETIME := [0.14, 0.23, 0.29, 0.36, 0.46]
const STRIKE_RADIUS := [28.0, 36.0, 61.0, 81.0, 103.0]
const STRIKE_COUNT := [4, 7, 11, 15, 19]
const MAX_STRIKES := 8
var _strikes: Array[Dictionary] = []
var _pending_sound := -1
var _strike_cooldown := 0.0
var _flashes: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []
var _voices: Array[AudioStreamPlayer] = []
var _cooldown := 0.0
var _voice_index := 0
var _last_cue := {}
var under_voice := false
var _clock := 0.0
var _power := -1.0
var _paths: Array[Vector2] = []


func _ready() -> void:
	z_index = 15
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = ink
	for i in 10:
		var voice := AudioStreamPlayer.new()
		voice.name = "Actuator%d" % i
		add_child(voice)
		_voices.append(voice)


func reset(keep_last_hit := false) -> void:
	_last_cue.clear()
	if not keep_last_hit:
		_strikes.clear()
		_pending_sound = -1
		_strike_cooldown = 0.0
	_flashes.clear()
	_sparks.clear()
	_paths.clear()
	_power = -1.0
	_cooldown = 0.0
	for voice in _voices:
		if not keep_last_hit or voice.stream != SOUNDS[&"fracture"]:
			voice.stop()
	queue_redraw()


func sound(cue: StringName, pitch := 1.0, volume := -12.0) -> void:
	# Trigger the physical attack immediately. The score answers it in time.
	if _clock - float(_last_cue.get(cue, -1.0)) < 0.048:
		return
	_last_cue[cue] = _clock
	sounded.emit(cue)
	if DisplayServer.get_name() == "headless":
		return
	var voice := _voices[_voice_index]
	_voice_index = (_voice_index + 1) % _voices.size()
	voice.stop()
	voice.stream = SOUNDS[cue]
	# The new recordings are tuned. Keep the old velocity and size hints subtle.
	voice.pitch_scale = 1.0 if cue in [&"power", &"warning", &"lock", &"beam", &"coda", &"coil"] else pow(pitch, 0.09)
	if cue == &"rush":
		voice.pitch_scale = pitch
	voice.volume_db = GAIN_DB[cue] + clampf((volume + 12.0) * 0.50, -5.0, 1.0) - (4.5 if under_voice else 0.0)
	voice.play()


func windup(move: StringName, seconds: float) -> void:
	# Finish the swell at actual contact. A short tracking tell has no room
	# for a second cue. Keep its existing lock signal unobstructed.
	if seconds >= 0.50 and move in [&"slam", &"hammer", &"bait", &"clamp", &"heavy", &"eyes", &"cannon", &"search", &"service_laser"]:
		sound(&"rush", SOUNDS[&"rush"].get_length() / seconds)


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


## Coalesce nearby pellet contacts and play the strongest cue of this physics tick.
## A rejected pellet at the end of a burst must not cover up a real hit.
func boss_strike(at: Vector2, direction: Vector2, dealt: int, broken: bool, heavy: bool, burn: bool) -> void:
	var kind := Strike.HIT
	if dealt <= 0:
		kind = Strike.BLOCK
	elif broken:
		kind = Strike.BREAK
	elif burn:
		kind = Strike.EMBER
	elif heavy or dealt > 1:
		kind = Strike.HEAVY
	for i in range(_strikes.size() - 1, -1, -1):
		var old := _strikes[i]
		if old.age >= 0.075:
			break
		var merge_radius := 125.0 if kind == Strike.BLOCK else 48.0
		if at.distance_squared_to(old.at) > merge_radius * merge_radius:
			continue
		if kind <= old.kind:
			return
		_strikes.remove_at(i)
		break
	if _strikes.size() >= MAX_STRIKES:
		_strikes.pop_front()
	var axis := -direction.normalized() if not direction.is_zero_approx() else Vector2.UP
	_strikes.append({"at":at.round(), "axis":axis, "kind":kind, "age":0.0})
	_pending_sound = maxi(_pending_sound, kind)
	queue_redraw()


func _advance_strikes(delta: float) -> void:
	_strike_cooldown = maxf(0.0, _strike_cooldown - delta)
	if _pending_sound >= 0 and _strike_cooldown <= 0.0:
		match _pending_sound:
			Strike.BLOCK: sound(&"deflect", 1.48, -17.0)
			Strike.EMBER: sound(&"shot", 1.44, -18.0)
			Strike.HIT: sound(&"steel", 1.14, -8.0)
			Strike.HEAVY: sound(&"puncture", 1.13, -8.0)
			Strike.BREAK: sound(&"fracture", 0.91, -6.5)
		_strike_cooldown = 0.10 if _pending_sound >= Strike.HIT else 0.045
	_pending_sound = -1
	for i in range(_strikes.size() - 1, -1, -1):
		var fx := _strikes[i]
		fx.age += delta
		if fx.age >= STRIKE_LIFETIME[fx.kind]:
			_strikes.remove_at(i)
	queue_redraw()


func split_power(start: Vector2, left: Vector2, right: Vector2, progress: float) -> void:
	_paths.assign([start, left, right])
	_power = progress
	queue_redraw()


func _physics_process(delta: float) -> void:
	_clock += delta
	_cooldown = maxf(_cooldown - delta, 0.0)
	if not _strikes.is_empty():
		_advance_strikes(delta)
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
	for strike in _strikes:
		_draw_strike(strike.at, strike.axis, strike.kind, strike.age)


func _draw_strike(at: Vector2, axis: Vector2, kind: int, age: float) -> void:
	var t: float = age / STRIKE_LIFETIME[kind]
	var span: float = STRIKE_RADIUS[kind]
	var energy := 1.0 - t
	var fade := 1.0 - smoothstep(0.50, 1.0, t)
	var hot := Color("ffb544", fade) if kind != Strike.BLOCK else Color("94d5ff", fade)
	var white := Color("fff8ce", fade) if kind != Strike.BLOCK else Color("c2edff", fade)
	if kind >= Strike.HIT:
		# Keep the reticle readable through the center of the split pressure ring.
		var flash := maxf(0.0, 1.0 - age / 0.092)
		var ring := maxf(0.0, 1.0 - t / 0.58)
		if ring > 0.0:
			var radius := span * (0.77 - 0.64 * ring * ring)
			for i in 4:
				var a := axis.angle() + PI * 0.5 * i + t * 0.65
				draw_arc(at, radius, a, a + 1.18, 7, Color("fa7629", ring), 3.0 + ring * 6.0)
				draw_arc(at, radius + 2, a, a + 1.18, 7, Color(white, ring), 1.0 + ring * 3.0)
				if kind == Strike.BREAK:
					draw_arc(at, radius * 1.27, a + 0.88, a + 1.62, 6, Color("8fe8ff", ring), 4)
		if flash > 0.0:
			var ray := span * flash
			for normal: Vector2 in [axis, axis.orthogonal()]:
				draw_line((at - normal * ray * 0.56).round(), (at + normal * ray * 0.56).round(), Color(hot, flash), 9)
				draw_line((at - normal * ray).round(), (at + normal * ray).round(), Color(white, flash), 3)
			draw_rect(Rect2(at - Vector2.ONE * 8, Vector2.ONE * 16), Color(white, flash))
	for i: int in STRIKE_COUNT[kind]:
		var ray := Vector2.from_angle(i * 2.40 + axis.angle())
		var gravity := 0.45
		if kind == Strike.EMBER:
			ray = (ray + 1.2 * Vector2.UP).normalized()
			gravity = -0.15
		elif i % 3 != 0:
			ray = (ray + axis * 0.78).normalized()
		var speed := 0.52 + 0.66 * absf(cos(i * 6.73))
		var p := (at + span * (ray * speed * (1.0 - energy * energy) + Vector2.DOWN * gravity * t * t)).round()
		if kind >= Strike.HEAVY and i % 3 == 1:
			var size := Vector2(8 + i % 5, 5 + i % 3)
			var brass := kind == Strike.BREAK and i % 2 == 0
			var corner := (-size * 0.5).round()
			draw_set_transform(p, snappedf(ray.angle() + t * (i % 2 * 2 - 1) * TAU, PI / 8))
			draw_rect(Rect2(corner - Vector2.ONE * 2, size + Vector2.ONE * 4), Color("090f20", fade))
			draw_rect(Rect2(corner, size), Color("a05920" if brass else "405478", fade))
			draw_rect(Rect2(corner, Vector2(size.x - 2.0, 2)), hot if brass else Color("afcde2", fade))
			draw_set_transform(Vector2.ZERO)
		else:
			var tail := p - ray * roundf(16 * energy)
			draw_line(tail, p, hot, 3)
			draw_rect(Rect2(p - Vector2.ONE * 2, Vector2.ONE * 4), white)
