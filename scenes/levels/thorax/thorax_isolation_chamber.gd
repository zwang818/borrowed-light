@tool
extends Node2D
## Three-layer left thorax isolation chamber with bi-parting blast doors and east sealing lever post.
## Visual & local door-blocker controller; gameplay interaction logic belongs to C/B.

const FLOOR_TEX := preload("res://assets/sprites/environment/thorax/parts/isolation_chamber_floor.png")
const WALLS_TEX := preload("res://assets/sprites/environment/thorax/parts/isolation_chamber_walls.png")
const CANOPY_TEX := preload("res://assets/sprites/environment/thorax/parts/isolation_chamber_canopy.png")
const DOOR_LEFT_TEX := preload("res://assets/sprites/environment/thorax/parts/isolation_chamber_door_left.png")
const DOOR_RIGHT_TEX := preload("res://assets/sprites/environment/thorax/parts/isolation_chamber_door_right.png")
const CONSOLE_BODY_TEX := preload("res://assets/sprites/environment/thorax/parts/isolation_sealing_console_body.png")
const CONSOLE_LEVER_TEX := preload("res://assets/sprites/environment/thorax/parts/isolation_sealing_console_lever.png")

const WALLS_SIZE := Vector2(240.0, 218.0)
const FLOOR_RECT := Rect2(50.0, 72.0, 140.0, 144.0)
const CANOPY_RECT := Rect2(0.0, 0.0, 240.0, 91.0)
const DOORWAY_RECT := Rect2(65.0, 162.0, 110.0, 54.0)
const LEAF_SIZE := Vector2(55.0, 54.0)
const CONSOLE_RECT := Rect2(246.0, 114.0, 46.0, 104.0)
const CONSOLE_TEX_SIZE := Vector2(144.0, 324.0)
const LEVER_TEX_SIZE := Vector2(39.0, 38.0)
const LEVER_POS_UP := Vector2(92.0, 108.0)
const LEVER_POS_DOWN := Vector2(92.0, 196.0)
const SEAL_ANIM_SECONDS := 0.30

const AMBER := Color("edaa57")
const HONEY_WHITE := Color("ffe4af")
const CONDUIT_SHADOW := Color("0b1428")
const CONDUIT_STEEL := Color("2d3d58")
const CONDUIT_HILITE := Color("647893")

const CANOPY_CELL_SPANS := [
	[92, 97], [108, 118], [128, 138], [149, 159], [169, 179], [190, 200], [211, 221],
	[232, 242], [253, 263], [274, 284], [295, 305], [316, 326], [337, 347], [358, 368],
	[379, 396], [407, 417], [428, 438], [449, 459], [469, 479], [490, 499], [510, 515],
]
const CANOPY_CELL_Y := Vector2(67.0, 119.0)

# Three slanted top status cells in CONSOLE_TEX_SIZE (144x324) coordinates.
const CONSOLE_LAMP_CELLS := [
	[Vector2(70, 72), Vector2(85, 66.5), Vector2(85, 78.5), Vector2(70, 84)],
	[Vector2(88, 65.5), Vector2(103, 60), Vector2(103, 72), Vector2(88, 77.5)],
	[Vector2(106, 59), Vector2(121, 53.5), Vector2(121, 65.5), Vector2(106, 71)],
]

const CONDUIT_PATH := [
	Vector2(249.0, 205.0),
	Vector2(240.0, 209.0),
	Vector2(232.0, 205.0),
	Vector2(226.0, 198.0),
]

var _target_inside := false
var _sealed := false
var _seal_progress := 0.0:
	set(value):
		_seal_progress = clampf(value, 0.0, 1.0)
		_queue_all()
var _seal_tween: Tween

@onready var _floor_indicators: Node2D = $FloorIndicators
@onready var _door_layer: Node2D = $DoorLayer
@onready var _door_indicators: Node2D = $DoorLayer/DoorIndicators
@onready var _walls_layer: Node2D = $WallsLayer
@onready var _wall_indicators: Node2D = $WallsLayer/WallIndicators
@onready var _console_layer: Node2D = $ConsoleLayer
@onready var _console_indicators: Node2D = $ConsoleLayer/ConsoleIndicators
@onready var _canopy_layer: Node2D = $CanopyLayer
@onready var _canopy_indicators: Node2D = $CanopyLayer/CanopyIndicators
@onready var _door_blocker: StaticBody2D = get_node_or_null("../../LeftIsolationDoorBlocker")
@onready var _left_cabinet: Node2D = get_node_or_null("../LeftBridgeCabinet")


func _ready() -> void:
	_floor_indicators.draw.connect(_draw_floor_indicators)
	_door_layer.draw.connect(_draw_doors)
	_door_indicators.draw.connect(_draw_door_indicators)
	_walls_layer.draw.connect(_draw_walls)
	_wall_indicators.draw.connect(_draw_wall_indicators)
	_console_layer.draw.connect(_draw_console)
	_console_indicators.draw.connect(_draw_console_indicators)
	_canopy_layer.draw.connect(_draw_canopy)
	_canopy_indicators.draw.connect(_draw_canopy_indicators)
	_sync_door_blocker(false)
	_queue_all()


func set_chamber_state(target_inside: bool, sealed: bool, immediate: bool = false) -> void:
	var state_changed := _target_inside != target_inside or _sealed != sealed
	var was_sealed := _sealed
	_target_inside = target_inside
	_sealed = sealed
	if is_instance_valid(_seal_tween):
		_seal_tween.kill()
		_seal_tween = null
	var target_progress := 1.0 if sealed else 0.0
	if immediate or Engine.is_editor_hint() or not is_inside_tree():
		_seal_progress = target_progress
		_sync_door_blocker(sealed)
		_queue_all()
		return
	if not sealed:
		# Opening immediately clears physical barrier and light occlusion.
		_sync_door_blocker(false)
	else:
		# Block entry as soon as the doors start closing so a free-moving player
		# cannot slip inside the chamber during the 0.30 s slide.
		var shape := _door_blocker.get_node_or_null("Collision") as CollisionShape2D if is_instance_valid(_door_blocker) else null
		if shape != null:
			shape.disabled = false
	if is_equal_approx(_seal_progress, target_progress):
		if sealed:
			_sync_door_blocker(true)
		if state_changed:
			_queue_all()
		return
	if state_changed or was_sealed != sealed:
		_queue_all()
	_seal_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_seal_tween.tween_property(self, "_seal_progress", target_progress, SEAL_ANIM_SECONDS)
	_seal_tween.finished.connect(func() -> void:
		if _sealed:
			_sync_door_blocker(true)
		_queue_all())


func is_target_inside() -> bool:
	return _target_inside


func contains_interior(world_position: Vector2) -> bool:
	var local := to_local(world_position)
	return Rect2(56.0, 81.0, 128.0, 99.0).has_point(local) or DOORWAY_RECT.has_point(local)


func is_sealed() -> bool:
	return _sealed


func is_door_closed() -> bool:
	if not _sealed or not is_equal_approx(_seal_progress, 1.0):
		return false
	if not is_instance_valid(_door_blocker):
		return true
	var shape := _door_blocker.get_node_or_null("Collision") as CollisionShape2D
	return shape != null and not shape.disabled


func _sync_door_blocker(blocked: bool) -> void:
	if not is_instance_valid(_door_blocker):
		return
	var shape := _door_blocker.get_node_or_null("Collision") as CollisionShape2D
	if shape != null:
		shape.disabled = not blocked
	var occluder := _door_blocker.get_node_or_null("Occluder") as LightOccluder2D
	if occluder != null:
		occluder.visible = blocked


func _is_locked_lit() -> bool:
	return _sealed and _seal_progress >= 0.96


func _queue_all() -> void:
	queue_redraw()
	for node in [_floor_indicators, _door_layer, _door_indicators, _walls_layer, _wall_indicators, _console_layer, _console_indicators, _canopy_layer, _canopy_indicators]:
		if is_instance_valid(node):
			node.queue_redraw()
	if is_instance_valid(_left_cabinet) and _left_cabinet.has_method("set_interlock_powered"):
		_left_cabinet.set_interlock_powered(_is_locked_lit())


func _draw() -> void:
	draw_texture_rect(FLOOR_TEX, FLOOR_RECT, false)


func _draw_doors() -> void:
	if _seal_progress <= 0.005:
		return
	var slide_w := LEAF_SIZE.x * _seal_progress
	var tex_w := float(DOOR_LEFT_TEX.get_width())
	var tex_h := float(DOOR_LEFT_TEX.get_height())
	var src_w := tex_w * _seal_progress

	# Left door leaf emerges from the west jamb (x = DOORWAY_RECT.position.x).
	var left_dst := Rect2(DOORWAY_RECT.position, Vector2(slide_w, LEAF_SIZE.y))
	var left_src := Rect2(tex_w - src_w, 0.0, src_w, tex_h)
	_door_layer.draw_texture_rect_region(DOOR_LEFT_TEX, left_dst, left_src)

	# Right door leaf emerges from the east jamb (x = DOORWAY_RECT.end.x).
	var right_dst := Rect2(Vector2(DOORWAY_RECT.end.x - slide_w, DOORWAY_RECT.position.y), Vector2(slide_w, LEAF_SIZE.y))
	var right_src := Rect2(0.0, 0.0, src_w, tex_h)
	_door_layer.draw_texture_rect_region(DOOR_RIGHT_TEX, right_dst, right_src)


func _draw_door_indicators() -> void:
	if not _is_locked_lit():
		return
	var cx := DOORWAY_RECT.get_center().x
	var y0 := DOORWAY_RECT.position.y + 3.0
	var h := DOORWAY_RECT.size.y - 6.0
	_door_indicators.draw_rect(Rect2(cx - 2.2, y0, 4.4, h), AMBER)
	_door_indicators.draw_rect(Rect2(cx - 0.9, y0 + 1.5, 1.8, h - 3.0), HONEY_WHITE)


func _draw_walls() -> void:
	_walls_layer.draw_texture_rect(WALLS_TEX, Rect2(Vector2.ZERO, WALLS_SIZE), false)


func _draw_console() -> void:
	var conduit := PackedVector2Array(CONDUIT_PATH)
	_console_layer.draw_polyline(conduit, CONDUIT_SHADOW, 6.2, true)
	_console_layer.draw_polyline(conduit, CONDUIT_STEEL, 3.6, true)
	_console_layer.draw_polyline(conduit, CONDUIT_HILITE, 0.9, true)
	_console_layer.draw_texture_rect(CONSOLE_BODY_TEX, CONSOLE_RECT, false)

	var sx := CONSOLE_RECT.size.x / CONSOLE_TEX_SIZE.x
	var sy := CONSOLE_RECT.size.y / CONSOLE_TEX_SIZE.y
	var lever_px := LEVER_POS_UP.lerp(LEVER_POS_DOWN, _seal_progress)
	var lever_rect := Rect2(
		CONSOLE_RECT.position + Vector2(lever_px.x * sx, lever_px.y * sy),
		Vector2(LEVER_TEX_SIZE.x * sx, LEVER_TEX_SIZE.y * sy)
	)
	_console_layer.draw_texture_rect(CONSOLE_LEVER_TEX, lever_rect, false)


func _draw_console_indicators() -> void:
	if _target_inside or _sealed:
		var sx := CONSOLE_RECT.size.x / CONSOLE_TEX_SIZE.x
		var sy := CONSOLE_RECT.size.y / CONSOLE_TEX_SIZE.y
		for cell: Array in CONSOLE_LAMP_CELLS:
			var poly := PackedVector2Array()
			for p: Vector2 in cell:
				poly.append(CONSOLE_RECT.position + Vector2(p.x * sx, p.y * sy))
			_console_indicators.draw_colored_polygon(poly, AMBER)
			var center := (poly[0] + poly[1] + poly[2] + poly[3]) * 0.25
			var inner := PackedVector2Array()
			for p in poly:
				inner.append(center.lerp(p, 0.65))
			_console_indicators.draw_colored_polygon(inner, HONEY_WHITE)
	if _is_locked_lit():
		var conduit := PackedVector2Array(CONDUIT_PATH)
		_console_indicators.draw_polyline(conduit, AMBER, 2.2, true)
		_console_indicators.draw_polyline(conduit, HONEY_WHITE, 0.9, true)


func _draw_canopy() -> void:
	_canopy_layer.draw_texture_rect(CANOPY_TEX, CANOPY_RECT, false)


func _draw_floor_indicators() -> void:
	if not _target_inside and not _sealed:
		return
	var strength := 0.55 if _sealed else 1.0
	var fill := Color(AMBER.r, AMBER.g, AMBER.b, strength)
	var core := Color(HONEY_WHITE.r, HONEY_WHITE.g, HONEY_WHITE.b, strength)
	var sx := FLOOR_RECT.size.x / float(FLOOR_TEX.get_width())
	var sy := FLOOR_RECT.size.y / float(FLOOR_TEX.get_height())
	var o := FLOOR_RECT.position
	for strip in [Rect2(42, 396, 99, 13), Rect2(162, 396, 99, 13)]:
		var r := Rect2(o.x + strip.position.x * sx, o.y + strip.position.y * sy, strip.size.x * sx, strip.size.y * sy)
		_floor_indicators.draw_rect(r, fill)
		_floor_indicators.draw_rect(Rect2(r.position + Vector2(2.0, 1.5), Vector2(r.size.x - 4.0, 1.5)), core)
	var brackets := [
		PackedVector2Array([Vector2(54, 134), Vector2(54, 108), Vector2(80, 108)]),
		PackedVector2Array([Vector2(224, 108), Vector2(250, 108), Vector2(250, 134)]),
		PackedVector2Array([Vector2(54, 282), Vector2(54, 308), Vector2(80, 308)]),
		PackedVector2Array([Vector2(224, 308), Vector2(250, 308), Vector2(250, 282)]),
	]
	for corner in brackets:
		var pts := PackedVector2Array()
		for p in corner:
			pts.append(Vector2(o.x + p.x * sx, o.y + p.y * sy))
		_floor_indicators.draw_polyline(pts, fill, 2.2, true)
		_floor_indicators.draw_polyline(pts, core, 0.9, true)


func _draw_wall_indicators() -> void:
	if not _is_locked_lit():
		return
	var sx := WALLS_SIZE.x / float(WALLS_TEX.get_width())
	var sy := WALLS_SIZE.y / float(WALLS_TEX.get_height())
	for x_px in [143.0, 458.5]:
		var rect := Rect2(x_px * sx, 428.0 * sy, 6.5 * sx, 86.0 * sy)
		_wall_indicators.draw_rect(rect, AMBER)
		_wall_indicators.draw_rect(Rect2(rect.position + Vector2(0.5, 1.5), Vector2(rect.size.x - 1.0, rect.size.y - 3.0)), HONEY_WHITE)


func _draw_canopy_indicators() -> void:
	if not _is_locked_lit():
		return
	var sx := CANOPY_RECT.size.x / float(CANOPY_TEX.get_width())
	var sy := CANOPY_RECT.size.y / float(CANOPY_TEX.get_height())
	for span in CANOPY_CELL_SPANS:
		var rect := Rect2(
			float(span[0]) * sx,
			CANOPY_CELL_Y.x * sy,
			float(span[1] - span[0]) * sx,
			(CANOPY_CELL_Y.y - CANOPY_CELL_Y.x) * sy
		)
		_canopy_indicators.draw_rect(rect, AMBER)
		_canopy_indicators.draw_rect(Rect2(rect.position + Vector2(0.5, 2.0), Vector2(maxf(1.0, rect.size.x - 1.0), rect.size.y - 4.0)), HONEY_WHITE)
