extends Node2D
## The generated core frames replace only the shutter opening in the existing shell.

const HATCH := preload("art/core_hatch.json")
const GATE := preload("res://assets/sprites/environment/thorax/parts/core_gate.png")
const BAY := preload("art/core_bay.png")
const SHUTTERS := preload("art/core_shutters.png")
const ART_SCALE := 0.59
const IDLE_TINT := Color(0.52, 0.58, 0.67)
const HIT_SECONDS := 0.12

var _gate: Sprite2D
var _bay: Sprite2D
var _shutters: Sprite2D
var _frame_index := -1
var _operating := false
var _flash_left := 0.0
var _flash_core := false


func _ready() -> void:
	var source_offset: Array = HATCH.data.source_gate_offset
	var core: Array = HATCH.data.marker.core
	var inset_origin := Vector2(source_offset[0], source_offset[1])
	var core_in_inset := Vector2(core[0], core[1])
	_gate = _add_sprite(&"Shell", GATE, -inset_origin - core_in_inset, 0)
	_bay = _add_sprite(&"Bay", BAY, -core_in_inset, 0)
	_shutters = _add_sprite(&"Shutters", SHUTTERS, -core_in_inset, 2)
	_bay.region_enabled = true
	_shutters.region_enabled = true
	present(&"closed", 0.0)
	_update_tint()
	set_process(false)


func present(clip: StringName, elapsed: float) -> void:
	if _bay == null:
		return
	var entry: Dictionary = HATCH.data.clips.get(String(clip), HATCH.data.clips.closed)
	var time := maxf(elapsed, 0.0)
	if entry.loop:
		time = fposmod(time, float(entry.duration_ms) * 0.001)
	var frames: Array = entry.frames
	for index: int in frames:
		var frame: Dictionary = HATCH.data.frames[index]
		var duration := float(frame.duration_ms) * 0.001
		if time + 0.00001 < duration or index == frames.back():
			_apply_frame(index, frame.rect)
			return
		time -= duration


func clip_seconds(clip: StringName) -> float:
	var entry: Dictionary = HATCH.data.clips.get(String(clip), {})
	return float(entry.get("duration_ms", 0)) * 0.001


func cue_seconds(clip: StringName, event: StringName) -> float:
	var entry: Dictionary = HATCH.data.clips.get(String(clip), {})
	var elapsed := 0.0
	for index: int in entry.get("frames", []):
		var frame: Dictionary = HATCH.data.frames[index]
		if frame.get("event", "") == String(event):
			return elapsed
		elapsed += float(frame.duration_ms) * 0.001
	return elapsed


func set_operating(active: bool) -> void:
	_operating = active
	_flash_left = 0.0
	if _gate != null:
		_update_tint()
		set_process(false)


func flash_hit(accepted: bool) -> void:
	if not _operating or _gate == null:
		return
	_flash_core = accepted
	_flash_left = HIT_SECONDS
	_update_tint()
	set_process(true)


func _process(delta: float) -> void:
	_flash_left = maxf(0.0, _flash_left - delta)
	_update_tint()
	if _flash_left == 0.0:
		set_process(false)


func _add_sprite(node_name: StringName, art: Texture2D, origin: Vector2, layer: int) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.name = node_name
	sprite.texture = art
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.centered = false
	sprite.region_filter_clip_enabled = true
	sprite.position = origin * ART_SCALE
	sprite.scale = Vector2.ONE * ART_SCALE
	sprite.z_index = layer
	add_child(sprite)
	return sprite


func _apply_frame(index: int, rect: Array) -> void:
	if _frame_index == index:
		return
	_frame_index = index
	var region := Rect2(rect[0], rect[1], rect[2], rect[3])
	_bay.region_rect = region
	_shutters.region_rect = region


func _update_tint() -> void:
	var base := Color.WHITE if _operating else IDLE_TINT
	var flash := _flash_left / HIT_SECONDS
	_gate.self_modulate = base
	_bay.self_modulate = base.lerp(Color(1.28, 1.12, 0.84), flash) if _flash_core else base
	_shutters.self_modulate = base if _flash_core else base.lerp(Color(1.12, 1.15, 1.25), flash)
