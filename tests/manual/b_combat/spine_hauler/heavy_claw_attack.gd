extends Node2D
## Validate each baked pose's tooth and palm sweeps before presenting it.

const ART := "res://tests/manual/b_combat/spine_hauler/art/second_encounter/claw/"
const DIRECTIONS := preload("art/second_encounter/claw/directions.json")
const HULL_OUTLINES := preload("art/second_encounter/claw/body_collision.json")
const SHELL := preload("shell.gd")
const WINDUP := preload("art/second_encounter/claw/windup.wav")
const IMPACT := preload("art/second_encounter/claw/impact.wav")
const DRAG := preload("art/second_encounter/claw/drag.wav")
const WALL_IMPACT := preload("res://tests/manual/b_combat/audio/enemy_hit.wav")
const CHIPS := preload("res://bracket_pulse_fx/particles.gd")
const TOOTH_RADIUS := 3.5
const PALM_RADIUS := 5.0
const PALM_RECESS := 8.0
const PLAYER_HIT_HEIGHT := 28.0
const RECOIL_HOLD := 0.085
const REVERSE_FPS := 34.0
const RESIDUE_SECONDS := 1.30
const MAX_BRACE_TRAVEL := 216.0
const BRACE_RADIUS := 19.0
# Tail, middle and head in each direction's recovered pose on the full canvas.
const RECOVERED_HULL := {
	"E": [Vector2(353, 147), Vector2(451, 117), Vector2(551, 107)],
	"SE": [Vector2(355, 81), Vector2(455, 90), Vector2(532, 145)],
	"S": [Vector2(376, 38), Vector2(456, 72), Vector2(483, 151)],
	"SW": [Vector2(414, 42), Vector2(498, 83), Vector2(448, 148)],
	"W": [Vector2(599, 188), Vector2(530, 125), Vector2(432, 106)],
	"NW": [Vector2(512, 213), Vector2(503, 116), Vector2(452, 66)],
	"N": [Vector2(457, 216), Vector2(478, 119), Vector2(497, 70)],
	"NE": [Vector2(389, 198), Vector2(452, 126), Vector2(538, 76)],
}

signal frame_shown(number: int)
signal ground_contact(point: Vector2, collider: Object)
signal wall_contact(point: Vector2, collider: Object)

class AnimatedShell extends AnimatableBody2D:
	var fight
	var solid := true

	func apply_damage(amount: int) -> void:
		receive_scatter_hit(amount, 0)

	func receive_scatter_hit(amount: int, burst: int) -> void:
		fight.hit_shell(self, amount, burst)

@export var debug_tooth_points := false

var room
var fight
var body := Sprite2D.new()
var scars := Sprite2D.new()
var sparks := Sprite2D.new()
var tracks := Node2D.new()
var marks := Node2D.new()
var copper: GPUParticles2D
var hit_sparks: GPUParticles2D
var hurtbox := AnimatedShell.new()
var hurt_shapes: Array[CollisionPolygon2D] = []
var probe := CircleShape2D.new()
var query := PhysicsShapeQueryParameters2D.new()
var frame := 0
var elapsed := 0.0
var started_at := 0
var clip := "E"
var first_target := Vector2.ZERO
var previous_feet := Vector2.ZERO
var pose_feet := Vector2.ZERO
var landing := Vector2.INF
var visual_tip := Vector2.INF
var blocked_by: Object
var block_point := Vector2.INF
var hits: Dictionary = {}
var last_hit_tooth := -1
var last_hit_point := Vector2.INF
var contacts := 0
var wall_impacts := 0
var locked := false
var blocked := false
var stopped_frame := 0
var recoil_time := 0.0
var bake_age := 0.0
var scratches: Array[PackedVector2Array] = []
var sector_axis := Vector2.RIGHT
var world_origin := Vector2.ZERO
var brace_target := Vector2.ZERO
var recovery_shift := Vector2.ZERO
var lock_frame := 0
var strike_frame := 0
var contact_frame := 0
var drag_frame := 0
var drag_end_frame := 0
var end_frame := 0
var tick := 0.05
var cell_size := Vector2.ZERO
var columns := 0
var cell_origin := Vector2.ZERO
var anchor := Vector2.ZERO


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var atlas: Dictionary = DIRECTIONS.data.atlas
	cell_size = Vector2(atlas.frame_size[0], atlas.frame_size[1])
	columns = int(atlas.columns)
	cell_origin = Vector2(atlas.cell_top_left_relative_to_anchor[0], atlas.cell_top_left_relative_to_anchor[1])
	var pivot: Array = DIRECTIONS.data.entry_anchor_on_640x360
	anchor = Vector2(pivot[0], pivot[1])
	var events: Dictionary = DIRECTIONS.data.events
	lock_frame = int(events.aim_pose)
	strike_frame = int(events.downswing)
	contact_frame = int(events.deck_hit)
	drag_frame = int(events.rake[0])
	drag_end_frame = int(events.rake[1])
	end_frame = int(events.ready)
	tick = 1.0 / float(DIRECTIONS.data.fps)
	for sprite: Sprite2D in [scars, body, sparks]:
		sprite.centered = false
		sprite.region_enabled = true
		sprite.region_filter_clip_enabled = true
		sprite.z_as_relative = false
		sprite.position = cell_origin
		add_child(sprite)
	scars.z_index = 6
	scars.top_level = true
	body.z_index = 8
	sparks.z_index = 11
	sparks.top_level = true
	tracks.z_as_relative = false
	tracks.z_index = 7
	tracks.top_level = true
	tracks.draw.connect(_draw_scratches)
	add_child(tracks)
	marks.z_as_relative = false
	marks.z_index = 12
	marks.draw.connect(_draw_tooth_marks)
	add_child(marks)
	hurtbox.sync_to_physics = false
	hurtbox.position = -anchor
	hurtbox.collision_layer = 0
	hurtbox.collision_mask = 0
	add_child(hurtbox)
	query.shape = probe
	query.collision_mask = 1
	copper = CHIPS.make(15, 0.29, Vector2.RIGHT, 37.0, 146.0, CHIPS.COPPER, 520, true, 69.0)
	copper.z_as_relative = false
	copper.z_index = 11
	copper.top_level = true
	add_child(copper)
	hit_sparks = CHIPS.make(5, 0.16, Vector2.RIGHT, 44.0, 84.0, CHIPS.COPPER, 520, true, 32.0)
	hit_sparks.z_as_relative = false
	hit_sparks.z_index = 11
	hit_sparks.top_level = true
	add_child(hit_sparks)
	hide()


func begin(owner_room, controller) -> void:
	room = owner_room
	fight = controller
	hurtbox.fight = controller
	var source: Transform2D = room.entry.reference_canvas_transform()
	var size := source.get_scale().abs()
	# The clip directions are screen XY, independently of the deck parent's rotation.
	global_transform = Transform2D(Vector2(size.x, 0), Vector2(0, size.y), source * anchor)
	world_origin = global_position
	play_toward(_player_feet())


func play_toward(player_feet_global_position: Vector2) -> void:
	reset()
	first_target = player_feet_global_position
	previous_feet = first_target
	pose_feet = first_target
	global_position = world_origin
	started_at = Engine.get_physics_frames()
	_select_clip(first_target - world_origin)
	brace_target = _plan_brace(first_target - _middle_hook(tooth_world_points(contact_frame)))
	landing = _forecast_landing()
	hurtbox.collision_layer = SHELL.ARMOR
	show()
	_present(1)
	room._play_at(WINDUP, global_position, -1.0, 1.0)


func reset() -> void:
	frame = 0
	elapsed = 0.0
	recoil_time = 0.0
	bake_age = 0.0
	locked = false
	blocked = false
	stopped_frame = 0
	contacts = 0
	wall_impacts = 0
	hits.clear()
	last_hit_tooth = -1
	last_hit_point = Vector2.INF
	landing = Vector2.INF
	visual_tip = Vector2.INF
	blocked_by = null
	block_point = Vector2.INF
	brace_target = Vector2.ZERO
	recovery_shift = Vector2.ZERO
	scratches.clear()
	for i in 3:
		scratches.append(PackedVector2Array())
	tracks.queue_redraw()
	copper.emitting = false
	copper.hide()
	hit_sparks.emitting = false
	hit_sparks.hide()
	scars.modulate.a = 1.0
	sparks.modulate.a = 1.0
	scars.hide()
	sparks.hide()
	hurtbox.collision_layer = 0
	hide()


func advance(delta: float) -> bool:
	if Engine.get_physics_frames() == started_at:
		return false
	if blocked:
		return _advance_recoil(delta)
	var feet := _player_feet()
	var before := elapsed
	elapsed += delta
	var next := 1 + floori(elapsed / tick + 0.0001)
	while frame < mini(next, end_frame):
		var portion := clampf((frame * tick - before) / maxf(delta, 0.0001), 0.0, 1.0)
		var sample_to := previous_feet.lerp(feet, portion)
		_advance_frame(frame + 1, pose_feet, sample_to)
		if blocked:
			return false
		pose_feet = sample_to
	previous_feet = feet
	if next > end_frame:
		hurtbox.collision_layer = 0
	return next > end_frame


func fade(delta: float) -> void:
	if not visible:
		return
	bake_age += delta
	scars.modulate.a = 1.0 - smoothstep(0.0, RESIDUE_SECONDS, bake_age)
	sparks.modulate.a = 1.0 - smoothstep(0.0, 0.4, bake_age)
	tracks.queue_redraw()
	if bake_age >= RESIDUE_SECONDS:
		hide()


func recovery_canvas() -> Transform2D:
	return global_transform.translated_local(-anchor)


func _player_feet() -> Vector2:
	return room.hero.get_node("CollisionShape2D").global_position


func tooth_world_points(number: int) -> PackedVector2Array:
	var origin := _pose_position(number)
	var points := PackedVector2Array()
	for point: Array in DIRECTIONS.data.tracks[clip][number - 1].teeth:
		points.append(origin + global_transform.basis_xform(Vector2(point[0], point[1])))
	return points


func _pose_position(number: int) -> Vector2:
	if number >= end_frame:
		return world_origin + brace_target + recovery_shift
	if number > drag_end_frame:
		var progress := float(number - drag_end_frame) / float(end_frame - drag_end_frame)
		return world_origin + brace_target + recovery_shift * progress
	var bracing := smoothstep(1.0, float(lock_frame - 1), float(number))
	return world_origin + brace_target * bracing


func _select_clip(bearing: Vector2) -> void:
	var sector := posmod(roundi(bearing.angle() / (PI / 4.0)), 8)
	clip = DIRECTIONS.data.directions_clockwise[sector]
	sector_axis = Vector2.from_angle(sector * PI / 4.0)
	body.texture = load(ART + clip + "_body.png") as Texture2D
	scars.texture = load(ART + clip + "_deck_fx.png") as Texture2D
	sparks.texture = load(ART + clip + "_contact_fx.png") as Texture2D


func _height(number: int) -> float:
	var pose: Dictionary = DIRECTIONS.data.tracks[clip][number - 1]
	return (float(pose.floor_center[1]) - float(pose.center[1])) * global_scale.y


func _middle_hook(points: PackedVector2Array) -> Vector2:
	return points[0].lerp(points[2], 0.5)


func _plan_brace(toward: Vector2) -> Vector2:
	var wanted := toward.limit_length(MAX_BRACE_TRAVEL)
	var canvas := recovery_canvas().translated(world_origin - global_position)
	var hull: Array = RECOVERED_HULL[clip]
	var stations := PackedVector2Array([hull[0], hull[0].lerp(hull[1], 0.5), hull[1], hull[1].lerp(hull[2], 0.5), hull[2]])
	for fraction: float in [1.0, 0.85, 0.7, 0.55, 0.4, 0.25, 0.0]:
		var shift := wanted * fraction
		var fits := true
		for station in stations:
			var origin := canvas * station
			if not fight.body_fits(origin + shift, BRACE_RADIUS):
				fits = false
				break
			if fight.body_fits(origin, BRACE_RADIUS) and not _wall_sweep(origin, origin + shift, BRACE_RADIUS).is_empty():
				fits = false
				break
		if fits:
			return shift
	return Vector2.ZERO


func _forecast_landing() -> Vector2:
	for i in range(strike_frame, contact_frame + 1):
		var wall := _first_wall(tooth_world_points(i - 1), tooth_world_points(i))
		if not wall.is_empty():
			return wall.point
	return _middle_hook(tooth_world_points(contact_frame))


func _plan_recovery_shift(at := Vector2.INF) -> Vector2:
	# Leave room for the physical seven sections once the baked clip hands back to AI.
	var route := _route_at(at if at.is_finite() else world_origin + brace_target)
	var points := PackedVector2Array()
	var parts: Array = room.boss.parts
	var distance := route.get_baked_length()
	for i in parts.size():
		points.append(route.sample_baked(distance * (1.0 - float(i) / (parts.size() - 1))))
	var basis: Transform2D = room.second.global_transform
	for local: Vector2 in [Vector2.ZERO, Vector2(0, 12), Vector2(0, -12), Vector2(0, 24),
			Vector2(0, -24), Vector2(0, 40), Vector2(0, -40), Vector2(0, 56), Vector2(0, -56)]:
		var offset := basis.basis_xform(local)
		var fits := true
		for i in parts.size():
			var radius: float = parts[i].radius
			if not fight.body_fits(points[i] + offset, radius):
				fits = false
				break
			if not offset.is_zero_approx() and fight.body_fits(points[i], radius) \
					and not _wall_sweep(points[i], points[i] + offset, radius).is_empty():
				fits = false
				break
		if fits:
			return offset
	return Vector2.ZERO


func _advance_frame(number: int, hero_from: Vector2, hero_to: Vector2) -> void:
	if number == lock_frame:
		locked = true
	if number == drag_end_frame + 1:
		recovery_shift = _plan_recovery_shift()
	var from := tooth_world_points(frame)
	var to := tooth_world_points(number)
	var wall := _first_wall(from, to) if number >= strike_frame else {}
	var limit: float = wall.get("fraction", 1.01)
	if number >= strike_frame and number <= contact_frame:
		_damage_sweep(number, from, to, hero_from, hero_to, limit)
	if number >= drag_frame and number <= drag_end_frame and contacts > 0:
		_record_scratch(from, to, minf(1.0, limit))
	if not wall.is_empty():
		wall["action_frame"] = number
		_start_recoil(wall)
		return
	if number == contact_frame:
		contacts += 1
		landing = _middle_hook(to)
	_present(number)
	if number == contact_frame:
		room._play_at(IMPACT, landing, -3.0, 1.0)
		ground_contact.emit(landing, null)
	elif number == drag_frame:
		room._play_at(DRAG, to[1], -4.0, 1.0)


func _first_wall(from: PackedVector2Array, to: PackedVector2Array) -> Dictionary:
	var hit := {}
	for i in 3:
		hit = _earlier(hit, _wall_sweep(from[i], to[i], TOOTH_RADIUS), i)
	# Overlapping circles cover the shallow palm between the outside hooks.
	var rear := sector_axis * PALM_RECESS
	for i in 5:
		var across := float(i) / 4.0
		var a := from[0].lerp(from[2], across) - rear
		var b := to[0].lerp(to[2], across) - rear
		var palm := _wall_sweep(a, b, PALM_RADIUS)
		if not palm.is_empty():
			palm.across = across
		hit = _earlier(hit, palm, 3)
	return hit


func _earlier(current: Dictionary, candidate: Dictionary, index: int) -> Dictionary:
	if not candidate.is_empty() and (current.is_empty() or candidate.fraction < current.fraction):
		candidate.probe_index = index
		return candidate
	return current


func _wall_sweep(from: Vector2, to: Vector2, radius: float, exclude: Array[RID] = []) -> Dictionary:
	var space := get_world_2d().direct_space_state
	probe.radius = radius
	query.exclude = exclude
	query.transform = Transform2D(0.0, from)
	query.margin = 0.0
	query.motion = Vector2.ZERO
	var contact := space.get_rest_info(query)
	var fraction := 0.0
	if contact.is_empty():
		query.motion = to - from
		var fractions := space.cast_motion(query)
		query.motion = Vector2.ZERO
		fraction = fractions[1]
		query.transform.origin = from.lerp(to, fraction)
		query.margin = 0.28
		contact = space.get_rest_info(query)
		if contact.is_empty() and fraction < 1.0:
			query.transform.origin += from.direction_to(to) * 0.35
			contact = space.get_rest_info(query)
	if not contact.is_empty():
		contact.fraction = fraction
		contact.collider = instance_from_id(int(contact.collider_id))
		contact.sweep_from = from
		contact.sweep_to = to
	return contact


func _damage_sweep(number: int, from: PackedVector2Array, to: PackedVector2Array,
		hero_from: Vector2, hero_to: Vector2, limit: float) -> void:
	var hero: CharacterBody2D = room.hero
	var id := hero.get_instance_id()
	var h := _height(number)
	if h > PLAYER_HIT_HEIGHT or not fight.vulnerable or hits.has(id) or hero.is_dead:
		return
	var previous := _height(number - 1)
	var low_at := inverse_lerp(previous, h, PLAYER_HIT_HEIGHT) if previous > PLAYER_HIT_HEIGHT else 0.0
	var hero_low := hero_from.lerp(hero_to, low_at)
	var radius: float = TOOTH_RADIUS + fight.player_radius
	var first := limit
	var tooth := -1
	for i in 3:
		var a := from[i].lerp(to[i], low_at) - hero_low
		var b := to[i] - hero_to
		var t := 0.0 if a.length_squared() <= radius * radius else Geometry2D.segment_intersects_circle(a, b, Vector2.ZERO, radius)
		if t < 0.0:
			continue
		t = lerpf(low_at, 1.0, t)
		if t < first and fight.cast_wall(from[i].lerp(to[i], t), hero_from.lerp(hero_to, t)).is_empty():
			first = t
			tooth = i
	if tooth < 0:
		return
	hits[id] = true
	last_hit_tooth = tooth
	last_hit_point = from[tooth].lerp(to[tooth], first)
	var health: int = hero.health
	hero.apply_damage(fight.claw_damage)
	if hero.health < health:
		hit_sparks.global_position = last_hit_point
		hit_sparks.global_rotation = from[tooth].angle_to_point(to[tooth])
		hit_sparks.show()
		hit_sparks.restart()
		hit_sparks.emitting = true


func _start_recoil(wall: Dictionary) -> void:
	blocked = true
	blocked_by = wall.collider
	block_point = wall.point
	wall_impacts += 1
	stopped_frame = frame
	sparks.hide()
	var normal: Vector2 = wall.normal
	_play_wall_copper(normal)
	room._play_at(WALL_IMPACT, block_point, -4.0, 0.65)
	wall_contact.emit(block_point, blocked_by)
	queue_redraw()


func _play_wall_copper(normal: Vector2) -> void:
	copper.global_position = block_point + normal * 1.5
	copper.global_rotation = normal.angle()
	copper.show()
	copper.restart()
	copper.emitting = true


func _advance_recoil(delta: float) -> bool:
	recoil_time += delta
	var rewind := floori(maxf(0.0, recoil_time - RECOIL_HOLD) * REVERSE_FPS)
	var next := maxi(1, stopped_frame - rewind)
	while frame > next:
		_present(frame - 1)
	if next == 1:
		hurtbox.collision_layer = 0
		return true
	return false


func _present(number: int) -> void:
	frame = number
	var index := number - 1
	global_position = _pose_position(number)
	var cell := Rect2(Vector2(index % columns, floori(index / float(columns))) * cell_size, cell_size)
	body.region_rect = cell
	body.visible = number > 1
	room.boss.modulate.a = 0.0 if number > 1 else 1.0
	visual_tip = tooth_world_points(number)[1]
	_sync_hurtbox()
	if not blocked:
		scars.visible = number >= contact_frame
		sparks.visible = number >= contact_frame
		if number == contact_frame:
			scars.global_transform = global_transform.translated_local(cell_origin)
			sparks.global_transform = scars.global_transform
		scars.region_rect = cell
		sparks.region_rect = cell
	queue_redraw()
	marks.queue_redraw()
	frame_shown.emit(number)


func _sync_hurtbox() -> void:
	var outlines: Array = HULL_OUTLINES.data[clip][frame - 1]
	while hurt_shapes.size() < outlines.size():
		var shape := CollisionPolygon2D.new()
		# Pulse rays use the outline. The animated claw can be concave and
		# doesn't need a filled collider on the projectile-only layer.
		shape.build_mode = CollisionPolygon2D.BUILD_SEGMENTS
		hurtbox.add_child(shape)
		hurt_shapes.append(shape)
	for i in hurt_shapes.size():
		var shape := hurt_shapes[i]
		shape.disabled = i >= outlines.size()
		if shape.disabled:
			continue
		var coords: Array = outlines[i]
		var polygon := PackedVector2Array()
		for j in range(0, coords.size(), 2):
			polygon.append(Vector2(coords[j], coords[j + 1]))
		shape.polygon = polygon


func _record_scratch(from: PackedVector2Array, to: PackedVector2Array, amount: float) -> void:
	for i in 3:
		if scratches[i].is_empty():
			scratches[i].append(from[i])
		var point := from[i].lerp(to[i], amount)
		if room.map.is_walkable_point(point):
			scratches[i].append(point)
	tracks.queue_redraw()


func _draw_scratches() -> void:
	var opacity := 1.0 - smoothstep(0.0, RESIDUE_SECONDS, bake_age)
	for scratch in scratches:
		if scratch.size() < 2:
			continue
		var local := tracks.global_transform.affine_inverse() * scratch
		tracks.draw_polyline(local, Color(0.15, 0.10, 0.10, 0.92 * opacity), 2.2)
		tracks.draw_polyline(local, Color(0.77, 0.46, 0.24, 0.69 * opacity), 0.82)


func recovered_route() -> Curve2D:
	return _route_at(global_position)


func _route_at(origin: Vector2) -> Curve2D:
	var route := Curve2D.new()
	var canvas := global_transform
	canvas.origin = origin - canvas.basis_xform(anchor)
	for point: Vector2 in RECOVERED_HULL[clip]:
		route.add_point(canvas * point)
	return route


func _draw_tooth_marks() -> void:
	if not debug_tooth_points or frame <= 1:
		return
	var points := tooth_world_points(frame)
	for i in 3:
		marks.draw_circle(marks.to_local(points[i]), 2.2, [Color.CORAL, Color.GOLD, Color.SKY_BLUE][i])


func _draw() -> void:
	if frame == 0:
		return
	if frame >= contact_frame or blocked or not landing.is_finite():
		return
	var ring := PackedVector2Array()
	for i in range(25):
		ring.append(to_local(landing + Vector2.from_angle(TAU * i / 24.0) * Vector2(25, 15)))
	var tint := Color("f9ab6b") if locked else Color("df9863a6")
	draw_polyline(ring, tint, 0.85)
