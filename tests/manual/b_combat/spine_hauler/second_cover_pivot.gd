extends Node2D

const ART := preload("claw_stride_art.gd")
const COVER_TIME := 1.5
const COOLDOWN := 3.0
const TRACE_TIME := 1.4

var stride
var cover: CollisionPolygon2D
var blocked_for := 0.0
var cooldown := 0.0
var reconsider := 0.0
var ground := Sprite2D.new()
var particles := Sprite2D.new()
var scuffs: Array[Sprite2D] = []
var finished := 0
var aborted := 0
var last_support := PackedVector2Array()
var outer_contact := PackedVector2Array()


func _ready() -> void:
	_layer(ground, 3)
	_layer(particles, 12)


func _layer(layer: Sprite2D, depth: int) -> void:
	layer.z_as_relative = false
	layer.z_index = depth
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	layer.centered = false
	layer.offset = -ART.socket(ART.PIVOTS.data.anchor)
	layer.region_enabled = true
	layer.region_filter_clip_enabled = true
	add_child(layer)
	layer.hide()


func reset() -> void:
	cover = null
	blocked_for = 0.0
	cooldown = 0.0
	reconsider = 0.0
	finished = 0
	aborted = 0
	last_support.clear()
	outer_contact.clear()
	hide_live_layers()
	for scuff in scuffs:
		scuff.hide()
		scuff.queue_free()
	scuffs.clear()


func elapse(dt: float) -> void:
	cooldown = maxf(0.0, cooldown - dt)
	reconsider = maxf(0.0, reconsider - dt)


func observe(dt: float) -> void:
	var target: Vector2 = stride.room.runner.feet.global_position
	var first: CollisionPolygon2D = stride.terrain.first_cover(stride._head(), target)
	if first != cover:
		cover = first
		blocked_for = 0.0
	elif cover != null:
		blocked_for += dt


func clear_cover() -> void:
	cover = null
	blocked_for = 0.0


func ready_to_try() -> bool:
	return is_instance_valid(cover) and not cover.disabled and blocked_for >= COVER_TIME and cooldown <= 0.0 and reconsider <= 0.0


func pick() -> Dictionary:
	if not ready_to_try():
		return {}
	var target: Vector2 = stride.room.runner.feet.global_position
	var from: Vector2 = stride._head()
	var center: Vector2 = stride.room._valve_center(cover)
	var base_clearance := Geometry2D.get_closest_point_to_segment(center, from, target).distance_to(center)
	var best := {}
	var best_score := -INF
	for side in [-1, 1]:
		var heading := posmod(int(stride.direction) + side, 8)
		var key := ART.motion_key("pivot", stride.direction, "_" + ART.DIRECTIONS[heading])
		var last := ART.motion_count(key) - 1
		if not stride._preflight(key, 0, last, stride.origin):
			continue
		var finish: Vector2 = stride.origin + ART.pivot_offset(key, last) * stride.pixel_scale
		var nose: Vector2 = stride._hull(key, heading, last, stride._world(finish, 0.0))[0]
		var clear: bool = stride.room.combat.cast_wall(nose, target).is_empty()
		var gain := Geometry2D.get_closest_point_to_segment(center, nose, target).distance_to(center) - base_clearance
		if not clear and gain < 5.0:
			continue
		var score := gain + (1000.0 if clear else 0.0)
		if score > best_score:
			best = {"clip": key, "dir": heading, "pivot_start": stride.origin, "valve": cover}
			best_score = score
	if best.is_empty():
		reconsider = 0.28
	return best


func begin() -> void:
	blocked_for = 0.0
	last_support.clear()
	outer_contact.clear()


func remember_contacts(name: String, frame: int, displayed: ART) -> void:
	var pose := ART.motion_pose(name, frame)
	var anchor := ART.SIDES.find(pose.anchor_side)
	if frame == 8:
		last_support = displayed.visible_tips[anchor].duplicate()
	elif frame == 22:
		outer_contact = displayed.visible_tips[1 - anchor].duplicate()


func present(name: String, frame: int, world: Transform2D, rewinding: bool) -> void:
	if rewinding:
		hide_live_layers()
		return
	for layer in [ground, particles]:
		layer.texture = stride.art.pivot_texture(name, "ground" if layer == ground else "particles")
		layer.region_rect = ART.pivot_cell(frame)
		layer.global_transform = world
		layer.show()


func leave(name: String, frame: int, world: Transform2D, success: bool) -> void:
	cooldown = COOLDOWN
	blocked_for = 0.0
	if success:
		finished += 1
	else:
		aborted += 1
	if frame >= 25:
		var scuff := Sprite2D.new()
		_layer(scuff, 3)
		scuff.texture = stride.art.pivot_texture(name, "ground")
		scuff.region_rect = ART.pivot_cell(frame)
		scuff.global_transform = world
		scuff.show()
		scuffs.append(scuff)
		var fade := scuff.create_tween()
		fade.tween_property(scuff, "modulate:a", 0.0, TRACE_TIME)
		fade.tween_callback(_remove_scuff.bind(scuff))
	hide_live_layers()


func _remove_scuff(scuff: Sprite2D) -> void:
	scuffs.erase(scuff)
	scuff.queue_free()


func hide_live_layers() -> void:
	ground.hide()
	particles.hide()
