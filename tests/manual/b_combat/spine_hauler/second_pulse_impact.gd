extends Node2D

const CHIPS := preload("res://bracket_pulse_fx/particles.gd")
const METAL := preload("res://assets/audio/mechanicals/02_shell_hit.wav")
const DARK_COPPER := [Color("#d09162"), Color("#996345"), Color("#583726"), Color("#58372600")]

var core_flash := false
var age := 0.0


func play(at: Vector2, outward: Vector2, core: bool) -> void:
	global_position = at
	core_flash = core
	var direction := outward.normalized() if not outward.is_zero_approx() else Vector2.UP
	global_rotation = direction.angle()
	if not core:
		var chips := CHIPS.make(5, 0.22, direction, 62.0, 114.0, DARK_COPPER,
			hash(at + Vector2.ONE * Engine.get_physics_frames()), true, 36.0)
		add_child(chips)
		chips.global_rotation = 0.0
		chips.emitting = true
	var audio := AudioStreamPlayer2D.new()
	audio.stream = METAL
	audio.volume_db = -11.0
	audio.pitch_scale = 1.43 if core else 0.95
	add_child(audio)
	audio.play()
	queue_redraw()


func _process(delta: float) -> void:
	age += delta
	if age >= 0.28:
		queue_free()
	elif core_flash:
		queue_redraw()


func _draw() -> void:
	if not core_flash or age >= 0.08:
		return
	var strength := 1.0 - age / 0.08
	var white := Color(1.0, 0.99, 0.91, strength)
	draw_polyline(PackedVector2Array([Vector2(1, -7), Vector2(3, -2), Vector2(0, 0),
		Vector2(5, 2), Vector2(7, 6)]), white, 2.0)
	draw_line(Vector2(2, 0), Vector2(12, -2), white, 1.0)
