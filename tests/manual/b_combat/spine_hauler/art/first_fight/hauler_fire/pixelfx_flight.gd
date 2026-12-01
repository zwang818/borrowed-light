extends RefCounted
## Render the library animation at its authored pixel size before scaling to the deck.
const SOURCE := preload("res://addons/pixelfx_particles/fx/fire/fireball.tscn")
const DISPLAY_SCALE := 7.0
const WAKE_EMITTERS := [&"Smoke", &"Tail", &"Sparks", &"BigEmbers"]


static func create(parent: Node2D) -> Sprite2D:
	var art := SOURCE.instantiate() as PfxEffect
	var view := SubViewport.new()
	view.name = "Pixels"
	view.size = art.canvas_size
	view.world_2d = World2D.new()
	view.disable_3d = true
	view.transparent_bg = true
	view.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	var sprite := Sprite2D.new()
	sprite.name = "Fireball"
	sprite.centered = false
	sprite.offset = -Vector2(art.origin)
	sprite.scale = Vector2.ONE * DISPLAY_SCALE
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var composite := CanvasItemMaterial.new()
	composite.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	sprite.material = composite
	sprite.add_child(view)
	art.position = Vector2(art.origin)
	view.add_child(art)
	sprite.texture = view.get_texture()
	parent.add_child(sprite)
	# The stock head and flame roots keep their pixel viewport. Detached particles
	# emit on the deck so a heading change cannot rotate particles already in flight.
	var wake := Node2D.new()
	wake.name = "Wake"
	wake.z_index = -2
	sprite.add_child(wake)
	for emitter_name in WAKE_EMITTERS:
		var emitter := art.get_node(NodePath(emitter_name)) as GPUParticles2D
		emitter.reparent(wake, false)
		emitter.local_coords = false
		emitter.restart(true)
	# Add light directly to the deck. Inside an RGBA viewport the glow shaders
	# also write opaque alpha across their otherwise unlit rectangles.
	var lights := Node2D.new()
	lights.name = "Glow"
	sprite.add_child(lights)
	for light_name in ["TailLight", "Halo", "Heart"]:
		var original := art.get_node(light_name) as ColorRect
		var light := original.duplicate(0) as ColorRect
		light.material = original.material
		lights.add_child(light)
		original.hide()
	return sprite


static func stop(sprite: Sprite2D) -> void:
	var art := sprite.get_node("Pixels/Fireball") as PfxEffect
	sprite.get_node("Glow").hide()
	for child in art.get_children():
		if child is ColorRect:
			child.hide()
	art.stop()
	var wake_life := 0.0
	for child in sprite.get_node("Wake").get_children():
		var emitter := child as GPUParticles2D
		emitter.emitting = false
		wake_life = maxf(wake_life, emitter.lifetime / emitter.speed_scale)
	sprite.get_tree().create_timer(wake_life, false).timeout.connect(sprite.queue_free, CONNECT_ONE_SHOT)
