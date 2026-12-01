extends Node2D
## Draws the projectile and particles. The host supplies movement and the actual collision point.

const FLIGHT := preload("pixelfx_flight.gd")
const PUFF_SHADER := preload("fire_puff.gdshader")
const MUZZLE := preload("res://addons/pixelfx_particles/fx/projectiles/muzzle-pistol.tscn")
const IMPACT := preload("res://addons/pixelfx_particles/fx/impacts/hit-spark.tscn")
const STREAK := preload("res://addons/pixelfx_particles/textures/streak6.png")
const HOT := [Color("#fff0b4"), Color("#ffad4f"), Color("#f56b2a"), Color("#ad3c2300")]
const ASH := [Color("#a87861"), Color("#574645dc"), Color("#44393dc4"), Color("#32282d00")]
const EMBER := [Color("#fff0c2"), Color("#ffc26b"), Color("#e56f30"), Color("#99492300")]
const BURST_LIFE := 1.8

var _phase := 0
var _age := 0.0
var _aim := Vector2.RIGHT
var _flight: Sprite2D
var _blob: Texture2D


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_blob = _white_texture()


func launch(muzzle: Vector2, bearing: Vector2, size := 1.0, flash := true) -> void:
	_phase = 1
	_age = 0.0
	_aim = bearing.normalized()
	if _aim.is_zero_approx():
		_aim = Vector2.RIGHT
	global_position = muzzle
	global_rotation = _aim.angle()
	if flash:
		_muzzle_flash()
	_flight = FLIGHT.create(self)
	_flight.scale = Vector2.ONE * FLIGHT.DISPLAY_SCALE * size


func set_flight(world_center: Vector2, direction: Vector2, size := 1.0) -> void:
	if not direction.is_zero_approx():
		_aim = direction.normalized()
	global_position = world_center
	global_rotation = _aim.angle()
	_flight.scale = Vector2.ONE * FLIGHT.DISPLAY_SCALE * size


func detonate(world_contact: Vector2, contact_normal: Vector2) -> void:
	if _phase != 1:
		return
	if is_instance_valid(_flight):
		var trail_transform := _flight.global_transform
		_flight.top_level = true
		_flight.global_transform = trail_transform
		FLIGHT.stop(_flight)
	_phase = 2
	_age = 0.0
	global_position = world_contact
	global_rotation = 0.0
	_terminal_burst(contact_normal)


func _muzzle_flash() -> void:
	var origin := Node2D.new()
	add_child(origin)
	origin.top_level = true
	origin.global_transform = global_transform
	var source := MUZZLE.instantiate()
	for node_name in ["Sparks", "SparksLight"]:
		var beam := source.get_node(node_name) as GPUParticles2D
		beam.owner = null
		source.remove_child(beam)
		beam.scale = Vector2.ONE * 1.4
		beam.modulate.a = .75
		origin.add_child(beam)
		beam.restart(true)
	source.free()
	_emitter(origin, 26, .22, Vector2.RIGHT, 105, 290, 42,
		Vector2(0, -80), .38, 1.0, HOT, 163, 0)
	get_tree().create_timer(.75, false).timeout.connect(origin.queue_free)


func _terminal_burst(normal: Vector2) -> void:
	var bearing := Vector2.RIGHT if normal.is_zero_approx() else normal
	var spread := 180.0 if normal.is_zero_approx() else 75.0
	var hit := IMPACT.instantiate() as PfxEffect
	hit.show_actor = false
	hit.light = .55
	hit.scale = Vector2.ONE * 1.25
	hit.rotation = bearing.angle()
	add_child(hit)
	hit.set_ramp("palette", PackedColorArray([
		Color("#381d1c"), Color("#73402b"), Color("#bd5128"), Color("#f17b34"),
		Color("#ffbc70"), Color("#ffe4ad"), Color("#fff2cf")
	]))
	_emitter(self, 82, .56, bearing, 90, 330, spread,
		Vector2(0, -102), .46, 1.6, HOT, 67, 0)
	_emitter(self, 92, .91, bearing, 120, 333, spread,
		Vector2(0, 111), .80, 1.8, EMBER, 1387, 2)
	_emitter(self, 53, 1.64, Vector2.UP if normal.is_zero_approx() else bearing, 35, 101, minf(spread, 109.0),
		Vector2(5, -41), .91, 2.65, ASH, 194, 1)


func _emitter(parent: Node2D, count: int, life: float, direction: Vector2,
		min_speed: float, max_speed: float, spread: float, gravity: Vector2,
		lo: float, hi: float, ramp: Array, seed_value: int, kind: int) -> void:
	var node := GPUParticles2D.new()
	node.name = ["Fire", "Smoke", "Embers"][kind]
	node.emitting = false
	node.amount = count
	node.lifetime = life
	node.preprocess = 0.0
	node.explosiveness = .82
	node.randomness = .28
	node.one_shot = true
	node.local_coords = false
	node.use_fixed_seed = true
	node.seed = seed_value
	node.fixed_fps = 60
	node.interpolate = true
	node.visibility_rect = Rect2(-1200, -600, 2400, 1200)
	node.texture = _blob if kind != 2 else STREAK
	if kind != 2:
		var material_fx := ShaderMaterial.new()
		material_fx.shader = PUFF_SHADER
		material_fx.set_shader_parameter("smoke", 1.0 if kind == 1 else 0.0)
		node.material = material_fx
		node.z_index = -1 if kind == 1 else 0
	var motion := ParticleProcessMaterial.new()
	motion.particle_flag_disable_z = true
	motion.direction = Vector3(direction.x, direction.y, 0)
	motion.spread = spread
	motion.initial_velocity_min = min_speed
	motion.initial_velocity_max = max_speed
	motion.gravity = Vector3(gravity.x, gravity.y, 0)
	motion.damping_min = 18.0 if kind == 2 else 25.0
	motion.damping_max = 72.0 if kind == 2 else 105.0
	motion.angular_velocity_min = -145.0
	motion.angular_velocity_max = 180.0
	motion.scale_min = lo
	motion.scale_max = hi
	motion.lifetime_randomness = .33
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray(ramp)
	gradient.offsets = PackedFloat32Array([0.0, .21, .58, 1.0])
	var palette := GradientTexture1D.new()
	palette.gradient = gradient
	motion.color_ramp = palette
	var curve := Curve.new()
	curve.add_point(Vector2(0, .55 if kind == 1 else .75))
	curve.add_point(Vector2(.24, .86 if kind == 1 else 1.0))
	curve.add_point(Vector2(.66, 1.34 if kind == 1 else .66))
	curve.add_point(Vector2(1, 1.55 if kind == 1 else .21))
	var growth := CurveTexture.new()
	growth.curve = curve
	motion.scale_curve = growth
	node.process_material = motion
	parent.add_child(node)
	node.restart()
	node.emitting = true


func _white_texture() -> Texture2D:
	var im := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	im.fill(Color.WHITE)
	return ImageTexture.create_from_image(im)


func _process(delta: float) -> void:
	if _phase != 2:
		return
	_age += delta
	if _age >= BURST_LIFE:
		queue_free()
