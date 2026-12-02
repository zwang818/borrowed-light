extends Node2D
## Frontal shutdown pose built from the existing head, body and arm atlas.

const BODY := preload("res://tests/manual/b_combat/art/xiaoyi/xiaoyi_body_rig.png")
const ARMS := preload("res://tests/manual/b_combat/art/xiaoyi/xiaoyi_arm_rig.png")
const HEAD := [
	Vector2(40,0),Vector2(195,0),Vector2(195,86),Vector2(187,85),Vector2(175,90),
	Vector2(163,105),Vector2(147,120),Vector2(132,125),Vector2(107,125),
	Vector2(86,123),Vector2(72,117),Vector2(60,105),Vector2(40,86)]
const TORSO := [
	Vector2(66,107),Vector2(83,115),Vector2(104,120),Vector2(134,120),
	Vector2(152,114),Vector2(166,106),Vector2(173,128),Vector2(167,145),
	Vector2(154,158),Vector2(138,164),Vector2(102,164),Vector2(79,157)]
const SHOULDER_JOINTS := [Vector2(84,130),Vector2(156,130)]
const HIP_JOINTS := [Vector2(99,154),Vector2(136,154)]
const KNEE_JOINTS := [Vector2(94,173),Vector2(139,173)]
const ANKLE_JOINTS := [Vector2(94,185),Vector2(140,185)]
const UPPER_LEGS := [
	[Vector2(80,149),Vector2(111,151),Vector2(113,170),Vector2(105,182),Vector2(79,183),Vector2(77,171)],
	[Vector2(124,151),Vector2(155,147),Vector2(157,170),Vector2(153,182),Vector2(127,182),Vector2(123,170)]]
const LOWER_LEGS := [
	[Vector2(78,174),Vector2(109,173),Vector2(111,191),Vector2(78,192)],
	[Vector2(125,173),Vector2(156,173),Vector2(159,192),Vector2(123,191)]]
const FEET := [
	[Vector2(77,183),Vector2(110,181),Vector2(116,200),Vector2(110,209),Vector2(75,209)],
	[Vector2(124,181),Vector2(158,183),Vector2(162,209),Vector2(124,209),Vector2(120,200)]]
const LIGHT_SHADER := """
	shader_type canvas_item;
	uniform float shutdown = 0.0;
	varying vec2 source_uv;
	void vertex() { source_uv = UV; }
	void fragment() {
		vec4 pixel = COLOR;
		vec3 rgb = pixel.rgb;
		vec2 pt = source_uv * vec2(887.0,1774.0);
		bool body_texture = TEXTURE_PIXEL_SIZE.x > 0.001;
		bool antenna = body_texture && pt.x > 85.0 && pt.x < 114.0 && pt.y < 29.0;
		bool eyes = body_texture && pt.x > 87.0 && pt.x < 160.0 && pt.y > 90.0 && pt.y < 116.0;
		bool core = body_texture && distance(pt, vec2(139.0,137.0)) < 4.5;
		if (antenna) { rgb *= mix(1.0, 0.46, shutdown); }
		if (eyes && rgb.b > rgb.r * 1.25 && rgb.g > rgb.r * 1.20) {
			rgb = mix(rgb, vec3(0.043,0.067,0.074), shutdown);
		}
		if (!body_texture && rgb.g > rgb.r * 1.25 && rgb.b > rgb.r * 1.25) {
			rgb *= mix(1.0, 0.22, shutdown);
		}
		if (core) {
			rgb = mix(rgb, rgb * vec3(0.87, 0.73, 0.54), shutdown);
		}
		COLOR = vec4(rgb, pixel.a);
	}
"""
const STANDING_FOOT := Vector2(118, 197)
const STOPPED_TIME := 0.92

var pose_time := 0.0
var waking := false
var has_laser := false
var has_scatter := false
var light_material := ShaderMaterial.new()

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var shader := Shader.new()
	shader.code = LIGHT_SHADER
	light_material.shader = shader
	material = light_material

func pose_at(seconds: float) -> void:
	pose_time = seconds
	light_material.set_shader_parameter("shutdown", _ease(0.48, 0.88))
	queue_redraw()

func _ease(start: float, finish: float) -> float:
	return smoothstep(start, finish, pose_time)

func _draw() -> void:
	var hit := 0.0 if waking else _ease(0.0, 0.07) * (1.0 - _ease(0.07, 0.22))
	var head_dip := _ease(0.11, 0.47)
	var kneel := _ease(0.27, 0.79)
	var settle := _ease(0.74, 0.92)
	var brace := 0.0 if waking else _ease(0.03, 0.22) * (1.0 - _ease(0.25, 0.66))
	var slack := _ease(0.36, 0.87)
	var torso := Transform2D(-0.075 * hit + 0.10 * kneel, Vector2(1.0, 1.0 - 0.10 * kneel), 0.0,
		Vector2(-4.0*hit + 3.0*kneel, -3.0*hit + 24.0*kneel - 2.0*settle))
	var waist := Vector2(118, 149)
	var tint := Color.WHITE.lerp(Color(0.78,0.81,0.82), _ease(0.68,0.92))
	# Shadow widens below the knees as the weight settles closer to the deck.
	var shadow := PackedVector2Array()
	for i in range(36):
		var direction := Vector2.from_angle(i * TAU / 36.0)
		shadow.append(Vector2(118,204 + 1.5*kneel) + direction * Vector2(53 + 7*kneel,11 + 3*kneel))
	draw_colored_polygon(shadow, Color(0.015,0.018,0.023,0.43))

	for side in range(2):
		var outward := -1.0 if side == 0 else 1.0
		var hip: Vector2 = waist + torso * (HIP_JOINTS[side] - waist)
		var knee: Vector2 = KNEE_JOINTS[side] + Vector2(outward * (14.0 if side == 0 else 11.0), 21.0 if side == 0 else 23.0) * kneel
		var ankle: Vector2 = ANKLE_JOINTS[side] + Vector2(outward * 3.0, -5.0 - 3.0 * outward) * kneel
		_limb(LOWER_LEGS[side], KNEE_JOINTS[side], ANKLE_JOINTS[side], knee, ankle, tint.lerp(Color(0.63, 0.67, 0.67), kneel), 1.0 - kneel * 0.25)
		var foot_turn := -outward * 0.13 * kneel
		_piece(FEET[side], BODY, ANKLE_JOINTS[side], Transform2D(foot_turn, ankle), tint)
		_limb(UPPER_LEGS[side], HIP_JOINTS[side], KNEE_JOINTS[side], hip, knee, tint)

	_piece(TORSO, BODY, waist, Transform2D(torso.x, torso.y, waist + torso.origin), tint)
	for side in range(2):
		var shoulder: Vector2 = waist + torso * (SHOULDER_JOINTS[side] - waist)
		var outward := -1.0 if side == 0 else 1.0
		var angle := PI / 2.0 - outward * lerpf(0.30, 0.06, slack)
		angle -= (0.65 if side == 1 else -0.21) * brace
		angle += outward * sin(minf(1.0, slack) * TAU) * 0.06
		var width := (0.125 if side == 0 else 0.13) * (1.0 - 0.10 * slack)
		var arm_transform := Transform2D(angle, Vector2(width, 0.15), 0.0, shoulder + Vector2(outward*(1.5 + 1.0*slack),1.0))
		var arm_rect := Rect2(51, 832, 499, 184)
		var pivot := Vector2(130, 925)
		if side == 0 and has_scatter:
			arm_rect = Rect2(692, 244, 518, 190)
			pivot = Vector2(771, 339)
		elif side == 1 and has_laser:
			arm_rect = Rect2(53, 251, 511, 190)
			pivot = Vector2(130, 346)
		_piece(_corners(arm_rect), ARMS, pivot, arm_transform, tint.lerp(Color(0.73,0.76,0.77), slack))

	var neck := Vector2(120,117)
	var head_center: Vector2 = waist + torso * (neck-waist)
	head_center += Vector2(2.0*head_dip, 11.0*head_dip-2.0*hit)
	var head_transform := Transform2D(-0.06*hit + 0.075*head_dip, Vector2(1.0,1.0 - 0.18*head_dip), 0.0, head_center)
	_piece(HEAD, BODY, neck, head_transform, tint)

func _corners(rect: Rect2) -> Array:
	return [rect.position, Vector2(rect.end.x,rect.position.y), rect.end, Vector2(rect.position.x,rect.end.y)]

func _limb(points: Array, start: Vector2, end: Vector2, at: Vector2, to: Vector2, tint: Color, thickness := 1.0) -> void:
	var rest := end - start
	var posed := to - at
	var frame := Transform2D(posed.angle(), Vector2(posed.length()/rest.length(),thickness), 0.0, at)
	frame = frame.rotated_local(-rest.angle())
	_piece(points, BODY, start, frame, tint)

func _piece(points: Array, texture: Texture2D, pivot: Vector2, pose: Transform2D, tint: Color) -> void:
	var vertices := PackedVector2Array()
	var uv := PackedVector2Array()
	for point: Vector2 in points:
		vertices.append(pose * (point - pivot))
		uv.append(point / texture.get_size())
	draw_polygon(vertices, PackedColorArray([tint]), uv, texture)
