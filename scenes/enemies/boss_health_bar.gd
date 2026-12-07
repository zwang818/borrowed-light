extends RefCounted
## World-space pixel pips shared by the two boss encounters.

const NORMAL_COLOR := Color(0.92, 0.60, 0.24)
const FINAL_PHASE_COLOR := Color("#f46b50")
const EMPTY_COLOR := Color(0.29, 0.21, 0.17)
const BACKING_COLOR := Color(0.08, 0.06, 0.05, 0.86)
const FLASH_SECONDS := 0.45
const BLOCK_SIZE := Vector2(4, 4)
const CELL_SPACING := 5.0
const PHASE_GAP := 4.0


static func draw_pips(canvas: CanvasItem, top_center: Vector2, maximum: int, health: int,
		phase_breaks: Array[int], pixel_scale: float, final_phase: bool, flash: float) -> void:
	var width := (maximum - 1) * CELL_SPACING + BLOCK_SIZE.x + phase_breaks.size() * PHASE_GAP
	var corner := top_center - Vector2(width * 0.5, 0.0)
	var backing := Rect2((corner - Vector2(2, 1)) * pixel_scale, Vector2(width + 4.0, 6.0) * pixel_scale)
	var lit := FINAL_PHASE_COLOR if final_phase else NORMAL_COLOR
	canvas.draw_rect(backing, BACKING_COLOR)
	for i in range(maximum):
		if i in phase_breaks:
			corner.x += PHASE_GAP
		canvas.draw_rect(Rect2(corner * pixel_scale, BLOCK_SIZE * pixel_scale), lit if i < health else EMPTY_COLOR)
		corner.x += CELL_SPACING
	if flash > 0.0:
		canvas.draw_rect(backing, Color(FINAL_PHASE_COLOR, flash), false, 1.0)
