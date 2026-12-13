extends RefCounted

const ART := "res://tests/manual/b_combat/thorax_mainframe/four_phase/rig_art/"
const PARTS := preload("rig_art/parts_manifest.json")
const WAKE := preload("rig_art/wake_v3_timeline.json")
const PALM := preload("rig_art/right_pulse.json")
const INK := Color("101a2c")
const STEEL := Color("3c4d6a")
const EDGE := Color("8192a9")
const GOLD := Color("efbc72")

static var _textures: Dictionary[String, Texture2D] = {}
static var _aura: GradientTexture2D


static func point(values: Array) -> Vector2:
	return Vector2(float(values[0]), float(values[1]))


static func rect(values: Array) -> Rect2:
	return Rect2(values[0], values[1], values[2], values[3])


static func ramp(value: float, from: float, until: float) -> float:
	return smoothstep(from, until, value)


static func texture(file: String) -> Texture2D:
	if not _textures.has(file):
		_textures[file] = load(ART + file) as Texture2D
	return _textures[file]


static func aura() -> GradientTexture2D:
	if _aura == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.28, 0.68, 1.0])
		gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.66), Color(1, 1, 1, 0.19), Color(1, 1, 1, 0.0)])
		_aura = GradientTexture2D.new()
		_aura.gradient = gradient
		_aura.width = 64
		_aura.height = 64
		_aura.fill = GradientTexture2D.FILL_RADIAL
		_aura.fill_from = Vector2(0.5, 0.5)
		_aura.fill_to = Vector2(1.0, 0.5)
	return _aura


static func sprite(parent: Node, label: String, file: String, pivot := Vector2.ZERO, section := Rect2()) -> Sprite2D:
	var result := Sprite2D.new()
	result.name = label
	if not file.is_empty():
		result.texture = texture(file)
	result.centered = false
	result.offset = -pivot
	result.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	result.region_enabled = section.has_area()
	result.region_filter_clip_enabled = true
	result.region_rect = section
	parent.add_child(result)
	return result


static func piece(parent: Node, key: String) -> Sprite2D:
	var entry: Dictionary = PARTS.data.parts[key]
	return sprite(parent, key, entry.file, point(entry.pivot))


static func strut(canvas: Node2D, start: Vector2, end: Vector2, width: float, warm := false) -> void:
	if start.distance_squared_to(end) < 0.5:
		return
	var lip := start.direction_to(end).orthogonal() * (width * 0.27)
	canvas.draw_line(start, end, INK, width)
	canvas.draw_line(start, end, STEEL, width - 4.0)
	canvas.draw_line(start + lip, end + lip, GOLD if warm else EDGE, 2.0)


static func dial(canvas: Node2D, at: Vector2, radius: float, lit := false) -> void:
	canvas.draw_circle(at, radius, INK)
	canvas.draw_circle(at, radius - 2.0, GOLD if lit else EDGE.darkened(0.28))
	canvas.draw_circle(at, radius - 4.0, Color("e5893d") if lit else INK)
	if lit:
		canvas.draw_rect(Rect2(at - Vector2(3, 3), Vector2(6, 6)), Color("fff0b0"))
