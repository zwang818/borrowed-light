extends RefCounted

const CYAN := [Color("#d5faff"), Color("#55d5f7"), Color("#1d73a7"), Color("#154b6b00")]
const COPPER := [Color("#ffedc4"), Color("#ffab5a"), Color("#b9673e"), Color("#93452a00")]
const WALL_CLIP := preload("res://bracket_pulse_fx/wall_clip.gdshader")

static var _chip: ImageTexture


static func wall_clip(at: Vector2, normal: Vector2) -> ShaderMaterial:
	var clip := ShaderMaterial.new()
	clip.shader = WALL_CLIP
	clip.set_shader_parameter("pfx_clip_plane", Vector3(normal.x, normal.y, -at.dot(normal)))
	return clip


static func make(amount: int, lifetime: float, direction: Vector2, minimum: float,
		maximum: float, ramp: Array, seed: int, one_shot := false, spread := 20.0) -> GPUParticles2D:
	var p := GPUParticles2D.new()
	p.emitting = false
	p.amount = amount
	p.lifetime = lifetime
	p.one_shot = one_shot
	p.explosiveness = 1.0 if one_shot else 0.0
	p.randomness = 0.18 if one_shot else 0.30
	p.fixed_fps = 60
	p.interpolate = false
	p.local_coords = false
	p.use_fixed_seed = true
	p.seed = seed
	p.visibility_rect = Rect2(-380, -140, 760, 280)
	p.texture = _shard_texture()

	var m := ParticleProcessMaterial.new()
	m.particle_flag_disable_z = true
	m.direction = Vector3(direction.x, direction.y, 0.0)
	m.spread = spread
	m.gravity = Vector3.ZERO
	m.initial_velocity_min = minimum
	m.initial_velocity_max = maximum
	m.damping_min = 90.0
	m.damping_max = 200.0
	m.angle_min = -35.0
	m.angle_max = 35.0
	m.angular_velocity_min = -340.0
	m.angular_velocity_max = 340.0
	m.scale_min = 0.60
	m.scale_max = 1.25
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray(ramp)
	gradient.offsets = PackedFloat32Array([0.0, 0.28, 0.69, 1.0])
	var ink := GradientTexture1D.new()
	ink.gradient = gradient
	m.color_ramp = ink
	p.process_material = m
	return p


static func _shard_texture() -> Texture2D:
	if _chip == null:
		var img := Image.create_empty(5, 3, false, Image.FORMAT_RGBA8)
		for point in [Vector2i(2, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1),
				Vector2i(3, 1), Vector2i(4, 1), Vector2i(2, 2), Vector2i(3, 2)]:
			img.set_pixelv(point, Color.WHITE)
		_chip = ImageTexture.create_from_image(img)
	return _chip
