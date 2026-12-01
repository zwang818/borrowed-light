extends Node
## Six exclusive atlas layers. The scene owns the four ground Y-sort anchors.

const MASK := preload("../../../claw_reseat.gdshader")
const ANCHOR_FOR_LAYER := [0, 0, 0, 1, 2, 3]
const SHELL_FOR_ANCHOR := [0, 3, 5, 6]
const LAYER_NAMES := ["HeadSprite", "LeftClawSprite", "RightClawSprite",
	"CargoSprite", "RearSprite", "TailSprite"]
const DEFORMATION_PARAMETERS := [&"offset", &"elbow", &"wrist", &"outer_toe", &"inner_toe",
	&"other_offset", &"other_elbow", &"other_wrist", &"other_outer_toe", &"other_inner_toe",
	&"rigid_arms", &"step_atlas", &"shoulder", &"joint_elbow", &"joint_wrist", &"other_shoulder",
	&"other_joint_elbow", &"other_joint_wrist", &"face_neck", &"face_head", &"face_mouth"]

var layer_sprites: Array[Sprite2D] = []
var _materials: Array[ShaderMaterial] = []
var _anchors: Array[Node2D] = []
var _baked: Sprite2D
var _baked_was_visible := false
var _static_frame: Array = []


func configure(anchors: Array) -> void:
	assert(_anchors.is_empty() and anchors.size() == 4)
	for anchor: Node2D in anchors:
		_anchors.append(anchor)
	for i in LAYER_NAMES.size():
		var sprite := Sprite2D.new()
		sprite.name = LAYER_NAMES[i]
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.centered = false
		sprite.region_enabled = true
		sprite.region_filter_clip_enabled = true
		sprite.hide()
		var material := ShaderMaterial.new()
		material.shader = MASK
		material.set_shader_parameter(&"split_layer", i)
		sprite.material = material
		_anchors[ANCHOR_FOR_LAYER[i]].add_child(sprite)
		layer_sprites.append(sprite)
		_materials.append(material)


func is_split_visible() -> bool:
	return is_instance_valid(_baked) and not layer_sprites.is_empty() and layer_sprites[0].visible


func hide_layers() -> void:
	for sprite in layer_sprites:
		sprite.hide()
	if is_instance_valid(_baked):
		_baked.visible = _baked_was_visible
	_baked = null
	_static_frame.clear()


func present(baked: Sprite2D, pose: Dictionary, world: Transform2D,
		ground := PackedVector2Array()) -> bool:
	var original := baked.material as ShaderMaterial if is_instance_valid(baked) else null
	if (_anchors.is_empty() or not is_instance_valid(baked) or baked.texture == null
			or not baked.region_enabled or baked.region_rect.size == Vector2.ZERO
			or (baked.material != null and (original == null or original.shader != MASK))
			or not _supports_pose(pose)
			or (not ground.is_empty() and ground.size() not in [4, 7])):
		hide_layers()
		return false
	var top_left := baked.position + baked.offset
	var tint := baked.modulate * baked.self_modulate if original == null else Color.WHITE
	if original == null:
		var frame := [baked.texture, baked.region_rect, top_left, world, pose, ground, tint]
		if _baked == baked and _static_frame == frame:
			return true
		_static_frame = frame
	else:
		_static_frame.clear()
	var rear := PackedVector2Array()
	for at: Array in pose.rear_segments:
		rear.append(_point(at))
	var authored := world * PackedVector2Array([_point(pose.head_ground), rear[0], rear[2], rear[3]])
	var placed := authored
	if ground.size() == 4:
		placed = ground
	elif ground.size() == 7:
		placed = PackedVector2Array()
		for i: int in SHELL_FOR_ANCHOR:
			placed.append(ground[i])
	for i in _anchors.size():
		_anchors[i].global_position = placed[i]
	var left := _arm(pose.left)
	var right := _arm(pose.right)
	var atlas_origin := baked.region_rect.position - top_left
	var parameters := {}
	if original != null:
		for param: StringName in DEFORMATION_PARAMETERS:
			parameters[param] = original.get_shader_parameter(param)
	# All six quads share the same authored transform. Sorting uses the
	# ground anchors; only a committed chain displacement moves a part.
	for i in layer_sprites.size():
		var sprite := layer_sprites[i]
		var material := _materials[i]
		var anchor: int = ANCHOR_FOR_LAYER[i]
		var shift := placed[anchor] - authored[anchor]
		sprite.global_transform = Transform2D(world.x, world.y, world.origin + shift)
		sprite.offset = top_left
		sprite.texture = baked.texture
		sprite.region_rect = baked.region_rect
		material.set_shader_parameter(&"split_deform", original != null)
		material.set_shader_parameter(&"split_origin", atlas_origin)
		material.set_shader_parameter(&"split_head", _point(pose.head))
		material.set_shader_parameter(&"split_rear", rear)
		material.set_shader_parameter(&"split_left", left)
		material.set_shader_parameter(&"split_right", right)
		material.set_shader_parameter(&"split_tint", tint)
		for param: StringName in parameters:
			material.set_shader_parameter(param, parameters[param])
		sprite.show()
	if _baked != baked:
		if is_instance_valid(_baked):
			_baked.visible = _baked_was_visible
		_baked = baked
		_baked_was_visible = baked.visible
	_baked.hide()
	return true


func _supports_pose(pose: Dictionary) -> bool:
	if not pose.has_all(["head", "head_ground", "rear_segments", "left", "right"]) or pose.rear_segments.size() != 4:
		return false
	for side: String in ["left", "right"]:
		var hand: Dictionary = pose[side]
		if not hand.has_all(["shoulder", "elbow", "wrist", "tips"]) or hand.tips.size() != 3:
			return false
	return true


func _point(pair: Array) -> Vector2:
	return Vector2(pair[0], pair[1])


func _arm(hand: Dictionary) -> PackedVector2Array:
	var points := PackedVector2Array([_point(hand.shoulder), _point(hand.elbow), _point(hand.wrist)])
	for toe: Array in hand.tips:
		points.append(_point(toe))
	return points
