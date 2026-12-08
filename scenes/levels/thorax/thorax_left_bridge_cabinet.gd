@tool
extends Node2D
## Presentation only. Controls the left bridge extraction cabinet and west-wall interlock cable.

const BASE_TEX = preload("res://assets/sprites/environment/thorax/parts/left_bridge_cabinet_base.png")
const SHUTTER_TEX = preload("res://assets/sprites/environment/thorax/parts/left_bridge_cabinet_shutter.png")
const HOOD_TEX = preload("res://assets/sprites/environment/thorax/parts/left_bridge_cabinet_hood.png")
const CARTRIDGE_TEX = preload("res://assets/sprites/environment/thorax/parts/core_bridge_cartridge.png")

const CABINET_RECT := Rect2(456.0, 732.0, 92.0, 78.0)
const BASE_TEX_SIZE := Vector2(296.0, 250.0)
const AMBER := Color("edaa57")
const HONEY_WHITE := Color("ffe4af")
const INTERLOCK_PATH := [
	Vector2(646, 650),
	Vector2(624, 692),
	Vector2(572, 720),
	Vector2(554, 764),
	Vector2(544, 791),
]

var _unlocked := false
var _taken := false
var _interlock_powered := false
var _rounded_cable := PackedVector2Array()

@onready var _cable_layer: Node2D = $CableLayer
@onready var _cable_indicators: Node2D = $CableLayer/CableIndicators
@onready var _cabinet_layer: Node2D = $CabinetLayer
@onready var _cabinet_indicators: Node2D = $CabinetLayer/CabinetIndicators


func _ready() -> void:
	_rounded_cable = _round_path(PackedVector2Array(INTERLOCK_PATH), 18.0)
	_cable_layer.draw.connect(_draw_cable)
	_cable_indicators.draw.connect(_draw_cable_indicators)
	_cabinet_layer.draw.connect(_draw_cabinet)
	_cabinet_indicators.draw.connect(_draw_cabinet_indicators)
	_queue_all()


func set_cabinet_state(unlocked: bool, taken: bool) -> void:
	if _unlocked == unlocked and _taken == taken:
		return
	_unlocked = unlocked
	_taken = taken
	_queue_cabinet()


func set_interlock_powered(powered: bool) -> void:
	if _interlock_powered == powered:
		return
	_interlock_powered = powered
	if is_instance_valid(_cable_indicators):
		_cable_indicators.queue_redraw()


func is_unlocked() -> bool:
	return _unlocked


func is_taken() -> bool:
	return _taken


func _queue_all() -> void:
	_queue_cabinet()
	for node in [_cable_layer, _cable_indicators]:
		if is_instance_valid(node):
			node.queue_redraw()


func _queue_cabinet() -> void:
	for node in [_cabinet_layer, _cabinet_indicators]:
		if is_instance_valid(node):
			node.queue_redraw()


func _draw_cable() -> void:
	_cable_layer.draw_polyline(_rounded_cable, Color("0b1428"), 6.2, true)
	_cable_layer.draw_polyline(_rounded_cable, Color("2d3d58"), 3.6, true)
	_cable_layer.draw_polyline(_rounded_cable, Color("647893"), 0.9, true)
	# Junction collar where the interlock cable exits the chamber west wall.
	_cable_layer.draw_rect(Rect2(640, 644, 8, 12), Color("0b1428"))
	_cable_layer.draw_rect(Rect2(641, 645, 6, 10), Color("35466b"))


func _draw_cable_indicators() -> void:
	if not _interlock_powered:
		return
	_cable_indicators.draw_polyline(_rounded_cable, AMBER, 2.1, true)
	_cable_indicators.draw_polyline(_rounded_cable, HONEY_WHITE, 0.9, true)


func _draw_cabinet() -> void:
	_cabinet_layer.draw_texture_rect(BASE_TEX, CABINET_RECT, false)
	var sx := CABINET_RECT.size.x / BASE_TEX_SIZE.x
	var sy := CABINET_RECT.size.y / BASE_TEX_SIZE.y
	var origin := CABINET_RECT.position
	if not _taken:
		var cart_rect := Rect2(origin + Vector2(73.0 * sx, 92.0 * sy), Vector2(150.0 * sx, 83.0 * sy))
		var tint := Color.WHITE if _unlocked else Color(0.55, 0.58, 0.72, 1.0)
		_cabinet_layer.draw_texture_rect(CARTRIDGE_TEX, cart_rect, false, tint)
	if not _unlocked:
		var shutter_rect := Rect2(origin + Vector2(61.0 * sx, 78.0 * sy), Vector2(174.0 * sx, 104.0 * sy))
		_cabinet_layer.draw_texture_rect(SHUTTER_TEX, shutter_rect, false)
	else:
		var hood_rect := Rect2(origin + Vector2(64.0 * sx, 68.0 * sy), Vector2(168.0 * sx, 18.0 * sy))
		_cabinet_layer.draw_texture_rect(HOOD_TEX, hood_rect, false)


func _draw_cabinet_indicators() -> void:
	if not _unlocked or _taken:
		return
	var sx := CABINET_RECT.size.x / BASE_TEX_SIZE.x
	var sy := CABINET_RECT.size.y / BASE_TEX_SIZE.y
	var origin := CABINET_RECT.position
	_cabinet_indicators.draw_rect(Rect2(origin + Vector2(109.0 * sx, 45.0 * sy), Vector2(78.0 * sx, 6.0 * sy)), AMBER)
	_cabinet_indicators.draw_rect(Rect2(origin + Vector2(113.0 * sx, 46.0 * sy), Vector2(70.0 * sx, 3.0 * sy)), HONEY_WHITE)
	_cabinet_indicators.draw_rect(Rect2(origin + Vector2(121.0 * sx, 125.0 * sy), Vector2(54.0 * sx, 15.0 * sy)), Color(1.0, 0.89, 0.69, 0.85))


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
