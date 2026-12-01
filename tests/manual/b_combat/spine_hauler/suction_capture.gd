extends Node2D
## The reel moves only this sprite. The player's feet stay on the deck.

const DATA := preload("art/second_encounter/suction/frames.json")
const ATLAS := preload("art/second_encounter/suction/player_intake_6x6.png")
const RIM_CLIP := preload("suction_rim.gdshader")
const CHIPS := preload("res://bracket_pulse_fx/particles.gd")
const HEIGHT_SCALE := 60.0 / 66.0
const FEET_OFFSET := Vector2(0.0, 29.0) * HEIGHT_SCALE

var frame := 0
var elapsed := 0.0
var body := Sprite2D.new()
var shadow := Node2D.new()
var copper: GPUParticles2D
var rim_material := ShaderMaterial.new()
var foot := Vector2.ZERO
var start := Vector2.ZERO
var takeoff := Vector2.ZERO
var across_rim := Vector2.ZERO
var mouth := Vector2.ZERO
var sample := 1.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rim_material.shader = RIM_CLIP
	body.material = rim_material
	body.texture = ATLAS
	body.centered = false
	body.region_enabled = true
	body.region_filter_clip_enabled = true
	var pivot: Array = DATA.data.pivot
	body.offset = -Vector2(pivot[0], pivot[1])
	body.scale = Vector2.ONE * HEIGHT_SCALE
	add_child(body)
	shadow.z_as_relative = false
	shadow.z_index = 4
	shadow.draw.connect(_draw_shadow)
	add_child(shadow)
	copper = CHIPS.make(7, 0.24, Vector2.RIGHT, 48.0, 76.0, CHIPS.COPPER, 520, true, 85.0)
	copper.top_level = true
	copper.z_index = 10
	add_child(copper)
	reset()


func begin(player_foot: Vector2, intake: Vector2, edge: Vector2, outward: Vector2) -> void:
	reset()
	foot = player_foot
	mouth = intake
	start = foot - FEET_OFFSET
	var axis := foot.direction_to(mouth)
	takeoff = start + axis * minf(10.0, foot.distance_to(mouth) * 0.05)
	var to_mouth := mouth - foot
	var plane_travel := to_mouth.dot(outward)
	var crossing := clampf((edge - foot).dot(outward) / plane_travel, 0.0, 1.0) if plane_travel > 0.001 else 0.55
	across_rim = foot.lerp(mouth, lerpf(crossing, 1.0, 0.24)) - Vector2(0.0, 14.0)
	rim_material.set_shader_parameter("rim_origin", edge)
	rim_material.set_shader_parameter("rim_outward", outward)
	_present(int(DATA.data.events.loss_of_control))
	show()
	copper.global_position = foot
	copper.global_rotation = (-axis).angle()
	copper.show()
	copper.restart()
	copper.emitting = true


func reset() -> void:
	frame = 0
	sample = 1.0
	elapsed = 0.0
	copper.emitting = false
	copper.hide()
	hide()


func advance(dt: float) -> bool:
	if frame == 0 or frame >= int(DATA.data.events.hidden_and_dead):
		return false
	elapsed += dt
	sample = minf(float(DATA.data.frames.size()), 1.0 + elapsed * float(DATA.data.fps) + 0.0001)
	_present(floori(sample))
	return frame == int(DATA.data.events.hidden_and_dead)


func _present(number: int) -> void:
	frame = number
	var events: Dictionary = DATA.data.events
	var pose: Dictionary = DATA.data.frames[number - 1]
	var cell := number - 1
	var columns := int(DATA.data.columns)
	var size := Vector2(DATA.data.size[0], DATA.data.size[1])
	body.region_rect = Rect2(Vector2(cell % columns, floori(float(cell) / columns)) * size, size)
	body.visible = pose.visible
	z_index = 7 if pose.close_lip_occlusion else 11
	rim_material.set_shader_parameter("clip_rim", number >= int(events.lift_off) and number < int(events.mouth_approach))
	global_position = _path(events)
	rim_material.set_shader_parameter("body_midline", global_position.y + 2.0)
	shadow.queue_redraw()


func _path(events: Dictionary) -> Vector2:
	var lift := float(events.lift_off)
	var gather := float(events.mouth_approach) - 1.0
	if sample < lift:
		return start.lerp(takeoff, smoothstep(1.0, lift, sample))
	if sample <= gather:
		var progress := inverse_lerp(lift, gather, sample)
		return takeoff.lerp(across_rim, progress) + Vector2.UP * sin(progress * PI) * 38.0
	var at_jaws := float(events.near_lip_occlusion)
	var jaw_edge := mouth + Vector2(-8.0, 6.0)
	if sample < at_jaws:
		var into_mouth := inverse_lerp(gather, at_jaws, sample)
		return across_rim.lerp(jaw_edge, pow(into_mouth, 1.30))
	return jaw_edge.lerp(mouth, inverse_lerp(at_jaws, float(events.hidden_and_dead), sample))


func _draw_shadow() -> void:
	var events: Dictionary = DATA.data.events
	var opacity := 1.0 - smoothstep(float(events.lift_off), float(events.mouth_approach) - 1.0, sample)
	if opacity <= 0.0:
		return
	var slide := global_position - start if sample < float(events.lift_off) else takeoff - start
	shadow.draw_set_transform(shadow.to_local(foot + slide), 0.0, Vector2(1.0, 0.33) * opacity)
	shadow.draw_circle(Vector2.ZERO, 17.0, Color(0.07, 0.04, 0.05, 0.43 * opacity))
