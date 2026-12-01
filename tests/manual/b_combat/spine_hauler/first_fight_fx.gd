extends Node2D
## The first-fight sprites use the authored PixelFX pivots. Ground clips can
## also be drawn into the exact polygons sampled by the attack and the walls.

const ARMOR := preload("art/first_fight/hauler-armor-break.tres")
const SKID := preload("art/first_fight/hauler-dash-skid.tres")
const SWEEP := preload("art/first_fight/hauler-tail-sweep.tres")
const CLAMP := preload("art/first_fight/hauler-bite-clamp.tres")
const CHARGE := preload("art/first_fight/forge-charge.tres")
const FIRE := preload("art/first_fight/forge-ground-fire.tres")
const GRAB := preload("art/first_fight/grab-poses.tres")
const DASH_HEAD := preload("art/first_fight/dash-poses.tres")
const ARMOR_HEAD := preload("art/first_fight/armor-poses.tres")
const BITE_HEAD := preload("art/first_fight/bite-poses.tres")
const FIRE_HEAD := preload("art/first_fight/fire-poses.tres")


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_as_relative = false
	z_index = 9


func spawn(clip: SpriteFrames, at: Vector2, angle: float, size: float) -> AnimatedSprite2D:
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = clip
	sprite.centered = false
	sprite.offset = -Vector2(clip.get_meta("pivot"))
	sprite.scale = Vector2.ONE * size
	add_child(sprite)
	sprite.global_position = at
	sprite.global_rotation = angle
	sprite.play()
	sprite.animation_finished.connect(sprite.queue_free)
	return sprite


func clear() -> void:
	for child in get_children():
		child.hide()
		child.queue_free()


static func frame_at(clip: SpriteFrames, seconds: float) -> int:
	var frame := maxi(0, int(seconds * clip.get_animation_speed(&"default")))
	var count := clip.get_frame_count(&"default")
	return frame % count if clip.get_animation_loop(&"default") else mini(frame, count - 1)


static func clipped(canvas: Node2D, clip: SpriteFrames, age: float, transform: Transform2D,
		floor_polygons: Array, tint := Color.WHITE) -> void:
	var tile := clip.get_frame_texture(&"default", frame_at(clip, age)) as AtlasTexture
	var pivot: Vector2 = clip.get_meta("pivot")
	var viewport := Rect2(-pivot, tile.region.size)
	var quad := PackedVector2Array([viewport.position, Vector2(viewport.end.x, viewport.position.y),
		viewport.end, Vector2(viewport.position.x, viewport.end.y)])
	quad = transform * quad
	var inverse := transform.affine_inverse()
	var atlas_size := tile.atlas.get_size()
	for floor in floor_polygons:
		for polygon in Geometry2D.intersect_polygons(quad, floor):
			var points := PackedVector2Array()
			var uv := PackedVector2Array()
			for point in polygon:
				points.append(canvas.to_local(point))
				uv.append((tile.region.position + inverse * point + pivot) / atlas_size)
			# A sprite grazing the deck edge can produce a zero-width clip.
			if points.size() >= 3 and not Geometry2D.triangulate_polygon(points).is_empty():
				canvas.draw_polygon(points, PackedColorArray([tint]), uv, tile.atlas)
