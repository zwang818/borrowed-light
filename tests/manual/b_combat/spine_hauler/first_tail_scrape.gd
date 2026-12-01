extends Node2D
## Atlas sparks follow the teeth. Floor marks use the sweep's clipped sections.

const TRACK := preload("heavy_tail.gd")
const META := preload("art/first_fight/tail_scrape/frames.json")
const CONTACT := preload("art/first_fight/tail_scrape/contact.png")
const GROUND := [
	preload("art/first_fight/tail_scrape/ground_0.png"),
	preload("art/first_fight/tail_scrape/ground_1.png"),
	preload("art/first_fight/tail_scrape/ground_2.png"),
]
const SPACING := [14.0, 24.0, 17.0, 28.0, 13.0, 21.0]
const EMBER_SCALE := [0.86, 1.15, 0.91, 1.03, 1.20]
const TRACK_OFFSET := 3.4
const COOL_INK := Color("#863c2b")
const HOT_INK := Color("#ffaa51")

class Mark:
	var polygon: PackedVector2Array
	var planted_at: float
	var glow: float

var contact: Sprite2D
var embers: Array[Sprite2D] = []
var marks: Array[Mark] = []
var points := PackedVector2Array()
var last_index := 0
var age := 0.0
var contact_started_at := -1.0
var travelled := 0.0
var next_root := 2.0
var root_attempts := 0
var cell := Vector2(META.data.cell[0], META.data.cell[1])
var anchor := Vector2(META.data.anchor[0], META.data.anchor[1])


func _ready() -> void:
	top_level = true
	global_transform = Transform2D.IDENTITY
	z_as_relative = false
	z_index = 6
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	contact = _sprite(CONTACT)
	contact.z_as_relative = false
	contact.z_index = 9
	contact.hide()


func follow(sweep: TRACK, index: int, root_fits: Callable) -> void:
	if points.is_empty():
		for pose in sweep.poses:
			points.append(sweep.contact(pose))
	if index <= last_index:
		return
	for i in range(last_index, index):
		_lay_section(i, sweep.slices[i], root_fits)
	var at := points[index]
	var motion := _visible_motion(sweep.slices[index - 1], points[index - 1], at)
	contact.visible = not motion.is_zero_approx()
	if contact.visible:
		if contact_started_at < 0.0:
			contact_started_at = age
		contact.global_position = at
		contact.global_rotation = motion.angle()
		contact.region_rect = _frame(floori((age - contact_started_at) * float(META.data.fps)))
	last_index = index
	queue_redraw()


func _visible_motion(slices: Array, from: Vector2, to: Vector2) -> Vector2:
	if from.is_equal_approx(to):
		return Vector2.ZERO
	for polygon: PackedVector2Array in slices:
		if not Geometry2D.is_point_in_polygon(to, polygon):
			continue
		if Geometry2D.is_point_in_polygon(from, polygon):
			return to - from
		# A valve or rail can cut off the beginning of this sample.
		for visible in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([from, to]), polygon):
			if visible[-1].distance_squared_to(to) < 0.001:
				return to - visible[0]
			if visible[0].distance_squared_to(to) < 0.001:
				return to - visible[-1]
	return Vector2.ZERO


func _lay_section(index: int, slices: Array, root_fits: Callable) -> void:
	var from := points[index]
	var to := points[index + 1]
	var length := from.distance_to(to)
	if length <= 0.001:
		return
	var end_distance := travelled + length
	if not slices.is_empty():
		var side_from := _normal(index)
		var side_to := _normal(index + 1)
		for lane: float in [-1.0, 1.0]:
			var a := from + side_from * TRACK_OFFSET * lane
			var b := to + side_to * TRACK_OFFSET * lane
			var band_a := side_from * _half_width(travelled, lane)
			var band_b := side_to * _half_width(end_distance, lane)
			var strip := PackedVector2Array([a - band_a, a + band_a, b + band_b, b - band_b])
			for area: PackedVector2Array in slices:
				for patch in Geometry2D.intersect_polygons(strip, area):
					if Geometry2D.triangulate_polygon(patch).is_empty():
						continue
					var mark := Mark.new()
					mark.polygon = patch
					mark.planted_at = age
					mark.glow = 0.86 + 0.14 * sin((end_distance + lane * 5.0) * 0.43)
					marks.append(mark)
	while next_root <= end_distance:
		var point := from.lerp(to, (next_root - travelled) / length)
		if _inside(slices, point) and root_fits.call(point, 2.5):
			_plant_ember(point)
		next_root += SPACING[root_attempts % SPACING.size()]
		root_attempts += 1
	travelled = end_distance


func _normal(index: int) -> Vector2:
	var at := points[index]
	var before := index - 1
	while before >= 0 and at.is_equal_approx(points[before]):
		before -= 1
	var after := index + 1
	while after < points.size() and at.is_equal_approx(points[after]):
		after += 1
	var start := points[before] if before >= 0 else at
	var end := points[after] if after < points.size() else at
	return start.direction_to(end).orthogonal()


func _half_width(distance: float, lane: float) -> float:
	return 1.0 + 0.30 * sin(distance * 0.18 + lane * 1.2) + 0.13 * sin(distance * 0.67)


func _inside(slices: Array, at: Vector2) -> bool:
	for polygon: PackedVector2Array in slices:
		if Geometry2D.is_point_in_polygon(at, polygon):
			return true
	return false


func _plant_ember(at: Vector2) -> void:
	var index := embers.size()
	var ember := _sprite(GROUND[index % GROUND.size()])
	ember.position = at
	ember.scale = Vector2.ONE * EMBER_SCALE[index % EMBER_SCALE.size()]
	ember.region_rect = _frame(_ember_phase(index))
	ember.set_meta(&"planted_frame", floori(age * float(META.data.fps)))
	embers.append(ember)


func _sprite(texture: Texture2D) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.centered = false
	sprite.offset = -anchor
	sprite.region_enabled = true
	sprite.region_filter_clip_enabled = true
	sprite.region_rect = _frame(0)
	add_child(sprite)
	return sprite


func _ember_phase(index: int) -> int:
	return (index * 7 + 3) % int(META.data.frames)


func _frame(index: int) -> Rect2:
	var frame := posmod(index, int(META.data.frames))
	var columns: int = META.data.columns
	return Rect2(Vector2(frame % columns, floori(float(frame) / columns)) * cell, cell)


func stop_contact() -> void:
	contact.hide()


func advance(dt: float, fade: float) -> void:
	age += dt
	modulate.a = fade
	if contact.visible:
		contact.region_rect = _frame(floori((age - contact_started_at) * float(META.data.fps)))
	var frame := floori(age * float(META.data.fps))
	for i in embers.size():
		var ember := embers[i]
		ember.region_rect = _frame(frame - int(ember.get_meta(&"planted_frame")) + _ember_phase(i))
	queue_redraw()


func _draw() -> void:
	for mark in marks:
		var heat := 1.0 - smoothstep(0.04, 0.46, age - mark.planted_at)
		var ink := COOL_INK.lerp(HOT_INK, heat)
		ink.a = lerpf(0.65, 1.0, heat) * mark.glow
		draw_colored_polygon(mark.polygon, ink)
