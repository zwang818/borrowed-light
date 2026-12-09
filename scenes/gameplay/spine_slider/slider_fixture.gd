extends Node2D

signal docked
signal rail_finished

enum Stage { PATROL, EXPOSED, DROPPING, RAIL, RELEASE, FLOOR, SEATING, DOCKED }

const CUBE_TEXTURE := preload("res://assets/sprites/interactables/spine_maintenance_cube.png")
const SOCKET := preload("socket_art.gd")
const TARGET := preload("guide_target.gd")
const LATCH := preload("res://assets/audio/mechanicals/08_duct_latch.wav")
const POWER := preload("res://assets/audio/mechanicals/06_terminal_power.wav")
const SEAT := preload("res://assets/audio/mechanicals/01_connector_seat.wav")
const RAIL_END := -34.0
const ROUTE_SCALE := 1.20
const RAIL_COLUMNS := [0.0, 60.0 * ROUTE_SCALE, 124.0 * ROUTE_SCALE]
const RAIL_ROWS := [0.0, 42.0 * ROUTE_SCALE, 92.0 * ROUTE_SCALE]
const DEMONSTRATION_ROUTE: Array[int] = [0, 1, 2, 5, 4, 7, 6, 3, 0]
const INSPECTION_JUNCTION := 4
const SOCKET_SCALE := 1.27
const SOCKET_CENTER := Vector2(224, RAIL_END)
const DOCK_MOUTH := SOCKET_CENTER + Vector2(-40 * SOCKET_SCALE, 0)
const RELEASE_OFFSET := Vector2(0, 32)
const PUSH_SPEED := 78.0
const BLOCK_HALF_SIZE := 13.5
const RAIL_CONTACT_RADIUS := 12.0
const PUSH_ALIGNMENT := 0.52
const JUNCTION_TURN_DISTANCE := 4.0
const APPROACH_ALIGN_SPEED := 145.0
const DIM := Color("765444")
const LIT := Color("ffbe69")

var stage := Stage.PATROL
var guide: CharacterBody2D
var player: CharacterBody2D
var block: CharacterBody2D
var target: StaticBody2D
var model: Sprite2D
var socket: SOCKET
var audio: AudioStreamPlayer2D
var clock := 0.0
var lit_rails: Dictionary[Vector2i, bool] = {}
var inlay: Node2D
var ground_index := 0
var hatch_panels: Node2D
var rail_points := PackedVector2Array()
var rails: Array[Vector2i] = []
var current_rail_point := 0
var next_rail_point := -1
var matched_steps := 0
var off_route := false
var seating_start := Vector2.ZERO
var socket_light := 0.0
var ritual_glow: Node2D

func configure(unit: CharacterBody2D, hero: CharacterBody2D, origin: Vector2, forward: Vector2) -> void:
	guide = unit
	player = hero
	global_position = origin
	global_rotation = forward.angle()
	for row in RAIL_ROWS.size():
		for column in RAIL_COLUMNS.size():
			var point := rail_points.size()
			rail_points.append(Vector2(RAIL_COLUMNS[column], RAIL_ROWS[row]))
			if column + 1 < RAIL_COLUMNS.size():
				rails.append(Vector2i(point, point + 1))
			if row + 1 < RAIL_ROWS.size():
				rails.append(Vector2i(point, point + RAIL_COLUMNS.size()))
	var demonstration := PackedVector2Array()
	for step in DEMONSTRATION_ROUTE.size() - 1:
		demonstration.append(to_global(rail_points[DEMONSTRATION_ROUTE[step]]))
	guide.configure_loop(demonstration, DEMONSTRATION_ROUTE.find(INSPECTION_JUNCTION))
	socket = SOCKET.new()
	socket.position = SOCKET_CENTER
	socket.scale = Vector2.ONE * SOCKET_SCALE
	socket.z_index = 2
	add_child(socket)
	ritual_glow = Node2D.new()
	ritual_glow.position = SOCKET_CENTER
	ritual_glow.scale = Vector2.ONE * SOCKET_SCALE
	ritual_glow.z_index = 4
	add_child(ritual_glow)
	ritual_glow.draw.connect(_draw_ritual_glow)
	inlay = Node2D.new()
	inlay.position = SOCKET_CENTER
	inlay.rotation = -global_rotation
	inlay.z_index = 4
	add_child(inlay)
	inlay.draw.connect(_draw_inlay)
	block = CharacterBody2D.new()
	block.collision_mask = 1
	block.collision_layer = 0
	block.z_index = 3
	add_child(block)
	add_shape(block, Vector2.ONE * (2.0 * BLOCK_HALF_SIZE))
	model = Sprite2D.new()
	model.texture = CUBE_TEXTURE
	model.scale = Vector2.ONE * 0.35
	model.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	block.add_child(model)
	model.rotation = -global_rotation
	target = TARGET.new()
	target.collision_layer = 0
	target.collision_mask = 0
	add_child(target)
	add_shape(target, Vector2(36, 34))
	hatch_panels = Node2D.new()
	hatch_panels.z_index = 4
	target.add_child(hatch_panels)
	for side in [-1, 1]:
		var plate := Polygon2D.new()
		plate.color = Color("a15e54")
		plate.polygon = PackedVector2Array([
			Vector2(side * 6, -18), Vector2(side * 15, -23),
			Vector2(side * 20, -18), Vector2(side * 15, -11),
			Vector2(side * 7, -12),
		])
		hatch_panels.add_child(plate)
	target.destroyed.connect(_drop_module)
	audio = AudioStreamPlayer2D.new()
	add_child(audio)
	reset(false)

func add_shape(body: CollisionObject2D, size: Vector2) -> void:
	var collision := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = size
	collision.shape = rectangle
	body.add_child(collision)

func reset(completed: bool) -> void:
	stage = Stage.DOCKED if completed else Stage.PATROL
	ground_index = 0
	lit_rails.clear()
	if completed:
		for step in range(1, DEMONSTRATION_ROUTE.size()):
			lit_rails[_rail_between(DEMONSTRATION_ROUTE[step - 1], DEMONSTRATION_ROUTE[step])] = true
	current_rail_point = 0
	next_rail_point = -1
	matched_steps = 0
	off_route = false
	socket_light = 1.0 if completed else 0.0
	queue_redraw()
	clock = 1.0 if completed else 0.0
	target.collision_layer = 0
	target.durability = 2
	hatch_panels.hide()
	block.collision_layer = 0
	block.position = SOCKET_CENTER if completed else Vector2.ZERO
	model.visible = completed
	_seat_faces(1.0 if completed else 0.0)
	guide.visible = not completed
	guide.restore_loop(0.0)
	guide.set_physics_process(false)
	_update_lamps()
	ritual_glow.queue_redraw()

func _physics_process(delta: float) -> void:
	if stage == Stage.PATROL:
		var watching: bool = player.controls_enabled and not player.is_dead \
			and player.global_position.distance_to(global_position) <= 205.0
		guide.set_physics_process(watching)
		if not watching:
			return
	clock += delta
	match stage:
		Stage.PATROL:
			if clock >= guide.loop_duration:
				_expose_module()
		Stage.DROPPING:
			model.position = Vector2(0, -20).lerp(Vector2.ZERO, clampf(clock / 0.24, 0, 1))
			if clock >= 0.24:
				stage = Stage.RAIL
				block.collision_layer = 1
				_play(LATCH)
		Stage.SEATING:
			var insertion := smoothstep(0.0, 0.34, clock)
			var sink := smoothstep(0.27, 0.96, clock)
			block.position = seating_start.lerp(SOCKET_CENTER, insertion)
			_seat_faces(sink)
			if clock >= 0.96:
				stage = Stage.DOCKED
				clock = 0.0
				_play(SEAT)
				docked.emit()
		Stage.DOCKED:
			if socket_light < 1.0:
				socket_light = move_toward(socket_light, 1.0, delta * 2.0)
				_update_lamps()
				ritual_glow.queue_redraw()
				inlay.queue_redraw()
				queue_redraw()

func _seat_faces(depth: float) -> void:
	model.position = Vector2(0, depth * 17.0).rotated(-global_rotation)
	model.modulate.a = 1.0 - depth * 0.18
	inlay.queue_redraw()

func _expose_module() -> void:
	stage = Stage.EXPOSED
	guide.restore_loop(0.0)
	guide.set_physics_process(false)
	target.collision_layer = 4
	hatch_panels.show()
	for index in hatch_panels.get_child_count():
		var panel := hatch_panels.get_child(index) as Node2D
		panel.position = Vector2.ZERO
		create_tween().tween_property(panel, "position:x", -13.0 if index == 0 else 13.0, 0.24)
	model.position.y = -20
	model.show()
	_play(LATCH)
	queue_redraw()

func _drop_module() -> void:
	stage = Stage.DROPPING
	clock = 0.0
	target.set_deferred("collision_layer", 0)
	guide.hide()
	hatch_panels.hide()
	_play(SEAT)
	queue_redraw()

func push_from(motion: Vector2, delta: float) -> void:
	var intent := motion.rotated(-global_rotation)
	if stage == Stage.RAIL:
		_push_along_rail(intent, delta)
		return
	if stage != Stage.FLOOR:
		return
	var contact_direction := Vector2.ZERO
	for index in player.get_slide_collision_count():
		var contact := player.get_slide_collision(index)
		if contact.get_collider() == block:
			contact_direction = -contact.get_normal().rotated(-global_rotation)
			break
	if intent.dot(contact_direction) < 0.35:
		return
	var next := block.position + contact_direction * (PUSH_SPEED * delta)
	var near_mouth := absf(block.position.y - RAIL_END) < 14.0 and block.position.x > DOCK_MOUTH.x - 4.0
	if near_mouth and contact_direction.x > 0.45 and intent.x > 0.52:
		next.x = minf(next.x, SOCKET_CENTER.x - 18.0)
		next.y = move_toward(block.position.y, RAIL_END, PUSH_SPEED * delta)
	else:
		next = next.clamp(Vector2(-36, RAIL_END - 6), Vector2(SOCKET_CENTER.x - 18.0, 12))
	_move_slide(next - block.position)
	if near_mouth and block.position.distance_to(SOCKET_CENTER - Vector2(18, 0)) < 1.6:
		stage = Stage.SEATING
		clock = 0.0
		seating_start = block.position

func _push_along_rail(intent: Vector2, delta: float) -> void:
	var junction := rail_points[current_rail_point]
	var destination_point := next_rail_point
	if block.position.distance_squared_to(junction) <= JUNCTION_TURN_DISTANCE * JUNCTION_TURN_DISTANCE:
		var chosen := _choose_rail_point(intent)
		if chosen != -1:
			destination_point = chosen
	if destination_point == -1:
		return
	var axis := junction.direction_to(rail_points[destination_point])
	var alignment := intent.dot(axis)
	if alignment <= -PUSH_ALIGNMENT:
		destination_point = current_rail_point
		axis = -axis
	elif alignment < PUSH_ALIGNMENT:
		return
	if not _approach_rail_push(axis, intent, delta):
		return
	if destination_point != current_rail_point and destination_point != next_rail_point:
		# A small overshoot from the previous push still belongs to this junction.
		block.position = junction
		next_rail_point = destination_point
	var destination := rail_points[destination_point]
	_move_slide(block.position.move_toward(destination, delta * PUSH_SPEED) - block.position)
	if block.position.distance_to(destination) > 0.35:
		return
	block.position = destination
	next_rail_point = -1
	if destination_point != current_rail_point:
		_record_rail_step(destination_point)

func _record_rail_step(destination: int) -> void:
	var rail := _rail_between(current_rail_point, destination)
	if not lit_rails.has(rail):
		lit_rails[rail] = true
		_play(LATCH)
		queue_redraw()
	current_rail_point = destination
	if not off_route:
		off_route = destination != DEMONSTRATION_ROUTE[matched_steps + 1]
		if not off_route:
			matched_steps += 1
	if destination != DEMONSTRATION_ROUTE[0]:
		return
	if not off_route and matched_steps == DEMONSTRATION_ROUTE.size() - 1:
		stage = Stage.RELEASE
		rail_finished.emit()
	else:
		matched_steps = 0
		off_route = false
		lit_rails.clear()
		queue_redraw()

func _rail_between(from: int, to: int) -> Vector2i:
	return Vector2i(mini(from, to), maxi(from, to))

func _approach_rail_push(axis: Vector2, intent: Vector2, delta: float) -> bool:
	var offset := block.position - to_local(player.global_position)
	var behind := offset.dot(axis)
	if behind < 7.0:
		return false
	var across := axis.orthogonal()
	var lateral := offset.dot(across)
	var approach_reach := 88.0 if next_rail_point == -1 else 36.0
	# Help a committed approach from behind, even when the cube's corner is missed.
	if behind <= approach_reach and absf(lateral) <= behind * 0.9 \
			and intent.dot(axis) >= 0.8 and intent.dot(offset.normalized()) >= 0.65:
		var target := clampf(lateral, -6.0, 6.0)
		var nudge := clampf(lateral - target, -APPROACH_ALIGN_SPEED * delta, APPROACH_ALIGN_SPEED * delta)
		if not is_zero_approx(nudge):
			player.move_and_collide((across * nudge).rotated(global_rotation))
			offset = block.position - to_local(player.global_position)
	var gap := (offset.abs() - Vector2.ONE * BLOCK_HALF_SIZE).max(Vector2.ZERO)
	return gap.length_squared() <= RAIL_CONTACT_RADIUS * RAIL_CONTACT_RADIUS

func _choose_rail_point(intent: Vector2) -> int:
	var best_point := -1
	var best_score := PUSH_ALIGNMENT
	for rail in rails:
		var neighbor := _other_endpoint(rail, current_rail_point)
		if neighbor == -1:
			continue
		var axis := rail_points[current_rail_point].direction_to(rail_points[neighbor])
		var score := axis.dot(intent)
		if score > best_score:
			best_point = neighbor
			best_score = score
	return best_point

func _other_endpoint(rail: Vector2i, point: int) -> int:
	if rail.x == point:
		return rail.y
	if rail.y == point:
		return rail.x
	return -1

func release_cube() -> void:
	if stage != Stage.RELEASE:
		return
	stage = Stage.FLOOR
	_play(LATCH)
	queue_redraw()

func _move_slide(offset: Vector2) -> void:
	block.move_and_collide(offset.rotated(global_rotation))

func power_on() -> void:
	_play(POWER)

func _play(stream: AudioStream) -> void:
	audio.stream = stream
	audio.play()

func _update_lamps() -> void:
	socket.set_charge(socket_light)

func _draw_inlay() -> void:
	if stage != Stage.DOCKED:
		return
	var color := Color(0.79, 1.0, 0.89, socket_light)
	for side in [-1.0, 1.0]:
		var seam := PackedVector2Array([
			Vector2(0, 0), Vector2(side * 8, -4), Vector2(side * 18, -4),
			Vector2(side * 25, -8), Vector2(side * 30, -8),
		])
		inlay.draw_polyline(seam, Color(0.43, 1.0, 0.75, socket_light * 0.24), 5.0, true)
		inlay.draw_polyline(seam, color, 1.4, true)
		inlay.draw_circle(seam[-1], 2.0, color)
	inlay.draw_circle(Vector2.ZERO, 3.2, color)

func _draw_ritual_glow() -> void:
	if socket_light <= 0.0:
		return
	var fade := minf(socket_light * 2.0, 1.0)
	var rise := 10.0 + socket_light * 31.0
	var lens := PackedVector2Array([
		Vector2(-7, 1), Vector2(-11, -rise), Vector2(11, -rise), Vector2(7, 1),
	])
	ritual_glow.draw_colored_polygon(lens, Color(1.0, 0.79, 0.48, fade * 0.16))
	ritual_glow.draw_line(Vector2(0, -8), Vector2(0, -rise - 4), Color(1.0, 0.91, 0.69, fade * 0.68), 1.5)
	var crest := Vector2(0, -rise - 3)
	ritual_glow.draw_polyline(PackedVector2Array([
		crest + Vector2(-5, 0), crest + Vector2(0, -5), crest + Vector2(5, 0),
		crest + Vector2(0, 5), crest + Vector2(-5, 0)
	]), Color(1.0, 0.90, 0.67, fade * 0.82), 1.2)

func _draw() -> void:
	for rail in rails:
		_draw_rail_section(rail_points[rail.x], rail_points[rail.y], lit_rails.has(rail))
	for point in rail_points.size():
		_draw_junction(point)
	if stage == Stage.EXPOSED:
		draw_arc(Vector2.ZERO, 24.0, 0.0, TAU, 36, Color("f7dfa3"), 2.0)
	if stage >= Stage.FLOOR:
		for distance in [18, 30]:
			var foot := Vector2(0, -distance)
			draw_polyline(PackedVector2Array([foot + Vector2(-4, 4), foot, foot + Vector2(4, 4)]), Color("e4ceaf"), 1.5)
	if socket_light > 0.0:
		for radius in [30.0, 36.0, 44.0]:
			draw_arc(SOCKET_CENTER, radius, 0, TAU, 36, Color(1, 0.84, 0.56, socket_light * 0.46), 1.3)

func _draw_junction(point: int) -> void:
	var center := rail_points[point]
	var plate := Rect2(center - Vector2(12, 12), Vector2(24, 24))
	draw_rect(Rect2(plate.position + Vector2(2, 4), plate.size), Color("462730"))
	draw_rect(plate, Color("ac6241"))
	draw_rect(plate, Color("e5a776"), false, 1.1)
	for rail in rails:
		var neighbor := _other_endpoint(rail, point)
		if neighbor != -1:
			var tip := center.move_toward(rail_points[neighbor], 12.0)
			draw_line(center, tip, Color("314d4c"), 7.0)
			draw_line(center, tip, Color("aefbe4" if lit_rails.has(rail) else "527e79"), 2.0)
	for corner in [Vector2(-8, -8), Vector2(8, -8), Vector2(-8, 8), Vector2(8, 8)]:
		_draw_rail_bolt(center + corner)

func _draw_rail_section(start: Vector2, end: Vector2, lit: bool) -> void:
	var axis := start.direction_to(end)
	var across := axis.orthogonal()
	var depth := Vector2(2, 5)
	draw_line(start + depth, end + depth, Color("29202a"), 27, true)
	draw_line(start + depth * 0.55, end + depth * 0.55, Color("5f302b"), 25, true)
	draw_line(start, end, Color("bb6d47"), 23, true)
	draw_line(start, end, Color("402e31"), 17, true)
	draw_line(start, end, Color("416e70" if not lit else "468b83"), 13, true)
	draw_line(start - across * 3, end - across * 3, Color("659c92" if not lit else "a9fbe4"), 4, true)
	for side in [-1, 1]:
		var edge: Vector2 = across * side * 10.0
		draw_line(start + edge, end + edge, Color("edaa73" if side == -1 else "cf8a5a"), 1.6, true)
	for distance in range(5, int(start.distance_to(end)), 4):
		var notch := start + axis * distance
		draw_line(notch - across * 5, notch + across * 5,
			Color(0.75, 0.97, 0.87, 0.39 if lit else 0.17), 1.0, true)
	if lit:
		draw_line(start, end, Color(0.50, 1.0, 0.82, 0.24), 11, true)
		draw_line(start, end, Color("b8ffe5"), 2.0, true)

func _draw_rail_bolt(at: Vector2) -> void:
	draw_circle(at + Vector2(0.6, 1.0), 2.4, Color("503039"))
	draw_circle(at, 1.8, Color("e0a575"))
	draw_line(at + Vector2(-0.9, 0), at + Vector2(0.9, 0.3), Color("704432"), 0.8, true)
