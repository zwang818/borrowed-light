extends Node2D

const CHIPS := preload("res://bracket_pulse_fx/particles.gd")
const METAL := preload("res://assets/audio/mechanicals/02_shell_hit.wav")
const POWER_DOWN := preload("res://tests/manual/b_combat/audio/enemy_shutdown.wav")
const IRON := [Color("#e6edf0"), Color("#b1bec5"), Color("#78828b"), Color("#64707a00")]

var core_flash := false
var strong_flash := false
var age := 0.0


func play(at: Vector2, outward: Vector2, core: bool, heavy := false, audible := true) -> void:
	global_position = at
	core_flash = core
	strong_flash = heavy
	var direction := outward.normalized() if not outward.is_zero_approx() else Vector2.UP
	global_rotation = direction.angle()
	var count := 14 if heavy else (8 if core else 4)
	var chips := CHIPS.make(count, 0.24 if core else 0.14, direction, 48.0, 158.0 if heavy else 91.0,
		CHIPS.COPPER if core else IRON,
		hash(at + Vector2.ONE * Engine.get_physics_frames()), true, 36.0)
	add_child(chips)
	chips.global_rotation = 0.0
	chips.emitting = true
	if audible:
		var audio := AudioStreamPlayer2D.new()
		audio.stream = METAL
		audio.volume_db = -2.0 if heavy else -6.0
		audio.pitch_scale = 0.77 if heavy else randf_range(1.15, 1.30)
		add_child(audio)
		audio.play()
	if heavy:
		var shutdown := AudioStreamPlayer2D.new()
		shutdown.stream = POWER_DOWN
		shutdown.volume_db = -5.0
		add_child(shutdown)
		shutdown.play()
		var decay := create_tween().set_ignore_time_scale(true)
		decay.tween_property(shutdown, "pitch_scale", 0.55, 0.22)
	queue_redraw()


func _process(delta: float) -> void:
	age += delta
	if age >= (0.92 if strong_flash else 0.28):
		queue_free()
	elif age < 0.18:
		queue_redraw()


func _draw() -> void:
	if not core_flash:
		if age < 0.04:
			draw_line(Vector2(-1, -4), Vector2(0, 4), Color(0.87, 0.91, 0.95, 1.0 - age / 0.04), 2.0)
		return
	if age >= 0.12:
		return
	var strength := 1.0 - age / 0.12
	var white := Color(1.0, 0.99, 0.91, strength)
	var copper := Color(1.0, 0.64, 0.28, strength * 0.85)
	var half := 3.0 if strong_flash else 2.0
	draw_rect(Rect2(-half, -half, 2.0 * half, 2.0 * half), white)
	draw_polyline(PackedVector2Array([Vector2(2, -7), Vector2(3, -3), Vector2.ZERO,
		Vector2(5, 2), Vector2(8, 6)]), copper, 2.0)
	draw_line(Vector2(2, 0), Vector2(12, -2), white, 2.0)
	if strong_flash:
		draw_polyline(PackedVector2Array([Vector2(2, 0), Vector2(8, -5), Vector2(11, -2),
			Vector2(18, -8)]), copper, 2.0)
