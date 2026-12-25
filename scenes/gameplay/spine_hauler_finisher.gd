extends Node2D
## The waiting lock, then Xiaoyi's stomp and the staged collapse of the gun row.

signal cue(cue_id: StringName, at: Vector2, pitch: float)
signal finished

const ART := preload("res://tests/manual/b_combat/spine_hauler/second_barrage_art.gd")
const VICTORY := preload("res://scenes/gameplay/abdomen_victory_title.gd")
const INPUT := preload("res://scenes/gameplay/input_bindings.gd")
const UI_THEME := preload("res://scenes/gameplay/spine_flow_theme.tres")
const IDLE := preload("res://tests/manual/b_combat/art/xiaoyi/xiaoyi_unarmed_8dir.png")
const FLIGHT := preload("res://assets/sprites/enemies/parallel_cleaner/grab_throw/xiaoyi_flight_atlas.png")
const GROUND := preload("res://assets/sprites/enemies/parallel_cleaner/grab_throw/xiaoyi_ground_atlas.png")
const CLEAN_FRAME := preload("res://tests/manual/b_combat/sprite_frame_cleanup.gd")
const CLIMB_END := 0.38
const APEX := 0.81
const STOMP := ART.FINISH_STOMP
const TITLE_AT := ART.FINISH_TAIL + 0.23
const BANK_COUNT := 4

var waiting := false
var playing := false
var prompt_visible := false
var elapsed := 0.0
var _art: ART
var _camera: Camera2D
var _player
var _start := Vector2.ZERO
var _opening_camera := Vector2.ZERO
var _opening_zoom := Vector2.ONE
var _camera_smoothing := false
var _player_was_visible := true
var _title: VICTORY
var _stand: Texture2D
var _step: Texture2D
var _crouch: Texture2D
var _jump: Texture2D
var _torso: Texture2D


func configure(art: ART, camera: Camera2D, player: CharacterBody2D) -> void:
	_art = art
	_camera = camera
	_player = player
	z_as_relative = false
	z_index = 19
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func offer() -> void:
	waiting = true
	elapsed = 0.0
	_art.present_finisher(0.0)
	queue_redraw()


func begin() -> void:
	_load_poses()
	waiting = false
	prompt_visible = false
	playing = true
	elapsed = 0.0
	_start = _player.feet.global_position
	_player_was_visible = _player.visible
	_player.controls_enabled = false
	_player.velocity = Vector2.ZERO
	_player.encounter_velocity = Vector2.ZERO
	_player.pulse_gun.cancel()
	_player.hide()
	_opening_camera = _camera.get_screen_center_position()
	_opening_zoom = _camera.zoom
	_camera_smoothing = _camera.position_smoothing_enabled
	_camera.position_smoothing_enabled = false
	cue.emit(&"entry/latch", _art.finisher_lock_world(), 1.14)


func cancel() -> void:
	if is_instance_valid(_title):
		_title.hide()
		_title.audio.stop()
		_title.queue_free()
		_title = null
	_restore_player()
	waiting = false
	prompt_visible = false
	elapsed = 0.0
	_art.present_finisher(-1.0)
	queue_redraw()


func advance(delta: float, can_interact: bool) -> void:
	if not waiting and not playing:
		return
	var before := elapsed
	elapsed += delta
	prompt_visible = waiting and can_interact
	queue_redraw()
	if not playing:
		return
	_art.present_finisher(elapsed)
	_frame_camera()
	if before < 0.12 and elapsed >= 0.12:
		cue.emit(&"entry/scrap_light", _art.finisher_lock_world(), 1.10)
	if before < STOMP and elapsed >= STOMP:
		cue.emit(&"state/latch_break", _art.finisher_lock_world(), 0.94)
	for index in BANK_COUNT:
		var impact := _bank_impact(index)
		if before < impact and elapsed >= impact:
			cue.emit(&"entry/scrap_heavy", _art.finisher_landing_world(index), 1.10 - 0.075 * index)
	if before < ART.FINISH_TAIL and elapsed >= ART.FINISH_TAIL:
		cue.emit(&"state/shutdown", _art.finisher_bank_world(BANK_COUNT - 1), 0.95)
	if before < TITLE_AT and elapsed >= TITLE_AT:
		_title = VICTORY.new()
		_title.spine_style = true
		_title.finished.connect(_on_title_finished, CONNECT_ONE_SHOT)
		add_child(_title)


func _bank_impact(index: int) -> float:
	return ART.FINISH_FIRST_DROP + ART.FINISH_DROP_GAP * index


func _on_title_finished() -> void:
	_title = null
	_restore_player()
	queue_redraw()
	finished.emit()


func _restore_player() -> void:
	if not playing:
		return
	playing = false
	_player.visible = _player_was_visible
	_player.controls_enabled = not _player.is_dead
	_camera.position_smoothing_enabled = _camera_smoothing


func _frame_camera() -> void:
	var first := _art.finisher_bank_world(0)
	var last := _art.finisher_bank_world(BANK_COUNT - 1)
	var follow_jump := smoothstep(CLIMB_END, APEX - 0.08, elapsed) * (1.0 - smoothstep(STOMP, STOMP + 0.23, elapsed))
	var close := first + Vector2(-40, 51 - 25.0 * follow_jump)
	var wide := first.lerp(last, 0.48) + Vector2(-51, 8)
	var spread := smoothstep(STOMP + 0.11, _bank_impact(BANK_COUNT - 1), elapsed)
	var intro := smoothstep(0.0, 0.34, elapsed)
	var zoom := lerpf(1.82, 1.39, spread)
	var view := get_viewport_rect().size
	zoom *= minf(view.x / 1152.0, view.y / 648.0)
	var release := smoothstep(TITLE_AT + 1.4, TITLE_AT + 2.3, elapsed)
	var destination := _start.lerp(first, 0.34)
	_camera.global_position = _opening_camera.lerp(close.lerp(wide, spread), intro).lerp(destination, release)
	_camera.zoom = _opening_zoom.lerp(Vector2.ONE * zoom, intro).lerp(_opening_zoom, release)
	var movement := _shake(STOMP) * 4.4
	for index in BANK_COUNT:
		movement += _shake(_bank_impact(index)) * (3.5 + index * 0.28)
	_camera.offset = Vector2(movement, -movement * 0.70)


func _shake(impact: float) -> float:
	var age := elapsed - impact
	return sin(age * 78.0 + 0.5) * exp(-age * 22.0) if age >= 0.0 and age < 0.2 else 0.0


func _draw() -> void:
	if waiting:
		_draw_guide()
	elif playing:
		_draw_actor()
		_draw_impact(_art.finisher_lock_world(), elapsed - STOMP, 2)
		for index in BANK_COUNT:
			_draw_impact(_art.finisher_landing_world(index), elapsed - _bank_impact(index), 5 + index)
	draw_set_transform(Vector2.ZERO)


func _draw_guide() -> void:
	var point := to_local(_art.finisher_lock_world()).round()
	var scale_on_screen := clampf(get_viewport_rect().size.x / 1152.0, 0.8, 1.2) / _camera.zoom.x
	draw_set_transform(point, 0, Vector2.ONE * scale_on_screen)
	var pulse := pow(0.5 + 0.5 * cos(elapsed * TAU / 1.05), 1.35)
	var light := Color("#ff614d").lerp(Color("#ffad83"), pulse)
	for layer in range(7, 0, -1):
		var strength := 0.023 + (8 - layer) * 0.012 + pulse * 0.029
		draw_circle(Vector2.ZERO, 10.0 + layer * (3.5 + pulse), Color("#ff3d3b", strength))
	draw_rect(Rect2(-8, -6, 16, 12), Color("#241114"))
	draw_rect(Rect2(-6, -4, 12, 8), light)
	draw_rect(Rect2(-4, -3, 8, 5), Color("#ffe1bd"))
	draw_rect(Rect2(-2, -2, 4, 3), Color("#fff5e6"))
	for side: float in [-1.0, 1.0]:
		for height: float in [-1.0, 1.0]:
			var corner := Vector2(side * 21, height * 14)
			var bracket := PackedVector2Array([
				corner + Vector2(0, -height * 6), corner, corner + Vector2(-side * 7, 0),
			])
			draw_polyline(bracket, Color("#361417"), 3.7, true)
			draw_polyline(bracket, Color(light, 0.74 + pulse * 0.26), 1.9, true)
	if prompt_visible:
		_draw_prompt()


func _draw_prompt() -> void:
	var panel := Vector2(35, 17)
	var key := INPUT.action_label(&"interact", true)
	var ui_font := UI_THEME.default_font
	var key_width := maxf(21.0, ui_font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 12.0)
	var size := Vector2(111 + key_width, 33)
	draw_polyline(PackedVector2Array([Vector2(21, 9), Vector2(26, 9),
		panel + Vector2(0, 13)]), Color("#d48767"), 1.0, true)
	draw_rect(Rect2(panel + Vector2(0, 2), size), Color("#1c0e13ad"))
	draw_rect(Rect2(panel, size), Color("#2a1b20"))
	draw_rect(Rect2(panel, size), Color("#a36252"), false, 1.0)
	draw_rect(Rect2(panel + Vector2(7, 6), Vector2(key_width, 21)), Color("#59302c"))
	draw_rect(Rect2(panel + Vector2(7, 6), Vector2(key_width, 21)), Color("#dc9770"), false, 1.0)
	draw_string(ui_font, panel + Vector2(13, 22), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#ffe1c2"))
	draw_string(ui_font, panel + Vector2(16 + key_width, 23), "踏落炮架", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("#f9dfcb"))


func _load_poses() -> void:
	if _stand != null:
		return
	var walk := IDLE.get_image()
	_stand = _crop(CLEAN_FRAME.clean_frame(walk.get_region(Rect2i(0, 1302, 222, 214))))
	_step = _crop(CLEAN_FRAME.clean_frame(walk.get_region(Rect2i(222, 1302, 222, 214))))
	var air := FLIGHT.get_image().get_region(Rect2i(288, 96, 96, 96))
	var bounds := air.get_used_rect()
	_jump = _crop(air)
	_torso = ImageTexture.create_from_image(air.get_region(Rect2i(bounds.position,
		Vector2i(bounds.size.x, bounds.size.y - 15))))
	_crouch = _crop(GROUND.get_image().get_region(Rect2i(288, 96, 96, 96)))


func _crop(image: Image) -> Texture2D:
	return ImageTexture.create_from_image(image.get_region(image.get_used_rect()))


func _draw_actor() -> void:
	var lock := _art.finisher_lock_world()
	var platform := lock + Vector2(0, 13)
	var ground := _start
	var lift := 0.0
	var squash := 1.0
	var pose := _stand
	if elapsed < CLIMB_END:
		var step := smoothstep(0.0, CLIMB_END - 0.08, elapsed)
		ground = _start.lerp(platform, step)
		lift = 13.0 * sin(step * PI * 0.5)
		pose = _step if step < 0.9 else _crouch
		squash = lerpf(1.02, 0.84, smoothstep(CLIMB_END - 0.14, CLIMB_END, elapsed))
	elif elapsed < STOMP:
		var rise := clampf(inverse_lerp(CLIMB_END, APEX, elapsed), 0.0, 1.0)
		var fall := clampf(inverse_lerp(APEX, STOMP, elapsed), 0.0, 1.0)
		ground = platform + Vector2(-13.0 * sin(rise * PI * 0.5) * (1.0 - fall), 0)
		lift = lerpf(13.0, 70.0, 1.0 - pow(1.0 - rise, 2.7)) - 57.0 * fall * fall
		pose = _jump
	elif elapsed < STOMP + 0.18:
		ground = platform
		lift = 13.0
		pose = _crouch
		squash = 0.84
	elif elapsed < STOMP + 0.60:
		var hop := clampf(inverse_lerp(STOMP + 0.18, STOMP + 0.60, elapsed), 0.0, 1.0)
		ground = platform.lerp(_start, smoothstep(0.0, 1.0, hop))
		lift = 13.0 * (1.0 - hop) + 22.0 * sin(hop * PI)
		pose = _jump
	else:
		pose = _crouch if elapsed < STOMP + 0.75 else _stand
	draw_set_transform(to_local(ground).round(), 0, Vector2(1.0, 0.39))
	draw_circle(Vector2.ZERO, maxf(9.0, 15.0 - lift * 0.06),
		Color(0.11, 0.06, 0.07, lerpf(0.52, 0.17, minf(1.0, lift / 70.0))))
	draw_set_transform(to_local(ground - Vector2(0, lift)).round(), 0, Vector2(1.0 + (1.0 - squash) * 0.38, squash))
	if elapsed >= APEX and elapsed < STOMP + 0.09:
		var extension := smoothstep(APEX, STOMP, elapsed)
		_leg(Vector2(-10, -15), Vector2(-6, -11), Color("#7f645b"))
		_leg(Vector2(8, -15).lerp(Vector2(4, -10), extension),
			Vector2(12, -12).lerp(Vector2(0, -2), extension), Color("#d6ae86"))
		var torso_size := _torso.get_size() * (44.0 / _torso.get_height())
		draw_texture_rect(_torso, Rect2(Vector2(-torso_size.x * 0.5, -torso_size.y - 16.0), torso_size), false)
	else:
		var size := pose.get_size() * (51.0 / pose.get_height())
		draw_texture_rect(pose, Rect2(Vector2(-size.x * 0.5, -size.y), size), false)
	draw_set_transform(Vector2.ZERO)


func _leg(knee: Vector2, boot: Vector2, tone: Color) -> void:
	var joints := PackedVector2Array([Vector2(-2, -19), knee, boot])
	draw_polyline(joints, Color("#2e2020"), 9.0)
	draw_polyline(joints, tone, 5.0)
	draw_rect(Rect2(boot.round() - Vector2(4, 1), Vector2(10, 4)), Color("#3a2929"))
	draw_rect(Rect2(boot.round() - Vector2(2, 2), Vector2(6, 2)), tone.lightened(0.12))


func _draw_impact(world: Vector2, age: float, seed: int) -> void:
	if age < 0.0 or age > 0.59:
		return
	var at := to_local(world)
	var flash := 1.0 - smoothstep(0.0, 0.10, age)
	draw_circle(at, 17.0 + age * 44.0, Color("#ffb669", flash * 0.16))
	draw_circle(at, 4.0 + age * 27.0, Color("#fff1cc", flash * 0.84))
	for index in 16:
		var angle := fposmod(float(index * 37 + 29 * seed), 93.0) / 93.0 * TAU
		var axis := Vector2.from_angle(angle)
		var speed := 55.0 + float((index * 19 + seed * 5) % 98)
		var tip := at + axis * speed * age + Vector2(0, age * age * 64.0)
		var tail := tip - axis * minf(9.0, 1.0 + age * 42.0)
		draw_line(tail.round(), tip.round(), Color("#ffbd82", (1.0 - age / 0.59) * 0.85), 1.0)
