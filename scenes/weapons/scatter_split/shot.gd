extends Node2D

signal shell_resolved(kind: StringName, at: Vector2)
signal fragment_resolved(kind: StringName, at: Vector2, actor: Node2D)

const TRACE := preload("res://scenes/weapons/laser_trace.gd")
const PARTICLES := preload("res://bracket_pulse_fx/particles.gd")
const CLIPS := [
	[preload("res://scenes/weapons/scatter_split/art/01_heavy_shell.png"), preload("res://scenes/weapons/scatter_split/art/01_heavy_shell.json")],
	[preload("res://scenes/weapons/scatter_split/art/02_split.png"), preload("res://scenes/weapons/scatter_split/art/02_split.json")],
	[preload("res://scenes/weapons/scatter_split/art/03_fragment.png"), preload("res://scenes/weapons/scatter_split/art/03_fragment.json")],
	[preload("res://scenes/weapons/scatter_split/art/04_endpoint_blast.png"), preload("res://scenes/weapons/scatter_split/art/04_endpoint_blast.json")],
]
const HEAVY_SPEED := 520.0
const SPLIT_DISTANCE := 130.0
const TARGET_SPLIT_LEAD := 32.0
const FRAGMENT_SPEED := 650.0
const FRAGMENT_RANGE := 152.0
const ANGLES := [-28.0, -14.0, 0.0, 14.0, 28.0]
# Pixels between the atlas pivot and the front edge of the flight silhouette.
const FLIGHT_NOSE := [14.0, 0.0, 7.0, 0.0]

enum Clip { HEAVY, SPLIT, FRAGMENT, BLAST }

class Pellet:
	var art: AnimatedSprite2D
	var direction: Vector2
	var index := 0
	var remaining := FRAGMENT_RANGE
	var excluded: Array[RID] = []
	var excluded_actor: Node2D

static var clips: Array[Dictionary] = []
var player: Node2D
var heavy: AnimatedSprite2D
var heavy_remaining := SPLIT_DISTANCE
var pellets: Array[Pellet] = []


static func prepare_art() -> void:
	if not clips.is_empty():
		return
	for clip in CLIPS:
		var atlas: Texture2D = clip[0]
		var manifest: Dictionary = clip[1].data
		var metadata: Dictionary = manifest.meta.pixelfx
		var frames := SpriteFrames.new()
		frames.set_animation_speed(&"default", metadata.fps)
		frames.set_animation_loop(&"default", metadata.loop)
		for sample in manifest.frames:
			var region: Dictionary = sample.frame
			var texture := AtlasTexture.new()
			texture.atlas = atlas
			texture.region = Rect2(region.x, region.y, region.w, region.h)
			texture.filter_clip = true
			frames.add_frame(&"default", texture)
		clips.append({"frames": frames, "pivot": Vector2(metadata.pivot[0], metadata.pivot[1])})


func _ready() -> void:
	add_to_group("b_scatter_flashes")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 8
	prepare_art()
	heavy = play_clip(Clip.HEAVY, global_position, global_rotation)


func play_clip(clip: Clip, at: Vector2, angle: float) -> AnimatedSprite2D:
	var data := clips[clip]
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = data.frames
	sprite.centered = false
	sprite.offset = -data.pivot - Vector2(FLIGHT_NOSE[clip], 0.0)
	add_child(sprite)
	sprite.global_position = at
	sprite.global_rotation = angle
	if not sprite.sprite_frames.get_animation_loop(&"default"):
		sprite.animation_finished.connect(sprite.queue_free, CONNECT_ONE_SHOT)
	sprite.play(&"default")
	return sprite


func _physics_process(delta: float) -> void:
	if not is_instance_valid(player) or player.is_dead or not player.controls_enabled:
		discard()
		return
	if is_instance_valid(heavy):
		advance_heavy(delta)
		return
	for index in range(pellets.size() - 1, -1, -1):
		if advance_pellet(pellets[index], delta):
			pellets.remove_at(index)
	if get_child_count() == 0:
		queue_free()


func cast(from: Vector2, to: Vector2, excluded: Array[RID] = []) -> Dictionary:
	var ray := PhysicsRayQueryParameters2D.create(from, to, 5, excluded)
	ray.collide_with_areas = true
	ray.hit_from_inside = true
	return get_world_2d().direct_space_state.intersect_ray(ray)


func damageable_actor(contact: Dictionary) -> Node2D:
	var collider := contact.get("collider") as CollisionObject2D
	if collider == null or collider.get_collision_layer_value(1):
		return null
	return TRACE.damage_receiver(collider) as Node2D


func advance_heavy(delta: float) -> void:
	var travelled := minf(delta * HEAVY_SPEED, heavy_remaining)
	var from := heavy.global_position
	var axis := global_transform.x.normalized()
	var end := from + axis * travelled
	var contact := cast(from, end + axis * TARGET_SPLIT_LEAD)
	if not contact.is_empty():
		var actor := damageable_actor(contact)
		var distance := from.distance_to(contact.position)
		if actor != null and actor.has_method("allows_scatter_presplit") and actor.allows_scatter_presplit():
			# This ray meets the armor before any wall. Leave room for the whole fan.
			var split_distance := clampf(distance - TARGET_SPLIT_LEAD, 0.0, travelled)
			split_shell(from + axis * split_distance, null)
			return
		if distance <= travelled + 0.00001:
			resolve_shell(contact.position, actor, contact.normal)
			return
	heavy.global_position = end
	heavy_remaining -= travelled
	if heavy_remaining <= 0.00001:
		split_shell(end, null)


func resolve_shell(at: Vector2, actor: Node2D, normal: Vector2) -> void:
	if is_instance_valid(actor):
		split_shell(at, actor)
	else:
		retire(heavy)
		heavy = null
		blast(at, normal if not normal.is_zero_approx() else -global_transform.x.normalized(), 0.7)
		shell_resolved.emit(&"wall", at)


func split_shell(at: Vector2, first_actor: Node2D) -> void:
	retire(heavy)
	heavy = null
	play_clip(Clip.SPLIT, at, global_rotation)
	for angle in ANGLES:
		var radians := deg_to_rad(angle)
		# Let the center pellet test the first enemy; the flanks leave its hull.
		var start := at - global_transform.x.normalized() * 0.06 if is_instance_valid(first_actor) else at
		var exclude := first_actor if not is_zero_approx(angle) else null
		add_pellet(start, Vector2.from_angle(global_rotation + radians), FRAGMENT_RANGE, exclude)
	shell_resolved.emit(&"enemy" if is_instance_valid(first_actor) else &"split", at)


func add_pellet(at: Vector2, direction: Vector2, remaining: float, excluded_actor: Node2D) -> void:
	var pellet := Pellet.new()
	pellet.direction = direction
	pellet.index = pellets.size()
	pellet.remaining = remaining
	pellet.excluded_actor = excluded_actor
	if is_instance_valid(excluded_actor):
		collect_colliders(excluded_actor, pellet.excluded)
	pellet.art = play_clip(Clip.FRAGMENT, at, direction.angle())
	pellets.append(pellet)


func collect_colliders(node: Node, shapes: Array[RID]) -> void:
	if node is CollisionObject2D:
		shapes.append(node.get_rid())
	for child in node.get_children():
		collect_colliders(child, shapes)


func advance_pellet(pellet: Pellet, delta: float) -> bool:
	var step := delta * FRAGMENT_SPEED
	var travelled := minf(step, pellet.remaining)
	var from := pellet.art.global_position
	var end := from + pellet.direction * travelled
	var contact := cast(from, end, pellet.excluded)
	if travelled > 0.0 and get_tree().has_group(&"scatter_fragment_interceptors"):
		var interception := _first_fragment_interceptor(from, end, travelled / step, contact)
		if not interception.is_empty() and interception.target.receive_scatter_contact(
				1, get_instance_id(), interception.position, -pellet.direction):
			fragment_resolved.emit(&"intercept", interception.position, interception.target)
			retire(pellet.art)
			return true
	if not contact.is_empty():
		var actor := damageable_actor(contact)
		var normal: Vector2 = contact.normal
		if normal.is_zero_approx():
			normal = -pellet.direction
		var fragment_impact := is_instance_valid(actor) and actor.has_method("receive_scatter_fragment")
		var surface_impact := is_instance_valid(actor) and actor.has_method("receive_scatter_contact")
		if is_instance_valid(actor):
			if fragment_impact:
				actor.receive_scatter_fragment(1, get_instance_id(), pellet.index, contact.position, normal)
			elif surface_impact:
				actor.receive_scatter_contact(1, get_instance_id(), contact.position, normal)
			elif actor.has_method("receive_scatter_hit"):
				actor.receive_scatter_hit(1, get_instance_id())
			elif actor.has_method("take_weapon_contact"):
				actor.take_weapon_contact(1, contact.position)
			elif actor.has_method("apply_damage"):
				actor.apply_damage(1)
		if not (fragment_impact or surface_impact):
			blast(contact.position, normal if actor == null else Vector2.ZERO)
		fragment_resolved.emit(&"enemy" if actor != null else &"wall", contact.position, actor)
	else:
		pellet.remaining -= travelled
		if pellet.remaining > 0.00001:
			pellet.art.global_position = end
			return false
		blast(end)
		fragment_resolved.emit(&"end", end, null)
	retire(pellet.art)
	return true


func _first_fragment_interceptor(from: Vector2, to: Vector2, step: float, contact: Dictionary) -> Dictionary:
	var nearest: Node2D
	var first := 1.000001 if contact.is_empty() else from.distance_to(contact.position) / from.distance_to(to)
	var world := get_world_2d()
	for target: Node2D in get_tree().get_nodes_in_group(&"scatter_fragment_interceptors"):
		if target.get_world_2d() != world:
			continue
		var fraction: float = target.scatter_intercept_fraction(from, to, step)
		if fraction >= 0.0 and fraction < first:
			nearest = target
			first = fraction
	return {"target": nearest, "position": from.lerp(to, first)} if nearest != null else {}


func blast(at: Vector2, wall_normal := Vector2.ZERO, size_factor := 1.0) -> void:
	var sprite := play_clip(Clip.BLAST, at, 0.0)
	sprite.scale = Vector2.ONE * size_factor
	if not wall_normal.is_zero_approx():
		sprite.material = PARTICLES.wall_clip(at, wall_normal)


func retire(sprite: AnimatedSprite2D) -> void:
	sprite.hide()
	sprite.queue_free()


func discard() -> void:
	process_mode = Node.PROCESS_MODE_DISABLED
	hide()
	queue_free()
