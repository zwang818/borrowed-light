extends RefCounted

const FX := preload("first_fight_fx.gd")
const REACH := 620.0
const HALF_ANGLE := deg_to_rad(68.0)
const PUSH_TIME := 0.69
const FUEL_TIME := 0.75
const BURN_TIME := 3.0
const CELL_STEP := 34.0
const FLOW_ROOT := 76.0

var patches: Array[Dictionary] = []


func begin(at: Vector2, axis: Vector2, zone: Array[PackedVector2Array]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(at.round()))
	var tiles: Array[Dictionary] = []
	for row in range(1, ceili(REACH / CELL_STEP) + 1):
		var along := row * CELL_STEP
		var width := ceili(minf(along * tan(HALF_ANGLE), REACH) / CELL_STEP)
		for column in range(-width, width + 1):
			var cross := (column + 0.38 * (row % 2)) * CELL_STEP + rng.randf_range(-10.0, 10.0)
			var travel := along + rng.randf_range(-12.0, 12.0)
			var center := at + axis * travel + axis.orthogonal() * cross
			if not _contains(zone, center):
				continue
			var radius := rng.randf_range(19.0, 31.0)
			var outline := PackedVector2Array()
			for k in 10:
				var spoke := Vector2.from_angle(k * TAU / 10.0)
				outline.append(center + spoke * radius * rng.randf_range(0.89, 1.09))
			var pieces: Array[PackedVector2Array] = []
			for floor in zone:
				pieces.append_array(Geometry2D.intersect_polygons(outline, floor))
			if not pieces.is_empty():
				tiles.append({"at": center, "bounds": Rect2(center - Vector2.ONE * radius * 1.1,
					Vector2.ONE * radius * 2.2), "pieces": pieces, "radius": radius,
					"arrival": minf(REACH, travel + rng.randf_range(-7.0, 7.0)), "phase": rng.randf_range(0.0, 2.5),
					"lit": -1.0, "expires": FUEL_TIME + BURN_TIME + rng.randf_range(-0.24, 0.24)})
	tiles.sort_custom(func(a: Dictionary, b: Dictionary): return a.arrival < b.arrival)
	patches.append({"at": at, "axis": axis, "zone": zone, "tiles": tiles, "age": 0.0,
		"next_lit": 0, "next_tick": 0.0, "streams": []})
	_light_tiles(patches[-1])
	_stream_footprints(patches[-1])


func front(age: float) -> float:
	return lerpf(38.0, REACH, smoothstep(0.0, PUSH_TIME, age))


func _light_tiles(patch: Dictionary) -> void:
	var limit := front(patch.age)
	while patch.next_lit < patch.tiles.size() and patch.tiles[patch.next_lit].arrival <= limit:
		patch.tiles[patch.next_lit].lit = patch.age
		patch.next_lit += 1


func advance(dt: float, room) -> void:
	var foot: Vector2 = room.runner.feet.global_position
	for i in range(patches.size() - 1, -1, -1):
		var patch := patches[i]
		patch.age += dt
		if patch.age > FUEL_TIME + BURN_TIME + 0.25:
			patches.remove_at(i)
			continue
		_light_tiles(patch)
		_stream_footprints(patch)
		if patch.age >= patch.next_tick and room.combat._inside(foot) and burning(patch, foot):
			patch.next_tick = patch.age + room.combat.burn_interval
			room.hero.apply_damage(room.combat.burn_damage)


func burning(patch: Dictionary, point: Vector2) -> bool:
	for stream in patch.streams:
		if _contains(stream.pieces, point):
			return true
	for i in patch.next_lit:
		var tile: Dictionary = patch.tiles[i]
		if patch.age < tile.expires and tile.bounds.has_point(point) and _contains(tile.pieces, point):
			return true
	return false


func _stream_footprints(patch: Dictionary) -> void:
	patch.streams.clear()
	var age: float = patch.age
	if age >= FUEL_TIME:
		return
	var axis: Vector2 = patch.axis
	var root: Vector2 = patch.at + axis * FLOW_ROOT
	var length := front(age)
	for branch in range(-3, 4):
		var angle := branch * 0.21 + sin(age * 18.0 + branch * 2.25) * 0.045
		var bearing := axis.rotated(angle)
		var end := length * (1.0 - absf(branch) * 0.065) + sin(age * 19.0 + branch) * 10.0
		var span := maxf(1.0, end - FLOW_ROOT)
		if span < 3.0:
			continue
		var side := bearing.orthogonal()
		var spread := minf(51.0, 6.0 + span * 0.16)
		var mid := root + bearing * span * 0.54
		var tip := root + bearing * span
		var tongue := PackedVector2Array([root - side * 9.0, mid - side * spread, tip - side * 6.0,
			tip + side * 6.0, mid + side * spread, root + side * 9.0])
		var pieces: Array[PackedVector2Array] = []
		for zone in patch.zone:
			pieces.append_array(Geometry2D.intersect_polygons(tongue, zone))
		if not pieces.is_empty():
			patch.streams.append({"root": root, "bearing": bearing, "span": span, "phase": branch + 3,
				"pieces": pieces})


func _contains(polygons: Array, point: Vector2) -> bool:
	for shape in polygons:
		if Geometry2D.is_point_in_polygon(point, shape):
			return true
	return false


func draw_floor(canvas: Node2D, assets, debug: bool) -> void:
	if patches.is_empty():
		return
	var clip: SpriteFrames = assets.emitter("ground")
	var world_to_canvas := canvas.global_transform.affine_inverse()
	for patch in patches:
		for i in patch.next_lit:
			var tile: Dictionary = patch.tiles[i]
			if patch.age >= tile.expires:
				continue
			var warm := 1.0 - smoothstep(tile.expires - 0.45, tile.expires, patch.age)
			var drawing: Dictionary = tile.get("drawing", {})
			if drawing.is_empty():
				drawing = _ground_drawing(tile, clip)
				tile.drawing = drawing
			for shape: PackedVector2Array in drawing.floor:
				var points := world_to_canvas * shape
				canvas.draw_colored_polygon(points, Color(0.97, 0.24, 0.055, warm * 0.17))
				if debug:
					var edge := points.duplicate()
					edge.append(edge[0])
					canvas.draw_polyline(edge, Color(1.0, 0.59, 0.23, 0.65), 1.0)
			var frame := FX.frame_at(clip, patch.age - tile.lit + tile.phase)
			var texture := clip.get_frame_texture(&"default", frame) as AtlasTexture
			var atlas_offset := texture.region.position / texture.atlas.get_size()
			var color := PackedColorArray([Color(1.0, 0.93, 0.77, warm)])
			for piece: Dictionary in drawing.sprite:
				var uv: PackedVector2Array = piece.uv.duplicate()
				for vertex_index in uv.size():
					uv[vertex_index] += atlas_offset
				canvas.draw_polygon(world_to_canvas * piece.world, color, uv, texture.atlas)


func _ground_drawing(tile: Dictionary, clip: SpriteFrames) -> Dictionary:
	# The crop stays on the same steel plate while atlas frames advance.
	var texture := clip.get_frame_texture(&"default", 0) as AtlasTexture
	var pivot: Vector2 = clip.get_meta("pivot")
	var size := texture.region.size
	var transform := Transform2D(0.0, Vector2(tile.radius / 41.0, tile.radius / 48.0), 0.0, tile.at)
	var inverse := transform.affine_inverse()
	var cell := transform * PackedVector2Array([-pivot, Vector2(size.x, 0) - pivot,
		size - pivot, Vector2(0, size.y) - pivot])
	var atlas_size := texture.atlas.get_size()
	var floor: Array[PackedVector2Array] = []
	var sprite: Array[Dictionary] = []
	for outline: PackedVector2Array in tile.pieces:
		if Geometry2D.triangulate_polygon(outline).is_empty():
			continue
		floor.append(outline)
		for piece in Geometry2D.intersect_polygons(cell, outline):
			if Geometry2D.triangulate_polygon(piece).is_empty():
				continue
			var uv := PackedVector2Array()
			for at in piece:
				uv.append((inverse * at + pivot) / atlas_size)
			sprite.append({"world": piece, "uv": uv})
	return {"floor": floor, "sprite": sprite}


func draw_stream(canvas: Node2D, assets) -> void:
	if patches.is_empty():
		return
	var patch := patches[-1]
	var age: float = patch.age
	var axis: Vector2 = patch.axis
	var floor: Vector2 = patch.at
	var length := front(age)
	var alpha := 1.0 - 0.22 * smoothstep(0.67, FUEL_TIME, age)
	var root := floor + axis * FLOW_ROOT
	for stream in patch.streams:
		var bearing: Vector2 = stream.bearing
		var span: float = stream.span
		var warm := Color(1.0, 0.76 + 0.06 * cos(stream.phase), 0.48, alpha)
		for shape: PackedVector2Array in stream.pieces:
			var points := canvas.global_transform.affine_inverse() * shape
			if not Geometry2D.triangulate_polygon(points).is_empty():
				canvas.draw_colored_polygon(points, Color(1.0, 0.29, 0.08, alpha * 0.095))
		FX.clipped(canvas, assets.emitter("jet"), age + 0.084 * stream.phase,
			Transform2D(bearing.angle(), Vector2(span / 140.0, 0.64 + span / 620.0), 0.0, stream.root),
			stream.pieces, warm)
		if span > 45.0:
			FX.clipped(canvas, assets.emitter("flame"), age + 0.12 * stream.phase,
				Transform2D(bearing.angle(), Vector2(span * 0.69 / 146.0, 0.59 + span / 920.0), 0.0,
					stream.root + bearing * span * 0.18), stream.pieces, Color(1.0, 0.60, 0.34, alpha * 0.82))
	for i in 22:
		var fraction := fposmod(age * (1.3 + 0.04 * i) + i * 0.618, 1.0)
		var bearing := axis.rotated(sin(i * 2.39) * 0.86)
		var at := root + bearing * length * fraction
		if fraction > 0.23 and _contains(patch.zone, at):
			canvas.draw_line(canvas.to_local(at), canvas.to_local(at + bearing * (3.0 + 8.0 * fraction)),
				Color(1.0, 0.69, 0.22, sin(PI * fraction) * 0.72), 1.7)


func draw_mouth(canvas: Node2D, assets, space, mouth: Vector2) -> void:
	if patches.is_empty():
		return
	var patch := patches[-1]
	var axis: Vector2 = patch.axis
	var landing: Vector2 = patch.at + axis * FLOW_ROOT
	var end: Vector2 = space.visible_point(mouth, landing)
	var distance := mouth.distance_to(end)
	if distance < 1.0:
		return
	# Ease around the vertical mouth-to-deck offset and meet the same root
	# as the floor tongues. This throat has its own mask while airborne.
	var control := minf(39.0, distance * 0.35)
	var a := mouth + axis * control
	var b := end - axis * control
	var extent := lerpf(0.25, 1.0, smoothstep(0.0, 0.12, patch.age))
	var samples := PackedVector2Array()
	var side_a := PackedVector2Array()
	var side_b := PackedVector2Array()
	var downrange := mouth.direction_to(end)
	for i in 10:
		var t := (float(i) / 9.0) * extent
		var u := 1.0 - t
		var at := u * u * u * mouth + 3.0 * u * u * t * a + 3.0 * u * t * t * b + t * t * t * end
		at = space.visible_point(mouth, at)
		if not samples.is_empty() and (at - samples[-1]).dot(downrange) < 0.1:
			break
		var width := lerpf(4.0, 24.0, t)
		var normal := downrange.orthogonal() * width
		samples.append(at)
		side_a.append(at + normal)
		side_b.append(at - normal)
	if samples.size() < 2:
		return
	side_b.reverse()
	side_a.append_array(side_b)
	var throat := side_a
	var bearing := mouth.direction_to(samples[-1])
	var length := mouth.distance_to(samples[-1])
	if length > 2.0:
		canvas.draw_colored_polygon(canvas.global_transform.affine_inverse() * throat, Color(1.0, 0.32, 0.07, 0.22))
		var ember := downrange.orthogonal()
		for bank: float in [-1.0, 1.0]:
			var edge_a := PackedVector2Array()
			var edge_b := PackedVector2Array()
			for i in samples.size():
				var gain := float(i) / float(samples.size() - 1)
				var flutter := sin(patch.age * 36.0 + gain * 7.0 + bank)
				var at: Vector2 = samples[i] + ember * bank * gain * (6.0 + flutter * 4.0)
				var width := lerpf(2.0, 11.0, gain) * (0.85 + flutter * 0.15)
				edge_a.append(canvas.to_local(at + ember * width))
				edge_b.append(canvas.to_local(at - ember * width))
			edge_b.reverse()
			edge_a.append_array(edge_b)
			canvas.draw_colored_polygon(edge_a, Color(1.0, 0.55, 0.17, 0.29))
		FX.clipped(canvas, assets.emitter("jet"), patch.age + 0.11,
			Transform2D(bearing.angle(), Vector2(length / 117.0, 0.61), 0.0, mouth), [throat])
	var core := samples[1].lerp(samples[mini(2, samples.size() - 1)], 0.55)
	var flare := axis.orthogonal()
	for i in 3:
		var half_width := 5.0 - i * 1.55
		var tip := mouth.lerp(core, 1.0 - i * 0.20)
		var shape := PackedVector2Array([mouth - flare * half_width, tip, mouth + flare * half_width])
		var color: Color = [Color(1.0, 0.51, 0.12, 0.85), Color(1.0, 0.80, 0.28), Color(1.0, 0.98, 0.82)][i]
		canvas.draw_colored_polygon(canvas.global_transform.affine_inverse() * shape, color)
