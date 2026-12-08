extends Node2D
## Collects intact pieces only after the docked row has passed their deck footprint.

signal intake_started(valve_id: int)
signal intake_completed(valve_id: int)

const VALVE_ATLAS := preload("art/valve_damage/valve2_damage_atlas.png")
const VALVE_FRAMES := preload("art/valve_damage/valve2_damage_atlas.json")
const SPARK := preload("art/stationary_barrage_fx/lock_break.tscn")
const VENT := preload("art/stationary_barrage_fx/hatch_vent.tscn")
const WIND := preload("art/second_encounter/suction/intake_wind.wav")
const LATCH := preload("res://assets/audio/mechanicals/01_connector_seat.wav")
const HATCH_AXIS := 3
const THROAT_OFFSET := Vector2(17.0, -14.0)
const REAR_EDGE := 39.0
const RECEIVE_DEPTH := 122.0
const RECEIVE_LATERAL := 155.0
const FRONT_REACH := 100.0
const FRONT_FEED_RANGE := 128.0
const GROUND_FEED_EXTENSION := 0.55
const WHEEL_ENTER := 0.30
const WHEEL_END := 0.84
const LATCH_TIME := 1.12
const INTAKE_TIME := 1.24
const WHEEL_OUTLINE := [
	Vector2(34, 96), Vector2(52, 94), Vector2(55, 97), Vector2(61, 100),
	Vector2(63, 109), Vector2(61, 119), Vector2(57, 126), Vector2(57, 133),
	Vector2(47, 135), Vector2(34, 132),
]
const SERVICE_PIPS := [
	Vector2(-12, -44), Vector2(-7, -35), Vector2(-2, -39), Vector2(-5, -36),
]
const THROAT_HOUSING := [
	Vector2(-16, -4), Vector2(-13, -10), Vector2(-6, -15), Vector2(0, -16),
	Vector2(7, -12), Vector2(12, -6), Vector2(14, 2), Vector2(10, 9),
	Vector2(4, 13), Vector2(-4, 12), Vector2(-11, 7),
]
const THROAT_CAVITY := [
	Vector2(-12, -3), Vector2(-7, -9), Vector2(-1, -11), Vector2(5, -9),
	Vector2(10, -4), Vector2(11, 1), Vector2(6, 8), Vector2(-2, 9), Vector2(-9, 5),
]

var _deck: Node2D
var _art: Node2D
var _pending: Dictionary[int, Dictionary] = {}
var _collected: Dictionary[int, bool] = {}
var _fragment_art: Array[Dictionary] = []
var _active_parts: Array[Dictionary] = []
var _active_id := -1
var _ground_feed := false
var _battle_age := 0.0
var _intake_age := 0.0
var _charged := false
var _lamp_age := 0.0
var _suction: AudioStreamPlayer2D
var _hatch := 0.0
var _flow := 0.0


func configure(deck: Node2D, art: Node2D) -> void:
	_deck = deck
	_art = art
	z_as_relative = false
	z_index = art.z_index + 3
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_physics_process(false)
	_cut_wreck_atlas()


func register_wreck(valve_id: int, at: Vector2) -> void:
	if valve_id == _active_id or _pending.has(valve_id) or _collected.has(valve_id):
		return
	var clear_x := INF
	var along := _deck.global_transform.x.normalized().abs()
	for fragment in _fragment_art:
		var world := at + Vector2(fragment.offset)
		var size: Vector2 = fragment.texture.get_size()
		clear_x = minf(clear_x, _deck.to_local(world).x - along.dot(size) * 0.5)
	var wreck_frames := int(VALVE_FRAMES.data.clips.hit_3_shatter.last) - int(VALVE_FRAMES.data.clips.hit_3_shatter.first) + 1
	_pending[valve_id] = {"at": at, "clear_x": clear_x, "ready": _battle_age + wreck_frames / float(VALVE_FRAMES.data.fps)}


func collecting() -> bool:
	return _active_id >= 0


func set_salvage_charge(charged: bool) -> void:
	if _charged == charged:
		return
	_charged = charged
	_lamp_age = 0.0
	set_physics_process(charged)
	queue_redraw()


func reset() -> void:
	_pending.clear()
	_collected.clear()
	_active_parts.clear()
	_active_id = -1
	_ground_feed = false
	_battle_age = 0.0
	_intake_age = 0.0
	_hatch = 0.0
	_flow = 0.0
	set_salvage_charge(false)
	_suction = null
	for child in get_children():
		if child is AudioStreamPlayer2D:
			child.stop()
		if child is CanvasItem:
			child.hide()
		child.queue_free()
	queue_redraw()


func advance(delta: float, allow_pickup: bool, allow_ground_feed := false) -> void:
	_battle_age += delta
	if not collecting() and allow_pickup and not _pending.is_empty():
		_find_pickup(allow_ground_feed)
	if collecting():
		_update_intake(delta)
	if collecting() or _charged:
		queue_redraw()


func _physics_process(delta: float) -> void:
	_lamp_age += delta
	queue_redraw()
	if _lamp_age >= 0.6:
		set_physics_process(false)


func _find_pickup(allow_ground_feed: bool) -> void:
	var row_x := _deck.to_local(_bank_world()).x
	var edge := row_x + REAR_EDGE
	var inlet_deck := _deck.to_local(_mouth_world())
	var selected := -1
	var nearest := INF
	var via_side := false
	for valve_id in _pending:
		var wreck := _pending[valve_id]
		var ground := _deck.to_local(wreck.at)
		if _battle_age < float(wreck.ready):
			continue
		var behind := float(wreck.clear_x) >= edge and ground.x <= edge + RECEIVE_DEPTH \
			and absf(inlet_deck.y - ground.y) <= RECEIVE_LATERAL
		var pickup := Vector2(row_x - FRONT_REACH, clampf(ground.y, -152.0, 152.0))
		var at_side := allow_ground_feed and ground.x < edge and ground.distance_to(pickup) <= FRONT_FEED_RANGE
		if not behind and not at_side:
			continue
		# Prefer the direct aft pickup when both paths are occupied.
		if not behind and selected >= 0 and not via_side:
			continue
		if behind and via_side:
			nearest = INF
		var distance := ground.distance_squared_to(inlet_deck if behind else pickup)
		if distance < nearest:
			selected = valve_id
			nearest = distance
			via_side = not behind
	if selected >= 0:
		_begin_intake(selected, via_side)


func _begin_intake(valve_id: int, via_side: bool) -> void:
	var at: Vector2 = _pending[valve_id].at
	_pending.erase(valve_id)
	_active_id = valve_id
	_ground_feed = via_side
	_intake_age = 0.0
	for fragment in _fragment_art:
		var sprite := Sprite2D.new()
		sprite.texture = fragment.texture
		sprite.z_as_relative = false
		sprite.z_index = _art.z_index - 1
		var world := at + Vector2(fragment.offset)
		sprite.position = to_local(world)
		add_child(sprite)
		var id := int(fragment.id)
		var enters := 0.14 + 0.035 * (id % 3)
		var ending := 0.69 if id == 1 else enters + 0.40
		if id == 0:
			enters = WHEEL_ENTER
			ending = WHEEL_END
		var route: Curve2D = _ground_route(world, _mouth_world()) if via_side else null
		_active_parts.append({"sprite": sprite, "world": world, "id": id, "enters": enters,
			"ending": ending + (GROUND_FEED_EXTENSION if via_side else 0.0), "route": route})
	_suction = _play_sound(WIND, -17.0)
	intake_started.emit(_active_id)


func _update_intake(delta: float) -> void:
	var previous := _intake_age
	_intake_age += delta
	var extension := GROUND_FEED_EXTENSION if _ground_feed else 0.0
	var wheel_end := WHEEL_END + extension
	var latch_time := LATCH_TIME + extension
	_hatch = smoothstep(0.0, 0.23, _intake_age) * (1.0 - smoothstep(wheel_end + 0.07, latch_time, _intake_age))
	_flow = smoothstep(0.07, 0.30, _intake_age) * (1.0 - smoothstep(wheel_end - 0.04, wheel_end + 0.16, _intake_age))
	var mouth := _mouth_world()
	if is_instance_valid(_suction):
		_suction.global_position = mouth
		_suction.volume_db = lerpf(-29.0, -15.0, _flow)
	var across := _deck.global_transform.y.normalized()
	for piece in _active_parts:
		var sprite: Sprite2D = piece.sprite
		if _intake_age <= float(piece.enters):
			continue
		var fraction := clampf(inverse_lerp(float(piece.enters), float(piece.ending), _intake_age), 0.0, 1.0)
		if fraction >= 1.0:
			sprite.hide()
			continue
		var id := int(piece.id)
		var flip := 1.0 if id % 2 == 0 else -1.0
		var arc := sin(fraction * PI)
		var world: Vector2 = piece.world
		sprite.z_index = _art.z_index + 2
		var route: Curve2D = piece.route
		if route != null:
			sprite.global_position = route.sample_baked(route.get_baked_length() * smoothstep(0.0, 1.0, fraction), true)
		else:
			sprite.global_position = world.lerp(mouth, pow(fraction, 1.66)) + across * (flip * arc * 8.0)
		sprite.global_position.y -= arc * (7.5 if id == 0 else 3.5)
		sprite.rotation = flip * fraction * (1.45 + float(id) * 0.18)
		sprite.scale = Vector2.ONE * lerpf(1.0, 0.18, smoothstep(0.52, 0.99, fraction))
		sprite.modulate.a = 1.0 - smoothstep(0.89, 1.0, fraction)
	if previous < wheel_end and _intake_age >= wheel_end:
		_show_effect(SPARK, 0.39, Color(0.88, 0.66, 0.45, 0.80))
		_collected[_active_id] = true
		intake_completed.emit(_active_id)
	if previous < latch_time and _intake_age >= latch_time:
		_play_sound(LATCH, -9.0)
		_show_effect(VENT, 0.49, Color(0.83, 0.78, 0.73, 0.63))
	if _intake_age >= INTAKE_TIME + extension:
		for piece in _active_parts:
			piece.sprite.queue_free()
		_active_parts.clear()
		if is_instance_valid(_suction):
			_suction.stop()
			_suction.queue_free()
		_suction = null
		_active_id = -1
		_ground_feed = false
		queue_redraw()


func _ground_route(at: Vector2, mouth: Vector2) -> Curve2D:
	var start := _deck.to_local(at)
	var inlet := _deck.to_local(mouth)
	var lane := -184.0 if start.y < 0.0 else 178.0
	var side := signf(lane - inlet.y)
	var behind := inlet.x + 64.0
	var x_axis := _deck.global_transform.x.normalized()
	var y_axis := _deck.global_transform.y.normalized()
	# Sweep the outer steel plates before turning in behind the moving bank.
	var path := Curve2D.new()
	path.add_point(at)
	path.add_point(_deck.to_global(Vector2(start.x + 18.0, lane)), -y_axis * side * 20.0, x_axis * 24.0)
	path.add_point(_deck.to_global(Vector2(behind, lane)), -x_axis * 22.0, -y_axis * side * 20.0)
	path.add_point(_deck.to_global(Vector2(behind, inlet.y)), y_axis * side * 22.0, -x_axis * 20.0)
	path.add_point(mouth)
	return path


func _bank_world() -> Vector2:
	var axis: PackedVector2Array = _art.docked_axis()
	return _art.to_global(axis[HATCH_AXIS])


func _mouth_world() -> Vector2:
	# Baked screen-space mount on the aft-facing dark red bank panel.
	return _bank_world() + THROAT_OFFSET


func _play_sound(clip: AudioStream, gain: float) -> AudioStreamPlayer2D:
	var sound := AudioStreamPlayer2D.new()
	sound.stream = clip
	sound.volume_db = gain
	sound.max_distance = 740.0
	sound.position = to_local(_mouth_world())
	add_child(sound)
	sound.finished.connect(sound.queue_free)
	sound.play()
	return sound


func _show_effect(clip: PackedScene, scale_factor: float, tint: Color) -> void:
	var effect := clip.instantiate() as PfxEffect
	effect.position = to_local(_mouth_world() + Vector2(4.0, -2.0))
	effect.rotation = _deck.global_rotation - 0.24
	effect.scale = Vector2.ONE * scale_factor
	effect.modulate = tint
	effect.light = 0.28
	effect.show_actor = false
	effect.finished.connect(effect.queue_free)
	add_child(effect)


func _cut_wreck_atlas() -> void:
	var metadata: Dictionary = VALVE_FRAMES.data
	var cell := Vector2i(int(metadata.cell[0]), int(metadata.cell[1]))
	var columns := int(metadata.columns)
	var frame := int(metadata.clips.wreck.first)
	var sheet := VALVE_ATLAS.get_image()
	if sheet.is_compressed():
		sheet.decompress()
	var source := sheet.get_region(Rect2i(Vector2i(frame % columns, floori(float(frame) / columns)) * cell, cell))
	source.convert(Image.FORMAT_RGBA8)
	var pivot := Vector2(float(metadata.pivot[0]), float(metadata.pivot[1]))
	var tiles: Array[Image] = []
	for slot in 6:
		tiles.append(Image.create_empty(cell.x, cell.y, false, Image.FORMAT_RGBA8))
	var wheel := PackedVector2Array(WHEEL_OUTLINE)
	for y in cell.y:
		for x in cell.x:
			var color := source.get_pixel(x, y)
			if color.a == 0.0:
				continue
			var slot := 1
			if Geometry2D.is_point_in_polygon(Vector2(x, y), wheel):
				slot = 0
			elif y < 72:
				slot = 2
			elif x >= 115:
				slot = 3
			elif x >= 102 and y >= 118:
				slot = 4
			elif y >= 120:
				slot = 5
			tiles[slot].set_pixel(x, y, color)
	for slot in tiles.size():
		var bounds := tiles[slot].get_used_rect()
		if bounds.has_area():
			var texture := ImageTexture.create_from_image(tiles[slot].get_region(bounds))
			var offset := Vector2(bounds.position) + Vector2(bounds.size) * 0.5 - pivot
			_fragment_art.append({"id": slot, "texture": texture, "offset": offset})


func _draw() -> void:
	if not is_instance_valid(_art) or not _art.is_visible_in_tree():
		return
	if _charged:
		_draw_service_lamps()
	if not collecting():
		return
	var socket := to_local(_mouth_world())
	if _flow > 0.001:
		_draw_air(socket)
		if _ground_feed:
			_draw_floor_air()
	draw_set_transform(socket.round())
	_draw_hatch()
	draw_set_transform(Vector2.ZERO)


func _draw_air(mouth: Vector2) -> void:
	var aft := _deck.global_transform.x.normalized()
	var across := _deck.global_transform.y.normalized()
	for index in 17:
		var phase := fposmod(_intake_age * (0.96 + float(index % 4) * 0.10) + float(index) * 0.374, 1.0)
		var fan := float(index % 6) - 2.5
		var reach := 43.0 + float(index % 4) * 9.0
		var sway := sin(phase * TAU + float(index) * 1.7) * 3.5
		var far := mouth + aft * reach + across * (fan * 7.1 + sway)
		var bend := mouth + aft * (reach * 0.33) + across * (fan * 1.9 - 7.5)
		var at := far.lerp(bend, phase).lerp(bend.lerp(mouth, phase), phase)
		var dust := Color(0.68, 0.61, 0.55, _flow * sin(phase * PI) * 0.56)
		draw_rect(Rect2(at.floor(), Vector2(2.0 if index % 3 else 1.0, 1.0)), dust)


func _draw_floor_air() -> void:
	var route: Curve2D = _active_parts[0].route
	var length := route.get_baked_length()
	for index in 12:
		var phase := fposmod(_intake_age * 1.9 + float(index) * 0.368, 1.0)
		var at := to_local(route.sample_baked(phase * length, true))
		var dust := Color(0.68, 0.58, 0.48, sin(phase * PI) * _flow * 0.35)
		draw_rect(Rect2(at.floor(), Vector2(2.0, 1.0)), dust)


func _draw_service_lamps() -> void:
	var axis: PackedVector2Array = _art.docked_axis()
	for index in range(HATCH_AXIS, -1, -1):
		var age := _lamp_age - float(HATCH_AXIS - index) * 0.105
		if age < 0.0:
			continue
		var warmth := 0.66 + 0.34 * sin(PI * clampf(age / 0.24, 0.0, 1.0))
		var at := (to_local(_art.to_global(axis[index])) + Vector2(SERVICE_PIPS[index])).round()
		draw_rect(Rect2(at - Vector2.ONE, Vector2(7.0, 4.0)), Color(0.97, 0.49, 0.19, 0.26 * warmth))
		draw_rect(Rect2(at, Vector2(5.0, 2.0)), Color(0.91, 0.58, 0.29, warmth))
		draw_rect(Rect2(at + Vector2(2.0, 0.0), Vector2(2.0, 1.0)), Color(1.0, 0.82, 0.53, warmth))


func _draw_hatch() -> void:
	draw_colored_polygon(PackedVector2Array(THROAT_HOUSING), Color("#503331"))
	draw_polyline(PackedVector2Array([
		Vector2(-14, -6), Vector2(-9, -11), Vector2(-2, -14), Vector2(3, -13),
	]), Color("#625c5c"), 1.5)
	draw_polyline(PackedVector2Array([
		Vector2(12, -4), Vector2(13, 2), Vector2(9, 8), Vector2(4, 12), Vector2(-4, 11),
	]), Color("#1d191c"), 1.75)
	draw_colored_polygon(PackedVector2Array(THROAT_CAVITY), Color("#181518"))
	if _hatch > 0.27:
		draw_polyline(PackedVector2Array([
			Vector2(9, 1), Vector2(6, 5), Vector2(0, 7), Vector2(-3, 6),
		]), Color(0.55, 0.35, 0.23, 0.57 + 0.27 * _flow), 1.15)
	var upper := Vector2(-0.8, -4.7) * _hatch
	var lower := Vector2(1.4, 4.8) * _hatch
	draw_colored_polygon(PackedVector2Array([
		Vector2(-12, -4), Vector2(-7, -10), Vector2(-1, -12), Vector2(5, -10),
		Vector2(10, -5), Vector2(9, -2) + upper, Vector2(1, 1) + upper, Vector2(-10, 4) + upper,
	]), Color("#4f413f"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(-10, 4) + lower, Vector2(1, 1) + lower, Vector2(9, -2) + lower,
		Vector2(11, 4), Vector2(6, 9), Vector2(-2, 11), Vector2(-9, 10),
	]), Color("#493331"))
	draw_polyline(PackedVector2Array([
		Vector2(-9, 3) + upper, Vector2(1, 0) + upper, Vector2(9, -3) + upper,
	]), Color("#83553c"), 1.25)
	draw_polyline(PackedVector2Array([
		Vector2(-6, 5) + lower, Vector2(0, 3) + lower, Vector2(6, 1) + lower,
	]), Color("#635251"), 1.0)
	draw_rect(Rect2(-10, -8, 1, 2), Color("#938385"))
	draw_rect(Rect2(-4, -12, 2, 1), Color("#888081"))
	draw_rect(Rect2(6, -9, 1, 1), Color("#a27c55"))
	draw_rect(Rect2(8, 4, 2, 1), Color("#83553c"))
