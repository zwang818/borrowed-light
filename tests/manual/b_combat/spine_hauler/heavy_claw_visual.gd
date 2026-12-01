extends "hauler_visual.gd"
## The live skin is the final entrance drawing split at the seven hull seams
## and shoulder pivots. Offsets stay in the source frame's pixel coordinates.

const LANDING_SKIN := preload("art/second_encounter/heavy_battle_pose.png")
const RECOVERY_SKIN := preload("art/second_encounter/heavy_recovery_skin.png")
const RECOVERY_LAYOUT := preload("art/second_encounter/heavy_recovery_layout.json")
const JAW_ART := preload("art/second_encounter/heavy_jaws.png")
const JAW_LAYOUT := preload("art/second_encounter/heavy_jaws.json")
const CELL_SIZE := Vector2(281, 144)
const SEAMS := [Vector2(188, 42), Vector2(167, 46), Vector2(146, 57),
	Vector2(111, 74), Vector2(91, 89), Vector2(65, 106)]
const SHOULDERS := [Vector2(190, 22), Vector2(195, 46)]
const JAW_HINGE := Vector2(218, 34)
const MUZZLE := Vector2(246, 28)
const NOSE := Vector2(254, 31)
const LANDING_PRESENTATION_TICKS := 2

var skin: Array[AtlasTexture] = []
var claws: Array[Sprite2D] = []
var jaw: Sprite2D
var recovered_jaws: Array[Sprite2D] = []
var recovered_face: AtlasTexture
var mouth_hinges := PackedVector2Array()
var mouth_lips := PackedVector2Array()
var fire_core := Node2D.new()
var core_heat := 0.0
var active_skin: Array[AtlasTexture] = []
var art_offsets := PackedVector2Array()
var pivots := PackedVector2Array()
var headings := PackedFloat32Array()
var seams := PackedVector2Array()
var muzzle_socket := MUZZLE
var nose_socket := NOSE
var source_scale := Vector2.ONE
var source_rotation := 0.0
var bound_frame := -1


func build(owner_boss) -> void:
	super.build(owner_boss)
	for i in 10:
		var region := AtlasTexture.new()
		region.atlas = LANDING_SKIN
		region.region = Rect2(Vector2(i % 5, floori(i / 5.0)) * CELL_SIZE, CELL_SIZE)
		region.filter_clip = true
		skin.append(region)
	for i in 2:
		claws.append(_add_attachment(skin[7 + i]))
	jaw = _add_attachment(skin[9])
	for i in 2:
		var piece := _add_attachment(null)
		piece.z_index = 2
		recovered_jaws.append(piece)
	fire_core.z_as_relative = false
	fire_core.z_index = DECK_Z + 1
	fire_core.draw.connect(_draw_fire_core)
	add_child(fire_core)
	fire_core.hide()


func _add_attachment(texture: Texture2D) -> Sprite2D:
	var piece := Sprite2D.new()
	piece.texture = texture
	piece.centered = false
	piece.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	piece.hide()
	sprites[0].add_child(piece)
	return piece


func clear_landing() -> void:
	bound_frame = -1
	for claw in claws:
		claw.hide()
	jaw.hide()
	recovered_face = null
	for piece in recovered_jaws:
		piece.hide()
	fire_core.hide()


func bind_landing(entry: Sprite2D) -> void:
	active_skin.assign(skin.slice(0, 7))
	art_offsets.resize(7)
	art_offsets.fill(Vector2.ZERO)
	seams = PackedVector2Array(SEAMS)
	muzzle_socket = MUZZLE
	nose_socket = NOSE
	for i in 2:
		claws[i].offset = -SHOULDERS[i]
		claws[i].show()
	jaw.offset = -JAW_HINGE
	jaw.show()
	_bind_pose(entry.global_transform)


func bind_recovered(canvas: Transform2D, clip: String) -> void:
	# The authored opener can recover at a different pose and facing. Its
	# last drawing is also split into live hull pieces at that world transform.
	clear_landing()
	var layout: Dictionary = RECOVERY_LAYOUT.data[clip]
	active_skin.clear()
	art_offsets.clear()
	seams.clear()
	for cell: Array in layout.pieces:
		var region := AtlasTexture.new()
		region.atlas = RECOVERY_SKIN
		region.region = Rect2(cell[0], cell[1], cell[2], cell[3])
		region.filter_clip = true
		active_skin.append(region)
		art_offsets.append(Vector2(cell[4], cell[5]))
	for seam: Array in layout.seams:
		seams.append(Vector2(seam[0], seam[1]))
	muzzle_socket = Vector2(layout.muzzle[0], layout.muzzle[1])
	nose_socket = Vector2(layout.tip[0], layout.tip[1])
	if JAW_LAYOUT.data.has(clip):
		var mouth: Dictionary = JAW_LAYOUT.data[clip]
		recovered_face = _jaw_region(mouth.cells[0])
		mouth_hinges.resize(2)
		mouth_lips.resize(2)
		for i in 2:
			recovered_jaws[i].texture = _jaw_region(mouth.cells[i + 1])
			mouth_hinges[i] = Vector2(mouth.hinges[i][0], mouth.hinges[i][1])
			mouth_lips[i] = Vector2(mouth.edges[i][0], mouth.edges[i][1])
			recovered_jaws[i].offset = -mouth_hinges[i]
		muzzle_socket = art_offsets[0] + mouth_lips[0].lerp(mouth_lips[1], 0.5)
	_bind_pose(canvas)


func _jaw_region(cell: Array) -> AtlasTexture:
	var region := AtlasTexture.new()
	region.atlas = JAW_ART
	region.region = Rect2(cell[0], cell[1], cell[2], cell[3])
	region.filter_clip = true
	return region


func has_recovered_mouth() -> bool:
	return recovered_face != null


func mouth_edges() -> PackedVector2Array:
	var result := PackedVector2Array()
	for i in 2:
		result.append(recovered_jaws[i].to_global(mouth_lips[i] - mouth_hinges[i]))
	return result


func sync_fire_head(axis: Vector2) -> void:
	sprites[0].global_rotation = _turn_for(0, axis)
	_pose_recovered_jaws()


func _pose_recovered_jaws() -> void:
	var firing: bool = first_fight.state == first_fight.Step.FIRE
	var age: float = first_fight.age
	var opening := smoothstep(0.0, 0.53, age) * (1.0 - smoothstep(0.86, 1.18, age)) if firing else 0.0
	var head := sprites[0]
	head.texture = recovered_face if opening > 0.001 else active_skin[0]
	head.position = Vector2.UP * (8.0 * opening)
	var across := mouth_lips[0].direction_to(mouth_lips[1])
	var along := mouth_hinges[0].lerp(mouth_hinges[1], 0.5).direction_to(mouth_lips[0].lerp(mouth_lips[1], 0.5))
	var chirality := 1.0 if along.cross(across) >= 0.0 else -1.0
	for i in 2:
		var side := float(i * 2 - 1)
		var piece := recovered_jaws[i]
		piece.position = art_offsets[0] - pivots[0] + mouth_hinges[i] + across * side * (1.7 * opening)
		piece.rotation = chirality * side * (0.23 * opening)
		piece.visible = opening > 0.001
	var edges := mouth_edges()
	fire_core.global_position = edges[0].lerp(edges[1], 0.5)
	core_heat = smoothstep(0.15, 0.80, age)
	fire_core.visible = firing and age >= 0.15 and not first_fight.fire_released and age <= 0.80 + 0.0001
	if fire_core.visible and not first_fight.cast_wall(boss.parts[0].global_position, fire_core.global_position).is_empty():
		fire_core.hide()
	fire_core.queue_redraw()


func _draw_fire_core() -> void:
	var radius := lerpf(1.5, 6.0, core_heat)
	fire_core.draw_circle(Vector2.ZERO, radius + 4.0, Color(1.0, 0.32, 0.05, 0.20 * core_heat))
	fire_core.draw_rect(Rect2(Vector2.ONE * -radius, Vector2.ONE * radius * 2.0), Color(1.0, 0.30 + 0.24 * core_heat, 0.06, 0.9))
	fire_core.draw_rect(Rect2(Vector2.ONE * -radius * 0.48, Vector2.ONE * radius * 0.96), Color(1.0, 0.84, 0.42).lerp(Color(1.0, 0.98, 0.83), core_heat))


func _bind_pose(canvas: Transform2D) -> void:
	pivots.clear()
	headings.clear()
	var local_from_world := canvas.affine_inverse()
	for i in boss.parts.size():
		pivots.append(local_from_world * boss.parts[i].global_position)
		headings.append(boss.axes[i].angle())
		boss.parts[i].flash = 0.0
	source_scale = canvas.get_scale()
	source_rotation = canvas.get_rotation()
	bound_frame = Engine.get_physics_frames()
	armor_overlay.hide()
	update_pose(false)


func set_atlas_pose(index: int, row: int) -> void:
	if bound_frame < 0:
		super.set_atlas_pose(index, row)
		return
	var sprite := sprites[index]
	sprite.texture = active_skin[index]
	sprite.offset = art_offsets[index] - pivots[index]
	sprite.scale = source_scale
	sprite.global_rotation = _turn_for(index, boss.axes[index])
	pose_rows[index] = row
	if index == 0:
		head_action = -1
		_pose_attachments()


func update_pose(active := true) -> void:
	super.update_pose(active)
	if bound_frame < 0:
		return
	# Intro claws take control before the hull colliders are armed. The
	# visual deck layer and color follow the authored pose at that point.
	for i in sprites.size():
		if not boss.parts[i].solid:
			sprites[i].modulate = Color.WHITE
			sprites[i].z_index = DECK_Z


func set_action_head(row: int) -> void:
	if bound_frame < 0:
		super.set_action_head(row)
		return
	head_action = row
	_pose_attachments()


func _turn_for(index: int, axis: Vector2) -> float:
	if landing_pose_active():
		return source_rotation
	return source_rotation + angle_difference(headings[index], axis.angle())


func landing_pose_active() -> bool:
	return bound_frame >= 0 and Engine.get_physics_frames() - bound_frame < LANDING_PRESENTATION_TICKS


func _pose_attachments() -> void:
	if has_recovered_mouth() and is_instance_valid(first_fight):
		_pose_recovered_jaws()
		return
	if not jaw.visible:
		return
	var opening := 0.0
	if not landing_pose_active() and is_instance_valid(first_fight):
		var time: float = first_fight.age
		match first_fight.state:
			first_fight.Step.FIRE:
				opening = smoothstep(0.0, 0.48, time) * (1.0 - smoothstep(0.8, 1.13, time))
			first_fight.Step.BITE:
				opening = smoothstep(0.0, 0.42, time) * (1.0 - smoothstep(0.61, 0.75, time))
	jaw.position = JAW_HINGE - pivots[0] + Vector2(0.0, 2.4) * opening
	jaw.rotation = opening * 0.16
	for i in 2:
		var side := float(i * 2 - 1)
		var claw := claws[i]
		claw.position = SHOULDERS[i] - pivots[0]
		claw.rotation = side * opening * 0.13
		# Draw each shoulder on its proper side after turning across the deck.
		claw.z_index = 1 if claw.global_position.y > sprites[0].global_position.y else -1


func head_point(key: String) -> Vector2:
	if bound_frame < 0:
		return super.head_point(key)
	if key == "mouth" and has_recovered_mouth() and is_instance_valid(first_fight) and first_fight.state == first_fight.Step.FIRE:
		var edges := mouth_edges()
		return edges[0].lerp(edges[1], 0.5)
	return head_point_in_pose(boss.axes[0], pose_rows[0], head_action, key)


func head_point_in_pose(axis: Vector2, row: int, action: int, key: String) -> Vector2:
	if bound_frame < 0:
		return super.head_point_in_pose(axis, row, action, key)
	var socket := muzzle_socket
	match key:
		"rear": socket = seams[0]
		"tip": socket = nose_socket
	return boss.parts[0].global_position + ((socket - pivots[0]) * source_scale).rotated(_turn_for(0, axis))


func connection(index: int, front: bool) -> Vector2:
	if bound_frame < 0:
		return super.connection(index, front)
	var seam := index - int(front)
	if seam < 0:
		return head_point("tip")
	if seam >= seams.size():
		return sprites[index].global_position
	return sprites[index].to_global(seams[seam] - pivots[index])


func draw_link(index: int, a: Vector2, b: Vector2, layer: int) -> void:
	if bound_frame >= 0 and a.distance_squared_to(b) < 4.0:
		couplings[index - 1].hide()
		return
	super.draw_link(index, a, b, layer)
