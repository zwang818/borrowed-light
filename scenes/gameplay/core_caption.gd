extends Control

@onready var line: Label = $Line
var shade := GradientTexture2D.new()
var glow := GradientTexture2D.new()

func _ready() -> void:
	for texture in [shade, glow]:
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.5)
		texture.fill_to = Vector2(1, 0.5)
		texture.gradient = Gradient.new()
		texture.gradient.offsets = PackedFloat32Array([0, 0.54, 1])
	shade.width = 512
	shade.gradient.colors = PackedColorArray([Color("10122bf5"), Color("181934df"), Color("332f5800")])
	glow.gradient.colors = PackedColorArray([Color("ffe3bdff"), Color("ffa37448"), Color("ff916000")])
	line.add_theme_constant_override("outline_size", 3)
	line.add_theme_color_override("font_outline_color", Color("110e24aa"))
	resized.connect(queue_redraw)

func _draw() -> void:
	var center := size * 0.5
	var em := float(line.get_theme_font_size("font_size"))
	var width := line.get_theme_font("font").get_string_size(line.text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(em)).x
	var radius := Vector2(maxf(center.x, width * 0.72), maxf(center.y, line.size.y * 0.6))
	draw_texture_rect(shade, Rect2(center - radius, radius * 2), false)
	var space := center.x - width * 0.5
	if space < em * 2.2:
		return
	var unit := minf(em, space / 4.0)
	for side in [-1, 1]:
		var axis := Vector2(side, 0)
		var star := center + axis * (width * 0.5 + unit * 1.8)
		var ink := Color("ffebd8cf")
		var stroke := maxf(1, unit * 0.032)
		draw_polyline_colors(PackedVector2Array([star - axis * unit, star, center + axis * center.x]),
			PackedColorArray([ink, ink, Color(ink, 0)]), stroke, true)
		var orbit := PackedVector2Array()
		for i in 65:
			var point := Vector2.from_angle(TAU * i / 64) * Vector2(1.05, 0.36)
			orbit.append(star + point.rotated(side * 0.54) * unit)
		draw_polyline(orbit, Color("efdff1bc"), stroke, true)
		for offset: float in [-0.83, 1.18]:
			draw_circle(star + axis * unit * offset, unit * 0.066, ink, true, -1, true)
		var halo := Vector2.ONE * unit * 0.58
		draw_texture_rect(glow, Rect2(star - halo, halo * 2), false)
		draw_circle(star, unit * 0.12, Color("fff4df"), true, -1, true)
