@tool
extends Node2D

const HOUSINGS := [
	preload("res://assets/sprites/environment/thorax/parts/rail_lamp.png"),
	preload("res://assets/sprites/environment/thorax/parts/work_lamp.png"),
	preload("res://assets/sprites/environment/thorax/parts/floor_lamp.png"),
]
const WINDOWS := [
	[Rect2(-12, -0.15, 6, 1.9), Rect2(-3.1, -0.15, 6, 1.9), Rect2(6, -0.15, 6, 1.9)],
	[Rect2(-8.6, 6, 17.3, 4.2)],
	[Rect2(-5.1, -4.4, 10.2, 2.6), Rect2(-5.1, 1.8, 10.2, 2.6)],
]
const ENERGIES := [0.82, 1.12, 0.69]
const WINDOW_COLOR := Color("ffdc9e")

@export_enum("Rail", "Work", "Floor") var style: int = 0:
	set(value):
		style = value
		queue_redraw()
@export var light_radius: float = 232.0
@export_range(0.0, 2.0, 0.05) var energy_scale := 1.0
@export var spill_offset := Vector2.ZERO

var _pool: PointLight2D
var _fade: Tween
var _powered := false
var _warning_brightness := 1.0
var _brightness := 0.0:
	set(value):
		_brightness = value
		_update_brightness()


func _draw() -> void:
	var housing: Texture2D = HOUSINGS[style]
	var extent := housing.get_size() * 0.5
	draw_texture_rect(housing, Rect2(-extent * 0.5, extent), false)
	if _brightness > 0.0:
		for window: Rect2 in WINDOWS[style]:
			draw_rect(window, Color(WINDOW_COLOR, _brightness * _warning_brightness))


func configure_pool(texture: Texture2D) -> void:
	_pool = PointLight2D.new()
	_pool.name = "Pool"
	_pool.position = spill_offset
	_pool.texture = texture
	_pool.texture_scale = light_radius * 2.0 / texture.get_width()
	_pool.color = Color(1, 0.84, 0.58)
	_pool.energy = 0.0
	_pool.enabled = false
	_pool.shadow_enabled = true
	_pool.shadow_filter = Light2D.SHADOW_FILTER_PCF5
	add_child(_pool)


func set_powered(powered: bool, cast_light: bool) -> void:
	_pool.enabled = powered and cast_light
	if powered == _powered:
		return
	_powered = powered
	if _fade != null:
		_fade.kill()
	if powered:
		_fade = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_fade.tween_property(self, "_brightness", 1.0, 0.26)
	else:
		_brightness = 0.0


func set_warning_brightness(amount: float) -> void:
	if is_equal_approx(_warning_brightness, amount):
		return
	_warning_brightness = amount
	_update_brightness()


func _update_brightness() -> void:
	_pool.energy = ENERGIES[style] * energy_scale * _brightness * _warning_brightness
	queue_redraw()
