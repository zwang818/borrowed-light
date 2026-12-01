extends Node2D
## The host drives this effect with the head and ground sockets after moving the boss.

const AIR := preload("res://addons/pixelfx_particles/fx/projectiles/arrow.tscn")
const HASTE := preload("res://addons/pixelfx_particles/fx/status/haste.tscn")
const WIND_ARCS := preload("nose_air.gdshader")
const RECT := Vector2(205, 110)

var dust_z_index := 0
var _arc: ColorRect
var _sheet: ShaderMaterial
var _wind := Node2D.new()
var _dust: GPUParticles2D
var _air: GPUParticles2D
var _lines: GPUParticles2D
var _front_lines: GPUParticles2D
var _active_time := 0.0
var _running := false


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_wind)
	_arc = ColorRect.new()
	_arc.name = "NoseAirArcs"
	_arc.position = Vector2(-140.0, -55.0)
	_arc.size = RECT
	_arc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet = ShaderMaterial.new()
	_sheet.shader = WIND_ARCS
	_arc.material = _sheet
	_wind.add_child(_arc)

	var arrow := AIR.instantiate()
	_air = _extract(arrow, ^"Air")
	arrow.free()
	_air.position = Vector2(-7, 0)
	_air.local_coords = true
	var flight := _air.process_material as ShaderMaterial
	var offsets: PackedVector4Array = flight.get_shader_parameter("slot_b")
	for i in offsets.size():
		offsets[i].y *= 5.0
	flight.set_shader_parameter("slot_b", offsets)
	var air_ink := _air.material as ShaderMaterial
	air_ink.set_shader_parameter("translucent", true)
	air_ink.set_shader_parameter("s0", Color("#d5dddb"))
	air_ink.set_shader_parameter("s1", Color("#b6bdbd"))
	air_ink.set_shader_parameter("s2", Color("#858485"))
	air_ink.set_shader_parameter("s3", Color("#b3a8a1"))
	_wind.add_child(_air)

	var haste := HASTE.instantiate()
	_lines = _extract(haste, ^"LinesBack")
	_front_lines = _extract(haste, ^"LinesFront")
	_dust = _extract(haste, ^"Dust-7")
	haste.free()
	_fit_speed_lines(_lines, Vector2(-28, -29), 6)
	_fit_speed_lines(_front_lines, Vector2(-30, 31), 4)
	add_child(_dust)
	_dust.local_coords = false
	_dust.z_as_relative = false
	_dust.z_index = dust_z_index
	move_child(_dust, 0)
	_dust.amount = 16
	_dust.lifetime = .34
	var dirt := _dust.process_material as ParticleProcessMaterial
	dirt.direction = Vector3(-1, 0, 0)
	dirt.spread = 31.0
	dirt.emission_box_extents = Vector3(9, 7, 0)
	dirt.initial_velocity_min = 25.0
	dirt.initial_velocity_max = 80.0
	dirt.gravity = Vector3(0, -15, 0)
	dirt.damping_min = 37.0
	dirt.damping_max = 95.0
	dirt.scale_min = .55
	dirt.scale_max = 1.4
	dirt.color_ramp = _ramp([
		Color("#a794826a"), Color("#a899875c"), Color("#82747132"), Color("#54454700")
	])
	var dirt_ink := _dust.material as ShaderMaterial
	dirt_ink.set_shader_parameter("translucent", true)
	dirt_ink.set_shader_parameter("alpha_scale", .7)
	_wind.hide()


func set_motion(world_head: Vector2, world_ground: Vector2, bearing: Vector2, speed_ratio: float,
		dashing: bool, winding_up := false) -> void:
	global_position = world_head
	if not bearing.is_zero_approx():
		global_rotation = bearing.angle()
	_dust.global_position = world_ground
	_dust.global_rotation = global_rotation
	var amount := clampf(speed_ratio, 0.0, 1.0)
	if dashing != _running:
		_running = dashing
		_wind.visible = _running
		_air.emitting = _running
		_lines.emitting = _running
		_front_lines.emitting = _running
		if _running:
			_active_time = 0.0
	if _running:
		_active_time += get_physics_process_delta_time()
		_sheet.set_shader_parameter("active_time", _active_time)
	var visible_air := smoothstep(.24, 1.0, amount) * smoothstep(0.0, .075, _active_time)
	_sheet.set_shader_parameter("strength", visible_air)
	var air_ink := _air.material as ShaderMaterial
	air_ink.set_shader_parameter("alpha_scale", .59 * visible_air)
	for trail in [_lines, _front_lines]:
		(trail.material as ShaderMaterial).set_shader_parameter("alpha_scale", .58 * visible_air)
	_dust.amount_ratio = lerpf(.25, .74, amount) if dashing else .24
	_dust.emitting = dashing or winding_up


func reset() -> void:
	_running = false
	_wind.hide()
	_active_time = 0.0
	for p in [_air, _lines, _front_lines, _dust]:
		p.restart(true)
		p.emitting = false


func _extract(source: Node, path: NodePath) -> GPUParticles2D:
	var p := source.get_node(path) as GPUParticles2D
	p.owner = null
	source.remove_child(p)
	p.material = p.material.duplicate()
	p.process_material = p.process_material.duplicate()
	p.emitting = false
	p.preprocess = 0.0
	p.z_index = 0
	p.modulate = Color.WHITE
	p.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	p.visibility_rect = Rect2(-230, -100, 460, 210)
	return p


func _fit_speed_lines(node: GPUParticles2D, location: Vector2, count: int) -> void:
	node.position = location
	node.amount = count
	node.local_coords = true
	node.lifetime = .17
	var material := node.process_material as ParticleProcessMaterial
	material.direction = Vector3(-1, 0, 0)
	material.spread = 12.0
	material.initial_velocity_min = 195.0
	material.initial_velocity_max = 285.0
	material.emission_box_extents = Vector3(14, 6, 0)
	material.color_ramp = _ramp([Color("#dbe2dc"), Color("#b9c3c2"), Color("#929396a0"), Color("#706d7000")])
	var ink := node.material as ShaderMaterial
	ink.set_shader_parameter("translucent", true)
	_wind.add_child(node)


func _ramp(colors: Array) -> GradientTexture1D:
	var ink := Gradient.new()
	ink.offsets = PackedFloat32Array([0.0, .32, .70, 1.0])
	ink.colors = PackedColorArray(colors)
	var texture := GradientTexture1D.new()
	texture.gradient = ink
	return texture
