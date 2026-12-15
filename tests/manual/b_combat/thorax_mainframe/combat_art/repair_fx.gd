extends Node2D
## Physics-time one-shots. Stage changes and death clear the same batch as the tools.
const ATLAS := preload("atlas/repair/repair.png")
const META := preload("atlas/repair/repair.json")
var _flashes: Array[Dictionary] = []
var _route: PackedVector2Array
var _travel := 1.0


func _ready() -> void:
	name = "RepairFX"
	z_index = 8
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unlit


func reset() -> void:
	_flashes.clear()
	_route.clear()
	_travel = 1.0
	queue_redraw()


func play(id: StringName, at: Vector2, magnification: float) -> void:
	var clip: Dictionary = META.data.clips[id]
	_flashes.append({"clip":clip, "at":to_local(at).round(), "scale":magnification, "time":0.0})
	queue_redraw()


func route(source: Vector2, target: Vector2, side: int) -> void:
	# A single moving spark traces the feed to the lock being repaired.
	_route.clear()
	_travel = 0.0
	var a := to_local(source)
	var b := to_local(target) + Vector2.UP * 65
	var bend := Vector2(-110 if side == 0 else 110, 0)
	for j in 41:
		_route.append(a.bezier_interpolate(a.lerp(b, 0.32) + bend, a.lerp(b, 0.8) + bend, b, j / 40.0).round())


func advance(delta: float) -> void:
	if _flashes.is_empty() and _travel >= 1.0:
		return
	_travel = minf(1.0, _travel + delta / 0.44)
	for i in range(_flashes.size() - 1, -1, -1):
		var event := _flashes[i]
		event.time += delta
		if event.time * event.clip.fps >= event.clip.count:
			_flashes.remove_at(i)
	queue_redraw()


func _draw() -> void:
	if _travel < 1.0:
		var head := floori(_travel * 40)
		for j in range(maxi(0, head - 7), head + 1):
			draw_line(_route[j], _route[j+1], Color(1, 0.72, 0.30, 1.0 - (head-j) * 0.12), 4.0)
		draw_rect(Rect2(_route[head] - Vector2(5,5), Vector2(10,10)), Color("ffefac"))
	var data: Dictionary = META.data
	var columns := int(data.columns)
	var cell := Vector2(data.cell[0], data.cell[1])
	var pivot := Vector2(data.pivot[0], data.pivot[1])
	for event in _flashes:
		var frame := int(event.clip.start) + floori(event.time * event.clip.fps)
		var uv := Vector2(frame % columns, floori(float(frame) / columns)) * cell
		draw_texture_rect_region(ATLAS, Rect2(event.at - pivot * event.scale, cell * event.scale), Rect2(uv, cell))
