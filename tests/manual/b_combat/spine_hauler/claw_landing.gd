extends Node2D
## Articulate the last push off the pipe using the entry plate and the
## selected rise plate. Each plate is bound in its own pixel coordinates.

const ART := preload("claw_stride_art.gd")
const TURN_FRAME := 144
const CELL_STEP := 4
const ARM_START := [7, 13]
const NOSE := 19
# Head, six rear sections, then shoulder, elbow, wrist and three teeth per claw.
const ENTRY_JOINTS := [
	Vector2(157, 54), Vector2(112, 67), Vector2(91, 88), Vector2(66, 104),
	Vector2(48, 126), Vector2(43, 148), Vector2(55, 187),
	Vector2(132, 51), Vector2(144, 35), Vector2(108, 48),
	Vector2(112, 41), Vector2(116, 38), Vector2(121, 40),
	Vector2(138, 64), Vector2(165, 65), Vector2(127, 86),
	Vector2(136, 87), Vector2(145, 91), Vector2(150, 93),
	Vector2(180, 51),
]
const LINKS := [
	Vector2i(0, NOSE),
	Vector2i(0, 1), Vector2i(1, 2), Vector2i(2, 3), Vector2i(3, 4), Vector2i(4, 5), Vector2i(5, 6),
	Vector2i(7, 8), Vector2i(8, 9), Vector2i(9, 10), Vector2i(9, 11), Vector2i(9, 12),
	Vector2i(13, 14), Vector2i(14, 15), Vector2i(15, 16), Vector2i(15, 17), Vector2i(15, 18),
]

var from := PackedVector2Array()
var to := PackedVector2Array()
var joints := PackedVector2Array()
var plates: Array[Dictionary] = []
var references: Array[PackedVector2Array] = []
var meshes: Array[ArrayMesh] = []
var opacities := PackedFloat32Array()
var age := 0.0
var pixel_scale := 1.0
var target_cells := {}
var source_cell := {}


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 8
	hide()


func reset() -> void:
	hide()
	plates.clear()
	references.clear()
	meshes.clear()


func begin(entry, stride, landing: Dictionary) -> void:
	reset()
	var heading: int = landing.direction
	pixel_scale = stride.pixel_scale
	var basis: Transform2D = stride._world(landing.origin, 0.0)
	from = entry.global_transform * PackedVector2Array(ENTRY_JOINTS)
	var target_joints := _stance_joints(heading)
	to = basis * target_joints
	if source_cell.is_empty():
		source_cell = _bind(entry.texture, entry.region_rect, PackedVector2Array(ENTRY_JOINTS), true)
	plates.append(source_cell)
	references.append(from)
	var arrival := ART.DIRECTIONS.find("NE")
	var sectors := posmod(heading - arrival + 4, 8) - 4
	if absi(sectors) >= 2:
		# Use the authored side of the head and shell during wide changes
		# in yaw, while keeping the world-space grip and lift independent.
		var middle := posmod(arrival + roundi(sectors * 0.5), 8)
		var middle_joints := _stance_joints(middle)
		plates.append(_stance_plate(stride, middle, middle_joints))
		references.append(Transform2D(0.0, Vector2.ONE * pixel_scale, 0.0, Vector2.ZERO) * middle_joints)
	plates.append(_stance_plate(stride, heading, target_joints))
	references.append(to)
	# Leave the claw that still takes the near lip load pinned until the
	# other claw has planted. Its three teeth share one world-space anchor.
	present(0.0)
	show()


func _stance_joints(heading: int) -> PackedVector2Array:
	var pose := ART.data("rise", heading, 0)
	var points := ART.sections_from_pose(pose)
	points[0] = ART.socket(pose.head)
	for side: String in ART.SIDES:
		var hand: Dictionary = pose[side]
		for key: String in ["shoulder", "elbow", "wrist"]:
			points.append(ART.socket(hand[key]))
		for point: Array in hand.tips:
			points.append(ART.socket(point))
	points.append(points[0] + Vector2.from_angle(heading * PI / 4.0) * ENTRY_JOINTS[0].distance_to(ENTRY_JOINTS[NOSE]))
	return points


func _stance_plate(stride, heading: int, points: PackedVector2Array) -> Dictionary:
	if not target_cells.has(heading):
		var size := ART.socket(ART.STANCE.data.cell_size)
		var pivot := ART.socket(ART.STANCE.data.pivot)
		var atlas_points := points.duplicate()
		for index in atlas_points.size():
			atlas_points[index] += pivot
		target_cells[heading] = _bind(stride.art.texture_for("rise", heading), Rect2(Vector2.ZERO, size), atlas_points, false)
	return target_cells[heading]


func present(progress: float) -> void:
	if plates.is_empty():
		return
	age = progress
	joints = from.duplicate()
	var lean := 0.30 * smoothstep(0.0, 0.45, age) + 0.70 * smoothstep(0.42, 0.85, age)
	joints[0] = from[0].lerp(to[0], lean)
	var look := smoothstep(0.0, 0.60, age)
	joints[NOSE] = joints[0] + (from[NOSE] - from[0]).slerp(to[NOSE] - to[0], look)
	for i in range(1, 7):
		var t := smoothstep(0.04 + 0.055 * (i - 1), 0.77 + 0.046 * (i - 1), age)
		var before := from[i] - from[i - 1]
		var after := to[i] - to[i - 1]
		joints[i] = joints[i - 1] + before.slerp(after, t)
	for side in 2:
		var arm := int(ARM_START[side])
		var lift := smoothstep(0.53, 0.89, age) if side == 1 else smoothstep(0.13, 0.51, age)
		var shoulder := from[arm] - from[0]
		joints[arm] = joints[0] + shoulder.slerp(to[arm] - to[0], look)
		for i in range(2, 6):
			joints[arm + i] = from[arm + i].lerp(to[arm + i], lift) + Vector2.UP * (sin(lift * PI) * 19.0)
		var bend_from := _bend(from, arm)
		var bend_to := _bend(to, arm)
		var hinge := bend_from.lerp(bend_to, look)
		var axis := joints[arm + 2] - joints[arm]
		joints[arm + 1] = joints[arm] + axis * hinge.x + axis.normalized().orthogonal() * hinge.y
	meshes.clear()
	if plates.size() == 3:
		var first := smoothstep(0.13, 0.26, age)
		var last := smoothstep(0.42, 0.63, age)
		opacities = PackedFloat32Array([1.0 - first, first * (1.0 - last), last])
	else:
		var blend := smoothstep(0.29, 0.53, age)
		opacities = PackedFloat32Array([1.0 - blend, blend])
	for index in plates.size():
		meshes.append(_skin(plates[index], references[index]) if opacities[index] > 0.0 else null)
	queue_redraw()


func _bend(ref: PackedVector2Array, arm: int) -> Vector2:
	var axis := ref[arm + 2] - ref[arm]
	var offset := ref[arm + 1] - ref[arm]
	return Vector2(offset.dot(axis) / axis.length_squared(), offset.dot(axis.normalized().orthogonal()))


func _bind(texture: Texture2D, cell: Rect2, points: PackedVector2Array, entry_plate: bool) -> Dictionary:
	var pixels := texture.get_image().get_region(Rect2i(cell))
	var used := pixels.get_used_rect().grow(1).intersection(Rect2i(Vector2i.ZERO, pixels.get_size()))
	var samples: Array[PackedVector2Array] = []
	for link in LINKS:
		samples.append(PackedVector2Array())
	var columns := ceili(float(used.size.x) / CELL_STEP) + 1
	var rows := ceili(float(used.size.y) / CELL_STEP) + 1
	for y in rows:
		for x in columns:
			var p := Vector2(used.position + Vector2i(mini(x * CELL_STEP, used.size.x), mini(y * CELL_STEP, used.size.y)))
			if x > 0 and y > 0:
				var q := p.min(Vector2(used.end) - Vector2.ONE)
				var d := (p - Vector2(used.position)).posmod(CELL_STEP)
				var left := p - Vector2(d.x if d.x > 0.0 else CELL_STEP, 0.0)
				var top := p - Vector2(0.0, d.y if d.y > 0.0 else CELL_STEP)
				var corner := Vector2(left.x, top.y)
				if pixels.get_pixelv(Vector2i(q)).a <= 0.0 and pixels.get_pixelv(Vector2i(corner)).a <= 0.0:
					var area := Rect2i(Vector2i(corner), Vector2i(p - corner))
					if pixels.get_region(area).is_invisible():
						continue
				var link := _nearest_link(p.lerp(corner, 0.5), points, entry_plate)
				samples[link].append_array(PackedVector2Array([corner, left, top, top, left, p]))
	var vertex_uv := PackedVector2Array()
	var bindings := PackedVector2Array()
	var counts := PackedInt32Array()
	for index in LINKS.size():
		var link: Vector2i = LINKS[index]
		var pivot := points[link.x]
		var axis := (points[link.y] - pivot).normalized()
		for p in samples[index]:
			vertex_uv.append((cell.position + p) / texture.get_size())
			var local := p - pivot
			bindings.append(Vector2(local.dot(axis), local.dot(axis.orthogonal())) * pixel_scale)
		counts.append(samples[index].size())
	return {"texture": texture, "uv": vertex_uv, "bindings": bindings, "counts": counts}


func _nearest_link(point: Vector2, points: PackedVector2Array, entry_plate: bool) -> int:
	var closest := 0
	var best := INF
	for index in LINKS.size():
		var link: Vector2i = LINKS[index]
		var base := points[link.x]
		var axis := points[link.y] - base
		var unit := axis.normalized()
		var along := (point - base).dot(unit) / maxf(1.0, axis.length())
		var across := (point - base).dot(unit.orthogonal())
		var gap := point.distance_squared_to(base + axis * clampf(along, 0.0, 1.0))
		if index == 0:
			var on_head := (point.x >= 147.0 and point.y >= 38.0 and point.y <= 65.0) if entry_plate else (
				along >= -0.43 and along < 1.10 and absf(across) <= 12.0)
			if on_head:
				return 0
		if gap < best:
			closest = index
			best = gap
	return closest


func _skin(plate: Dictionary, reference: PackedVector2Array) -> ArrayMesh:
	var vertices := PackedVector2Array()
	var uv := PackedVector2Array()
	var begins := PackedInt32Array()
	var total := 0
	var order: Array[int] = []
	for i in LINKS.size():
		begins.append(total)
		total += plate.counts[i]
		order.append(i)
	order.sort_custom(func(a: int, b: int): return _link_depth(a) < _link_depth(b))
	for i in order:
		var link: Vector2i = LINKS[i]
		var axis := joints[link.y] - joints[link.x]
		var old_length := reference[link.x].distance_to(reference[link.y])
		var unit := axis.normalized()
		var anchor := joints[link.x]
		for at in range(begins[i], begins[i] + plate.counts[i]):
			var binding: Vector2 = plate.bindings[at]
			var along := clampf(binding.x / old_length, 0.0, 1.0)
			var spill := binding.x - along * old_length
			var point := anchor + axis * along + unit * spill + unit.orthogonal() * binding.y
			vertices.append(to_local(point))
			uv.append(plate.uv[at])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	return mesh


func _link_depth(index: int) -> float:
	var link: Vector2i = LINKS[index]
	return (joints[link.x].y + joints[link.y].y) * 0.5 + (25.0 if index == 0 else 0.0)


func _draw() -> void:
	for index in meshes.size():
		if meshes[index] != null:
			draw_mesh(meshes[index], plates[index].texture, Transform2D.IDENTITY, Color(1, 1, 1, opacities[index]))
