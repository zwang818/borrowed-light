extends RefCounted
## Ground fire keeps the clipped sweep footprint in world coordinates.

const PUFF := preload("art/first_fight/hauler_fire/fire_puff.gdshader")
const INK := Color("dc6d2c")
const ROOT_SPACING := 18.0
const SCRAPE := preload("first_tail_scrape.gd")

class Burn:
	var floor: Array[PackedVector2Array]
	var source: Vector2
	var flames: Node2D
	var left: float

var fight
var burns: Array[Burn] = []
var damage_left := 0.0
var _flame_texture: ImageTexture
var scrape: SCRAPE


func follow_scrape(sweep: SCRAPE.TRACK, index: int) -> void:
	if not is_instance_valid(scrape):
		scrape = SCRAPE.new()
		scrape.name = "TailScrape"
		fight.add_child(scrape)
	scrape.follow(sweep, index, fight.body_fits)


func ignite(sweep) -> void:
	var burn := Burn.new()
	burn.floor = sweep.outline.duplicate()
	burn.source = sweep.pivot
	burn.left = fight.tail_burn_seconds
	burns.append(burn)
	if fight.tail_scrape_atlas:
		if is_instance_valid(scrape):
			scrape.stop_contact()
			burn.flames = scrape
			scrape = null
		return
	var points := PackedVector2Array()
	for pose in sweep.poses:
		var at: Vector2 = sweep.contact(pose)
		if not points.is_empty() and points[-1].distance_squared_to(at) < ROOT_SPACING * ROOT_SPACING:
			continue
		if _covers(burn, at) and fight.body_fits(at, 5.0):
			points.append(at)
	if not points.is_empty():
		burn.flames = _spawn_flames(points, burn.source)


func advance(dt: float) -> void:
	damage_left = maxf(0.0, damage_left - dt)
	if is_instance_valid(scrape):
		scrape.advance(dt, 1.0)
	var hero = fight.boss.player
	for i in range(burns.size() - 1, -1, -1):
		var burn := burns[i]
		burn.left -= dt
		if burn.left <= 0.0:
			_remove_flames(burn)
			burns.remove_at(i)
			continue
		if burn.flames is SCRAPE:
			burn.flames.advance(dt, _fade(burn))
		elif is_instance_valid(burn.flames):
			burn.flames.modulate.a = _fade(burn)
		if damage_left <= 0.0 and _covers(burn, hero.global_position) and fight.can_hurt_from(burn.source):
			hero.apply_damage(fight.tail_burn_damage)
			damage_left = fight.tail_burn_interval


func draw_effects(canvas: Node2D) -> void:
	if fight.tail_scrape_atlas:
		return
	for burn in burns:
		var alpha := _fade(burn)
		for patch in burn.floor:
			var polygon: PackedVector2Array = canvas.to_local_poly(patch)
			canvas.draw_colored_polygon(polygon, Color(INK, alpha * 0.26))
			polygon.append(polygon[0])
			canvas.draw_polyline(polygon, Color(INK, alpha * 0.53), 1.25, true)


func reset() -> void:
	if is_instance_valid(scrape):
		scrape.hide()
		scrape.queue_free()
		scrape = null
	for burn in burns:
		_remove_flames(burn)
	burns.clear()
	damage_left = 0.0


func _covers(burn: Burn, at: Vector2) -> bool:
	for polygon in burn.floor:
		if Geometry2D.is_point_in_polygon(at, polygon):
			return true
	return false


func _fade(burn: Burn) -> float:
	return clampf(burn.left / 0.38, 0.0, 1.0)


func _remove_flames(burn: Burn) -> void:
	if is_instance_valid(burn.flames):
		burn.flames.hide()
		burn.flames.queue_free()


func _spawn_flames(points: PackedVector2Array, source: Vector2) -> GPUParticles2D:
	var positions := Image.create_empty(points.size(), 1, false, Image.FORMAT_RGBF)
	var bounds := Rect2()
	for i in points.size():
		var offset := points[i] - source
		positions.set_pixel(i, 0, Color(offset.x, offset.y, 0.0))
		bounds = bounds.expand(offset)
	var motion := ParticleProcessMaterial.new()
	motion.particle_flag_disable_z = true
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
	motion.emission_point_count = points.size()
	motion.emission_point_texture = ImageTexture.create_from_image(positions)
	motion.direction = Vector3(0, -1, 0)
	motion.spread = 16.0
	motion.initial_velocity_min = 8.0
	motion.initial_velocity_max = 23.0
	motion.gravity = Vector3(0, -12, 0)
	motion.scale_min = 0.56
	motion.scale_max = 1.05
	var colors := Gradient.new()
	colors.offsets = PackedFloat32Array([0.0, 0.23, 0.7, 1.0])
	colors.colors = PackedColorArray([Color("e46d34af"), Color("ffc177"), Color("ed672be6"), Color("8b332000")])
	var tint := GradientTexture1D.new()
	tint.gradient = colors
	motion.color_ramp = tint

	var material := ShaderMaterial.new()
	material.shader = PUFF
	material.set_shader_parameter("ground_flame", 1.0)
	if _flame_texture == null:
		var shape := Image.create_empty(18, 26, false, Image.FORMAT_RGBA8)
		shape.fill(Color.WHITE)
		_flame_texture = ImageTexture.create_from_image(shape)
	var particles := GPUParticles2D.new()
	particles.name = "TailGroundFlames"
	particles.texture = _flame_texture
	particles.material = material
	particles.process_material = motion
	particles.amount = points.size() * 3
	particles.lifetime = 0.43
	particles.preprocess = 0.26
	particles.randomness = 0.45
	particles.fixed_fps = 24
	particles.interpolate = false
	particles.local_coords = true
	particles.visibility_rect = bounds.grow(35.0)
	particles.z_as_relative = false
	particles.z_index = 7
	fight.add_child(particles)
	particles.global_position = source
	particles.global_rotation = 0.0
	return particles
