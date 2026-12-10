extends "res://addons/pixelfx_particles/core/pfx_effect.gd"
## The contact core stays legible under the thorax's ambient tint.

const FLASH_SECONDS := 0.10
const FLECK_SECONDS := 0.19
const FLECK_PATHS := [Vector2(22, -9), Vector2(18, 8), Vector2(-14, -9)]


func _process(delta: float) -> void:
	var redraw := t < FLECK_SECONDS
	super._process(delta)
	if redraw:
		queue_redraw()


func _draw() -> void:
	if t >= FLECK_SECONDS:
		return
	var travel := t / FLECK_SECONDS
	var fleck := Color(1.0, 0.66, 0.28, 1.0 - smoothstep(0.36, 1.0, travel))
	for end in FLECK_PATHS:
		draw_rect(Rect2((end * sqrt(travel)).round(), Vector2(3, 2)), fleck)
	if t >= FLASH_SECONDS:
		return
	var flash_alpha := 1.0 - smoothstep(0.047, FLASH_SECONDS, t)
	var copper := Color(1.0, 0.67, 0.28, flash_alpha)
	var white := Color(0.91, 0.98, 1.0, flash_alpha)
	draw_rect(Rect2(-4, -4, 8, 8), Color(0.31, 0.20, 0.13, flash_alpha))
	draw_rect(Rect2(-10, -1, 24, 2), copper)
	draw_rect(Rect2(-1, -6, 2, 12), copper)
	draw_rect(Rect2(-2, -2, 4, 4), white)
	draw_rect(Rect2(-6, -1, 16, 2), white)
	draw_rect(Rect2(-1, -5, 2, 10), white)
