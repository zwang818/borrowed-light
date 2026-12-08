extends Node2D
## An authored body cell and its sockets share one rigid world transform.

const ROOT := "res://tests/manual/b_combat/spine_hauler/art/second_encounter/locomotion/"
const RIM := preload("art/second_encounter/locomotion/rim_step/frames.json")
const STANCE := preload("art/second_encounter/locomotion/stance/frames.json")
const MOTION := preload("art/second_encounter/locomotion/eight_way/motion.json")
const COMPACT := preload("art/second_encounter/locomotion/compact_turn/frames.json")
const SHUFFLE := preload("art/second_encounter/locomotion/small_step/frames.json")
const PIVOTS := preload("art/second_encounter/cover_pivot/frames.json")
const PIVOT_ROOT := "res://tests/manual/b_combat/spine_hauler/art/second_encounter/cover_pivot/"
const SIDES := ["left", "right"]
const DIRECTIONS := ["E", "SE", "S", "SW", "W", "NW", "N", "NE"]
const RESEAT := preload("claw_reseat.gdshader")
const PHASE_ONE_PALETTE := preload("phase_one_palette.tres")
const MOUTH_RISE := 10.971

var sprite := Sprite2D.new()
var sheets := {}
var visible_tips: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]
var presented_pose: Dictionary = {}
var reseat_material: ShaderMaterial
var use_phase_one_palette := false
static var motion_poses := {}
static var claw_shapes := {}


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 8
	sprite.centered = false
	sprite.region_enabled = true
	sprite.region_filter_clip_enabled = true
	add_child(sprite)
	hide()


static func socket(value: Array) -> Vector2:
	return Vector2(value[0], value[1])


static func data(clip: String, direction: int, index: int) -> Dictionary:
	var side: String = DIRECTIONS[direction]
	if clip.contains("/"):
		return motion_pose(clip, index)
	return STANCE.data.sockets[side][index + (28 if clip == "idle" else 0)]


static func tips(pose: Dictionary, side: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for at: Array in pose[SIDES[side]].tips:
		points.append(socket(at))
	return points


static func ground_sections(clip: String, direction: int, index: int) -> PackedVector2Array:
	return sections_from_pose(data(clip, direction, index))


static func motion_key(kind: String, from: int, suffix := "") -> String:
	return kind + "/" + DIRECTIONS[from] + suffix


static func motion_clip(key: String) -> Dictionary:
	if key.begins_with("compact/"):
		return COMPACT.data.clips[key.get_slice("/", 1)]
	if key.begins_with("shuffle/"):
		var frames: Array = SHUFFLE.data.clips[key.get_slice("/", 1)]
		return {"count": frames.size(), "frames": frames}
	return MOTION.data.clips[key]


static func compact_choices(from: int, to: int) -> Array[String]:
	var clockwise := posmod(to - from, 8)
	var steps := mini(clockwise, 8 - clockwise)
	var result: Array[String] = []
	if steps < 2:
		return result
	for side: String in (["CW", "CCW"] if steps == 4 else ["CW" if clockwise < 4 else "CCW"]):
		var key := motion_key("compact", from, "_%s%d_%s" % [side, steps * 45, DIRECTIONS[to]])
		if COMPACT.data.clips.has(key.get_slice("/", 1)):
			result.append(key)
	return result


static func compact_handoff(key: String, index: int) -> int:
	var clip := motion_clip(key)
	if not clip.both_planted.any(func(mark): return int(mark) == index + 1):
		return -1
	var reference: Array = clip.frames[index]
	var step: String = reference[0]
	if index == 0:
		return DIRECTIONS.find(step.get_slice("_", 0))
	return DIRECTIONS.find(step.get_slice("_", 1)) if int(reference[1]) == COMPACT.data.steps[step].size() else -1


static func motion_count(key: String) -> int:
	if key.begins_with("pivot/"):
		return PIVOTS.data.clips[key.get_slice("/", 1)].size()
	var clip := motion_clip(key)
	return clip.frame_order.size() if clip.has("source") else int(clip.count)


static func motion_delta(key: String, index: int) -> Vector2:
	if key.begins_with("compact/"):
		return Vector2.ZERO
	if key.begins_with("shuffle/"):
		var next := mini(index + 1, motion_count(key) - 1)
		return motion_offset(key, next) - motion_offset(key, index)
	if key.begins_with("pivot/"):
		return pivot_offset(key, mini(index + 1, motion_count(key) - 1)) - pivot_offset(key, index)
	var clip := motion_clip(key)
	if clip.has("source"):
		var order: Array = clip.frame_order
		if index + 1 < order.size():
			return -socket(motion_clip(clip.source).frames[int(order[index + 1]) - 1].delta_to_next)
		return Vector2.ZERO
	return socket(clip.frames[index].delta_to_next)


static func motion_offset(key: String, index: int) -> Vector2:
	return socket(motion_clip(key).frames[index].shift)


static func motion_fps(key: String) -> float:
	var kind := key.get_slice("/", 0)
	if kind == "compact":
		return float(COMPACT.data.fps)
	if kind == "shuffle":
		return float(SHUFFLE.data.fps)
	if kind == "pivot":
		return float(PIVOTS.data.fps)
	var fps_key := "start_stop_fps" if kind in ["start", "stop"] else kind + "_fps"
	return float(MOTION.data[fps_key])


static func motion_pose(key: String, index: int) -> Dictionary:
	if key.begins_with("shuffle/"):
		return motion_clip(key).frames[index]
	if key.begins_with("compact/"):
		var cache := "%s:%d" % [key, index]
		if not motion_poses.has(cache):
			var reference: Array = motion_clip(key).frames[index]
			var source: Dictionary = COMPACT.data.steps[reference[0]][int(reference[1]) - 1]
			var anchor := socket(COMPACT.data.raw_origin) + socket(COMPACT.data.pivot)
			motion_poses[cache] = _root_relative_pose(source, anchor)
		return motion_poses[cache]
	if key.begins_with("pivot/"):
		return _pivot_pose(key, index)
	var clip := motion_clip(key)
	if clip.has("source"):
		return motion_pose(clip.source, int(clip.frame_order[index]) - 1)
	var cache := "%s:%d" % [key, index]
	if not motion_poses.has(cache):
		var pose: Dictionary = clip.frames[index].duplicate()
		var names := key.get_slice("/", 1).split("_")
		var from := DIRECTIONS.find(names[0])
		var base := data("idle", from, 0)
		var first_shoulder := _shoulder(base)
		var floor := socket(base.head_ground)
		var head := socket(base.head)
		if key.begins_with("turn/"):
			var goal := data("idle", DIRECTIONS.find(names[1]), 0)
			# The authored tail turns after the shoulder. Use shoulder axis
			# motion to locate the nose while the rear sockets follow the atlas.
			var t := smoothstep(0.07, 0.89, float(index) / float(int(clip.count) - 1))
			first_shoulder = first_shoulder.lerp(_shoulder(goal), t)
			floor = floor.lerp(socket(goal.head_ground), t)
			head = head.lerp(socket(goal.head), t)
		var shift := _shoulder(pose) - first_shoulder
		pose.head_ground = [floor.x + shift.x, floor.y + shift.y * 0.22]
		pose.head = [head.x + shift.x, head.y + shift.y]
		motion_poses[cache] = pose
	return motion_poses[cache]


static func pivot_offset(key: String, index: int) -> Vector2:
	return socket(PIVOTS.data.clips[key.get_slice("/", 1)][index].root)


static func pivot_cell(index: int) -> Rect2:
	var size := socket(PIVOTS.data.cell)
	var columns := int(PIVOTS.data.cols)
	return Rect2(Vector2(index % columns, index / columns) * size, size)


static func _pivot_pose(key: String, index: int) -> Dictionary:
	var cache := "%s:%d" % [key, index]
	if motion_poses.has(cache):
		return motion_poses[cache]
	var source: Dictionary = PIVOTS.data.clips[key.get_slice("/", 1)][index]
	motion_poses[cache] = _root_relative_pose(source, socket(PIVOTS.data.anchor))
	return motion_poses[cache]


static func _root_relative_pose(source: Dictionary, anchor: Vector2) -> Dictionary:
	var result := source.duplicate(true)
	for bone: String in ["head", "head_ground"]:
		var at := socket(source[bone]) - anchor
		result[bone] = [at.x, at.y]
	for i in source.rear_segments.size():
		var at := socket(source.rear_segments[i]) - anchor
		result.rear_segments[i] = [at.x, at.y]
	for side: String in SIDES:
		for bone: String in ["shoulder", "elbow", "wrist"]:
			var at := socket(source[side][bone]) - anchor
			result[side][bone] = [at.x, at.y]
		for bone: String in ["knuckles", "tips"]:
			for i in source[side][bone].size():
				var at := socket(source[side][bone][i]) - anchor
				result[side][bone][i] = [at.x, at.y]
	return result


static func _shoulder(pose: Dictionary) -> Vector2:
	return socket(pose.left.shoulder).lerp(socket(pose.right.shoulder), 0.5)


static func face_anchors(pose: Dictionary) -> PackedVector2Array:
	var head := socket(pose.head)
	var neck := _shoulder(pose)
	# The stance atlas omits the mouth socket. Its eight neutral poses
	# share the claw atlas rig, which gives this projected shoulder-to-mouth offset.
	var mouth := socket(pose.mouth) if pose.has("mouth") else (
		head + (head - neck - Vector2(0.0, 1.553)) * 2.536 + Vector2.UP * MOUTH_RISE)
	return PackedVector2Array([neck, head, mouth])


static func _opposite_key(key: String) -> String:
	var kind := key.get_slice("/", 0)
	var labels := key.get_slice("/", 1).split("_")
	var heading := DIRECTIONS.find(labels[0])
	if kind == "compact":
		var finish := DIRECTIONS.find(labels[2])
		return motion_key(kind, posmod(heading + 4, 8), "_" + labels[1] + "_" + DIRECTIONS[posmod(finish + 4, 8)])
	var suffix := ""
	if labels.size() > 1:
		suffix = "_" + (DIRECTIONS[posmod(DIRECTIONS.find(labels[1]) + 4, 8)]
			if kind in ["turn", "pivot"] else labels[1])
	return motion_key(kind, posmod(heading + 4, 8), suffix)


static func claw_probes(key: String, index: int) -> Array[PackedVector3Array]:
	var cache := "%s:%d" % [key, index]
	if claw_shapes.has(cache):
		return claw_shapes[cache]
	var pose := motion_pose(key, index)
	var opposite := motion_pose(_opposite_key(key), index)
	var floor_y := (socket(pose.head_ground).y + socket(opposite.head_ground).y) * 0.5
	var result: Array[PackedVector3Array] = []
	for side: String in SIDES:
		var hand: Dictionary = pose[side]
		var back: Dictionary = opposite[side]
		var probes := PackedVector3Array()
		for toe in 3:
			var a := socket(hand.tips[toe])
			if hand.has("ground_tips"):
				var ground := socket(hand.ground_tips[toe])
				probes.append(Vector3(ground.x, ground.y, maxf(0.0, ground.y - a.y)))
				continue
			var height := 0.0 if hand.get("planted", true) else maxf(0.0, floor_y - (a.y + socket(back.tips[toe]).y) * 0.5)
			probes.append(Vector3(a.x, a.y + height, height))
		var wrist := _ground_probe(hand.wrist, back.wrist, floor_y)
		var elbow := _ground_probe(hand.elbow, back.elbow, floor_y)
		for toe in 3:
			var knuckle := _ground_probe(hand.knuckles[toe], back.knuckles[toe], floor_y)
			probes.append(knuckle)
			probes.append(knuckle.lerp(wrist, 0.54))
		probes.append(wrist)
		for joint in range(1, 7):
			probes.append(wrist.lerp(elbow, joint / 6.0))
		if key.begins_with("shuffle/"):
			var shoulder := _ground_probe(hand.shoulder, back.shoulder, floor_y)
			for joint in range(1, 5):
				probes.append(elbow.lerp(shoulder, joint / 4.0))
		result.append(probes)
	claw_shapes[cache] = result
	return result


static func _ground_probe(raw: Array, opposite: Array, floor_y: float) -> Vector3:
	var p := socket(raw)
	var height := maxf(0.0, floor_y - (p.y + socket(opposite).y) * 0.5)
	return Vector3(p.x, p.y + height, height)


static func sections_from_pose(pose: Dictionary) -> PackedVector2Array:
	var nose := socket(pose.head_ground)
	var cargo := socket(pose.rear_segments[0])
	var axis := cargo.direction_to(nose)
	var result := PackedVector2Array([nose, cargo + axis * 36.0, cargo + axis * 18.0])
	for at: Array in pose.rear_segments:
		result.append(socket(at))
	return result


func texture_for(clip: String, direction: int) -> Texture2D:
	var key := "%s_%s" % [DIRECTIONS[direction], clip]
	if not sheets.has(key):
		var path := "stance/%s.png" % key
		sheets[key] = load(ROOT + path)
	return sheets[key]


func present(clip: String, direction: int, index: int, world: Transform2D) -> void:
	if clip.begins_with("shuffle/"):
		var path := ROOT + "small_step/" + clip.get_slice("/", 1) + ".png"
		if not sheets.has(path):
			sheets[path] = load(path)
		var size := socket(SHUFFLE.data.cell)
		var columns := int(SHUFFLE.data.columns)
		var cell := Vector2(index % columns, floori(float(index) / columns)) * size
		present_cell(sheets[path], Rect2(cell, size), socket(SHUFFLE.data.pivot), motion_pose(clip, index), world)
		return
	if clip.begins_with("compact/"):
		var path := ROOT + "compact_turn/" + clip.get_slice("/", 1) + ".png"
		if not sheets.has(path):
			sheets[path] = load(path)
		var size := socket(COMPACT.data.cell)
		var columns := int(COMPACT.data.grid_columns)
		var cell := Vector2(index % columns, floori(float(index) / columns)) * size
		present_cell(sheets[path], Rect2(cell, size), socket(COMPACT.data.pivot), motion_pose(clip, index), world)
		return
	if clip.begins_with("pivot/"):
		present_cell(pivot_texture(clip, "body"), pivot_cell(index), socket(PIVOTS.data.anchor),
			motion_pose(clip, index), world)
		return
	if clip.contains("/"):
		var pack := motion_clip(clip)
		var sheet_index := index
		if pack.has("source"):
			sheet_index = int(pack.frame_order[index]) - 1
			pack = motion_clip(pack.source)
		if not sheets.has(pack.atlas):
			sheets[pack.atlas] = load(ROOT + "eight_way/" + pack.atlas)
		var size := socket(MOTION.data.cell_size)
		var column_count: int = pack.columns
		var top_left := Vector2(sheet_index % column_count, floori(float(sheet_index) / column_count)) * size
		present_cell(sheets[pack.atlas], Rect2(top_left, size), socket(MOTION.data.pivot),
			motion_pose(clip, index), world)
		return
	var atlas := STANCE.data
	var size := socket(atlas.cell_size)
	var pivot := socket(atlas.pivot)
	var columns := int(atlas.clips[clip].columns)
	var cell := Vector2(index % columns, floori(float(index) / columns)) * size
	present_cell(texture_for(clip, direction), Rect2(cell, size), pivot, data(clip, direction, index), world)


func pivot_texture(key: String, layer: String) -> Texture2D:
	var path := PIVOT_ROOT + key.get_slice("/", 1) + "/" + layer + ".png"
	if not sheets.has(path):
		sheets[path] = load(path)
	return sheets[path]


func present_rim(key: String, index: int, pose: Dictionary, world: Transform2D) -> void:
	var path := ROOT + "rim_step/" + key + ".png"
	if not sheets.has(path):
		sheets[path] = load(path)
	var size := socket(RIM.data.cell)
	var cols := int(RIM.data.columns)
	var cell := Vector2(index % cols, index / cols) * size
	present_cell(sheets[path], Rect2(cell, size), socket(RIM.data.pivot), pose, world)


func present_cell(texture: Texture2D, region: Rect2, pivot: Vector2, pose: Dictionary,
		world: Transform2D) -> void:
	sprite.material = PHASE_ONE_PALETTE if use_phase_one_palette else null
	presented_pose = pose
	global_transform = world
	sprite.texture = texture
	sprite.position = -pivot
	sprite.region_rect = region
	for side in 2:
		visible_tips[side] = world * tips(pose, side)


func reseat_claw(side: int, world_offset: Vector2) -> void:
	if world_offset.is_zero_approx():
		return
	_prepare_reseat()
	reseat_material.set_shader_parameter("other_offset", Vector2.ZERO)
	_offset_claw(side, world_offset, "")


func offset_claws(left: Vector2, right: Vector2) -> void:
	if left.is_zero_approx():
		reseat_claw(1, right)
	elif right.is_zero_approx():
		reseat_claw(0, left)
	else:
		_prepare_reseat()
		_offset_claw(0, left, "")
		_offset_claw(1, right, "other_")


func present_step_pose(footing: Dictionary, pose: Dictionary, world: Transform2D) -> void:
	present_cell(footing.texture, footing.region, footing.pivot, pose, world)
	if pose == footing.pose:
		return
	_prepare_reseat(footing.pose)
	reseat_material.set_shader_parameter("rigid_arms", true)
	reseat_material.set_shader_parameter("step_atlas", footing.texture)
	var base := sprite.region_rect.position - sprite.position
	for side in 2:
		var name: String = SIDES[side]
		var prefix := "" if side == 0 else "other_"
		var before: Dictionary = footing.pose[name]
		var after: Dictionary = pose[name]
		for joint: String in ["shoulder", "elbow", "wrist"]:
			reseat_material.set_shader_parameter(prefix + joint, base + socket(before[joint]))
		reseat_material.set_shader_parameter(prefix + "joint_elbow", base + socket(after.elbow))
		reseat_material.set_shader_parameter(prefix + "joint_wrist", base + socket(after.wrist))
		reseat_material.set_shader_parameter(prefix + "outer_toe", base + socket(before.tips[0]))
		reseat_material.set_shader_parameter(prefix + "inner_toe", base + socket(before.tips[2]))


func lift_claws(height: float) -> void:
	if height <= 0.0:
		return
	_prepare_reseat()
	_offset_claw(0, Vector2.UP * height, "")
	_offset_claw(1, Vector2.UP * height, "other_")


func _prepare_reseat(source_pose := {}) -> void:
	if reseat_material == null:
		reseat_material = ShaderMaterial.new()
		reseat_material.shader = RESEAT
	reseat_material.set_shader_parameter(&"phase_one_palette", use_phase_one_palette)
	if source_pose.is_empty():
		source_pose = presented_pose
	var face := face_anchors(source_pose)
	var base := sprite.region_rect.position - sprite.position
	reseat_material.set_shader_parameter("face_neck", base + face[0])
	reseat_material.set_shader_parameter("face_head", base + face[1])
	reseat_material.set_shader_parameter("face_mouth", base + face[2])
	reseat_material.set_shader_parameter("rigid_arms", false)
	sprite.material = reseat_material


func _offset_claw(side: int, world_offset: Vector2, prefix: String) -> void:
	var offset := global_transform.affine_inverse().basis_xform(world_offset)
	var key: String = SIDES[side]
	var hand: Dictionary = presented_pose[key].duplicate(true)
	var base := sprite.region_rect.position - sprite.position
	reseat_material.set_shader_parameter(prefix + "offset", offset)
	reseat_material.set_shader_parameter(prefix + "elbow", base + socket(hand.elbow))
	reseat_material.set_shader_parameter(prefix + "wrist", base + socket(hand.wrist))
	reseat_material.set_shader_parameter(prefix + "outer_toe", base + socket(hand.tips[0]))
	reseat_material.set_shader_parameter(prefix + "inner_toe", base + socket(hand.tips[2]))
	var wrist := socket(hand.wrist) + offset
	hand.wrist = [wrist.x, wrist.y]
	for i in 3:
		for anchors: String in ["tips", "knuckles"]:
			var at := socket(hand[anchors][i]) + offset
			hand[anchors][i] = [at.x, at.y]
	presented_pose = presented_pose.duplicate()
	presented_pose[key] = hand
	visible_tips[side] = global_transform * tips(presented_pose, side)


func footing_snapshot() -> Dictionary:
	# Route planning uses this field to detect displaced claws.
	var deformation := sprite.material if sprite.material != PHASE_ONE_PALETTE else null
	return {"texture": sprite.texture, "region": sprite.region_rect, "pivot": -sprite.position,
		"pose": presented_pose, "world": global_transform, "material": deformation}


func restore_footing(cell: Dictionary) -> void:
	present_cell(cell.texture, cell.region, cell.pivot, cell.pose, cell.world)
	if cell.material != null:
		sprite.material = cell.material
