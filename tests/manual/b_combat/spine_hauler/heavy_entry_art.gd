@tool
extends Sprite2D

const SHEETS := [
	preload("art/second_encounter/entry_atlas_1.png"),
	preload("art/second_encounter/entry_atlas_2.png"),
	preload("art/second_encounter/entry_atlas_3.png"),
]
const METADATA := preload("art/second_encounter/frames.json")
const CELL := Vector2(281, 293)
const FPS := 20.0
const SUCTION_END := 45
const FIRST_GRIP := 82
const BOTH_GRIPS := 89
const BODY_PULL := 95
const BATTLE_READY := 170

@export_range(0, BATTLE_READY) var preview_frame := 0:
	set(value):
		preview_frame = value
		if Engine.is_editor_hint():
			visible = value > 0
			if visible:
				show_frame(value)
var shown_frame := 0


func reference_canvas_transform() -> Transform2D:
	var crop: Array = METADATA.data.crop_xyxy
	return global_transform.translated_local(-Vector2(crop[0], crop[1]))


func show_frame(number: int) -> void:
	if shown_frame == number:
		return
	shown_frame = number
	var index := number - 1
	var cell := index % 60
	texture = SHEETS[floori(index / 60.0)]
	region_rect = Rect2(Vector2(cell % 10, floori(cell / 10.0)) * CELL, CELL)
