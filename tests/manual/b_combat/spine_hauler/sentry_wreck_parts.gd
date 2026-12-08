extends RefCounted

const HEADS: Texture2D = preload("res://tests/manual/b_combat/art/sentry/head_16dir_a.png")
const PEDESTAL: Texture2D = preload("res://tests/manual/b_combat/art/sentry/pedestal_a.png")
const HEAD_CELL_WIDTH := 313.5
const HEAD_DISPLAY_WIDTH := 44.0
const PEDESTAL_TEXTURE_HEIGHT := 1254.0
const PEDESTAL_DISPLAY_HEIGHT := 68.0


static func create_pieces(snapshot: Dictionary) -> Array[Dictionary]:
	var head_scale := HEAD_DISPLAY_WIDTH / HEAD_CELL_WIDTH
	var base_scale := PEDESTAL_DISPLAY_HEIGHT / PEDESTAL_TEXTURE_HEIGHT
	var head_region := Rect2(snapshot.get("head_region", Rect2(673, 29, 230, 242)))
	if not head_region.has_area() or not Rect2(Vector2.ZERO, HEADS.get_size()).encloses(head_region):
		head_region = Rect2(673, 29, 230, 242)
	# The stock pedestal is split at its two joints. Offsets are from its former foot contact.
	return [
		_piece("pedestal_foot", PEDESTAL, Rect2(298, 793, 652, 408), base_scale, Vector2(20, 0), 1.0, 0.23),
		_piece("sensor_head", HEADS, head_region, head_scale, Vector2(-20, -10), 0.93, 0.32),
		_piece("pedestal_shaft", PEDESTAL, Rect2(439, 248, 365, 545), base_scale, Vector2(-1, 10), 0.77, 1.10),
		_piece("tray", PEDESTAL, Rect2(334, 68, 584, 180), base_scale, Vector2(10, -20), 0.61, -0.17),
		_piece("copper_shard", PEDESTAL, Rect2(804, 153, 112, 77), base_scale, Vector2(-23, 12), 0.21, -0.72),
		_piece("steel_shard", PEDESTAL, Rect2(307, 1035, 140, 105), base_scale, Vector2(23, 17), 0.16, 0.40),
		_piece("casing_shard", HEADS, Rect2(695, 60, 61, 46), head_scale, Vector2(-5, -26), 0.10, 1.17),
	]


static func _piece(
		id: String,
		source: Texture2D,
		region: Rect2,
		game_scale: float,
		offset: Vector2,
		mass: float,
		angle: float
) -> Dictionary:
	var atlas := AtlasTexture.new()
	atlas.atlas = source
	atlas.region = region
	atlas.filter_clip = true
	return {
		"id": id,
		"texture": atlas,
		"size": region.size * game_scale,
		"offset": offset,
		"mass": mass,
		"angle": angle,
	}
