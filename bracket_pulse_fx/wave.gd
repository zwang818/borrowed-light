extends Node2D
## Presentation-only projectile. Its origin is the leading edge of the wave.

const FLIGHT := preload("res://bracket_pulse_fx/borrowed-light-bracket-expansion.png")
const BREAK := preload("res://bracket_pulse_fx/borrowed-light-bracket-dispersal.png")
const BOLT := preload("res://addons/pixelfx_particles/fx/projectiles/laser-bolt.tscn")
const CHIPS := preload("res://bracket_pulse_fx/particles.gd")
const END_TIME := 0.15

var _body: Sprite2D
var _atlas: AtlasTexture
var _stripes: Array[ColorRect] = []
var _edges: Array[GPUParticles2D] = []
var _progress := 0.0
var _age := 0.0
var _end_age := -1.0
var _hold_end_frame := false
var _collided := false
var _burst := false


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 3
	_body = Sprite2D.new()
	_body.centered = false
	_body.offset = Vector2(-62, -30)
	_atlas = AtlasTexture.new()
	_atlas.atlas = FLIGHT
	_atlas.filter_clip = true
	_body.texture = _atlas
	add_child(_body)

	var source := BOLT.instantiate()
	var original := source.get_node("Body") as ColorRect
	var ramp := PackedVector4Array([
		Vector4(0.035, 0.12, 0.23, 0.0), Vector4(0.07, 0.25, 0.37, 0.0),
		Vector4(0.08, 0.38, 0.62, 0.0), Vector4(0.16, 0.55, 0.74, 0.44),
		Vector4(0.24, 0.71, 0.86, 0.66), Vector4(0.39, 0.83, 0.95, 0.8),
		Vector4(0.67, 0.94, 1.0, 0.88), Vector4(0.88, 0.99, 1.0, 0.92)
	])
	for i in range(2):
		var side := -1.0 if i == 0 else 1.0
		var stripe := ColorRect.new()
		stripe.name = "UpperFlow" if i == 0 else "LowerFlow"
		stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stripe.size = Vector2(28, 8)
		stripe.z_index = 1
		var flow := original.material.duplicate() as ShaderMaterial
		flow.set_shader_parameter("size", Vector2(28, 8))
		flow.set_shader_parameter("center", Vector2(-10, 0))
		flow.set_shader_parameter("len", 22.0)
		flow.set_shader_parameter("cols", ramp)
		flow.set_shader_parameter("palette_size", 0)
		flow.set_shader_parameter("alpha_scale", 1.0)
		flow.set_shader_parameter("translucent", true)
		stripe.material = flow
		add_child(stripe)
		_stripes.append(stripe)

		var grains := CHIPS.make(12, 0.105, Vector2(-1.0, side * 0.48), 55.0, 165.0,
			CHIPS.CYAN, 2301 + i)
		grains.name = "UpperTipParticles" if i == 0 else "LowerTipParticles"
		grains.amount_ratio = 0.64
		add_child(grains)
		_edges.append(grains)
	source.free()
	_apply_flight()
	for grains in _edges:
		grains.emitting = true


func set_flight(origin: Vector2, travelled: float, reach: float, delta: float) -> void:
	if _end_age >= 0.0:
		return
	# origin and rotation are world canvas coordinates.
	global_position = origin
	_progress = clampf(travelled / maxf(reach, 0.001), 0.0, 1.0)
	_age += delta
	_apply_flight()


func finish(on_contact: bool) -> void:
	_end_age = 0.0
	_hold_end_frame = not on_contact
	_collided = on_contact
	for grains in _edges:
		grains.emitting = false
	for stripe in _stripes:
		stripe.hide()
	_body.visible = not on_contact
	queue_redraw()


func clip_to_wall(at: Vector2, normal: Vector2) -> void:
	var clip := CHIPS.wall_clip(at, normal)
	for grains in _edges:
		grains.material = clip


func _apply_flight() -> void:
	var frame := mini(31, roundi(_progress * 31.0))
	_atlas.region = Rect2((frame % 5) * 88, floori(frame / 5.0) * 60, 88, 60)
	var u := frame / 31.0
	var half_width := 8.0 + 5.0 * u + 2.0 * u * u
	var hinge := -9.0 - 2.0 * u
	var rail := 3.0 + 12.0 * smoothstep(0.02, 1.0, u)
	var fold_tip := hinge - rail
	for i in range(2):
		var side := -1.0 if i == 0 else 1.0
		var stripe := _stripes[i]
		stripe.scale = Vector2(maxf(rail, 5.0) / 26.0, 0.52)
		stripe.position = Vector2(fold_tip, side * (half_width - 1.6) - 2.0)
		var flow := stripe.material as ShaderMaterial
		flow.set_shader_parameter("t", u * 1.4 + i * 0.11)
		flow.set_shader_parameter("fr", float(frame))
		var grains := _edges[i]
		grains.position = Vector2(fold_tip, side * (half_width - 1.3))
		grains.amount_ratio = lerpf(0.64, 1.0, smoothstep(0.36, 0.88, u))
		var process := grains.process_material as ParticleProcessMaterial
		process.scale_min = lerpf(0.42, 0.72, u)
		process.scale_max = lerpf(0.76, 1.45, u)
		process.angular_velocity_min = -540.0 * u
		process.angular_velocity_max = 540.0 * u
	queue_redraw()


func _process(delta: float) -> void:
	if _end_age < 0.0:
		return
	if _hold_end_frame:
		_hold_end_frame = false
		return
	_end_age += delta
	if _collided:
		if _end_age >= 0.11:
			queue_free()
		return
	if not _burst and _end_age >= 1.0 / 60.0:
		_burst = true
		_atlas.atlas = BREAK
		_body.offset = Vector2(-62, -34)
		for i in range(2):
			var side := -1.0 if i == 0 else 1.0
			var chips := CHIPS.make(4, 0.125, Vector2(-0.34, side), 72.0, 160.0,
				CHIPS.CYAN, 937 + i, true)
			chips.position = Vector2(-17, side * 14)
			add_child(chips)
			chips.restart(true)
	if _burst:
		var frame := clampi(floori(_end_age * 60.0), 0, 8)
		_atlas.region = Rect2((frame % 3) * 90, floori(frame / 3.0) * 68, 90, 68)
	queue_redraw()
	if _end_age >= END_TIME + 0.0001:
		queue_free()


func _draw() -> void:
	if _collided:
		return
	if _burst:
		_draw_core_break()
		return
	if _end_age >= 0.0:
		var rim := PackedVector2Array([Vector2(-11, -14), Vector2(-7, -8),
			Vector2(0, -5), Vector2(0, 5), Vector2(-7, 8), Vector2(-11, 14)])
		draw_polyline(rim, Color("#b8f6ff"), 2.0)
		return

	# Two short segmented tracks. Break up the rear of each one.
	for side in [-1.0, 1.0]:
		var u := _progress
		var y: float = side * (6.0 + 5.0 * u + 2.0 * u * u)
		var x := -12.0 - 14.0 * u
		draw_line(Vector2(x + 1, y), Vector2(x - 9, y + side * 1.5),
			Color(0.20, 0.72, 0.90, 0.66), 1.0)
		draw_line(Vector2(x - 11, y + side * 2), Vector2(x - 19, y + side * 3.5),
			Color(0.14, 0.51, 0.69, 0.42), 1.0)
		var slip := fposmod(_age * 86.0, 7.0)
		draw_rect(Rect2(roundf(x - 22.0 - slip), roundf(y + side * 4.0), 3, 1),
			Color(0.30, 0.68, 0.84, 0.52 - slip * 0.05))


func _draw_core_break() -> void:
	var phase := clampf((_end_age - 1.0 / 60.0) / 0.115, 0.0, 1.0)
	var a := 1.0 - smoothstep(0.11, 1.0, phase)
	for i in range(4):
		var lane := float(i) - 1.5
		var pt := Vector2(-3.0 - phase * (9.0 + 6.0 * absf(lane)),
			lane * (3.0 + 12.0 * phase)).round()
		var shape := PackedVector2Array([pt + Vector2(-3, -1), pt + Vector2(1, -2),
			pt + Vector2(3, 0), pt + Vector2(-1, 2)])
		draw_colored_polygon(shape, Color(0.08, 0.30, 0.52, a))
		draw_line(pt + Vector2(-2, -1), pt + Vector2(1, -1), Color(0.74, 0.96, 1.0, a), 1.0)
