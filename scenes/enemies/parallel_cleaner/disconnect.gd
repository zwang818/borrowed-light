extends Node2D
## The encounter owns progression. This node plays the knockdown and unplug animation.
signal chassis_landed
signal victory_cue

const FOLD := preload("res://scenes/enemies/parallel_cleaner/disconnect.gdshader")
const CONTACT := preload("res://assets/audio/mechanicals/disconnect_contact.wav")
const STRUT := preload("res://assets/audio/mechanicals/disconnect_strut.wav")
const CHASSIS := preload("res://assets/audio/mechanicals/disconnect_chassis.wav")
const RELAY := preload("res://assets/audio/mechanicals/01_servo_warning.wav")
const LATCH := preload("res://assets/audio/mechanicals/08_duct_latch.wav")
const HITSTOP := 0.06
const KNEEL := 0.21
const PULL := 0.57
const UNPLUG := 0.66
const SLAM := 0.84
const VICTORY_AT := SLAM + 0.20
const END := 1.30
const LEFT_PORT := Vector2(76, 55)
const RIGHT_PORT := Vector2(135, 54)
# These must match the deformation of the upper armor in disconnect.gdshader.
const LEG_MOUNT_UV := 0.54

var shell := Sprite2D.new()
var fold := ShaderMaterial.new()
var fixture := Node2D.new()
var details := Node2D.new()
var animation := AnimationPlayer.new()
var clock := 0.0
var ready_to_unplug := false
var executing := false
var holding := false
var prior_speed := 1.0
var struck_pose: Sprite2D
var hit_at := Vector2.INF
var socket_left := true
var socket_assigned := false
var left_drop := 0.0
var right_drop := 0.0
var foot_line := 0.0
var reaches_from := Vector2.ZERO
var shoulder := Vector2.ZERO
var body_shift := Vector2.ZERO
var approach_offset := Vector2.ZERO
var standby_audio: AudioStreamPlayer
var execution_time := 0.0:
	set(value):
		var previous := execution_time
		execution_time = value
		if executing:
			_animate_execution(previous, value)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	shell.centered = false
	shell.z_index = 1
	fold.shader = FOLD
	shell.material = fold
	add_child(shell)
	fixture.z_index = 2
	add_child(fixture)
	fixture.draw.connect(_draw_fixture)
	fixture.hide()
	details.z_index = 8
	add_child(details)
	details.draw.connect(_draw_details)
	animation.root_node = NodePath("..")
	add_child(animation)

	var sequence := Animation.new()
	sequence.length = END
	var track := sequence.add_track(Animation.TYPE_VALUE)
	sequence.track_set_path(track, NodePath(".:execution_time"))
	sequence.value_track_set_update_mode(track, Animation.UPDATE_CONTINUOUS)
	sequence.track_insert_key(track, 0.0, 0.0)
	sequence.track_insert_key(track, END, END)
	var library := AnimationLibrary.new()
	library.add_animation(&"unplug", sequence)
	animation.add_animation_library(&"", library)
	animation.animation_finished.connect(_finish_execution)
	set_process(false)


func configure(texture: Texture2D, anchor: Vector2, art_scale: float, mirrored: bool) -> void:
	shell.texture = texture
	shell.scale = Vector2.ONE * art_scale
	shell.position = -anchor * art_scale
	shell.flip_h = mirrored
	fold.set_shader_parameter("mirrored", mirrored)
	foot_line = anchor.y / texture.get_height()
	fold.set_shader_parameter("foot_line", foot_line)


func set_stand(world_position: Vector2) -> void:
	socket_left = to_local(world_position).x < 0.0
	socket_assigned = true
	fixture.show()
	fixture.queue_redraw()


func leave_wreck() -> void:
	_set_fold(0.55, 0.51, 1.0)
	shell.show()
	fixture.show()
	fixture.queue_redraw()
	details.hide()
	set_process(false)


func wait_at_socket(original: Sprite2D) -> void:
	struck_pose = original
	_cancel_hitstop()
	animation.stop()
	executing = false
	execution_time = 0.0
	clock = KNEEL
	ready_to_unplug = true
	struck_pose.hide()
	shell.show()
	details.show()
	_stop_relay()
	set_process(true)


func begin(original: Sprite2D, contact: Vector2) -> void:
	struck_pose = original
	hit_at = to_local(contact)
	shell.hide()
	details.queue_redraw()
	_sound(CONTACT, -5.0)
	holding = true
	prior_speed = Engine.time_scale
	Engine.time_scale = 0.001
	var timer := Timer.new()
	timer.one_shot = true
	timer.ignore_time_scale = true
	timer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(timer)
	timer.timeout.connect(_release_hitstop)
	timer.start(HITSTOP)


func _release_hitstop() -> void:
	if not holding:
		return
	_cancel_hitstop()
	struck_pose.hide()
	shell.show()
	set_process(true)


func _cancel_hitstop() -> void:
	if holding:
		Engine.time_scale = prior_speed
		holding = false


func _exit_tree() -> void:
	_cancel_hitstop()


func _process(delta: float) -> void:
	var previous := clock
	clock += delta
	if previous < KNEEL and clock >= KNEEL:
		ready_to_unplug = true
		_sound(STRUT, -6.0)
	if ready_to_unplug:
		var twitch := pow(maxf(0.0, sin((clock - KNEEL) * 11.0)), 3.0)
		_set_fold(0.42, 0.02 - twitch * 0.036, 0.0)
		if int((clock - KNEEL) / 1.65) > int((previous - KNEEL) / 1.65):
			standby_audio = _sound(RELAY, -23.0)
	else:
		_set_fold(0.42 * ease(clampf(clock / KNEEL, 0.0, 1.0), 2.2), 0.02, 0.0)
	fixture.queue_redraw()
	details.queue_redraw()


func execute(feet: Vector2, arm_root: Vector2, step_in: Vector2) -> void:
	ready_to_unplug = false
	reaches_from = to_local(feet)
	shoulder = to_local(arm_root)
	approach_offset = step_in
	executing = true
	execution_time = 0.0
	set_process(false)
	animation.play(&"unplug")


func _animate_execution(previous: float, time: float) -> void:
	var brace := (smoothstep(0.15, 0.32, time) - smoothstep(0.35, PULL, time)) * 0.09
	brace += smoothstep(PULL, UNPLUG, time) * 0.13
	var shift := -5.0 * smoothstep(0.03, 0.20, time)
	shift += 3.0 * (smoothstep(0.21, 0.32, time) - smoothstep(0.35, 0.47, time))
	shift += 13.0 * smoothstep(PULL, 0.77, time)
	var away := _pull_direction()
	body_shift = approach_offset * (1.0 - smoothstep(0.0, 0.14, time))
	body_shift += Vector2(away.x, 0.3 * away.y) * shift
	var fall := ease(clampf((time - UNPLUG) / (SLAM - UNPLUG), 0.0, 1.0), 2.5)
	var rebound := smoothstep(SLAM, 0.88, time) - smoothstep(0.88, 0.97, time)
	_set_fold(0.42 + 0.13 * fall - 0.023 * rebound, 0.02 - brace + 0.62 * fall - 0.05 * rebound, float(time >= UNPLUG))
	if previous < 0.30 and time >= 0.30:
		_sound(LATCH, -17.0)
	if previous < UNPLUG and time >= UNPLUG:
		_stop_relay()
		_sound(LATCH, -3.0)
		_sound(CONTACT, -7.0)
	if previous < SLAM and time >= SLAM:
		_sound(CHASSIS, -2.0)
		chassis_landed.emit()
	if previous < VICTORY_AT and time >= VICTORY_AT:
		victory_cue.emit()
	fixture.queue_redraw()
	details.queue_redraw()


func _finish_execution(_name: StringName) -> void:
	executing = false
	leave_wreck()


func _set_fold(left: float, right: float, power_loss: float) -> void:
	left_drop = left
	right_drop = right
	fold.set_shader_parameter("left_drop", left)
	fold.set_shader_parameter("right_drop", right)
	fold.set_shader_parameter("claw_tuck", smoothstep(0.04, 0.42, left))
	fold.set_shader_parameter("power_loss", power_loss)


func _socket_pixel() -> Vector2:
	return LEFT_PORT if socket_left != shell.flip_h else RIGHT_PORT


func _armor_point(pixel: Vector2) -> Vector2:
	var texture_size := shell.texture.get_size()
	var drawn_x := texture_size.x - pixel.x if shell.flip_h else pixel.x
	var drop := lerpf(left_drop, right_drop, smoothstep(0.28, 0.72, drawn_x / texture_size.x))
	var mount := foot_line + (LEG_MOUNT_UV - foot_line) * (1.0 - 1.40 * drop)
	var y := mount + (pixel.y / texture_size.y - LEG_MOUNT_UV) * (1.0 - 0.25 * drop)
	return shell.position + Vector2(drawn_x, y * texture_size.y) * shell.scale


func socket() -> Vector2:
	return to_global(_armor_point(_socket_pixel()))


func _pull_direction() -> Vector2:
	return Vector2.LEFT if socket_left else Vector2.RIGHT


func _plug_tip(port: Vector2) -> Vector2:
	if not executing:
		return port
	var time := execution_time
	var away := _pull_direction()
	var loosen := smoothstep(0.19, 0.32, time) - smoothstep(0.35, 0.46, time)
	var tip := port + away * (2.5 * loosen + 4.0 * smoothstep(PULL, UNPLUG, time))
	if time >= UNPLUG:
		var pull := smoothstep(UNPLUG, 0.79, time)
		tip += away * (4.0 + 17.0 * pull) + Vector2(0.0, lerpf(-3.0, 7.0, pull))
	return tip


func _draw_fixture() -> void:
	var port := _armor_point(_socket_pixel()).round()
	var powered := ready_to_unplug or (executing and execution_time < UNPLUG)
	var pulse := 0.0
	if ready_to_unplug and socket_assigned:
		pulse = pow(0.5 + 0.5 * cos((clock - KNEEL) * TAU / 0.86), 2.0)
		fixture.draw_circle(port, 14.0, Color(1.0, 0.58, 0.28, 0.05 + pulse * 0.12))
		fixture.draw_circle(port, 9.0, Color(1.0, 0.70, 0.41, 0.08 + pulse * 0.20))
		fixture.draw_arc(port, 8.0 + 5.0 * (1.0 - pulse), 0.0, TAU, 24, Color(1.0, 0.78, 0.47, pulse * 0.65), 1.0, true)

	var bezel := Color("8c7e68") if powered else Color("4d5048")
	fixture.draw_rect(Rect2(port - Vector2(6, 4), Vector2(12, 8)), Color("181b1a"))
	fixture.draw_rect(Rect2(port - Vector2(5, 3), Vector2(10, 6)), bezel, false, 1)
	fixture.draw_rect(Rect2(port - Vector2(3, 2), Vector2(6, 4)), Color("090d0e"))
	if powered:
		var lamp := Color("d47538").lerp(Color("fff0ad"), 0.18 + 0.82 * pulse)
		fixture.draw_rect(Rect2(port + Vector2(-2, -2), Vector2(4, 3)), lamp)
		fixture.draw_rect(Rect2(port + Vector2(-1, -2), Vector2(2, 1)), Color("fff0b8"))


func _draw_details() -> void:
	if holding or clock < 0.11:
		if hit_at.is_finite():
			_draw_glint(hit_at, clock / 0.11, 1.0)
		return
	if not executing:
		return

	var port := _armor_point(_socket_pixel()).round()
	var time := execution_time
	var away := _pull_direction()
	var unplugged := time >= UNPLUG
	var tip := _plug_tip(port)

	if time < SLAM:
		var pixel := _socket_pixel()
		var inboard := 1.0 if pixel == LEFT_PORT else -1.0
		var cable_start := _armor_point(pixel + Vector2(inboard * 9.0, -6.0)).round()
		var bend := (cable_start + tip) * 0.5 + Vector2(0, 1.0 if not unplugged else 8.0)
		var cable := PackedVector2Array([cable_start, bend.round(), tip.round()])
		details.draw_polyline(cable, Color("1a191b"), 3)
		details.draw_polyline(cable, Color("906e4e"), 1)
		if time < 0.18 or unplugged:
			details.draw_rect(Rect2(tip.round() - Vector2(3, 2), Vector2(6, 4)), Color("2b2825"))
			details.draw_rect(Rect2(tip.round() - Vector2(2, 1), Vector2(4, 1)), Color("dcaa68"))

	if time < SLAM:
		var rest := reaches_from + body_shift + Vector2(away.x * -8.0, -14.0)
		var hand := rest.lerp(tip, smoothstep(0.03, 0.18, time)).round()
		var shoulder_now := shoulder + body_shift
		var elbow := shoulder_now.lerp(hand, 0.53) + Vector2(0, lerpf(8.0, 2.0, smoothstep(PULL, UNPLUG, time)))
		var arm := PackedVector2Array([shoulder_now.round(), elbow.round(), hand])
		details.draw_polyline(arm, Color("282325"), 8)
		details.draw_line(arm[0], arm[1], Color("b88d68"), 5)
		details.draw_line(arm[1], arm[2], Color("b3a18a"), 5)
		details.draw_line(arm[1] + Vector2(0, -1), arm[2] + Vector2(0, -1), Color("e1ceb1"), 2)
		details.draw_rect(Rect2(arm[1] - Vector2(2, 2), Vector2(4, 4)), Color("694d3a"))
		details.draw_rect(Rect2(hand - Vector2(3, 2), Vector2(6, 5)), Color("5c493a"))
		details.draw_rect(Rect2(hand - Vector2(2, 2), Vector2(4, 2)), Color("e0bd91"))
	if unplugged and time < UNPLUG + 0.14:
		_draw_glint(port, (time - UNPLUG) / 0.14, 1.45)


func _draw_glint(at: Vector2, age: float, size: float) -> void:
	var fade := 1.0 - smoothstep(0.0, 1.0, age)
	var cold := Color(0.84, 0.96, 1.0, fade)
	details.draw_rect(Rect2(at - Vector2(2, 2), Vector2(4, 4)), cold)
	for i in 6:
		var ray := Vector2.from_angle(i * TAU / 6.0 + 0.24)
		var reach := 10.0 if i % 2 == 0 else 6.0
		details.draw_line(at + ray * (2.0 + age * 6.0), at + ray * (reach + age * 5.0) * size, cold, 1.5)


func _stop_relay() -> void:
	if is_instance_valid(standby_audio):
		standby_audio.stop()
		standby_audio.queue_free()
		standby_audio = null


func _sound(stream: AudioStream, db: float) -> AudioStreamPlayer:
	var voice := AudioStreamPlayer.new()
	voice.stream = stream
	voice.volume_db = db
	add_child(voice)
	voice.finished.connect(voice.queue_free)
	voice.play()
	return voice
