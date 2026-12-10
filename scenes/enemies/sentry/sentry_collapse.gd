extends Node2D
## Shared multi-part mechanical collapse animation for all floating sentries.
## Plays from the sentry's standing silhouette down into the 7 settled wreck pieces.

signal finished

const PARTS := preload("res://tests/manual/b_combat/spine_hauler/sentry_wreck_parts.gd")
const COLLAPSE_SOUND := preload("res://assets/audio/mechanicals/sentry_collapse.wav")
const DURATION := 0.56
const SHUDDER_END := 0.055
const HEAD_IMPACT_AT := 0.29
const COLLAPSE_SOUND_START := HEAD_IMPACT_AT - 0.15
const CONTACT_SHADOW := Color("#332922")
const DUST_TINT := Color("#a89078")
const SPARK_CORE := Color("#fff3c4")
const SPARK_OUTER := Color("#ff9840")

# Per-part choreography: assembled height above floor (relative to resting sprite height),
# start/end time, initial upward pop, bounce heights, split ratios, and extra mid-air spin.
const CHOREOGRAPHY := {
	"pedestal_foot": {
		"origin_offset": Vector2(0.0, 0.0), "start_lift": 3.0, "pop": 4.0,
		"t0": 0.04, "t1": 0.30, "split1": 0.58, "split2": 0.84, "hop1": 5.0, "hop2": 1.6,
		"start_angle": 0.0, "spin": 0.0, "dust_at": 0.19,
	},
	"pedestal_shaft": {
		"origin_offset": Vector2(0.0, -4.0), "start_lift": 24.0, "pop": 5.0,
		"t0": 0.055, "t1": 0.43, "split1": 0.54, "split2": 0.82, "hop1": 7.5, "hop2": 2.4,
		"start_angle": 0.0, "spin": 0.0, "dust_at": 0.26,
	},
	"tray": {
		"origin_offset": Vector2(0.0, -6.0), "start_lift": 50.0, "pop": 11.0,
		"t0": 0.045, "t1": 0.48, "split1": 0.52, "split2": 0.80, "hop1": 10.5, "hop2": 3.2,
		"start_angle": 0.0, "spin": -0.65, "dust_at": 0.27,
	},
	"sensor_head": {
		"origin_offset": Vector2(0.0, -2.0), "start_lift": 64.0, "pop": 3.0,
		"t0": 0.06, "t1": 0.56, "split1": 0.46, "split2": 0.78, "hop1": 15.0, "hop2": 4.8,
		"start_angle": 0.0, "spin": 0.35, "dust_at": HEAD_IMPACT_AT, "impact_sparks": true,
	},
	"copper_shard": {
		"origin_offset": Vector2(10.0, -4.0), "start_lift": 48.0, "pop": 22.0,
		"t0": 0.03, "t1": 0.50, "split1": 0.52, "split2": 0.80, "hop1": 9.0, "hop2": 2.8,
		"start_angle": 0.0, "spin": -2.4, "dust_at": -1.0,
	},
	"steel_shard": {
		"origin_offset": Vector2(-8.0, 2.0), "start_lift": 16.0, "pop": 18.0,
		"t0": 0.035, "t1": 0.46, "split1": 0.54, "split2": 0.82, "hop1": 8.0, "hop2": 2.5,
		"start_angle": 0.0, "spin": 2.1, "dust_at": -1.0,
	},
	"casing_shard": {
		"origin_offset": Vector2(-4.0, -4.0), "start_lift": 62.0, "pop": 26.0,
		"t0": 0.025, "t1": 0.54, "split1": 0.50, "split2": 0.78, "hop1": 11.0, "hop2": 3.0,
		"start_angle": 0.0, "spin": 3.2, "dust_at": -1.0,
	},
}

var elapsed := 0.0
var done := false
var impact_audio_enabled := false
var _origin := Vector2.ZERO
var _pieces: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []
var _puffs: Array[Dictionary] = []
var _impact_burst_done := false
var _handoff_mode := false


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	y_sort_enabled = true


func setup_standalone(snapshot: Dictionary, instant := false) -> void:
	_clear()
	_handoff_mode = false
	_origin = Vector2.ZERO
	var base_angle := float(snapshot.get("angle", 0.0))
	var head_angle := float(snapshot.get("head_angle", base_angle))
	var definitions: Array[Dictionary] = PARTS.create_pieces(snapshot)
	var entries: Array[Dictionary] = []
	for def in definitions:
		var target_pos: Vector2 = Vector2(def.offset).rotated(base_angle)
		var target_angle := base_angle + float(def.angle)
		if def.id == "sensor_head":
			target_angle = head_angle
		entries.append({
			"id": String(def.id),
			"texture": def.texture,
			"size": def.size,
			"mass": float(def.mass),
			"target_pos": target_pos,
			"target_angle": target_angle,
			"head_angle": head_angle,
		})
	_build_pieces(entries, Vector2.ZERO, base_angle, instant)


func setup_handoff(origin_local: Vector2, base_angle: float, entries: Array[Dictionary], instant := false) -> void:
	_clear()
	_handoff_mode = true
	_origin = origin_local
	_build_pieces(entries, origin_local, base_angle, instant)


func finish_immediately() -> void:
	if done:
		return
	elapsed = DURATION
	done = true
	set_physics_process(false)
	_update_visuals()
	finished.emit()


func _clear() -> void:
	for p in _pieces:
		var pivot: Node2D = p.pivot
		if is_instance_valid(pivot):
			pivot.queue_free()
	_pieces.clear()
	_sparks.clear()
	_puffs.clear()
	elapsed = 0.0
	done = false
	_impact_burst_done = false


func _build_pieces(entries: Array[Dictionary], origin_local: Vector2, base_angle: float, instant: bool) -> void:
	for entry in entries:
		var id: String = entry.id
		var cfg: Dictionary = CHOREOGRAPHY.get(id, CHOREOGRAPHY["steel_shard"])
		var texture: Texture2D = entry.texture
		var size: Vector2 = entry.size
		var pivot := Node2D.new()
		add_child(pivot)
		var sprite := Sprite2D.new()
		sprite.texture = texture
		sprite.scale = size / texture.get_size()
		pivot.add_child(sprite)
		var start_ground: Vector2 = origin_local + Vector2(cfg.origin_offset).rotated(base_angle)
		var start_rot: float = float(entry.get("head_angle", base_angle)) if id == "sensor_head" else base_angle + float(cfg.start_angle)
		_pieces.append({
			"id": id,
			"cfg": cfg,
			"pivot": pivot,
			"sprite": sprite,
			"size": size,
			"mass": float(entry.mass),
			"resting_y": size.y * 0.34,
			"start_ground": start_ground,
			"target_ground": Vector2(entry.target_pos),
			"start_angle": start_rot,
			"target_angle": float(entry.target_angle),
			"ground": start_ground,
			"lift": float(cfg.start_lift),
			"dust_spawned": instant,
		})
	if instant:
		elapsed = DURATION
		done = true
		set_physics_process(false)
		_update_visuals()
		return
	_spawn_sparks(origin_local + Vector2(0.0, -60.0), 8, 52.0, 118.0, 0.24)
	_spawn_sparks(origin_local + Vector2(0.0, -28.0), 5, 34.0, 78.0, 0.20)
	elapsed = 0.0
	done = false
	set_physics_process(true)
	_update_visuals()


func _spawn_sparks(at: Vector2, count: int, min_speed: float, max_speed: float, lifetime: float) -> void:
	for i in count:
		var angle := (TAU * float(i) / float(maxi(count, 1))) + sin(float(i) * 3.7 + at.x * 0.13) * 0.32
		var speed := lerpf(min_speed, max_speed, fmod(absf(sin(float(i) * 5.3 + at.y * 0.07)), 1.0))
		_sparks.append({
			"pos": at,
			"vel": Vector2.from_angle(angle) * speed + Vector2(0.0, -34.0),
			"age": 0.0,
			"life": lifetime * lerpf(0.72, 1.15, fmod(float(i) * 0.37, 1.0)),
		})


func _spawn_dust(ground: Vector2, scale_factor: float) -> void:
	for i in 4:
		var angle := float(i) * (TAU * 0.25) + 0.35 + fmod(ground.x * 0.05, 0.8)
		_puffs.append({
			"pos": ground + Vector2.from_angle(angle) * (3.0 * scale_factor),
			"vel": Vector2.from_angle(angle) * (16.0 * scale_factor) + Vector2(0.0, -7.0),
			"radius": (3.2 + float(i % 2) * 1.4) * scale_factor,
			"age": 0.0,
			"life": 0.24 + float(i % 2) * 0.06,
		})


func _physics_process(delta: float) -> void:
	if done:
		return
	var previous_elapsed := elapsed
	elapsed = minf(elapsed + delta, DURATION)
	if impact_audio_enabled and previous_elapsed < COLLAPSE_SOUND_START and elapsed >= COLLAPSE_SOUND_START:
		_play_collapse_sound()
	for spark in _sparks:
		spark.age += delta
		spark.pos += spark.vel * delta
		spark.vel.y += 280.0 * delta
	for puff in _puffs:
		puff.age += delta
		puff.pos += puff.vel * delta
		puff.vel *= maxf(0.0, 1.0 - delta * 4.5)
	_update_visuals()
	if elapsed >= DURATION:
		done = true
		set_physics_process(false)
		finished.emit()


func _ballistic_lift(u: float, start_lift: float, pop: float, hop1: float, hop2: float,
		split1: float, split2: float) -> float:
	if u <= 0.0:
		return start_lift
	if u >= 1.0:
		return 0.0
	if u < split1:
		var s := u / split1
		# Parabolic trajectory from start_lift with initial upward pop velocity, hitting 0 at s=1.
		return maxf(0.0, start_lift * (1.0 - s * s) + pop * 4.0 * s * (1.0 - s))
	if u < split2:
		var s := (u - split1) / (split2 - split1)
		return hop1 * 4.0 * s * (1.0 - s)
	var s := (u - split2) / (1.0 - split2)
	return hop2 * 4.0 * s * (1.0 - s)


func _update_visuals() -> void:
	var shudder := Vector2.ZERO
	if elapsed < SHUDDER_END:
		var strength := (1.0 - elapsed / SHUDDER_END) * 2.4
		shudder = Vector2(sin(elapsed * 210.0), cos(elapsed * 170.0) * 0.5) * strength
	for p in _pieces:
		var cfg: Dictionary = p.cfg
		var t0: float = cfg.t0
		var t1: float = cfg.t1
		var u := clampf(inverse_lerp(t0, t1, elapsed), 0.0, 1.0)
		var slide := 1.0 - pow(1.0 - u, 1.65)
		var ground: Vector2 = p.start_ground.lerp(p.target_ground, slide)
		var lift := _ballistic_lift(u, float(cfg.start_lift), float(cfg.pop),
			float(cfg.hop1), float(cfg.hop2), float(cfg.split1), float(cfg.split2))
		var rot_u := smoothstep(0.0, 0.88, u)
		var angle := lerpf(float(p.start_angle), float(p.target_angle), rot_u) + float(cfg.spin) * sin(u * PI) * (1.0 - u)
		if u >= 1.0:
			ground = p.target_ground
			lift = 0.0
			angle = float(p.target_angle)
		elif elapsed < t0:
			ground += shudder
		p.ground = ground
		p.lift = lift
		var pivot: Node2D = p.pivot
		var sprite: Sprite2D = p.sprite
		pivot.position = ground.round()
		sprite.position = Vector2(0.0, -(float(p.resting_y) + lift))
		sprite.rotation = angle
		var dust_at: float = cfg.dust_at
		if dust_at > 0.0 and not p.dust_spawned and elapsed >= dust_at:
			p.dust_spawned = true
			_spawn_dust(ground, 1.35 if p.id == "sensor_head" else 0.95)
			if cfg.get("impact_sparks", false) and not _impact_burst_done:
				_impact_burst_done = true
				_spawn_sparks(ground + Vector2(0.0, -8.0), 6, 36.0, 88.0, 0.22)
		# Brief white-amber hit flash on initial shatter, settling to clean unlit wreck tone.
		if not done and elapsed < 0.08:
			var flash := 1.0 - elapsed / 0.08
			sprite.modulate = Color(1.0 + 0.9 * flash, 1.0 + 0.75 * flash, 1.0 + 0.45 * flash)
		else:
			sprite.modulate = Color.WHITE
	queue_redraw()


func _play_collapse_sound() -> void:
	var sound := AudioStreamPlayer2D.new()
	sound.name = &"SentryCollapseSound"
	sound.stream = COLLAPSE_SOUND
	sound.volume_db = -3.0
	sound.max_distance = 1500.0
	sound.attenuation = 0.45
	# Keep the impact tail audible when the collapse hands off to moving debris.
	get_parent().add_child(sound, true)
	sound.global_position = to_global(_origin)
	sound.finished.connect(sound.queue_free)
	sound.play()


static func stop_collapse_sounds(parent: Node) -> void:
	for child in parent.get_children():
		if child is AudioStreamPlayer2D and child.stream == COLLAPSE_SOUND:
			child.stop()
			child.queue_free()


func _draw() -> void:
	for p in _pieces:
		var mass: float = p.mass
		var size: Vector2 = p.size
		var lift: float = p.lift
		var ground: Vector2 = p.ground.round()
		var altitude := clampf(lift / 68.0, 0.0, 1.0)
		var span := maxf(2.5, 0.30 * size.x) * lerpf(1.0, 0.62, altitude)
		var height := maxf(1.25, 0.085 * size.y) * lerpf(1.0, 0.65, altitude)
		var shade := lerpf(0.24, 0.43, mass) * lerpf(1.0, 0.45, altitude)
		var shadow := PackedVector2Array([
			ground + Vector2(-span, 0.0), ground + Vector2(-span * 0.61, -height),
			ground + Vector2(span * 0.62, -height), ground + Vector2(span, 0.0),
			ground + Vector2(span * 0.57, height), ground + Vector2(-span * 0.66, height),
		])
		draw_colored_polygon(shadow, Color(CONTACT_SHADOW, shade))
	# Initial levitation-core discharge flash.
	if not done and elapsed < 0.14:
		var f := 1.0 - elapsed / 0.14
		var core := _origin + Vector2(0.0, -60.0)
		draw_circle(core, 16.0 * f + 3.0, Color(SPARK_OUTER, 0.34 * f))
		draw_circle(core, 7.5 * f + 1.5, Color(SPARK_CORE, 0.78 * f))
	for puff in _puffs:
		if puff.age >= puff.life:
			continue
		var t: float = puff.age / puff.life
		var r: float = float(puff.radius) * (1.0 + t * 0.95)
		draw_circle(Vector2(puff.pos).round(), r, Color(DUST_TINT, 0.36 * (1.0 - t)))
	for spark in _sparks:
		if spark.age >= spark.life:
			continue
		var t: float = spark.age / spark.life
		var pos := Vector2(spark.pos).round()
		var tail := (pos - Vector2(spark.vel).normalized() * (5.0 * (1.0 - t))).round()
		draw_line(tail, pos, Color(SPARK_OUTER, 0.75 * (1.0 - t)), 2.0)
		draw_rect(Rect2(pos - Vector2.ONE, Vector2(2.0, 2.0)), Color(SPARK_CORE, 0.95 * (1.0 - t)))
