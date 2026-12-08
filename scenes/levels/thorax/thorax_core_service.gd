@tool
extends Node2D
## Presentation only. The caller supplies the actual state of the two bridges.

const CONSOLE = preload("res://assets/sprites/environment/thorax/parts/core_service_console.png")
const SOCKET = preload("res://assets/sprites/environment/thorax/parts/core_bridge_socket.png")
const CARTRIDGE = preload("res://assets/sprites/environment/thorax/parts/core_bridge_cartridge.png")

const LEFT_SOCKET := Rect2(1160, 452, 128, 110)
const RIGHT_SOCKET := Rect2(1562, 452, 128, 110)
const CONSOLE_BOX := Rect2(982, 565, 199, 146)
const AMBER := Color("edaa57")
const HONEY_WHITE := Color("ffe4af")
const HARNESS := [
	Vector2(1125, 580), Vector2(1131, 572), Vector2(1146, 572),
	Vector2(1155, 567), Vector2(1159, 558), Vector2(1159, 540), Vector2(1168, 532),
]

var _left_seated := false
var _right_seated := false

@onready var _indicators: Node2D = $Indicators


func _ready() -> void:
	_indicators.draw.connect(_draw_indicators)


func set_bridge_state(left_seated: bool, right_seated: bool) -> void:
	if _left_seated == left_seated and _right_seated == right_seated:
		return
	_left_seated = left_seated
	_right_seated = right_seated
	$"../EdgingAndCables".set_core_line_power(left_seated, right_seated)
	queue_redraw()
	_indicators.queue_redraw()


func _draw() -> void:
	var conduit := PackedVector2Array(HARNESS)
	draw_polyline(conduit, Color("10172a"), 15.0, true)
	draw_polyline(conduit, Color("40506a"), 10.0, true)
	draw_polyline(conduit, Color("65768b"), 2.0, true)
	draw_rect(Rect2(1152, 544, 14, 5), Color("756143"))
	draw_line(Vector2(1153, 545), Vector2(1163, 545), Color("bd9d69"), 1.5)
	if _left_seated:
		draw_polyline(conduit.slice(2, 6), AMBER, 1.7, true)
	draw_texture_rect(CONSOLE, CONSOLE_BOX, false)
	_draw_socket(LEFT_SOCKET, _left_seated, 1)
	_draw_socket(RIGHT_SOCKET, _right_seated, 2)


func _draw_indicators() -> void:
	if _left_seated:
		_draw_console_status(CONSOLE_BOX.position + Vector2(73, 53))
		_draw_socket_indicators(LEFT_SOCKET.position)
	if _right_seated:
		_draw_console_status(CONSOLE_BOX.position + Vector2(66, 75))
		_draw_socket_indicators(RIGHT_SOCKET.position)


func _draw_socket(box: Rect2, seated: bool, channel: int) -> void:
	draw_texture_rect(SOCKET, box, false)
	var origin := box.position
	for index in range(channel):
		var notch := origin + Vector2(65 + 9 * index - 4.5 * (channel - 1), 103)
		draw_rect(Rect2(notch, Vector2(4, 4)), Color("131c31"))
		draw_rect(Rect2(notch, Vector2(4, 1)), Color("c9a36d"))
	if seated:
		draw_texture_rect(CARTRIDGE, Rect2(origin + Vector2(26, 44), Vector2(76, 42)), false)


func _draw_socket_indicators(origin: Vector2) -> void:
	_indicators.draw_rect(Rect2(origin + Vector2(44, 21), Vector2(40, 2)), AMBER)
	_indicators.draw_rect(Rect2(origin + Vector2(49, 64), Vector2(29, 3)), HONEY_WHITE)


func _draw_console_status(origin: Vector2) -> void:
	for index in range(5):
		var offset := Vector2(index * 9.0, 0)
		_indicators.draw_rect(Rect2(origin + offset, Vector2(7.5, 5)), AMBER)
		_indicators.draw_rect(Rect2(origin + offset, Vector2(7.5, 1.5)), HONEY_WHITE)
