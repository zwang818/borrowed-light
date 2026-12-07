extends Node2D
## The original Hauler flight art, rendered at native pixels and driven by the host projectile.

const FLIGHT := preload("res://addons/pixelfx_particles/fx/fire/fireball.tscn")
const DETACHED := [&"Smoke", &"Tail", &"Sparks", &"BigEmbers"]
const DIRECT_LIGHTS := [&"TailLight", &"Halo", &"Heart"]
const GROWTH_SECONDS := 0.13

@export_range(1.0, 7.0, 0.1) var display_scale := 3.6

var _age := 0.0
var _view_sprite: Sprite2D
var _wake: Node2D


func _ready() -> void:
	var art := FLIGHT.instantiate() as PfxEffect
	art.show_actor = false
	art.light = 0.63
	art.position = Vector2(art.origin)

	var view := SubViewport.new()
	view.size = art.canvas_size
	view.world_2d = World2D.new()
	view.disable_3d = true
	view.transparent_bg = true
	view.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	view.add_child(art)

	_wake = Node2D.new()
	_wake.name = "DetachedFlameWake"
	_wake.z_index = -1
	add_child(_wake)
	for part_name: StringName in DETACHED:
		var emitter := art.get_node(NodePath(part_name)) as GPUParticles2D
		emitter.owner = null
		emitter.reparent(_wake, false)
		emitter.local_coords = false
		emitter.preprocess = 0.0
		emitter.restart(true)

	_view_sprite = Sprite2D.new()
	_view_sprite.name = "FlightPixels"
	_view_sprite.centered = false
	_view_sprite.offset = -Vector2(art.origin)
	_view_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var composite := CanvasItemMaterial.new()
	composite.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	_view_sprite.material = composite
	_view_sprite.add_child(view)
	_view_sprite.texture = view.get_texture()
	for part_name: StringName in DIRECT_LIGHTS:
		var original := art.get_node(NodePath(part_name)) as ColorRect
		var lamp := original.duplicate(0) as ColorRect
		lamp.material = original.material
		_view_sprite.add_child(lamp)
		original.hide()
	add_child(_view_sprite)
	_resize_from_mouth()


func _process(delta: float) -> void:
	_age = minf(_age + delta, GROWTH_SECONDS)
	_resize_from_mouth()
	if _age >= GROWTH_SECONDS:
		set_process(false)


func _resize_from_mouth() -> void:
	var growth := smoothstep(0.0, GROWTH_SECONDS, _age)
	var size := Vector2.ONE * display_scale * lerpf(0.16, 1.0, growth)
	_view_sprite.scale = size
	_wake.scale = size


## Use at contact when the already emitted wake should be allowed to cool.
func finish() -> void:
	if not is_instance_valid(_view_sprite) or not _view_sprite.visible:
		return
	_view_sprite.hide()
	set_process(false)
	var wait := 0.0
	for child in _wake.get_children():
		var emitter := child as GPUParticles2D
		emitter.emitting = false
		wait = maxf(wait, emitter.lifetime / emitter.speed_scale)
	get_tree().create_timer(wait, false).timeout.connect(queue_free, CONNECT_ONE_SHOT)
