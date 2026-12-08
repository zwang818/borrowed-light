extends Node2D
## First encounter choreography, using the same segments and collision bodies as the fight.

const LARGE := preload("large_hauler_art.gd")
const FX := preload("res://tests/manual/b_combat/spine_hauler/encounter_fx.gd")
const ENTRY_HEAD := [preload("art/encounter/entry/head_grip.png"), preload("art/encounter/entry/head_kick.png"), preload("art/encounter/entry/head_land.png")]
const EXIT_HEAD := [preload("art/encounter/exit/head_reach.png"), preload("art/encounter/exit/head_drop.png"), preload("art/encounter/exit/head_crawl.png")]
const EXIT_TAIL := [preload("art/encounter/exit/tail_reach.png"), preload("art/encounter/exit/tail_drop.png"), preload("art/encounter/exit/tail_crawl.png")]
const LAND_ART_BLEND := 0.105
const GRIP_CLAW := Vector2(0.81, 0.056)
const WAVE_DISTANCE := 670.0

enum Stage { QUIET, ENTRY, RETREAT }

signal ground_contact(at: Vector2)
signal shock_arrived(at: Vector2)
signal rim_scraped(at: Vector2)

@export var climb_speed := 198.0
@export var jump_speed := 625.0
@export var settle_speed := 291.0
@export var large_settle_hold := 0.28
@export var retreat_speed := 325.0
@export var pipe_speed := 465.0
@export var jump_height := 54.0
@export var grip_hold := 0.31
@export var recoil_hold := 0.27
@export var wave_speed := 586.0
@export var shove_distance := 29.0
@export var shove_duration := 0.21
@export var upper_copper_edge := -132.0
@export var lower_copper_edge := 281.0

@onready var entry_path: Path2D = $EntryPath
@onready var exit_path: Path2D = $ExitPath
@onready var trigger: CollisionShape2D = $Trigger/Shape
@onready var grip: Marker2D = $GripPoint
@onready var entry_lip: Marker2D = $EntryLip
@onready var landing: Marker2D = $Landing
@onready var exit_lip: Marker2D = $ExitLip
@onready var exit_pipe: Marker2D = $ExitPipe
@onready var entry_camera: Marker2D = $EntryCamera
@onready var exit_camera: Marker2D = $ExitCamera

var boss
var fx: FX
var stage := Stage.QUIET
var path: Curve2D
var distance := 0.0
var grip_station := 0.0
var entry_lip_station := 0.0
var land_station := 0.0
var lip_station := 0.0
var pipe_station := 0.0
var pause_left := 0.0
@onready var audio := get_node_or_null("../HaulerAudio")

var gripped := false
var retreat_moving := false
var wave_age := -1.0
var player_reached := false
var push_age := 0.0
var push_heading := Vector2.ZERO
var push_requested := 0.0
var shook := false
var scraped := false
var frame_bounds: Dictionary = {}
var atlas_images: Dictionary = {}
var settle_age := 0.0
var landing_overlay := Sprite2D.new()
var air_lift := PackedFloat32Array()
var footage_layer := PackedInt32Array()
var below_lip := PackedByteArray()
var retreat_reflow := PackedFloat32Array()
var retreat_departure := 0.0
var collision_probe := PhysicsShapeQueryParameters2D.new()
var clearance := CircleShape2D.new()


func _ready() -> void:
	fx = FX.new()
	fx.name = "ImpactEffects"
	fx.audio_enabled = audio == null
	add_child(fx)
	collision_probe.shape = clearance
	collision_probe.collision_mask = 3 # Map geometry and Xiaoyi's feet.
	for pack in [ENTRY_HEAD, EXIT_HEAD, EXIT_TAIL]:
		for frame in pack:
			frame_bounds[frame] = Rect2(frame.get_image().get_used_rect())
	landing_overlay.name = "LandingHeadBlend"
	landing_overlay.centered = false
	landing_overlay.z_as_relative = false
	landing_overlay.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	landing_overlay.hide()
	add_child(landing_overlay)


func is_triggered(at: Vector2) -> bool:
	var half: Vector2 = (trigger.shape as RectangleShape2D).size * 0.5
	return Rect2(-half, half * 2.0).has_point(trigger.to_local(at))


func _new_curve() -> Curve2D:
	var result := Curve2D.new()
	result.bake_interval = 3.0
	return result


func _append_path(destination: Curve2D, node: Path2D) -> void:
	var source := node.curve
	for i in source.point_count:
		var point := node.to_global(source.get_point_position(i))
		destination.add_point(point, node.global_transform.basis_xform(source.get_point_in(i)),
			node.global_transform.basis_xform(source.get_point_out(i)))


func begin_entry(owner_boss) -> void:
	boss = owner_boss
	stage = Stage.ENTRY
	path = _new_curve()
	_append_path(path, entry_path)
	if boss.visual.large != null:
		# Finish on the original approach to the valve once the longer tail is on deck.
		path.add_point(to_global(Vector2(124.0, 0.0)))
	settle_age = 0.0
	grip_station = path.get_closest_offset($GripBody.global_position)
	entry_lip_station = path.get_closest_offset(entry_lip.global_position)
	land_station = path.get_closest_offset(landing.global_position)
	distance = 0.0
	pause_left = 0.45
	gripped = false
	wave_age = -1.0
	player_reached = false
	shook = false
	_allocate_body()
	boss.player.controls_enabled = false
	boss.player.velocity = Vector2.ZERO
	fx.roar(path.get_point_position(0))
	_play_audio(&"entry/pipe_call", path.get_point_position(0))


func begin_retreat(owner_boss, from_fight := false) -> void:
	boss = owner_boss
	stage = Stage.RETREAT
	retreat_moving = false
	pause_left = recoil_hold
	scraped = false
	path = _new_curve()
	retreat_reflow.clear()
	if from_fight:
		_append_combat_departure()
	else:
		# The short drill still departs from its original valve strike.
		var tail: float = maxf(0.0, boss.progress - boss.section_spacing * (boss.parts.size() - 1) - 12.0)
		var count := maxi(2, ceili((boss.progress - tail) / 6.0))
		for i in range(count + 1):
			path.add_point(boss.route.sample_baked(lerpf(tail, boss.progress, float(i) / count)))
		distance = path.get_baked_length()
		_append_path(path, exit_path)
	lip_station = path.get_closest_offset(exit_lip.global_position)
	pipe_station = path.get_closest_offset(exit_pipe.global_position)
	_allocate_body()
	boss.player.controls_enabled = false
	boss.player.velocity = Vector2.ZERO


func _append_combat_departure() -> void:
	# Seed from the actual seven body locations, including a death mid-sweep.
	for i in range(boss.parts.size() - 1, -1, -1):
		path.add_point(boss.parts[i].global_position)
	distance = path.get_baked_length()
	retreat_departure = distance
	for i in boss.parts.size():
		retreat_reflow.append(distance - path.get_closest_offset(boss.parts[i].global_position))

	var mouth: Vector2 = boss.parts[0].global_position
	var local := to_local(mouth)
	var join := exit_path.curve.get_point_position(4)
	var join_world := exit_path.to_global(join)
	var align := to_global(Vector2(lerpf(local.x, join.x, 0.40), maxf(125.0, local.y)))
	if mouth.distance_to(align) > 8.0 and align.distance_to(join_world) > 8.0:
		path.add_point(align)
	for i in range(4, exit_path.curve.point_count):
		var in_handle := exit_path.curve.get_point_in(i) if i > 4 else Vector2.ZERO
		path.add_point(exit_path.to_global(exit_path.curve.get_point_position(i)),
			exit_path.global_transform.basis_xform(in_handle),
			exit_path.global_transform.basis_xform(exit_path.curve.get_point_out(i)))


func _body_station(index: int) -> float:
	var offset: float = boss.section_spacing * index
	if stage == Stage.RETREAT and not retreat_reflow.is_empty():
		offset = lerpf(retreat_reflow[index], offset, smoothstep(0.0, 130.0, distance - retreat_departure))
	return distance - offset


func _allocate_body() -> void:
	air_lift.resize(boss.parts.size())
	air_lift.fill(0.0)
	footage_layer.resize(boss.parts.size())
	below_lip.resize(boss.parts.size())
	below_lip.fill(0)


func advance_entry(dt: float) -> bool:
	if pause_left > 0.0:
		pause_left = maxf(0.0, pause_left - dt)
	else:
		var speed := climb_speed if not gripped else (jump_speed if not shook else settle_speed)
		var goal := grip_station if not gripped else (land_station if not shook else path.get_baked_length())
		var previous := distance
		distance = move_toward(distance, goal, speed * dt)
		if gripped and not shook and previous == grip_station and distance > previous:
			_play_audio(&"entry/vault", path.sample_baked(previous))
		if distance >= goal:
			if not gripped:
				gripped = true
				pause_left = grip_hold
				fx.grip(grip.global_position)
				_play_audio(&"entry/deck_grip", grip.global_position)
			elif not shook:
				shook = true
				wave_age = 0.0
				fx.impact(landing.global_position)
				_play_audio(&"entry/landing", landing.global_position)
				_play_audio(&"entry/shockwave", landing.global_position)
				ground_contact.emit(landing.global_position)
	_place_body()
	if shook:
		_advance_wave(dt)
	if distance < path.get_baked_length() or not player_reached or push_age < shove_duration:
		return false
	settle_age += dt
	return boss.visual.large == null or settle_age >= large_settle_hold


func _advance_wave(dt: float) -> void:
	wave_age += dt
	var radius := wave_age * wave_speed
	var hero: CharacterBody2D = boss.player
	if not player_reached and (radius >= hero.global_position.distance_to(landing.global_position) or radius >= WAVE_DISTANCE):
		player_reached = true
		push_heading = landing.global_position.direction_to(hero.global_position)
		push_age = 0.0
		push_requested = 0.0
		shock_arrived.emit(hero.global_position)
	if player_reached and push_age < shove_duration:
		push_age = minf(push_age + dt, shove_duration)
		var ratio := push_age / shove_duration
		var wanted := shove_distance * (1.0 - pow(1.0 - ratio, 3.0))
		var motion := push_heading * (wanted - push_requested)
		push_requested = wanted
		if _feet_on_floor(hero.global_position + motion):
			hero.move_and_collide(motion)
		_set_lean(0.25 * push_heading.x * sin(ratio * PI))
	fx.set_wave(radius if radius < WAVE_DISTANCE else -1.0, 1.0 - smoothstep(60.0, WAVE_DISTANCE, radius) * 0.62)
	fx.subtitle.visible = wave_age < 1.08


func _feet_on_floor(at: Vector2) -> bool:
	return boss._has_floor(at, 10.0)


func _set_lean(lean: float) -> void:
	if is_instance_valid(boss) and is_instance_valid(boss.player):
		var rig := boss.player.get_node_or_null("Facing/XiaoyiCombatVisual") as Node2D
		if rig != null:
			rig.skew = lean


func advance_retreat(dt: float) -> bool:
	if pause_left > 0.0:
		pause_left = maxf(0.0, pause_left - dt)
		return false
	if not retreat_moving:
		retreat_moving = true
		_play_audio(&"retreat/reverse_crawl", path.sample_baked(distance))
	distance = move_toward(distance, path.get_baked_length(), (pipe_speed if distance > pipe_station else retreat_speed) * dt)
	_place_body()
	if distance < path.get_baked_length():
		return false
	# Extra travel follows the terminal pipe tangent if a wide viewport still shows the tail.
	var tail_sprite: Sprite2D = boss.visual.sprites[-1]
	var screen := tail_sprite.get_global_transform_with_canvas().origin
	if get_viewport_rect().grow(95.0).has_point(screen):
		var tangent := path.sample_baked(distance - 14.0).direction_to(path.sample_baked(distance))
		path.add_point(path.sample_baked(distance) + tangent * 280.0)
		return false
	return true


func _place_body() -> void:
	for i in boss.parts.size():
		var station := _body_station(i)
		var physical := path.sample_baked(maxf(0.0, station))
		var axis := path.sample_baked(maxf(0.0, station - 3.0)).direction_to(path.sample_baked(maxf(0.0, station) + 3.0))
		var part = boss.parts[i]
		part.global_position = physical
		part.visible = station >= 0.0 and not (stage == Stage.ENTRY and distance == 0.0 and pause_left > 0.0)
		if not axis.is_zero_approx():
			boss.axes[i] = axis
		var lift := 0.0
		var may_touch := false
		if stage == Stage.ENTRY:
			var arc := clampf(inverse_lerp(grip_station, land_station, station), 0.0, 1.0)
			lift = sin(arc * PI) * jump_height
			may_touch = station >= land_station
		else:
			var flip := clampf(inverse_lerp(lip_station - 105.0, lip_station + 98.0, station), 0.0, 1.0)
			lift = sin(flip * PI) * 24.0
			may_touch = station < lip_station - 56.0
		air_lift[i] = lift
		part.set_solid(part.visible and may_touch and _section_fits(physical, part.radius))


func _section_fits(at: Vector2, radius: float) -> bool:
	if not boss._has_floor(at, radius):
		return false
	clearance.radius = radius
	collision_probe.transform = Transform2D(0, at)
	return get_world_2d().direct_space_state.intersect_shape(collision_probe, 1).is_empty()


func render_segments() -> void:
	if stage == Stage.QUIET:
		return
	for i in boss.parts.size():
		var sprite: Sprite2D = boss.visual.sprites[i]
		var station := _body_station(i)
		sprite.position = Vector2(0, -air_lift[i])
		if stage == Stage.ENTRY:
			_entry_art(sprite, i, station)
		else:
			_retreat_art(sprite, i, station)
		var bounds := _visible_bounds(sprite.texture)
		var top := _outer_edge(sprite, bounds, true)
		var bottom := _outer_edge(sprite, bounds, false)
		var raised := false
		if stage == Stage.ENTRY:
			raised = station > grip_station + 12.0 and (bottom >= upper_copper_edge or station >= entry_lip_station)
		else:
			if top > lower_copper_edge or station >= pipe_station:
				below_lip[i] = 1
			raised = below_lip[i] == 0
			if i == boss.parts.size() - 1 and not scraped and station >= lip_station and top >= exit_lip.position.y:
				scraped = true
				fx.rim_sparks(exit_lip.global_position)
				_play_audio(&"retreat/pipe_lip_scrape", exit_lip.global_position)
				rim_scraped.emit(exit_lip.global_position)
		var z: int = boss.visual.DECK_Z if raised else boss.terrain.z_index - (31 if stage == Stage.ENTRY and station < grip_station - 38.0 else 20)
		footage_layer[i] = z
		sprite.z_index = z
		var settled: bool = stage == Stage.ENTRY and station >= land_station and boss.parts[i].solid
		sprite.modulate = Color.WHITE if settled or (raised and stage == Stage.RETREAT and pause_left > 0.0) else Color("c9abb0")
		if boss.parts[i].flash > 0.0:
			sprite.modulate = sprite.modulate.lightened(0.28)
	_blend_landing_head()
	for i in range(1, boss.parts.size()):
		var depth := mini(footage_layer[i - 1], footage_layer[i]) - 1
		boss.visual.draw_link(i, _connection(i - 1, false), _connection(i, true), depth)


func _visible_bounds(texture: Texture2D) -> Rect2:
	if not frame_bounds.has(texture):
		var frame := texture as AtlasTexture
		if frame == null:
			frame_bounds[texture] = Rect2(texture.get_image().get_used_rect())
		else:
			if not atlas_images.has(frame.atlas):
				atlas_images[frame.atlas] = frame.atlas.get_image()
			var image: Image = atlas_images[frame.atlas]
			frame_bounds[texture] = Rect2(image.get_region(Rect2i(frame.region)).get_used_rect())
	return frame_bounds[texture]


func _connection(index: int, front: bool) -> Vector2:
	var sprite: Sprite2D = boss.visual.sprites[index]
	var uv := Vector2.INF
	if index == 0 and (ENTRY_HEAD.has(sprite.texture) or EXIT_HEAD.has(sprite.texture)):
		uv = Vector2(0.28, 0.69) if sprite.texture == ENTRY_HEAD[0] else Vector2(0.25, 0.37)
	elif EXIT_TAIL.has(sprite.texture):
		uv = Vector2(0.77, 0.73)
	if uv.is_finite():
		return sprite.to_global(sprite.offset + sprite.texture.get_size() * uv)
	return boss.visual.connection(index, front)


func _entry_art(sprite: Sprite2D, index: int, station: float) -> void:
	if index != 0:
		return
	if boss.visual.large != null:
		_large_entry_head(sprite, station)
		return
	if station >= land_station:
		return
	var frame := 0 if station <= grip_station + 2.0 else (1 if station < land_station - 16.0 else 2)
	_set_frame(sprite, ENTRY_HEAD[frame], Vector2(0.49, 0.55), 0.187)
	if frame == 0:
		var overlap := smoothstep(grip_station - 46.0, grip_station, station)
		var claw := sprite.to_global(sprite.offset + sprite.texture.get_size() * GRIP_CLAW)
		sprite.global_position += (grip.global_position - claw) * overlap
	else:
		sprite.rotation = clampf(angle_difference(0.71, boss.axes[index].angle()), -0.72, 0.72)


func _large_entry_head(sprite: Sprite2D, station: float) -> void:
	var row := LARGE.ENTRY_SETTLED
	if station <= grip_station + 2.0:
		row = LARGE.ENTRY_GRIP
	elif station < land_station - 19.0:
		row = LARGE.ENTRY_SPRING
	elif wave_age < 0.075:
		row = LARGE.ENTRY_CONTACT
	boss.visual.set_action_head(row)
	if row == LARGE.ENTRY_GRIP:
		var amount := smoothstep(grip_station - 46.0, grip_station, station)
		sprite.global_position += (grip.global_position - boss.visual.head_point("grip")) * amount


func _blend_landing_head() -> void:
	if boss.visual.large != null or stage != Stage.ENTRY or wave_age < 0.0 or wave_age >= LAND_ART_BLEND:
		landing_overlay.hide()
		return
	var head: Sprite2D = boss.visual.sprites[0]
	var blend := smoothstep(0.0, LAND_ART_BLEND, wave_age)
	_set_frame(landing_overlay, ENTRY_HEAD[2], Vector2(0.49, 0.55), 0.187)
	landing_overlay.global_position = head.global_position
	landing_overlay.global_rotation = head.global_rotation - head.rotation + clampf(
		angle_difference(0.71, boss.axes[0].angle()), -0.72, 0.72)
	landing_overlay.z_index = head.z_index
	landing_overlay.modulate = Color(head.modulate, 1.0 - blend)
	head.modulate.a = blend
	landing_overlay.show()


func _retreat_art(sprite: Sprite2D, index: int, station: float) -> void:
	if boss.visual.large != null:
		return
	if pause_left > 0.0:
		if index == 0 and retreat_reflow.is_empty():
			boss.visual.set_atlas_pose(index, boss.visual.Pose.HEAD_OPEN)
		return
	if index not in [0, 6] or station < lip_station - 65.0:
		return
	var frame := 0 if station < lip_station else (1 if station < pipe_station else 2)
	if index == 0:
		_set_frame(sprite, EXIT_HEAD[frame], Vector2(0.48, 0.51), 0.189)
	else:
		_set_frame(sprite, EXIT_TAIL[frame], Vector2(0.49, 0.48), 0.119)
	var art_axis := 0.55 if frame == 0 else (1.04 if frame == 1 else 0.27)
	if index == 6:
		art_axis = 0.67 if frame != 1 else 1.06
	sprite.rotation = clampf(angle_difference(art_axis, boss.axes[index].angle()), -1.0, 1.0)


func _set_frame(sprite: Sprite2D, art: Texture2D, pivot: Vector2, scale: float) -> void:
	sprite.texture = art
	sprite.offset = -art.get_size() * pivot
	sprite.scale = Vector2.ONE * scale
	sprite.rotation = 0.0


func _outer_edge(sprite: Sprite2D, bounds: Rect2, leading: bool) -> float:
	var low := INF if leading else -INF
	for at in [bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(bounds.position.x, bounds.end.y)]:
		var y := to_local(sprite.to_global(at + sprite.offset)).y
		low = minf(low, y) if leading else maxf(low, y)
	return low


func finish_entry() -> void:
	boss.route = path
	boss.route_points.clear()
	for i in path.point_count:
		boss.route_points.append(path.get_point_position(i))
	boss.home = path.get_baked_length()
	boss.progress = boss.home
	finish()


func finish() -> void:
	stage = Stage.QUIET
	landing_overlay.hide()
	_set_lean(0.0)
	for sprite in boss.visual.sprites:
		sprite.position = Vector2.ZERO
	boss.player.controls_enabled = not boss.player.is_dead
	fx.set_wave(-1.0, 0.0)
	fx.subtitle.hide()


func _play_audio(cue: StringName, at: Vector2) -> void:
	if audio != null:
		audio.play_cue(cue, at)


func reset() -> void:
	landing_overlay.hide()
	if is_instance_valid(boss):
		finish()
	distance = 0.0
	gripped = false
	shook = false
	scraped = false
	player_reached = false
	wave_age = -1.0
	settle_age = 0.0
	retreat_reflow.clear()
	fx.reset()
