extends Control
## Short spoken lines share the dialogue glass without blocking play or owning a timer.

const OPTICAL := preload("res://scenes/gameplay/optical_ui.gd")
const FONT := preload("res://scenes/gameplay/thorax_story_font.tres")
const GOLD := Color("edbc7e")

var _glass := glass()
var _name := ""
var _message := ""
var _font_size := 18


static func glass() -> Texture2D:
	return OPTICAL.gradient(Color("031d2cfa"), Color("042334ef"))


static func draw_glass(frame: Control, surface: Texture2D) -> void:
	frame.draw_texture_rect(surface, Rect2(Vector2.ZERO, frame.size), false)
	for y in range(0, int(frame.size.y), 4):
		frame.draw_rect(Rect2(0, y, frame.size.x, 1), Color(OPTICAL.LIGHT, 0.026))
	frame.draw_rect(Rect2(0, 0, frame.size.x, 1), Color(OPTICAL.LIGHT, 0.46))
	frame.draw_rect(Rect2(0, 0, 2, frame.size.y), OPTICAL.LIGHT)


static func waveform(frame: Control, start: Vector2, tint: Color) -> void:
	for h in [4, 9, 15, 7, 12, 6, 3]:
		frame.draw_rect(Rect2(start.x, start.y - h * 0.5, 2, h), tint)
		start.x += 4


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	size_flags_horizontal = SIZE_SHRINK_CENTER
	size_flags_vertical = SIZE_SHRINK_CENTER
	hide()


func present(speaker: String, message: String, font_size := 18) -> void:
	if visible and _name == speaker and _message == message and _font_size == font_size:
		return
	_name = speaker
	_message = message
	_font_size = font_size
	var width := FONT.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	custom_minimum_size = Vector2(124 + width, font_size + 22)
	show()
	queue_redraw()


func _draw() -> void:
	draw_glass(self, _glass)
	var tint := GOLD if _name == "小一" else OPTICAL.LIGHT
	var y := roundf(size.y / 2)
	waveform(self, Vector2(16, y), tint)
	draw_string(FONT, Vector2(54, y + 6), _name, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, tint)
	draw_line(Vector2(98, y - 9), Vector2(98, y + 9), Color(tint, 0.4))
	draw_string(FONT, Vector2(110, y + roundf(_font_size * 0.34)), _message, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, OPTICAL.WHITE)
