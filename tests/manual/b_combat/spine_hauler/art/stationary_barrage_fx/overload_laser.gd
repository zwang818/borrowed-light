extends Node2D
## A timed rail discharge. The nozzle is local (0, 0) and the beam points along +X.

const STRIP_HEIGHT := 48.0
const IGNITION := 0.045
const FADE_FROM := 0.48
const DURATION := 0.8

@export_range(8.0, 1600.0, 1.0, "or_greater") var beam_length := 640.0
@export_range(0.18, 1.0, 0.01) var strength := 1.0

@onready var _body: ColorRect = $BeamBody
@onready var _body_material: ShaderMaterial = _body.material
@onready var _stream: GPUParticles2D = $RailCurrent
@onready var _terminal: GPUParticles2D = $EndSparks
@onready var _terminal_light: ColorRect = $EndLight
@onready var _terminal_material: ShaderMaterial = _terminal_light.material

var _age := 0.0
var _reached_end := false


func configure(length: float, power: float = 1.0) -> void:
	beam_length = maxf(length, 8.0)
	strength = clampf(power, 0.18, 1.0)


func _ready() -> void:
	_body.position = Vector2(0.0, -STRIP_HEIGHT * 0.5)
	_body.size = Vector2(beam_length, STRIP_HEIGHT)
	_body_material.set_shader_parameter(&"beam_length", beam_length)
	_body_material.set_shader_parameter(&"power", strength)
	_body_material.set_shader_parameter(&"effect_age", 0.0)

	# Seed short streaks across the corridor, with room to move before the end.
	var material := _stream.process_material as ParticleProcessMaterial
	var speed_factor := clampf(beam_length / 165.0, 0.04, 1.0)
	material.initial_velocity_min *= speed_factor
	material.initial_velocity_max *= speed_factor
	var margin := material.initial_velocity_max * _stream.lifetime + 2.0
	var start := minf(4.0, beam_length * 0.15)
	var end := maxf(start, beam_length - margin)
	_stream.position.x = (start + end) * 0.5
	_stream.visibility_rect = Rect2(-beam_length, -28.0, beam_length * 2.0, 56.0)
	material.emission_box_extents = Vector3((end - start) * 0.5, 7.5 * strength, 0.0)
	_stream.self_modulate.a = 0.0
	_stream.emitting = true

	_terminal.position.x = beam_length
	_terminal.self_modulate.a = lerpf(0.55, 1.0, strength)
	_terminal_light.position.x = beam_length - _terminal_light.size.x * 0.5
	_terminal_material.set_shader_parameter(&"radius", 18.0 * sqrt(strength))
	_terminal_material.set_shader_parameter(&"alpha", 0.0)


func _process(delta: float) -> void:
	_age += delta
	if _age >= DURATION:
		queue_free()
		return

	_body_material.set_shader_parameter(&"effect_age", _age)
	_stream.self_modulate.a = smoothstep(0.02, IGNITION + 0.04, _age) \
		* (1.0 - smoothstep(FADE_FROM, DURATION - 0.03, _age)) * strength
	if _age >= FADE_FROM:
		_stream.emitting = false

	if _age >= IGNITION and not _reached_end:
		_reached_end = true
		_terminal.emitting = true
	var flash := smoothstep(IGNITION * 0.7, IGNITION, _age) \
		* (1.0 - smoothstep(IGNITION + 0.045, 0.29, _age))
	_terminal_material.set_shader_parameter(&"alpha", flash * strength * 0.68)
