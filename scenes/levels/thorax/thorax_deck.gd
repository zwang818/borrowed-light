@tool
extends Polygon2D
## The editable top face also supplies the perimeter collision and shadow.
const LIGHT_CHUNK_SIZE := 304.0

var _last_outline := PackedVector2Array()

func _ready() -> void:
	_sync_outline()
	set_process(Engine.is_editor_hint())
	if not Engine.is_editor_hint():
		_build_lit_faces()

func _process(_delta: float) -> void:
	if polygon != _last_outline:
		_sync_outline()

func _sync_outline() -> void:
	_last_outline = polygon.duplicate()
	$Perimeter/Collision.polygon = polygon
	var shadow := OccluderPolygon2D.new()
	shadow.polygon = polygon
	$Occluder.occluder = shadow

func _build_lit_faces() -> void:
	if polygon.size() < 3:
		return
	# Keep the editable collision outline, but let each floor patch receive nearby lights.
	var bounds := Rect2(polygon[0], Vector2.ZERO)
	for point in polygon:
		bounds = bounds.expand(point)
	for row in range(ceili(bounds.size.y / LIGHT_CHUNK_SIZE)):
		for column in range(ceili(bounds.size.x / LIGHT_CHUNK_SIZE)):
			var start := bounds.position + Vector2(column, row) * LIGHT_CHUNK_SIZE
			var right := Vector2(LIGHT_CHUNK_SIZE, 0)
			var down := Vector2(0, LIGHT_CHUNK_SIZE)
			var patch := PackedVector2Array([start, start + right, start + right + down, start + down])
			for clipped in Geometry2D.intersect_polygons(polygon, patch):
				var face := Polygon2D.new()
				face.polygon = clipped
				face.use_parent_material = true
				add_child(face)
	self_modulate.a = 0.0
