extends Node2D
## Draws the world-space hazard bands produced by the sweep plan.

const RED_FILL := Color(0.94, 0.08, 0.13, 0.32)
const RED_EDGE := Color("#ff594e")
const DARK_EDGE := Color("#210b12")
const VALVE_FILL := Color(1.0, 0.54, 0.22, 0.24)
const VALVE_EDGE := Color(1.0, 0.70, 0.36, 0.86)

var _bands: Array[PackedVector2Array] = []
var _over_valve := false


func show_warning(bands: Array[PackedVector2Array], over_valve := false) -> void:
	_bands = bands.duplicate()
	_over_valve = over_valve
	queue_redraw()


func clear_warning() -> void:
	if _bands.is_empty():
		return
	_bands.clear()
	queue_redraw()


func has_warning() -> bool:
	return not _bands.is_empty()


func _draw() -> void:
	var to_local_space := global_transform.affine_inverse()
	for area in _bands:
		if area.size() < 3:
			continue
		var local := to_local_space * area
		draw_colored_polygon(local, VALVE_FILL if _over_valve else RED_FILL)
		local.append(local[0])
		if not _over_valve:
			draw_polyline(local, DARK_EDGE, 5.0, true)
		draw_polyline(local, VALVE_EDGE if _over_valve else RED_EDGE, 1.4 if _over_valve else 2.3, true)
