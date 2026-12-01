extends Node2D

const LEVER_UP := 0.75
const LEVER_DOWN := -0.56

@onready var lever: Node2D = $LeverPivot
@onready var power_window: Polygon2D = $PowerWindow

var _motion: Tween


func set_powered(powered: bool) -> void:
	if power_window.visible == powered:
		return
	power_window.visible = powered
	if _motion != null:
		_motion.kill()
	if powered:
		# Project the lever's travel around the horizontal axle into the map view.
		_motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		_motion.tween_property(lever, "scale:y", LEVER_DOWN, 0.18)
	else:
		lever.scale.y = LEVER_UP
