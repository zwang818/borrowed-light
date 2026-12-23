extends Node2D
## Deck stencil and compact spinal-fluid tap. The encounter supplies pressure and progress.

const FIXTURE := preload("res://scenes/levels/spine/spine_interaction_fixture.gd")
const FIXTURE_FINISH := preload("res://scenes/levels/spine/spine_fixture_finish.gdshader")
const USE_RECT := Rect2(-18, -16, 36, 32)
const STENCIL := Color(0.75, 0.55, 0.32, 0.8)
const CORNER_LIGHT := Color("#f4b769")
const STENCIL_SHADOW := Color(0.20, 0.13, 0.12, 0.42)

var _tap := FIXTURE.new()
var _filling := false


func _ready() -> void:
	var finish := ShaderMaterial.new()
	finish.shader = FIXTURE_FINISH
	_tap.name = &"PressureTap"
	_tap.kind = &"fluid"
	_tap.position.x = 31.0
	_tap.scale = Vector2.ONE * 0.40
	_tap.material = finish
	add_child(_tap)


func set_pressure(fraction: float, progress: float) -> void:
	_tap.set_fluid_state(fraction, progress)
	var filling := progress >= 0.0
	if _filling != filling:
		_filling = filling
		queue_redraw()


func _draw() -> void:
	var paint := FIXTURE.AMBER if _filling else STENCIL
	for side in [-1, 1]:
		for end in [-1, 1]:
			var corner := USE_RECT.get_center() + USE_RECT.size * 0.5 * Vector2(side, end)
			var bracket := PackedVector2Array([
				corner - Vector2(7 * side, 0), corner, corner - Vector2(0, 7 * end),
			])
			draw_polyline(bracket, STENCIL_SHADOW, 3.0)
			draw_polyline(bracket, Color("#ffda92") if _filling else CORNER_LIGHT, 1.5)
	for x in [-8, -2, 4]:
		draw_rect(Rect2(x, -5, 4, 10), STENCIL_SHADOW)
		draw_rect(Rect2(x + 1, -4, 2, 6), paint)
		draw_rect(Rect2(x, 3, 4, 1), paint)
