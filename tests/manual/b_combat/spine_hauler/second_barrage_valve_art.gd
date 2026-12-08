extends Sprite2D
## Damage frames share the original valve's world anchor and baked deck angle.

signal break_impact(at: Vector2)

const ATLAS := preload("art/valve_damage/valve2_damage_atlas.png")
const FRAME_TABLE := preload("art/valve_damage/valve2_damage_atlas.json")

var clip: StringName = &"intact"
var atlas_frame := -1
var _elapsed := 0.0
var _impact := Vector2.ZERO


func _ready() -> void:
	texture = ATLAS
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	centered = false
	region_enabled = true
	var pivot: Array = FRAME_TABLE.data.pivot
	offset = -Vector2(float(pivot[0]), float(pivot[1]))
	reset()


func reset() -> void:
	_play(&"intact")
	hide()


func take_hit(remaining: int, at: Vector2) -> void:
	_impact = at
	show()
	match remaining:
		2: _play(&"hit_1_crack")
		1: _play(&"hit_2_vent_start")
		0: _play(&"hit_3_shatter")


func _play(next: StringName, elapsed := 0.0) -> void:
	clip = next
	_elapsed = elapsed
	var frames: Dictionary = FRAME_TABLE.data.clips[String(clip)]
	_present(int(frames.first))
	set_physics_process(int(frames.last) > int(frames.first))


func _physics_process(delta: float) -> void:
	_elapsed += delta
	var frames: Dictionary = FRAME_TABLE.data.clips[String(clip)]
	var first := int(frames.first)
	var last := int(frames.last)
	var length := last - first + 1
	var fps := float(FRAME_TABLE.data.fps)
	var age_frames := floori(_elapsed * fps + 0.000001)
	if bool(frames.loop):
		_present(first + age_frames % length)
		return
	var next := mini(first + age_frames, last)
	var event: Dictionary = FRAME_TABLE.data.events.break_impact
	var impact_frame := first + int(event.frame)
	var at_impact := String(clip) == String(event.clip) and atlas_frame < impact_frame and next >= impact_frame
	_present(next)
	if at_impact:
		break_impact.emit(_impact)
	if age_frames < length:
		return
	match clip:
		&"hit_2_vent_start": _play(&"vent_loop", _elapsed - length / fps)
		&"hit_3_shatter": _play(&"wreck")
		_: set_physics_process(false)


func _present(frame: int) -> void:
	if frame == atlas_frame:
		return
	atlas_frame = frame
	var cell: Array = FRAME_TABLE.data.cell
	var size := Vector2i(int(cell[0]), int(cell[1]))
	var columns := int(FRAME_TABLE.data.columns)
	var column := frame % columns
	var row := floori(float(frame) / columns)
	region_rect = Rect2(Vector2(Vector2i(column, row) * size), Vector2(size))
