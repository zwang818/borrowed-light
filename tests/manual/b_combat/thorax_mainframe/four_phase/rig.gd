extends Node2D
## Pose only. The encounter supplies all impacts, aim locks, damage and gate progress.

const ART := preload("rig_art.gd")
const ARM := preload("rig_arm.gd")
const HEAD := preload("rig_head.gd")
const CAPTURE_TOP := Vector2(600, 310)
const GATE_PIXELS := Vector2(461, 341)
const CAPTURE_SCALE := 2.0
const LEFT_REST := Vector2(297.8, 562.5)
const RIGHT_REST := Vector2(916.8, 561.6)
const LEFT_BRACE := Vector2(362, 551)
const RIGHT_BRACE := Vector2(843, 551)
const WAKE_LAST := 69.0

const GATE_BLEND := """
shader_type canvas_item;
uniform sampler2D awake_art : source_color, filter_nearest;
uniform sampler2D ring_mask : filter_nearest;
uniform float left_power;
uniform float right_power;
varying vec4 sprite_tint;
void vertex() { sprite_tint = COLOR; }
void fragment() {
	float power = mix(left_power, right_power, smoothstep(0.42, 0.58, UV.x));
	vec4 shell = mix(texture(TEXTURE, UV), texture(awake_art, UV), power);
	shell.rgb += vec3(0.12, 0.068, 0.020) * texture(ring_mask, UV).r * power;
	COLOR = shell * sprite_tint;
}
"""

class Neck extends Node2D:
	var head_at := Vector2.ZERO
	var ready_amount := 0.0
	var heat := 0.0

	func _draw() -> void:
		if ready_amount < 0.01:
			return
		var root := Vector2(0, 62)
		var end := head_at + Vector2.UP * 11.0
		var axis := root.direction_to(end)
		var perpendicular := axis.orthogonal()
		ART.strut(self, root, end, 52.0)
		for side: float in [-1.0, 1.0]:
			var offset := perpendicular * side * 29.0
			ART.strut(self, root + offset, end + offset, 12.0, true)
		var length := root.distance_to(end)
		for height in range(8, floori(length) - 3, 12):
			var midpoint := root + axis * height
			draw_line(midpoint - perpendicular * 18.0, midpoint + perpendicular * 18.0, ART.INK, 5.0)
			draw_line(midpoint - perpendicular * 19.0 + axis * 3.0, midpoint + perpendicular * 13.0 + axis * 3.0, ART.GOLD if heat > 0.62 else ART.EDGE, 2.0)


class BraceSupport extends Node2D:
	var lift := 0.0
	var grip := 0.0
	var heat := 0.0
	var clamps_only := false

	func _draw() -> void:
		if lift <= 0.002:
			return
		if not clamps_only:
			var rim := PackedVector2Array([Vector2(-91, -23), Vector2(-78, -34), Vector2(78, -34), Vector2(91, -23),
				Vector2(91, 29), Vector2(78, 41), Vector2(-78, 41), Vector2(-91, 29)])
			draw_colored_polygon(rim, ART.INK)
			var inset := PackedVector2Array()
			for vertex in rim:
				inset.append(vertex * Vector2(0.96, 0.91))
			draw_colored_polygon(inset, ART.EDGE.darkened(0.31))
			draw_rect(Rect2(-85, -24, 170, 56), Color("24324b"))
			for i in range(9):
				draw_rect(Rect2(-43 + i * 10, 23, 7, 3), ART.GOLD if i % 2 == 1 else ART.EDGE)
		for side: float in [-1.0, 1.0]:
			var at := Vector2(side * 72.0, 3.0)
			if clamps_only:
				var jaw := Vector2(side * lerpf(88.0, 69.0, grip), 7.0 - 29.0 * grip)
				ART.strut(self, at + Vector2.DOWN * 16.0, jaw, 21.0, true)
				draw_rect(Rect2(jaw - Vector2(14, 8), Vector2(28, 16)), ART.INK)
				draw_rect(Rect2(jaw - Vector2(12, 6), Vector2(24, 12)), ART.STEEL)
				draw_rect(Rect2(jaw - Vector2(9, 4), Vector2(18, 2)), ART.GOLD if heat > 0.25 else ART.EDGE)
			else:
				draw_rect(Rect2(at - Vector2(13, 25), Vector2(26, 50)), ART.INK)
				draw_rect(Rect2(at - Vector2(9, 23), Vector2(18, 46)), Color("604c3b"))
				draw_rect(Rect2(at - Vector2(7, 21), Vector2(3, 42)), ART.GOLD)


class PassageLight extends Node2D:
	const VANISH := Vector2(230, 202)
	var opening := 0.0

	func _draw() -> void:
		var warmth := smoothstep(0.05, 0.95, opening)
		if warmth <= 0.001:
			return
		for i in range(7):
			var radius := 85.0 - i * 10.5
			var color := Color(1.0, 0.64 + i * 0.026, 0.29 + i * 0.04, warmth * (0.21 + i * 0.032))
			draw_arc(VANISH + Vector2.DOWN * 10.0, radius, PI * 0.76, PI * 2.24, 32, color, 2.0)
		var amber := Vector2.ONE * 89.0
		var white := Vector2(48, 62)
		draw_texture_rect(ART.aura(), Rect2(VANISH - amber, amber * 2.0), false, Color(1.0, 0.67, 0.29, warmth * 0.92))
		draw_texture_rect(ART.aura(), Rect2(VANISH - white, white * 2.0), false, Color(1.0, 0.91, 0.64, warmth))
		for i in range(8):
			var step := float(i) / 7.0
			var y := 229.0 + step * step * 81.0
			var width := 10.0 + step * step * 24.0
			draw_line(Vector2(230.0 - width, y), Vector2(230.0 + width, y), Color(1.0, 0.84, 0.50, warmth * 0.63), 1.5)


var _original_gate: Sprite2D
var _gate: Node2D
var _shell: Sprite2D
var _shell_power: ShaderMaterial
var _shell_lit: Texture2D
var _shell_lintel_open: Texture2D
var _lintels: Array[Sprite2D] = []
var _portal: Sprite2D
var _passage_light: PassageLight
var _leaves: Array[Sprite2D] = []
var _body: Node2D
var _neck: Neck
var _neck_cover: Sprite2D
var _clavicles: Array[Sprite2D] = []
var _sternum: Sprite2D
var _brace_bases: Array[BraceSupport] = []
var _brace_clamps: Array[BraceSupport] = []
var _head: HEAD
var _left: ARM
var _right: ARM
var _door_open := 0.0
var _wake := -1.0
var _ready_to_pose := false


func setup(gate: Sprite2D) -> void:
	if _ready_to_pose or not is_instance_valid(gate):
		return
	_original_gate = gate
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var original_rect := gate.get_rect()
	var gate_transform := gate.global_transform
	var top_left := gate.to_global(original_rect.position)
	var top := gate.to_global(original_rect.position + Vector2(original_rect.size.x * 0.5, 0.0))
	_gate = Node2D.new()
	_gate.name = "LayeredGate"
	add_child(_gate)
	_gate.global_transform = Transform2D(gate_transform.x * original_rect.size.x / GATE_PIXELS.x,
		gate_transform.y * original_rect.size.y / GATE_PIXELS.y, top_left)
	_build_gate()
	_body = Node2D.new()
	_body.name = "Giant"
	_body.z_index = 1
	add_child(_body)
	_body.global_transform = Transform2D(gate_transform.x.normalized() * CAPTURE_SCALE,
		gate_transform.y.normalized() * CAPTURE_SCALE, top)
	_build_body()
	_ready_to_pose = true
	present({"wake": -1.0})


func _build_gate() -> void:
	_shell = ART.sprite(_gate, "RingAndRecess", "gate_dormant_recess.png")
	_shell_lit = ART.texture("gate_lit_recess.png")
	_shell_lintel_open = ART.texture("gate_lit_lintel_open.png")
	_shell_power = ShaderMaterial.new()
	_shell_power.shader = Shader.new()
	_shell_power.shader.code = GATE_BLEND
	_shell_power.set_shader_parameter("ring_mask", ART.texture("gate_ring_mask.png"))
	_shell.material = _shell_power
	for i in range(2):
		var suffix := "L" if i == 0 else "R"
		var name_prefix := "lintel_cover_" + suffix
		var texture := ART.texture(name_prefix + ".png")
		_lintels.append(ART.sprite(_gate, "Lintel" + suffix, name_prefix + "_dormant.png", Vector2(6 if i == 0 else texture.get_width() - 6, 44)))
	_portal = ART.sprite(_gate, "OpenPassage", "gate_passage.png")
	_portal.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_passage_light = PassageLight.new()
	_passage_light.name = "GuideLight"
	var emissive := CanvasItemMaterial.new()
	emissive.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_passage_light.material = emissive
	_portal.add_child(_passage_light)
	for i in range(2):
		var left_edge := 132 if i == 0 else 230
		var region := Rect2(left_edge, 117, 98, 197)
		var leaf := ART.sprite(_portal, "DoorLeaf%d" % i, "gate_lit_lintel_open.png", Vector2.ZERO, region)
		_leaves.append(leaf)


func _build_body() -> void:
	_neck = Neck.new()
	_neck.name = "TelescopingNeck"
	_body.add_child(_neck)
	_neck_cover = ART.piece(_body, "neck_column")
	for suffix in ["L", "R"]:
		_clavicles.append(ART.piece(_body, "chest_clavicle_" + suffix))
	_sternum = ART.piece(_body, "chest_center_sternum")
	for i in range(2):
		var base := BraceSupport.new()
		base.name = "BraceBase%d" % i
		base.z_index = -1
		_body.add_child(base)
		_brace_bases.append(base)
		var clamp_visual := BraceSupport.new()
		clamp_visual.name = "BraceClamps%d" % i
		clamp_visual.clamps_only = true
		clamp_visual.z_index = 5
		_body.add_child(clamp_visual)
		_brace_clamps.append(clamp_visual)
	_head = HEAD.new()
	_head.name = "ArticulatedHead"
	_body.add_child(_head)
	_head.setup()
	_left = ARM.new()
	_left.name = "LeftArm"
	_body.add_child(_left)
	_left.setup(false)
	_right = ARM.new()
	_right.name = "RightArm"
	_body.add_child(_right)
	_right.setup(true)


func present(pose: Dictionary) -> void:
	if not _ready_to_pose:
		return
	_wake = clampf(float(pose.get("wake", 1.0)), -1.0, 1.0)
	var awake := _wake >= 0.0
	_original_gate.visible = not awake
	_gate.visible = awake
	_body.visible = awake
	_door_open = clampf(float(pose.get("gate_open", 0.0)), 0.0, 1.0)
	var sample := maxf(_wake, 0.0) * WAKE_LAST
	var start := floori(sample)
	var after := mini(start + 1, int(WAKE_LAST))
	var alpha := sample - float(start)
	var from: Dictionary = ART.WAKE.data.frames[start]
	var to: Dictionary = ART.WAKE.data.frames[after]
	var left_power := lerpf(float(from.power_L), float(to.power_L), alpha)
	var right_power := lerpf(float(from.power_R), float(to.power_R), alpha)
	var power := clampf(float(pose.get("power", 1.0)), 0.0, 1.0)
	var breakdown := clampf(float(pose.get("breakdown", 0.0)), 0.0, 1.0)
	# The map's night lighting also darkens the metal above the lit deck.
	# Restore its authored highlights progressively as the two circuits energise.
	var live := minf(left_power, right_power) * (1.0 - breakdown)
	_body.modulate = Color.WHITE.lerp(Color(1.52, 1.49, 1.42), live)
	var lintel := lerpf(float(from.lintel_open), float(to.lintel_open), alpha)
	var chest := ART.ramp(sample, 50.0, 59.0)
	_present_gate(left_power * power, right_power * power, lintel, chest, breakdown)
	_present_arms(pose, from, to, alpha, sample,
		left_power * power * float(pose.get("left_drive", 1.0)),
		right_power * power * float(pose.get("right_drive", 1.0)))
	_present_braces(pose, breakdown)
	var gaze: Vector2 = pose.get("head_target", Vector2.INF)
	var gaze_local := _body.to_local(gaze) if gaze.is_finite() else Vector2.INF
	var head_rise := lerpf(float(from.head_rise), float(to.head_rise), alpha)
	var eyes := lerpf(float(from.eye_glow), float(to.eye_glow), alpha) * (1.0 if breakdown > 0.0 else power)
	_head.present(pose, gaze_local, sample, head_rise, eyes, chest)
	_present_chest(pose, chest, lerpf(float(from.chest_clamp), float(to.chest_clamp), alpha), sample)
	queue_redraw()


func default_pose() -> Dictionary:
	return {
		"left_wrist": anchor(&"left_rest_wrist"),
		"right_wrist": anchor(&"right_rest_wrist"),
		"left_angle": deg_to_rad(-5.0),
		"right_angle": deg_to_rad(5.0),
		"left_hand": &"fist",
		"right_hand": &"fist",
		"wake": 1.0,
	}


func anchor(key: StringName, slot: int = 0) -> Vector2:
	if not _ready_to_pose:
		return Vector2.INF
	match key:
		&"gate_top": return _body.global_position
		&"left_rest_wrist": return _reference(LEFT_REST)
		&"right_rest_wrist": return _reference(RIGHT_REST)
		&"left_brace": return _reference(LEFT_BRACE)
		&"right_brace": return _reference(RIGHT_BRACE)
		&"left_wrist": return _left.wrist.global_position
		&"right_wrist": return _right.wrist.global_position
		&"left_palm", &"left_contact": return _left.wrist.to_global(ARM.CONTACT)
		&"right_palm": return _right.wrist.to_global(_right.palm_muzzle if _right.palm_frame >= 0 else ARM.CONTACT)
		&"right_contact": return _right.wrist.to_global(ARM.CONTACT)
		&"left_pin": return _left.pin_world(slot)
		&"right_latch": return _right.latch_world(slot)
		&"left_finger": return _left.finger_world(slot)
		&"right_finger": return _right.finger_world(slot)
		&"right_muzzle": return _right.wrist.to_global(_right.palm_muzzle)
		&"left_shoulder": return _body.to_global(_left.shoulder)
		&"right_shoulder": return _body.to_global(_right.shoulder)
		&"eye": return _head.eye_world(slot)
		&"lens": return _head.eye_world(0).lerp(_head.eye_world(1), 0.5)
		&"head_muzzle": return _head.muzzle_world()
	return Vector2.INF


func wrist_for_palm(side: StringName, point: Vector2, angle: float, palm_frame: int = -1) -> Vector2:
	var offset := ARM.CONTACT
	if side == &"right" and palm_frame >= 0:
		var frames: Array = ART.PALM.data.frames
		offset = ART.point(frames[mini(palm_frame, frames.size() - 1)].muzzle_local) - ARM.PALM_PIVOT
	return point - offset.rotated(angle) * CAPTURE_SCALE


static func palm_events() -> Array:
	return ART.PALM.data.events.duplicate(true)


static func wake_seconds() -> float:
	return float(ART.WAKE.data.duration_s)


func _reference(px: Vector2) -> Vector2:
	return _body.to_global(px - CAPTURE_TOP)


func _present_gate(left_power: float, right_power: float, lintel: float, chest: float, breakdown: float) -> void:
	var shutdown := 1.0 - ART.ramp(breakdown, 0.0, 0.27)
	var restarted := ART.ramp(breakdown, 0.87, 1.0) * 0.90
	var door_energy := ART.ramp(_door_open, 0.0, 0.25)
	var live := maxf(minf(left_power, right_power) * shutdown, maxf(restarted, door_energy))
	_shell.self_modulate = Color.WHITE.lerp(Color(1.57, 1.52, 1.46), live)
	_shell_power.set_shader_parameter("left_power", maxf(left_power * shutdown, maxf(restarted, door_energy)))
	_shell_power.set_shader_parameter("right_power", maxf(right_power * shutdown, maxf(restarted, door_energy)))
	_shell_power.set_shader_parameter("awake_art", _shell_lintel_open if lintel > 0.001 else _shell_lit)
	var powers := [left_power, right_power]
	for i in range(2):
		var side := -1.0 if i == 0 else 1.0
		var suffix := "L" if i == 0 else "R"
		var cover := _lintels[i]
		cover.visible = chest < 0.85
		cover.texture = ART.texture("lintel_cover_%s%s.png" % [suffix, "" if powers[i] > 0.35 else "_dormant"])
		var hinge: Array = ART.PARTS.data.gate["lintel_hinge_" + suffix]
		cover.position = ART.point(hinge) + Vector2(side * 20.0, 8.0) * lintel
		cover.rotation = side * deg_to_rad(58.0) * lintel
	_portal.visible = _door_open > 0.0001
	_passage_light.opening = _door_open
	_passage_light.queue_redraw()
	for i in range(2):
		var leaf := _leaves[i]
		var side := -1.0 if i == 0 else 1.0
		leaf.position = leaf.region_rect.position + Vector2(side * 99.0 * _door_open, 0.0)


func _present_arms(pose: Dictionary, from: Dictionary, to: Dictionary, weight: float, sample: float, left_power: float, right_power: float) -> void:
	for arm: ARM in [_left, _right]:
		var is_left := arm == _left
		var key := "left" if is_left else "right"
		var rest := LEFT_REST if is_left else RIGHT_REST
		var world: Vector2 = pose.get(key + "_wrist", _reference(rest))
		if not world.is_finite():
			world = _reference(rest)
		var world_angle := float(pose.get(key + "_angle", deg_to_rad(-5.0 if is_left else 5.0)))
		var local := _body.to_local(world)
		# A strike retargeted to the north lip otherwise lifts the wrist
		# through the shoulder. Ease just the high windup into its travel stop.
		if local.y < 64.0 and pose.get(key + "_hand") == &"slam":
			local.y = 12.0 + 52.0 * exp((local.y - 64.0) / 52.0)
		arm.present(pose, local, world_angle - _body.global_rotation,
			from.arms[key], to.arms[key], weight, sample, left_power if is_left else right_power)


func _present_chest(pose: Dictionary, rise: float, clamp_amount: float, sample: float) -> void:
	var tilt := (_right.shoulder - _left.shoulder).angle()
	var dip := 7.0 * float(pose.get("overload", 0.0)) + 12.0 * float(pose.get("breakdown", 0.0))
	_neck.head_at = _head.position
	_neck.ready_amount = ART.ramp(sample, 20.0, 26.0)
	_neck.heat = maxf(float(pose.get("eye_charge", 0.0)), float(pose.get("head_charge", 0.0)))
	_neck.queue_redraw()
	_neck_cover.visible = _neck.ready_amount > 0.05
	_neck_cover.position = _head.position.lerp(Vector2(0, 61), 0.52)
	_neck_cover.rotation = (Vector2(0, 61) - _head.position).angle() - PI / 2.0
	_neck_cover.scale = Vector2(0.76, clampf(_head.position.distance_to(Vector2(0, 61)) / 132.0, 0.26, 1.10))
	for i in range(2):
		var side := -1.0 if i == 0 else 1.0
		_clavicles[i].visible = rise > 0.025
		_clavicles[i].self_modulate.a = smoothstep(0.02, 0.21, rise)
		_clavicles[i].position = Vector2(side * (38.0 + 34.0 * (1.0 - clamp_amount)), lerpf(64.0, -36.0, rise) + dip)
		_clavicles[i].rotation = tilt + deg_to_rad(-14.0 * side * (1.0 - clamp_amount))
	_sternum.visible = rise > 0.01
	_sternum.self_modulate.a = smoothstep(0.01, 0.19, rise)
	_sternum.position = Vector2(0.0, lerpf(80.0, -16.0, rise) + dip)
	_sternum.rotation = tilt * 0.5


func _present_braces(pose: Dictionary, breakdown: float) -> void:
	for i in range(2):
		var key := "left" if i == 0 else "right"
		var planted := StringName(pose.get(key + "_hand", &"")) == &"brace"
		var brace := LEFT_BRACE if i == 0 else RIGHT_BRACE
		var arm := _left if i == 0 else _right
		var wrist_distance := arm.wrist.global_position.distance_to(_reference(brace))
		var approach := 1.0 - ART.ramp(wrist_distance, 82.0, 335.0)
		var default_lift := maxf(approach, float(breakdown > 0.0)) if planted else 0.0
		var lift := clampf(float(pose.get(key + "_support", default_lift)), 0.0, 1.0)
		var grip := (1.0 - ART.ramp(wrist_distance, 12.0, 72.0)) if planted else 0.0
		grip *= 1.0 - ART.ramp(breakdown, 0.40, 0.75)
		var anchor_px := brace + Vector2(0.0, 87.0) - CAPTURE_TOP
		for support: BraceSupport in [_brace_bases[i], _brace_clamps[i]]:
			support.visible = lift > 0.002
			support.position = anchor_px + Vector2.DOWN * (1.0 - lift) * 53.0
			support.modulate.a = lift
			support.lift = lift
			support.grip = grip
			support.heat = float(pose.get(key + "_heat", 0.0))
			support.queue_redraw()


func _draw() -> void:
	if not _ready_to_pose or _wake < 0.0:
		return
	if _wake > 0.75:
		for arm in [_left, _right]:
			var point: Vector2 = arm.wrist.to_global(ARM.CONTACT)
			var floor_at := to_local(Vector2(point.x, maxf(point.y, _reference(Vector2(600, 678)).y)))
			draw_set_transform(floor_at, 0, Vector2(1.0, 0.38))
			draw_circle(Vector2.ZERO, 117.0, Color(0.025, 0.039, 0.07, 0.26 * smoothstep(0.75, 1.0, _wake)))
			draw_set_transform(Vector2.ZERO)
	if _door_open > 0.05:
		var light := smoothstep(0.05, 0.8, _door_open)
		var glow_top := Vector2(600, 616)
		var vertices := PackedVector2Array()
		for offset in [Vector2(-35, 0), Vector2(35, 0), Vector2(178, 183), Vector2(-178, 183)]:
			vertices.append(to_local(_reference(glow_top + offset)))
		var gold := Color(1.0, 0.74, 0.30, light * 0.39)
		draw_polygon(vertices, PackedColorArray([gold, gold, Color.TRANSPARENT, Color.TRANSPARENT]))
