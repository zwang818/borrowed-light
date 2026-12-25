extends RefCounted
## Shared optical display primitives. All drawing uses the control's local size.

const ALERT := Color("ff9b73")
const LIGHT := Color("6bffed")
const WHITE := Color("ecffff")
const MUTED := Color("a2c4ce")
const ROBOT := preload("res://assets/sprites/title/xiaoyi_greeting.png")


static func gradient(left: Color, right: Color) -> GradientTexture1D:
	var texture := GradientTexture1D.new()
	texture.gradient = Gradient.new()
	texture.gradient.colors = PackedColorArray([left, right])
	return texture


static func backdrop(parent: Node) -> TextureRect:
	var shade := TextureRect.new()
	shade.texture = gradient(Color("000e19fa"), Color("00162699"))
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	parent.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return shade


static func dial(parent: Control, height: float) -> CenterContainer:
	var holder := CenterContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.custom_minimum_size.y = height
	parent.add_child(holder)
	var glow := GradientTexture2D.new()
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5, 0.5)
	glow.fill_to = Vector2(1, 0.5)
	glow.gradient = Gradient.new()
	glow.gradient.colors = PackedColorArray([Color("26cbde35"), Color("26cbde00")])
	holder.draw.connect(_dial_face.bind(holder, glow))
	return holder


static func _dial_face(c: Control, glow: Texture2D) -> void:
	var center := c.size * 0.5
	var r := minf(center.x, center.y) * 0.92
	var tint := Color(LIGHT, 0.58)
	c.draw_texture_rect(glow, Rect2(center - Vector2.ONE*r, Vector2.ONE*r*2), false)
	c.draw_arc(center, r*0.85, 0, TAU, 144, Color(LIGHT, 0.32), 1, true)
	for i in 96:
		var angle := TAU*i/96
		var dir := Vector2.from_angle(angle)
		var tick := 0.90 if i%6 == 0 else 0.964
		c.draw_line(center + dir*r*tick, center + dir*r, tint, 1, true)
		if i%2 == 0:
			c.draw_arc(center, r*0.72, angle, angle+0.044, 4, Color(LIGHT, 0.38), 1, true)
		if i%24 == 0:
			c.draw_arc(center, r*0.89, angle-0.14, angle+0.14, 12, LIGHT, 2, true)
			c.draw_line(center + dir*r*0.65, center + dir*r*1.06, tint, 1, true)


static func portrait(parent: Control) -> Control:
	var face := dial(parent, 326)
	var sprite := TextureRect.new()
	var atlas := AtlasTexture.new()
	atlas.atlas = ROBOT
	atlas.region = Rect2(Vector2.ZERO, (ROBOT.get_size()/Vector2(4, 2)).floor())
	sprite.texture = atlas
	sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sprite.custom_minimum_size = Vector2(246, 246)
	sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.add_child(sprite)
	return face


static func draw_signal_loss(c: Control) -> void:
	var trace := PackedVector2Array([Vector2(0, 20), Vector2(38, 20), Vector2(46, 14),
		Vector2(51, 24), Vector2(59, 2), Vector2(67, 36), Vector2(74, 20), Vector2(101, 20),
		Vector2(108, 16), Vector2(115, 24), Vector2(122, 20), Vector2(147, 20)])
	c.draw_polyline(trace, Color(ALERT, 0.12), 7, true)
	c.draw_polyline(trace, ALERT, 2, true)
	for x in [154, 162]:
		c.draw_line(Vector2(x, 26), Vector2(x + 5, 14), ALERT, 2, true)
	c.draw_line(Vector2(175, 20), Vector2(c.size.x, 20), Color(MUTED, 0.45), 1)
	c.draw_circle(Vector2(c.size.x - 3, 20), 3, ALERT)


static func action(button: Button, symbol: String) -> void:
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_size_override("font_size", 20)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var surface := StyleBoxTexture.new()
		surface.content_margin_left = 64
		if state in ["normal", "disabled"]:
			surface.texture = gradient(Color("163944cc"), Color("21434a36"))
		else:
			surface.texture = gradient(Color("19898dcc"), Color("18616938"))
		button.add_theme_stylebox_override(state, surface)
	button.add_theme_color_override("font_color", WHITE)
	button.add_theme_color_override("font_focus_color", WHITE)
	button.add_theme_color_override("font_disabled_color", Color("719099"))
	if button.focus_mode != Control.FOCUS_NONE:
		button.mouse_entered.connect(func():
			if not button.disabled:
				button.grab_focus()
		)
	button.draw.connect(_action_face.bind(button, symbol))


static func _action_face(b: Button, symbol: String) -> void:
	var lit := not b.disabled and (b.has_focus() or b.is_hovered())
	var color := LIGHT if lit else MUTED
	b.draw_rect(Rect2(0, b.size.y-1, b.size.x, 1), Color(color, 0.44))
	var mid := b.size.y/2
	if lit:
		b.draw_rect(Rect2(0, 0, 3, b.size.y), LIGHT)
		b.draw_set_transform(Vector2(b.size.x-30, mid))
		b.draw_polyline(PackedVector2Array([Vector2(-3,-6), Vector2(3,0), Vector2(-3,6)]), LIGHT, 2, true)
	b.draw_set_transform(Vector2(31, mid))
	match symbol:
		"check":
			b.draw_polyline(PackedVector2Array([Vector2(-9,0), Vector2(-3,6), Vector2(9,-7)]), color, 2, true)
		"back":
			b.draw_line(Vector2(-8,0), Vector2(9,0), color, 2)
			b.draw_polyline(PackedVector2Array([Vector2(-1,-7), Vector2(-8,0), Vector2(-1,7)]), color, 2, true)
		"play":
			b.draw_polyline(PackedVector2Array([Vector2(-6,-8), Vector2(8,0), Vector2(-6,8), Vector2(-6,-8)]), color, 2, true)
		"retry":
			b.draw_arc(Vector2.ZERO, 8, -2.9, 2.4, 32, color, 2, true)
			b.draw_polyline(PackedVector2Array([Vector2(-9,-9), Vector2(-9,-1), Vector2(-2,-1)]), color, 2)
		"controls":
			b.draw_rect(Rect2(-11, -7, 22, 14), color, false, 2.0)
			for kx in [-6, -1, 4]:
				b.draw_rect(Rect2(kx, -3, 2, 2), color, true)
			b.draw_line(Vector2(-6, 3), Vector2(6, 3), color, 2.0)
		"settings":
			for pair in [[-6, -3], [0, 4], [6, -1]]:
				var y: float = pair[0]
				var kx: float = pair[1]
				b.draw_line(Vector2(-10, y), Vector2(10, y), color, 2.0)
				b.draw_rect(Rect2(kx - 2, y - 2.5, 4, 5), color, true)
		"medal":
			b.draw_polyline(PackedVector2Array([Vector2(-7,-9), Vector2(7,-9), Vector2(7,4), Vector2(0,10), Vector2(-7,4), Vector2(-7,-9)]), color, 2, true)
			for y in [-4, 1]:
				b.draw_line(Vector2(-3,y), Vector2(3,y), color, 2)
		"home":
			b.draw_polyline(PackedVector2Array([Vector2(-10,0), Vector2(0,-9), Vector2(10,0)]), color, 2, true)
			b.draw_polyline(PackedVector2Array([Vector2(-7,-2), Vector2(-7,8), Vector2(7,8), Vector2(7,-2)]), color, 2)
	b.draw_set_transform(Vector2.ZERO)


static func station(frame: Control) -> VBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 36)
	frame.add_child(row)
	var scope := dial(row, 288)
	scope.name = "Scope"
	scope.custom_minimum_size.x = 310
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.alignment = BoxContainer.ALIGNMENT_CENTER
	details.add_theme_constant_override("separation", 12)
	row.add_child(details)
	return details
