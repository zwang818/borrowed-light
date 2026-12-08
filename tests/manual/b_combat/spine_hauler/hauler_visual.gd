extends Node2D

const ATLAS := preload("art/cargo/hauler_cargo_poses.png")
const LARGE := preload("large_hauler_art.gd")
const BELLOWS := preload("art/cargo/bellows.png")
const V03 := preload("res://tests/manual/b_combat/spine_hauler/v03_parts.gd")
const DOCK_LAMPS := preload("res://tests/manual/b_combat/spine_hauler/dock_lamps.gdshader")
const PARTICLES := preload("res://bracket_pulse_fx/particles.gd")
const METAL_KNOCK := preload("res://tests/manual/b_combat/audio/enemy_hit.wav")
const POWER_DOWN := preload("res://tests/manual/b_combat/audio/enemy_shutdown.wav")
const HEAVY_CONTACT := preload("res://tests/manual/b_combat/audio/cleaner_attack.wav")
const CELL := Vector2i(128, 112)
const PIVOT := Vector2(64, 67)
const DIRECTIONS := 8
const DECK_Z := 8
const SCALES := [1.14, 1.10, 1.06, 1.08, 0.99, 0.95, 1.06]
# Front/rear socket reach in render pixels at zero yaw. The two hopper sockets
# stay fixed across poses. The articulated link spans to its neighbor's socket.
const SOCKET_REACH := [
	Vector2(0, 16), Vector2(16, 16), Vector2(13, 13), Vector2(20, 20),
	Vector2(13, 13), Vector2(13, 13), Vector2(15, 0),
]
const COUPLING_WIDTH := [28.0, 26.0, 24.0, 24.0, 23.0, 22.0]
const RENDER_ELEVATION_SINE := 0.809017

enum Pose {
	HEAD_A, HEAD_B, HEAD_BRACE, HEAD_OPEN, HEAD_STOP,
	STEEL_A, STEEL_B, STEEL_STOP,
	TANK_CLOSED, TANK_OPEN, TANK_STOP,
	CARGO_CLOSED, CARGO_OPEN, CARGO_STOP,
	TAIL_A, TAIL_B, TAIL_BRACE, TAIL_SWEEP, TAIL_STOP,
}

var boss
var sprites: Array[Sprite2D] = []
var couplings: Array[Line2D] = []
var regions: Array[AtlasTexture] = []
var prior_head := Vector2.ZERO
var crawl_distance := 0.0
var outside_z := 0
var brush_sparks: GPUParticles2D
var brush_trail := PackedVector2Array()
var latch_sparks: Array[GPUParticles2D] = []
var sound: AudioStreamPlayer2D
var fixed_facing := -1
var dim_dock_lamps := false
var clipped_tail := false
var dock_lamps := ShaderMaterial.new()
var impact_sparks: GPUParticles2D
var pose_rows: Array[int] = []
var columns: Array[int] = []
var first_fight: Node
var damage_anchor := Vector2.INF
var damage_plate: Node2D
var large: LARGE
var head_action := -1
var armor_overlay: Sprite2D


func build(owner_boss) -> void:
	boss = owner_boss
	z_index = 2
	dock_lamps.shader = DOCK_LAMPS
	for row in Pose.size():
		for direction in DIRECTIONS:
			var region := AtlasTexture.new()
			region.atlas = ATLAS
			region.region = Rect2(Vector2i(direction, row) * CELL, CELL)
			region.filter_clip = true
			regions.append(region)
	for i in boss.parts.size():
		var sprite := Sprite2D.new()
		sprite.centered = false
		sprite.offset = -PIVOT
		sprite.scale = Vector2.ONE * SCALES[i]
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.z_as_relative = false
		boss.parts[i].add_child(sprite)
		sprites.append(sprite)
		pose_rows.append(0)
		columns.append(0)
		if i == 0:
			continue
		var cable := Line2D.new()
		cable.width = COUPLING_WIDTH[i - 1]
		cable.texture = BELLOWS
		cable.texture_mode = Line2D.LINE_TEXTURE_TILE
		cable.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		cable.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		cable.z_as_relative = false
		add_child(cable)
		couplings.append(cable)

	brush_sparks = PARTICLES.make(16, 0.24, Vector2.LEFT, 45.0, 103.0, PARTICLES.COPPER, 261, false, 27.0)
	brush_sparks.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(brush_sparks)
	for i in boss.latches.size():
		var burst := PARTICLES.make(16, 0.22, Vector2.UP, 53.0, 124.0, PARTICLES.COPPER, 742 + i, true, 81.0)
		burst.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(burst)
		latch_sparks.append(burst)

	armor_overlay = Sprite2D.new()
	armor_overlay.centered = false
	armor_overlay.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	armor_overlay.hide()
	sprites[0].add_child(armor_overlay)
	damage_plate = Node2D.new()
	damage_plate.z_as_relative = false
	damage_plate.z_index = DECK_Z + 2
	damage_plate.draw.connect(_draw_broken_plate)
	add_child(damage_plate)
	sound = AudioStreamPlayer2D.new()
	sound.position = Vector2.ZERO
	sound.max_distance = 850.0
	sound.attenuation = 0.65
	add_child(sound)

func configure_large(enabled: bool) -> void:
	if enabled:
		if large == null:
			large = LARGE.new()
	else:
		large = null
	armor_overlay.hide()
	head_action = -1
	for i in couplings.size():
		couplings[i].width = float(large.data.coupling_width[i]) if large != null else COUPLING_WIDTH[i]


func active_atlas() -> Texture2D:
	return LARGE.SECTIONS if large != null else ATLAS


func active_pivot() -> Vector2:
	return large.pivot if large != null else PIVOT


func set_fixed_art(facing: int) -> void:
	fixed_facing = facing

func reset() -> void:
	outside_z = boss.terrain.z_index + 1
	prior_head = boss.parts[0].global_position
	crawl_distance = 0.0
	sound.stop()
	brush_sparks.emitting = false
	brush_sparks.hide()
	brush_trail.clear()
	if is_instance_valid(impact_sparks):
		impact_sparks.emitting = false
		impact_sparks.hide()
	for burst in latch_sparks:
		burst.emitting = false
	update_pose(false)


func latch_broken(index: int) -> void:
	var at: Vector2 = boss.latches[index].global_position
	latch_sparks[index].global_position = at
	latch_sparks[index].restart()
	latch_sparks[index].emitting = true
	_play(METAL_KNOCK, at, -8.0, 1.15)


func phase_changed(previous: int) -> void:
	var at: Vector2 = boss.parts[0].global_position
	match boss.phase:
		boss.Phase.OPEN:
			_play(METAL_KNOCK, at, -7.0, 0.76)
		boss.Phase.TAIL:
			if not clipped_tail and absf(boss.tail_angle) > 0.09:
				_play(HEAVY_CONTACT, boss.parts[-1].global_position, -12.0, 0.85)
		boss.Phase.WITHDRAW:
			if previous == boss.Phase.STOPPING:
				_play(POWER_DOWN, at, -9.0, 0.92)


func heavy_tail_contact(at: Vector2, emit_sparks := true, play_sound := true) -> void:
	if play_sound:
		_play(METAL_KNOCK, at, -6.0, 0.69)
	if emit_sparks:
		contact_sparks(at)


func armored_obstacle_impact(at: Vector2, frontal: bool, play_sound := true) -> void:
	if play_sound:
		_play(METAL_KNOCK, at, -3.0 if frontal else -10.0, 0.70 if frontal else 1.12)
	contact_sparks(at, 26 if frontal else 12)


func contact_sparks(at: Vector2, amount := 10) -> void:
	if not is_instance_valid(impact_sparks):
		impact_sparks = PARTICLES.make(10, 0.20, Vector2.UP, 34.0, 74.0, PARTICLES.COPPER, 419, true, 62.0)
		add_child(impact_sparks)
	impact_sparks.amount = amount
	impact_sparks.global_position = at
	impact_sparks.show()
	impact_sparks.restart()
	impact_sparks.emitting = true


func _play(stream: AudioStream, at: Vector2, db: float, pitch: float) -> void:
	sound.global_position = at
	sound.stream = stream
	sound.volume_db = db
	sound.pitch_scale = pitch
	sound.play()


func update_pose(active := true) -> void:
	var head: Vector2 = boss.parts[0].global_position
	var distance := head.distance_to(prior_head)
	prior_head = head
	if distance < 22.0:
		crawl_distance += distance
	var step := int(crawl_distance / 20.0) % 2
	var stopping: bool = boss.at_gate and boss.hp <= 0
	var dimmed: bool = dim_dock_lamps and boss.phase == boss.Phase.OPEN
	for i in sprites.size():
		var part = boss.parts[i]
		var sprite := sprites[i]
		var powered_off: bool = stopping and (boss.phase != boss.Phase.STOPPING
			or boss.phase_time <= 0.38 - float(sprites.size() - 1 - i) * 0.048)
		var row := _pose(i, step, powered_off)
		if is_instance_valid(first_fight):
			row = first_fight.frame_for(i, row)
		set_atlas_pose(i, row)
		sprite.z_index = DECK_Z if part.solid else outside_z
		sprite.material = dock_lamps if dimmed else null
		sprite.modulate = Color.WHITE if part.solid else Color("#99858b")
		if part.flash > 0.0:
			sprite.modulate = sprite.modulate.lightened(0.35)
	for i in range(1, sprites.size()):
		var both_on_deck: bool = boss.parts[i - 1].solid and boss.parts[i].solid
		draw_link(i, connection(i - 1, false), connection(i, true),
			DECK_Z - 1 if both_on_deck else outside_z - 1)
	var brush = boss.parts[-1]
	var ground: Vector2 = boss.brush_contact()
	var brush_motion := Vector2.ZERO
	if ground.is_finite():
		brush_motion = ground - brush_sparks.global_position
		brush_sparks.global_position = ground
	var dragging := brush_motion.length_squared() > 0.4
	if dragging:
		brush_sparks.rotation = brush_motion.angle()
	brush_sparks.emitting = active and brush.visible and brush.solid and dragging and boss.brush_scraping()
	if brush_sparks.emitting:
		brush_sparks.show()
	if brush_sparks.emitting and not clipped_tail:
		brush_trail.append(brush.global_position)
	elif not brush_trail.is_empty():
		brush_trail.remove_at(0)
	if brush_trail.size() > 5:
		brush_trail.remove_at(0)
	damage_plate.queue_redraw()
	queue_redraw()


func _draw_broken_plate() -> void:
	if large != null or not damage_anchor.is_finite():
		return
	var anchor := damage_plate.to_local(damage_anchor)
	var axis: Vector2 = boss.axes[0]
	var side := axis.orthogonal()
	var outline := PackedVector2Array([anchor - axis * 8.0 - side * 3.0,
		anchor - axis * 3.0 - side * 7.0, anchor + axis * 6.0 - side * 4.0,
		anchor + axis * 7.0 + side * 4.0, anchor + axis * 1.0 + side * 7.0,
		anchor - axis * 5.0 + side * 3.0])
	damage_plate.draw_colored_polygon(outline, Color("#26202a"))
	damage_plate.draw_polyline(PackedVector2Array([outline[0], outline[1], outline[2], outline[3]]),
		Color("#996650"), 1.6)


func _pose(index: int, step: int, stopping: bool) -> int:
	var phase: int = boss.phase
	if index == 0:
		if stopping:
			return Pose.HEAD_STOP
		if phase == boss.Phase.OPEN and not boss.at_gate:
			return Pose.HEAD_OPEN
		if (phase == boss.Phase.WINDUP and not boss.attack_is_tail) or phase == boss.Phase.DASH:
			return Pose.HEAD_BRACE
		return Pose.HEAD_A + step
	if index == sprites.size() - 1:
		if stopping:
			return Pose.TAIL_STOP
		if boss.attack_is_tail and phase == boss.Phase.WINDUP:
			return Pose.TAIL_BRACE
		if boss.brush_extended():
			return Pose.TAIL_SWEEP
		return Pose.TAIL_A + step
	if index == 1 or index == 3:
		var base := Pose.TANK_CLOSED if index == 1 else Pose.CARGO_CLOSED
		if stopping or (boss.at_gate and boss.latches[0 if index == 1 else 1].health <= 0):
			return base + 2
		if boss.at_gate and boss.latches[0 if index == 1 else 1].exposed:
			return base + 1
		return base
	return Pose.STEEL_STOP if stopping else Pose.STEEL_A + (step + index) % 2

func set_atlas_pose(index: int, row: int) -> void:
	var axis: Vector2 = boss.axes[index]
	if index == sprites.size() - 1 and row == Pose.TAIL_SWEEP and \
			(boss.at_gate or is_instance_valid(first_fight)):
		# The deployed teeth follow the same radial direction as the swept blade.
		axis = boss.parts[index].global_position.direction_to(boss.tail_joint)
	var angle := axis.angle()
	var slice := TAU / DIRECTIONS
	var direction := roundi(angle / slice)
	var column := V03.column(fixed_facing) if fixed_facing >= 0 else posmod(direction, DIRECTIONS)
	var sprite := sprites[index]
	var frames := large.section_frames if large != null else regions
	sprite.texture = frames[row * DIRECTIONS + column]
	sprite.offset = -active_pivot()
	sprite.scale = Vector2.ONE * SCALES[index]
	sprite.rotation = 0.0 if fixed_facing >= 0 else angle_difference(direction * slice, angle) * 0.70
	pose_rows[index] = row
	columns[index] = column


	if index == 0 and large != null:
		head_action = -1
		_sync_armor_overlay()


func set_action_head(row: int) -> void:
	head_action = row
	sprites[0].texture = large.action_frames[row * DIRECTIONS + columns[0]]
	_sync_armor_overlay()


func _sync_armor_overlay() -> void:
	var index := columns[0]
	var cracked: bool = is_instance_valid(first_fight) and first_fight.broken
	armor_overlay.visible = cracked
	if not cracked:
		return
	armor_overlay.offset = -large.pivot
	armor_overlay.texture = (large.action_plates[head_action * DIRECTIONS + index] if head_action >= 0
		else large.plates[pose_rows[0] * DIRECTIONS + index])


func head_point(key: String) -> Vector2:
	var offset := large.head_mount(pose_rows[0], head_action, columns[0], key)
	return sprites[0].to_global(offset)


func head_point_in_pose(axis: Vector2, row: int, action: int, key: String) -> Vector2:
	# Same orientation and display coefficient as set_atlas_pose. Input can
	# target a future pose before the visual update for this physics tick.
	var slice := TAU / DIRECTIONS
	var direction := roundi(axis.angle() / slice)
	var column := posmod(direction, DIRECTIONS)
	var turn := angle_difference(direction * slice, axis.angle()) * 0.70
	var offset := large.head_mount(row, action, column, key)
	return sprites[0].global_position + (offset * SCALES[0]).rotated(turn)


func connection(index: int, front: bool) -> Vector2:
	if large != null:
		if index == 0 and not front:
			return head_point("rear")
		return sprites[index].to_global(large.socket(index, columns[index], front))
	var heading := Vector2.from_angle(columns[index] * TAU / DIRECTIONS)
	var projection := Vector2(heading.x, heading.y / RENDER_ELEVATION_SINE).length()
	var reach: Vector2 = SOCKET_REACH[index]
	var socket := heading * (reach.x if front else -reach.y) / projection - Vector2(0.0, 6.0)
	return sprites[index].to_global(socket)


func draw_link(index: int, a: Vector2, b: Vector2, layer: int) -> void:
	var cable := couplings[index - 1]
	var before = boss.parts[index - 1]
	var after = boss.parts[index]
	cable.visible = before.visible and after.visible
	if not cable.visible:
		return
	cable.global_position = a
	cable.rotation = a.angle_to_point(b)
	cable.z_index = layer
	cable.modulate = sprites[index - 1].modulate.lerp(sprites[index].modulate, 0.5)
	cable.points = PackedVector2Array([Vector2.ZERO, Vector2(a.distance_to(b), 0.0)])


func _draw() -> void:
	if boss == null or boss.phase == boss.Phase.WAIT or boss.phase == boss.Phase.DONE:
		return
	for part in boss.parts:
		if not part.visible or not part.solid:
			continue
		var at := to_local(part.global_position)
		var footprint := Vector2(part.radius * 1.44, part.radius * 0.45)
		draw_rect(Rect2(at - Vector2(footprint.x / 2.0, -2.0), footprint), Color(0.09, 0.06, 0.07, 0.31))
	for i in range(1, brush_trail.size()):
		var from := to_local(brush_trail[i - 1])
		var to := to_local(brush_trail[i])
		var opacity := i / 5.0
		draw_line(from, to, Color(0.74, 0.36, 0.22, opacity * 0.52), 8.0)
		draw_line(from, to, Color(1.0, 0.80, 0.55, opacity * 0.85), 2.0)
