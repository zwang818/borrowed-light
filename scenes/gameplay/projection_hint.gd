extends Control
## Project a compact strip behind the existing HUD text, including rebound keys.

var _label: Label
var _notice: bool
var _accent: Color
var _fill := GradientTexture1D.new()
var _edge := GradientTexture1D.new()


func _init(label: Label, notice: bool) -> void:
	_label = label
	_notice = notice
	_accent = Color("ffd28a") if notice else Color("95e5dc")
	_fill.gradient = Gradient.new()
	_fill.gradient.offsets = PackedFloat32Array([0.0, 0.13, 0.87, 1.0])
	_fill.gradient.colors = PackedColorArray([
		Color("04101944"), Color("06121bee"), Color("06121bee"), Color("04101944")
	])
	_edge.gradient = Gradient.new()
	_edge.gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	_edge.gradient.colors = PackedColorArray([Color(_accent, 0), _accent, Color(_accent, 0)])
	mouse_filter = MOUSE_FILTER_IGNORE
	show_behind_parent = true
	label.add_theme_color_override("font_color", Color("fff2cd") if notice else Color("e2fffb"))
	label.add_theme_color_override("font_shadow_color", Color("03090e"))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.add_child(self)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	label.draw.connect(queue_redraw)


func _draw() -> void:
	if _label.text.is_empty():
		return
	var font := _label.get_theme_font("font")
	var font_size := _label.get_theme_font_size("font_size")
	var measured := font.get_multiline_string_size(_label.text, HORIZONTAL_ALIGNMENT_LEFT,
			-1, font_size)
	var span := minf(size.x, ceilf(measured.x))
	var half := ceilf(span / 2.0) + (40 if _notice else 30)
	var center := (size / 2.0).round()
	if _notice:
		center.x -= 10 # Balance the extra left padding reserved for the waveform.
	var height := maxf(44 if _notice else 36, measured.y + 10)
	if _label.get_line_count() > 1:
		height = maxf(height, size.y + 12)
	var strip := Rect2(center - Vector2(half, ceilf(height / 2)), Vector2(half * 2, height))
	draw_texture_rect(_fill, strip, false)
	for y in [strip.position.y, strip.end.y - 2]:
		draw_texture_rect(_edge, Rect2(strip.position.x, y, strip.size.x, 2), false, Color(1, 1, 1, 0.65))
	for side in [-1, 1]:
		for i in range(-4, 5):
			var x: float = center.x + side * (half - 1 - 2 * absi(i))
			draw_rect(Rect2(x - 1, center.y + i * 2 - 1, 2, 2), _accent)
	if _notice:
		var wave := Vector2(strip.position.x + 28, center.y)
		for i in range(-2, 3):
			var bar := 10 if i == 0 else 4
			draw_rect(Rect2(wave.x + i * 4 - 1, wave.y - bar, 2, bar * 2), _accent)
		draw_rect(Rect2(wave.x - 6, wave.y - 1, 12, 2), _accent)
