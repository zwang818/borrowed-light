extends Node2D

const ART := preload("claw_stride_art.gd")
const DATA := preload("art/second_encounter/remnant/sentry/frames.json")
const EYES := preload("art/second_encounter/remnant/sentry/eye_points.json")
const SPARK := preload("art/second_encounter/remnant/shared/spark.json")
const BEAM_TEXTURE := "res://tests/manual/b_combat/spine_hauler/art/second_encounter/remnant/sentry/laser_beam.png"
const ROOT := "res://tests/manual/b_combat/spine_hauler/art/second_encounter/remnant/"
const CELL := Vector2(88, 84)
const PIVOT := Vector2(44, 63)
const FPS := 20.0
const WINDUP_RATE := 1.15
const REACH := 470.0
const LABELS := ["", "reboot", "tracking", "lock", "shot", "break", "wreck"]
enum State { OFF, REBOOT, TRACKING, LOCK, SHOT, BREAK, WRECK }

class Eye extends AnimatableBody2D:
	var remnant
	var health := 0

	func apply_damage(_amount: int) -> void:
		pass

	func take_pulse_hit(amount: int, _shooter: Node2D) -> void:
		if amount > 0 and health > 0:
			remnant.break_head()

	func take_directional_pulse_contact(amount: int, shooter: Node2D, _at: Vector2, _normal: Vector2) -> int:
		var before := health
		take_pulse_hit(amount, shooter)
		return before - health

var room
var state := State.OFF
var pending := false
var frame := 0
var age := 0.0
var sector := 0
var axis := Vector2.RIGHT
var tracing := false
var fired := {}
var warning := {}
var shot_count := 0
var reboot_count := 0
var break_count := 0
var last_shot := {}
var body := Sprite2D.new()
var effects := Sprite2D.new()
var eye := Eye.new()
var eye_shape := CircleShape2D.new()
var texture_cache := {}
var spark_frames: SpriteFrames
var beam_texture: Texture2D
var muzzle_world := Vector2.ZERO


func _ready() -> void:
	z_as_relative = false
	z_index = 10
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for layer in [body, effects]:
		layer.centered = false
		layer.position = -PIVOT
		layer.region_enabled = true
		layer.region_filter_clip_enabled = true
		add_child(layer)
	eye.name = "RemnantEye"
	eye.remnant = self
	eye.sync_to_physics = false
	eye.collision_layer = 0
	eye.collision_mask = 0
	var shape := CollisionShape2D.new()
	shape.shape = eye_shape
	eye.add_child(shape)
	add_child(eye)
	reset()


func reset() -> void:
	pending = false
	tracing = false
	warning = {}
	fired = {}
	last_shot = {}
	shot_count = 0
	reboot_count = 0
	break_count = 0
	sector = 0
	axis = Vector2.RIGHT
	_enter(State.OFF)
	_set_eye(false)
	hide()
	queue_redraw()


func durability_changed(before: int, after: int, maximum: int) -> void:
	if after <= 0:
		pending = false
		cancel_shot()
	elif room.preview_remnant_laser and state == State.OFF and before * 2 > maximum and after * 2 <= maximum:
		pending = true


func cancel_shot() -> void:
	tracing = false
	warning = {}
	fired = {}
	if state in [State.LOCK, State.SHOT]:
		_enter(State.TRACKING)
	queue_redraw()


func break_head() -> void:
	if eye.health == 0 or state in [State.OFF, State.BREAK, State.WRECK]:
		return
	_set_eye(false)
	cancel_shot()
	_enter(State.BREAK)
	break_count += 1
	_present_frame()
	_spark(eye.global_position, -axis, 0.62)


func advance(dt: float, art: ART, ordinary: bool, blocked: bool) -> void:
	if pending and ordinary and state == State.OFF:
		pending = false
		_enter(State.REBOOT)
		reboot_count += 1
		show()
	if state == State.OFF:
		return
	_follow(art)
	if state == State.REBOOT and frame == 0:
		_aim()
	if blocked:
		cancel_shot()
	tracing = not blocked
	if (state == State.REBOOT and ordinary) or (not blocked and state in [State.TRACKING, State.LOCK, State.SHOT]) or state == State.BREAK:
		age += dt
		var seconds := _frame_seconds()
		while age + 0.000001 >= seconds:
			age -= seconds
			_next_frame()
			if state == State.WRECK:
				break
			seconds = _frame_seconds()
	if state == State.TRACKING and not blocked:
		_aim()
	_present_frame()
	if not blocked and state in [State.TRACKING, State.LOCK]:
		warning = _trace()
	queue_redraw()


func _frame_seconds() -> float:
	return 1.0 / (FPS * WINDUP_RATE) if state in [State.TRACKING, State.LOCK] else 1.0 / FPS


func _follow(art: ART) -> void:
	var at := ART.socket(art.presented_pose.rear_segments[0]) + Vector2(0, -12.0)
	var stride = room.stride
	if art == stride.art and String(stride.shown_clip).begins_with("walk/"):
		var heading: String = ART.DIRECTIONS[stride.shown_direction]
		at = ART.socket(DATA.data.walk_mounts[heading][stride.shown_frame].bay)
	global_position = art.global_transform * at
	global_scale = Vector2.ONE * art.global_transform.x.length()


func _next_frame() -> void:
	frame += 1
	var data: Dictionary = DATA.data.states[LABELS[state]]
	if frame < int(data.frames):
		return
	match state:
		State.REBOOT, State.SHOT:
			_enter(State.TRACKING)
		State.TRACKING:
			_aim()
			if global_position.distance_to(_target()) <= REACH:
				_enter(State.LOCK)
			else:
				frame = 0
		State.LOCK:
			_enter(State.SHOT)
			_present_frame()
			fired = _trace()
			last_shot = fired.duplicate()
			shot_count += 1
			if not fired.wall.is_empty() or fired.player:
				_spark(fired.at, fired.wall.get("normal", -axis), 0.55)
			if fired.player and not room.hero.is_dead:
				room.hero.apply_damage(1)
		State.BREAK:
			_enter(State.WRECK)


func _enter(next: State) -> void:
	state = next
	frame = 0
	age = 0.0


func _target() -> Vector2:
	return room.runner.feet.global_position + Vector2(0, -20)


func _aim() -> void:
	var toward := global_position.direction_to(_target())
	sector = posmod(roundi(toward.angle() / (TAU / 16.0)), 16)
	axis = (global_transform * _muzzle("tracking", 0)).direction_to(_target())
	if axis.is_zero_approx():
		axis = Vector2.from_angle(sector * TAU / 16.0)


func _muzzle(name: String, index: int) -> Vector2:
	return ART.socket(DATA.data.states[name].muzzle[sector][index]) - PIVOT


func _trace() -> Dictionary:
	return room.skills.space.shot_trace(muzzle_world, muzzle_world + axis * REACH, _target(), 14.0)


func _present_frame() -> void:
	var name: String = LABELS[state]
	var cell := Rect2(Vector2(frame, sector) * CELL, CELL)
	body.texture = _texture("sentry/" + name + "_body.png")
	effects.texture = _texture("sentry/" + name + "_fx.png")
	body.region_rect = cell
	effects.region_rect = cell
	var local_muzzle := _muzzle(name, frame)
	muzzle_world = global_transform * local_muzzle
	var exposed: bool = EYES.data[sector] != null and (state in [State.TRACKING, State.LOCK, State.SHOT]
		or (state == State.REBOOT and frame >= 17))
	if exposed:
		var eye_socket := ART.socket(EYES.data[sector]) - PIVOT + local_muzzle - _muzzle("tracking", 0)
		eye.global_position = global_transform * eye_socket
		eye_shape.radius = 3.6
	_set_eye(exposed)


func _set_eye(exposed: bool) -> void:
	var value := int(exposed)
	if eye.health == value:
		return
	eye.health = value
	eye.set_deferred("collision_layer", 4 if exposed else 0)


func _texture(path: String) -> Texture2D:
	if not texture_cache.has(path):
		texture_cache[path] = load(ROOT + path)
	return texture_cache[path]


func _spark(at: Vector2, outward: Vector2, size_factor: float) -> void:
	if spark_frames == null:
		var info: Dictionary = SPARK.data
		var cell_size := ART.socket(info.cell)
		var sheet := _texture("shared/spark.png")
		spark_frames = SpriteFrames.new()
		spark_frames.set_animation_speed(&"default", float(info.fps))
		spark_frames.set_animation_loop(&"default", false)
		spark_frames.set_meta("pivot", ART.socket(info.pivot))
		for i in int(info.frames):
			var tile := AtlasTexture.new()
			tile.atlas = sheet
			tile.region = Rect2(Vector2(i % int(info.columns), i / int(info.columns)) * cell_size, cell_size)
			tile.filter_clip = true
			spark_frames.add_frame(&"default", tile)
	room.combat.fx.spawn(spark_frames, at, outward.angle(), size_factor)


func _draw() -> void:
	if not tracing:
		return
	if state in [State.TRACKING, State.LOCK] and not warning.is_empty():
		var tint := Color(1.0, 0.25, 0.18, 0.36 if state == State.TRACKING else 0.84)
		draw_line(to_local(warning.from), to_local(warning.at), tint, 1.0)
	elif state == State.SHOT and frame < 3 and not fired.is_empty():
		if beam_texture == null:
			beam_texture = load(BEAM_TEXTURE)
		var start := to_local(fired.from)
		var end := to_local(fired.at)
		draw_set_transform(start, start.angle_to_point(end))
		draw_texture_rect(beam_texture, Rect2(0.0, -3.5, start.distance_to(end), 7.0), false)
		draw_set_transform(Vector2.ZERO)
