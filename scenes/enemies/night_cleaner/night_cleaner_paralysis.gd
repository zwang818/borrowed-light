extends "res://addons/pixelfx_particles/core/pfx_effect.gd"
## Origin at Xiao Yi's feet. The arcs stay below the face and outside the hands.

const PULSES_PER_SECOND := 24.0
const ARC_EDGE := Color(0.19, 0.48, 0.91)
const ARC_CORE := Color(0.77, 0.95, 1.0)


func _process(delta: float) -> void:
	var redraw := not is_done()
	super._process(delta)
	if redraw:
		queue_redraw()


func _draw() -> void:
	if is_done():
		return
	var pulse := floori(t * PULSES_PER_SECOND)
	var fade := 1.0 - smoothstep(duration * 0.62, duration, t)
	var lead := -1.0 if pulse % 2 == 0 else 1.0
	var jump := float(pulse % 3) - 1.0
	_draw_joint_arc(lead, jump, fade)
	_draw_joint_arc(-lead, -jump, fade * 0.61)
	var grounding := PackedVector2Array([
		Vector2(-12, -5), Vector2(-17, -1), Vector2(-6, 2),
		Vector2(-2, -1 + jump), Vector2(6, 2), Vector2(12, -3),
	])
	_draw_current(grounding, fade * 0.70)


func _draw_joint_arc(side: float, jump: float, opacity: float) -> void:
	var bolts := PackedVector2Array([
		Vector2(side * 13, -23), Vector2(side * (19 + jump), -20),
		Vector2(side * 16, -16 + jump), Vector2(side * (23 + jump), -13),
		Vector2(side * 17, -11), Vector2(side * 12, -7),
	])
	_draw_current(bolts, opacity)


func _draw_current(points: PackedVector2Array, opacity: float) -> void:
	draw_polyline(points, Color(ARC_EDGE, opacity), 3.0)
	draw_polyline(points, Color(ARC_CORE, opacity), 1.35)
