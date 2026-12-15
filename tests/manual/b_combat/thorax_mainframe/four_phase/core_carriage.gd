extends "res://scenes/enemies/thorax_mainframe/mainframe_visual.gd"
## Reuse the original cue times. The copper rotor sits behind thermal effects,
## while the two moving plates above it physically occlude the burn on closing.

const CASING := preload("../combat_art/atlas/shutter.png")
const LAYOUT := preload("../combat_art/atlas/shutter.json")
const CARRIAGE_SCALE := 1.52


func _ready() -> void:
	super._ready()
	_gate.hide()
	z_index = 5
	var pivot: Array = LAYOUT.data.pivot
	for piece in [_bay, _shutters]:
		piece.texture = CASING
		piece.position = -Vector2(pivot[0], pivot[1]) * CARRIAGE_SCALE
		piece.scale = Vector2.ONE * CARRIAGE_SCALE
	# The burn is parented to the core hit area at effective z=6.
	_shutters.z_index = 2
	set_operating(true)


func _apply_frame(index: int, _old_rect: Array) -> void:
	if _frame_index == index:
		return
	_frame_index = index
	_bay.region_rect = _cell(int(LAYOUT.data.clips.bay.start) + index)
	_shutters.region_rect = _cell(int(LAYOUT.data.clips.lid.start) + index)


func _cell(index: int) -> Rect2:
	var columns := int(LAYOUT.data.columns)
	var size := Vector2(LAYOUT.data.cell[0], LAYOUT.data.cell[1])
	var at := Vector2(index % columns, floori(float(index) / columns)) * size
	return Rect2(at, size)
