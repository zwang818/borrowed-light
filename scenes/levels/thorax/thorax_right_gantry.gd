@tool
extends Node2D
## Presentation and blocker controller for Right Thorax Gantry, armored baffle, and drop pad.

const TOWER_TEX = preload("res://assets/sprites/environment/thorax/parts/right_gantry_tower.png")
const CLAW_OPEN_TEX = preload("res://assets/sprites/environment/thorax/parts/right_gantry_claw_open.png")
const CLAW_CLAMPED_TEX = preload("res://assets/sprites/environment/thorax/parts/right_gantry_claw_clamped.png")
const BAFFLE_TEX = preload("res://assets/sprites/environment/thorax/parts/right_baffle_plate.png")
const DROP_PAD_TEX = preload("res://assets/sprites/environment/thorax/parts/right_baffle_drop_pad.png")
const ORIGIN_PAD_TEX = preload("res://assets/sprites/environment/thorax/parts/right_baffle_origin_pad.png")
const CONSOLE_BODY_TEX = preload("res://assets/sprites/environment/thorax/parts/right_gantry_console_body.png")
const CONSOLE_HANDLE_TEX = preload("res://assets/sprites/environment/thorax/parts/right_gantry_console_handle.png")

const GANTRY_POS := Vector2(2019.12, 139.12)
const GANTRY_SCALE := Vector2(1.4808, 1.3653)
const TOWER_SPLIT_X := 248.0
const BOOM_SPLIT_Y := 114.0

const WEST_X := 2116.0
const EAST_X := 2248.0
const BAFFLE_Y := 436.0
const BAFFLE_SIZE := Vector2(84.0 * 1.4808, 66.0 * 1.3653)
const PAD_SIZE := Vector2(90.0 * 1.4808, 70.0 * 1.3653)
const DROP_PAD_RECT := Rect2(Vector2(EAST_X, BAFFLE_Y + BAFFLE_SIZE.y * 0.5) - PAD_SIZE * 0.5, PAD_SIZE)
const ORIGIN_RECESS_RECT := Rect2(Vector2(WEST_X, BAFFLE_Y + BAFFLE_SIZE.y * 0.5) - PAD_SIZE * 0.5, PAD_SIZE)

const CLAW_SIZE := Vector2(104.0 * 1.4808, 138.0 * 1.3653)
const CLAW_TOP_Y := 277.0
const CARRIAGE_HEIGHT_PX := 16.0
const LIFT_HEIGHT := 26.0

const CONSOLE_POS := Vector2(2446.0, 592.0)
const CONSOLE_SIZE := Vector2(58.0 * 1.4808, 50.0 * 1.3653)
const HANDLE_SIZE := Vector2(12.0 * 1.4808, 14.0 * 1.3653)
const CONDUIT_PATH := [
	Vector2(2449, 642),
	Vector2(2414, 642),
	Vector2(2390, 616),
	Vector2(2388, 560),
]

const AMBER := Color("edaa57")
const HONEY_WHITE := Color("ffe4af")

var control_powered := false
var generator_running := false
var _supply_in_transit := false
var _baffle_moved := false
var _clamped := false
var _operating := false
var _anim_tween: Tween
var _rounded_conduit := PackedVector2Array()
var puzzle


# Only the journey and the crane playtest install an interactive winch.
# The art inspection map and finale retain the inexpensive static version.
func setup_puzzle() -> void:
	if puzzle != null:
		return
	puzzle = load("res://scenes/levels/thorax/gantry/gantry_controller.gd").new()
	puzzle.name = "GantryController"
	add_child(puzzle)
	_trolley_layer.hide()
	_baffle_layer.hide()
	_queue_all()

var _travel := 0.0:
	set(value):
		_travel = value
		_queue_all()

var _lift := 0.0:
	set(value):
		_lift = value
		_queue_all()

@onready var _pad_layer: Node2D = $PadLayer
@onready var _pad_indicators: Node2D = $PadLayer/PadIndicators
@onready var _tower_layer: Node2D = $TowerLayer
@onready var _baffle_layer: Node2D = $BaffleLayer
@onready var _trolley_layer: Node2D = $TrolleyLayer
@onready var _boom_layer: Node2D = $BoomLayer
@onready var _boom_indicators: Node2D = $BoomLayer/BoomIndicators
@onready var _console_cable_layer: Node2D = $ConsoleCableLayer
@onready var _console_cable_indicators: Node2D = $ConsoleCableLayer/ConsoleCableIndicators
@onready var _console_layer: Node2D = $ConsoleLayer
@onready var _console_indicators: Node2D = $ConsoleLayer/ConsoleIndicators
@onready var _origin_blocker: StaticBody2D = get_node_or_null("../../RightBaffleOriginBlocker")
@onready var _drop_blocker: StaticBody2D = get_node_or_null("../../RightBaffleDropBlocker")
@onready var _right_cabinet: Node2D = get_node_or_null("../RightBridgeCabinet")


func _ready() -> void:
	_rounded_conduit = _round_path(PackedVector2Array(CONDUIT_PATH), 14.0)
	_pad_layer.draw.connect(_draw_pad)
	_pad_indicators.draw.connect(_draw_pad_indicators)
	_tower_layer.draw.connect(_draw_tower)
	_baffle_layer.draw.connect(_draw_baffle)
	_trolley_layer.draw.connect(_draw_trolley)
	_boom_layer.draw.connect(_draw_boom)
	_boom_indicators.draw.connect(_draw_boom_indicators)
	_console_cable_layer.draw.connect(_draw_console_cable)
	_console_cable_indicators.draw.connect(_draw_console_cable_indicators)
	_console_layer.draw.connect(_draw_console)
	_console_indicators.draw.connect(_draw_console_indicators)
	_sync_blocker(_origin_blocker, not _baffle_moved)
	_sync_blocker(_drop_blocker, _baffle_moved)
	_queue_all()


func set_generator_running(running: bool) -> void:
	generator_running = running
	set_supply_in_transit(false)


# The gameplay interlock uses generator_running immediately. Only the existing
# indicator pair and cable follow the arrival of power at the connector.
func set_supply_in_transit(pending: bool) -> void:
	_supply_in_transit = pending
	_console_indicators.queue_redraw()
	_console_cable_indicators.queue_redraw()


func set_control_powered(powered: bool) -> void:
	if control_powered == powered:
		return
	control_powered = powered
	_console_indicators.queue_redraw()
	_console_cable_indicators.queue_redraw()


func set_gantry_state(baffle_moved: bool, immediate: bool = false) -> void:
	var already_at_target := _baffle_moved == baffle_moved and not is_animating()
	_baffle_moved = baffle_moved
	if is_instance_valid(_anim_tween):
		_anim_tween.kill()
		_anim_tween = null

	var target_travel := 1.0 if baffle_moved else 0.0
	if immediate or Engine.is_editor_hint() or not is_inside_tree():
		_travel = target_travel
		_lift = 0.0
		_clamped = false
		_operating = false
		_sync_blocker(_origin_blocker, not baffle_moved)
		_sync_blocker(_drop_blocker, baffle_moved)
		_queue_all()
		return

	if already_at_target:
		return

	_operating = true
	_clamped = true
	_queue_all()

	_anim_tween = create_tween()
	_anim_tween.tween_interval(0.14)
	if baffle_moved:
		_anim_tween.tween_callback(func() -> void: _sync_blocker(_origin_blocker, false))
	else:
		_anim_tween.tween_callback(func() -> void: _sync_blocker(_drop_blocker, false))
	_anim_tween.tween_property(self, "_lift", 1.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_anim_tween.tween_property(self, "_travel", target_travel, 0.46).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_anim_tween.tween_property(self, "_lift", 0.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_anim_tween.tween_callback(func() -> void:
		_sync_blocker(_origin_blocker, not _baffle_moved)
		_sync_blocker(_drop_blocker, _baffle_moved)
		_clamped = false
		_operating = false
		_anim_tween = null
		_queue_all())


func is_baffle_moved() -> bool:
	return _baffle_moved


func is_animating() -> bool:
	return _operating or (is_instance_valid(_anim_tween) and _anim_tween.is_running())


func _sync_blocker(blocker: StaticBody2D, blocked: bool) -> void:
	if not is_instance_valid(blocker):
		return
	var shape := blocker.get_node_or_null("Collision") as CollisionShape2D
	if shape != null:
		shape.disabled = not blocked
	var occluder := blocker.get_node_or_null("Occluder") as LightOccluder2D
	if occluder != null:
		occluder.visible = blocked


func _queue_all() -> void:
	for node in [
		_pad_layer, _pad_indicators, _tower_layer, _baffle_layer,
		_trolley_layer, _boom_layer, _boom_indicators,
		_console_cable_layer, _console_cable_indicators, _console_layer, _console_indicators,
	]:
		if is_instance_valid(node):
			node.queue_redraw()
	if is_instance_valid(_right_cabinet) and _right_cabinet.has_method("set_interlock_powered"):
		_right_cabinet.set_interlock_powered(_baffle_moved and not _operating)


func _draw_pad() -> void:
	_pad_layer.draw_texture_rect(ORIGIN_PAD_TEX, ORIGIN_RECESS_RECT, false)
	_pad_layer.draw_texture_rect(DROP_PAD_TEX, DROP_PAD_RECT, false)


func _draw_pad_indicators() -> void:
	if not _operating and not _baffle_moved:
		return
	var r := DROP_PAD_RECT
	for corner in [
		Rect2(r.position + Vector2(3, 3), Vector2(10, 3)),
		Rect2(Vector2(r.end.x - 13, r.position.y + 3), Vector2(10, 3)),
		Rect2(Vector2(r.position.x + 3, r.end.y - 6), Vector2(10, 3)),
		Rect2(r.end - Vector2(13, 6), Vector2(10, 3)),
	]:
		_pad_indicators.draw_rect(corner, AMBER)


func _draw_tower() -> void:
	# Draw right tower column (x >= 248) and diagonal lower brace/foot (x 195..248, y >= 114) behind character.
	var col_src := Rect2(TOWER_SPLIT_X, 0.0, TOWER_TEX.get_width() - TOWER_SPLIT_X, TOWER_TEX.get_height())
	var col_dst := Rect2(
		GANTRY_POS + Vector2(TOWER_SPLIT_X * GANTRY_SCALE.x, 0.0),
		col_src.size * GANTRY_SCALE
	)
	_tower_layer.draw_texture_rect_region(TOWER_TEX, col_dst, col_src)

	var brace_x := 195.0
	var brace_src := Rect2(brace_x, BOOM_SPLIT_Y, TOWER_SPLIT_X - brace_x, TOWER_TEX.get_height() - BOOM_SPLIT_Y)
	var brace_dst := Rect2(
		GANTRY_POS + Vector2(brace_x * GANTRY_SCALE.x, BOOM_SPLIT_Y * GANTRY_SCALE.y),
		brace_src.size * GANTRY_SCALE
	)
	_tower_layer.draw_texture_rect_region(TOWER_TEX, brace_dst, brace_src)


func _draw_baffle() -> void:
	var cx := lerpf(WEST_X, EAST_X, _travel)
	var lift_px := _lift * LIFT_HEIGHT
	if _lift > 0.01:
		var shadow_w := BAFFLE_SIZE.x * lerpf(0.94, 0.80, _lift)
		var shadow_rect := Rect2(cx - shadow_w * 0.5, BAFFLE_Y + BAFFLE_SIZE.y - 12.0, shadow_w, 14.0)
		_baffle_layer.draw_rect(shadow_rect, Color(0.03, 0.05, 0.11, 0.52 * (1.0 - 0.35 * _lift)))
	var baffle_rect := Rect2(Vector2(cx - BAFFLE_SIZE.x * 0.5, BAFFLE_Y - lift_px), BAFFLE_SIZE)
	_baffle_layer.draw_texture_rect(BAFFLE_TEX, baffle_rect, false)


func _draw_trolley() -> void:
	var tex: Texture2D = CLAW_CLAMPED_TEX if _clamped else CLAW_OPEN_TEX
	var cx := lerpf(WEST_X, EAST_X, _travel)
	var left_x := cx - CLAW_SIZE.x * 0.5

	# Hanging shaft & jaws telescope vertically during lift while carriage stays on the boom rail.
	var split_py := CARRIAGE_HEIGHT_PX
	var body_src := Rect2(0.0, split_py, tex.get_width(), tex.get_height() - split_py)
	var body_dst := Rect2(
		Vector2(left_x, CLAW_TOP_Y + split_py * GANTRY_SCALE.y - _lift * LIFT_HEIGHT),
		body_src.size * GANTRY_SCALE
	)
	_trolley_layer.draw_texture_rect_region(tex, body_dst, body_src)

	# Carriage stays locked cleanly along the boom underside track.
	var cap_src := Rect2(0.0, 0.0, tex.get_width(), split_py + 2.0)
	var cap_dst := Rect2(Vector2(left_x, CLAW_TOP_Y), cap_src.size * GANTRY_SCALE)
	_trolley_layer.draw_texture_rect_region(tex, cap_dst, cap_src)


func _draw_boom() -> void:
	if puzzle != null:
		# Extend the straight portion, then move the original cast end stop.
		for i in 3:
			var piece := Rect2(100, 0, 64, BOOM_SPLIT_Y)
			var start := GANTRY_POS + Vector2(100 - (i + 1) * 64, 0) * GANTRY_SCALE
			_boom_layer.draw_texture_rect_region(TOWER_TEX, Rect2(start, piece.size * GANTRY_SCALE), piece)
		var cap := Rect2(0, 0, 100, BOOM_SPLIT_Y)
		var pos := GANTRY_POS - Vector2(192 * GANTRY_SCALE.x, 0)
		_boom_layer.draw_texture_rect_region(TOWER_TEX, Rect2(pos, cap.size * GANTRY_SCALE), cap)
		var src := Rect2(100, 0, TOWER_SPLIT_X - 100.0, BOOM_SPLIT_Y)
		var dst := Rect2(GANTRY_POS + src.position * GANTRY_SCALE, src.size * GANTRY_SCALE)
		_boom_layer.draw_texture_rect_region(TOWER_TEX, dst, src)
		return
	var boom_src := Rect2(0.0, 0.0, TOWER_SPLIT_X, BOOM_SPLIT_Y)
	var boom_dst := Rect2(GANTRY_POS, boom_src.size * GANTRY_SCALE)
	_boom_layer.draw_texture_rect_region(TOWER_TEX, boom_dst, boom_src)


func _draw_boom_indicators() -> void:
	if puzzle != null:
		return
	if not _operating and not _baffle_moved:
		return
	var cx := lerpf(WEST_X, EAST_X, _travel)
	var lamp_rect := Rect2(cx - 10.5, CLAW_TOP_Y + 10.5, 21.0, 3.0)
	_boom_indicators.draw_rect(lamp_rect, AMBER)
	_boom_indicators.draw_rect(Rect2(cx - 7.5, CLAW_TOP_Y + 11.0, 15.0, 1.5), HONEY_WHITE)
	# Rail travel lock lamp on boom end-stop
	var stop_x := GANTRY_POS.x + 213.0 * GANTRY_SCALE.x
	var stop_y := GANTRY_POS.y + 104.0 * GANTRY_SCALE.y
	_boom_indicators.draw_rect(Rect2(stop_x, stop_y, 5.0, 6.0), AMBER)


func _draw_console_cable() -> void:
	_console_cable_layer.draw_polyline(_rounded_conduit, Color("090e1c"), 7.0, true)
	_console_cable_layer.draw_polyline(_rounded_conduit, Color("293855"), 4.2, true)
	_console_cable_layer.draw_polyline(_rounded_conduit, Color("5e7290"), 1.0, true)
	_console_cable_layer.draw_rect(Rect2(2381, 556, 14, 9), Color("090e1c"))
	_console_cable_layer.draw_rect(Rect2(2383, 558, 10, 5), Color("7d613b"))


func _draw_console_cable_indicators() -> void:
	if not control_powered and not _operating and not _baffle_moved:
		return
	var active := (generator_running and not _supply_in_transit) or _operating or _baffle_moved
	_console_cable_indicators.draw_polyline(_rounded_conduit, AMBER if active else Color("8a5c28"), 2.2, true)
	if active:
		_console_cable_indicators.draw_polyline(_rounded_conduit, HONEY_WHITE, 0.9, true)


func _draw_console() -> void:
	_console_layer.draw_texture_rect(CONSOLE_BODY_TEX, Rect2(CONSOLE_POS, CONSOLE_SIZE), false)
	var hx_px := lerpf(13.0, 25.0, _travel)
	if puzzle != null and puzzle.active:
		hx_px = 19.0 + 6.0 * clampf(puzzle.motion.vx / 95.0, -1.0, 1.0)
	var handle_pos := CONSOLE_POS + Vector2(hx_px * GANTRY_SCALE.x, 13.0 * GANTRY_SCALE.y)
	_console_layer.draw_texture_rect(CONSOLE_HANDLE_TEX, Rect2(handle_pos, HANDLE_SIZE), false)


func _draw_console_indicators() -> void:
	if not _operating and not _baffle_moved and (not generator_running or _supply_in_transit):
		if control_powered:
			var standby := CONSOLE_POS + Vector2(15.0, 7.0) * GANTRY_SCALE
			_console_indicators.draw_rect(Rect2(standby, Vector2(8.0, 5.0) * GANTRY_SCALE), AMBER)
		return
	var r_cell := Rect2(
		CONSOLE_POS + Vector2(25.0 * GANTRY_SCALE.x, 7.0 * GANTRY_SCALE.y),
		Vector2(8.0 * GANTRY_SCALE.x, 4.0 * GANTRY_SCALE.y)
	)
	_console_indicators.draw_rect(r_cell, AMBER)
	_console_indicators.draw_rect(r_cell.grow(-1.5), HONEY_WHITE)
	var l_cell := Rect2(
		CONSOLE_POS + Vector2(15.0 * GANTRY_SCALE.x, 7.0 * GANTRY_SCALE.y),
		Vector2(7.0 * GANTRY_SCALE.x, 4.0 * GANTRY_SCALE.y)
	)
	_console_indicators.draw_rect(l_cell, Color("8a5c28"))


func _round_path(points: PackedVector2Array, reach: float) -> PackedVector2Array:
	var result := PackedVector2Array([points[0]])
	for index in range(1, points.size() - 1):
		var p := points[index]
		var pre := p.move_toward(points[index - 1], minf(reach, p.distance_to(points[index - 1]) * 0.45))
		var post := p.move_toward(points[index + 1], minf(reach, p.distance_to(points[index + 1]) * 0.45))
		for hop in range(5):
			var t := float(hop) / 4.0
			result.append(pre.lerp(p, t).lerp(p.lerp(post, t), t))
	result.append(points[-1])
	return result
