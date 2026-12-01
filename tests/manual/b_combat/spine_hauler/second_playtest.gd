extends "playtest.gd"
## Upper-deck review checkpoint. One articulated body is driven by the pipe path
## until it can be handed to the same shell, damage and attack controllers.

const SENTRY := preload("res://scenes/enemies/sentry/sentry.tscn")
const FLOATING := preload("res://tests/manual/b_combat/floating_sentry.gd")
const PULL_PLAYER := preload("second_player.gd")
const COMBAT := preload("second_combat.gd")
const SENTRY_HEADS := preload("res://tests/manual/b_combat/art/sentry/head_16dir_a.png")
const IMPACT := preload("res://tests/manual/b_combat/audio/enemy_hit.wav")
const SUCTION := preload("art/second_encounter/suction/intake_wind.wav")
const INTAKE_CAPTURE := preload("suction_capture.gd")
const MENUS := preload("res://scenes/gameplay/game_menus.gd")
const CLAW_STRIDE := preload("claw_stride.gd")
const SPLIT_LAYERS := preload("art/second_encounter/split/hauler_split_layers.gd")
const VALVE2_WRECK := preload("second_valve2_wreck.gd")
const SENTRY_MARKERS := [&"ExitSentry", &"Sentry03", &"Sentry04", &"Sentry05", &"Sentry06"]
const ENTRY := preload("heavy_entry_art.gd")
const INTAKE_ON_REFERENCE := Vector2(756, 646)
const SUCTION_SECONDS := 5.0
const ENTRY_HEAD_FOOT := Vector2(1102, 203)
const ENTRY_TAIL_FOOT := Vector2(750, 376)
const GRIP_FEEDBACK := [Vector2(691, 473), Vector2(807, 409)]
const HEAVY_BODY_SCALE := 1.12
const TURN_CLEARANCE := 64.0
const TURN_END := 1136.0
const CLAW_HITSTOP_SCALE := 0.05
const CLAW_HITSTOP_SECONDS := 0.07

enum Stage { SENTRIES, SUCTION, CLIMB, COMBAT, COMPLETE, INTAKE_CAPTURE }

@export var maximum_pull := 136.0
@export_range(0.5, 1.0, 0.01) var boss_size_ratio := 0.91
@export var preview_legacy_combat := false
@export var preview_exposed_copper_core := false
@export_range(1.5, 6.0, 0.1) var battle_suction_seconds := 3.0
@export_range(70.0, 250.0, 1.0) var crawl_stop_distance := 158.0
@export_range(95.0, 320.0, 1.0) var crawl_start_distance := 202.0

@onready var second: Node2D = $Second
@onready var runner: PULL_PLAYER = $Actors/Player
@onready var combat: COMBAT = $Second/Combat
@onready var lip: Marker2D = $Second/SteelLip
@onready var entry: ENTRY = $EntryArt
@onready var world_actors: Node2D = $WorldActors
@onready var body_layers := SPLIT_LAYERS.new()

var stage := Stage.SENTRIES
var stage_age := 0.0
var entry_time := 0.0
var entry_frame := 0
var sheltered := false
var pull := Vector2.ZERO
var intake := Vector2.ZERO
var sentries := Node2D.new()
var enemy_shots := Node2D.new()
var scrap_layer := Node2D.new()
var sound := AudioStreamPlayer2D.new()
var suction_sound := AudioStreamPlayer2D.new()
var capture_art := INTAKE_CAPTURE.new()
var death_menu := MENUS.new()
var stride := CLAW_STRIDE.new()
var skills := preload("second_skills.gd").new()
var preview_movement_only := false
var preview_low_sweep_valve := false
var live_ids: Dictionary = {}
var wrecks: Array[Dictionary] = []
var covers: Array[CollisionPolygon2D] = []
var valve2_broken := false
var valve2_impact := Vector2.INF
var _valve2: CollisionPolygon2D
var _valve2_body: StaticBody2D
var _valve2_wreck: Node2D
var _valve2_visual: Node2D
var _valve2_occluder: LightOccluder2D
var _valve2_layer := 0
var _valve2_mask := 0
var _valve2_original_disabled := false
var _valve2_occluder_visible := false
var _valve2_revision := 0
var handoff_frame := -1
var suction_location := Vector2.ZERO
var dust: Array[Vector3] = []
var scrap_orb := AtlasTexture.new()
var prior_pulse_target_mask := -1
var _applying_melee := false
var _melee_feedback_epoch := 0
var _melee_hitstop_timer: SceneTreeTimer
var _melee_death_timer: SceneTreeTimer
var _melee_hitstop_callback := Callable()
var _melee_death_callback := Callable()
var _melee_saved_scale := 1.0
var _melee_hitstop_due_us := 0
var _melee_death_due_us := 0


func _enter_tree() -> void:
	super._enter_tree()
	if preview_legacy_combat:
		return
	$Second/Combat/FarLine.position.x = TURN_END
	var deck_to_map: Transform2D = $Map.transform.affine_inverse() * $Second.transform
	if preview_low_sweep_valve:
		_add_low_valve(deck_to_map * Vector2(680.0, -16.0))
	var door := $Map/Markers/Door as Node2D
	var door_at: Vector2 = deck_to_map.affine_inverse() * door.position
	door_at.x = TURN_END + 24.0
	door.position = deck_to_map * door_at
	for name: String in ["SpineSegment05", "SpineSegment06"]:
		var deck := get_node("Map/Floors/" + name)
		var top := deck.get_node("Top") as Polygon2D
		var underside := deck.get_node("Volume/Underside") as Polygon2D
		top.polygon = _wider_deck(top.polygon, deck_to_map)
		underside.polygon = _wider_deck(underside.polygon, deck_to_map, 20.0)
		for line: Line2D in [top.get_node("Rim")] + top.get_node("Ribs").get_children():
			line.points = _wider_deck(line.points, deck_to_map)
	var boundary := get_node("Map/Boundaries/Perimeter00/Collision") as CollisionPolygon2D
	boundary.polygon = _wider_deck(boundary.polygon, deck_to_map)
	var outline := boundary.polygon.duplicate()
	outline.append(outline[0])
	$Map/BoundaryDebug/Perimeter00.points = outline


func _add_low_valve(at: Vector2) -> void:
	var template := $Map/Covers/Valve4 as Node2D
	var valve := template.duplicate() as Node2D
	valve.name = "LowSweepValve"
	var collision := valve.get_node("Body/Collision") as CollisionPolygon2D
	var center := collision.polygon[0].lerp(collision.polygon[2], 0.5)
	var fit := Transform2D(0.0, Vector2.ONE * 0.65, 0.0, at - center * 0.65)
	for path: String in ["Body/Collision", "Volume/Top", "Volume/Side"]:
		var surface = valve.get_node(path)
		surface.polygon = fit * surface.polygon
	var edge := valve.get_node("Volume/Edge") as Line2D
	edge.points = fit * edge.points
	var shadow := valve.get_node("Occluder") as LightOccluder2D
	if shadow.occluder != null:
		shadow.occluder = shadow.occluder.duplicate()
		shadow.occluder.polygon = fit * shadow.occluder.polygon
	template.get_parent().add_child(valve)


func _wider_deck(points: PackedVector2Array, deck_to_map: Transform2D, depth := 0.0) -> PackedVector2Array:
	var map_to_deck := deck_to_map.affine_inverse()
	var result := PackedVector2Array()
	for point in points:
		var at := map_to_deck * (point - Vector2.DOWN * depth)
		# Keep the approach and all central fixtures in place. The artwork
		# generates the rolled rim from the same widened perimeter.
		at.y += signf(at.y) * TURN_CLEARANCE * smoothstep(-1720.0, -1060.0, at.x)
		result.append(deck_to_map * at + Vector2.DOWN * depth)
	return result


func _ready() -> void:
	# Scale the entry about the steel lip so both grips stay on its line.
	var grip_center: Vector2 = GRIP_FEEDBACK[0].lerp(GRIP_FEEDBACK[1], 0.5)
	var deck_anchor := _reference_to_world(grip_center)
	entry.scale *= boss_size_ratio
	entry.global_position += deck_anchor - _reference_to_world(grip_center)
	process_physics_priority = -10
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 7.0
	for container in [sentries, enemy_shots, scrap_layer, sound, suction_sound, capture_art, stride, skills]:
		add_child(container)
	death_menu.name = "DeathMenu"
	$HUD.add_child(death_menu)
	runner.protocol_after_move = _resolve_suction_after_move
	stride.opening_finished.connect(_refresh_hud)
	hero.died.connect(_on_hero_died)
	death_menu.retry_requested.connect(_retry_checkpoint)
	death_menu.title_requested.connect(_return_home)
	scrap_layer.z_index = 4
	scrap_layer.draw.connect(_draw_scrap_and_dust)
	scrap_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	scrap_orb.atlas = SENTRY_HEADS
	var cell := SENTRY_HEADS.get_size() / 4.0
	scrap_orb.region = Rect2(Vector2(0, 1) * cell, cell)
	sound.max_distance = 900.0
	suction_sound.max_distance = 1450.0
	suction_sound.stream = SUCTION
	suction_sound.volume_db = -2.0
	for valve_name in ["Valve1", "Valve2", "Valve3", "Valve4"]:
		covers.append(map.get_node("Covers/%s/Body/Collision" % valve_name))
	if preview_low_sweep_valve and not preview_legacy_combat:
		covers.insert(3, map.get_node("Covers/LowSweepValve/Body/Collision"))
	if not preview_legacy_combat:
		_prepare_sorted_actors()
		_prepare_breakable_valve2()
	await super._ready()


func _prepare_sorted_actors() -> void:
	runner.reparent(world_actors)
	runner.z_index = 0
	var rig := $WorldActors/Hauler as Node2D
	rig.add_child(body_layers)
	body_layers.configure([rig.get_node("Head"), rig.get_node("Segment_1"), rig.get_node("Segment_2"), rig.get_node("Tail")])
	# The wall, valve height lookups and fixture IDs stay with the map.
	# Only their drawn fixtures join the deck's actor sorting space.
	var fittings := map.get_node("SpineArt/Fittings")
	for cover: CollisionPolygon2D in covers:
		var source: Node2D = cover.get_parent().get_parent()
		var fixture := fittings.get_node_or_null(NodePath(source.name)) as Node2D
		if fixture == null:
			continue
		var floor := source.get_node("Volume/Side") as Polygon2D
		var anchor := Node2D.new()
		anchor.name = source.name
		world_actors.add_child(anchor)
		anchor.global_position = floor.global_transform * floor.polygon[0].lerp(floor.polygon[2], 0.5)
		fixture.reparent(anchor)
		fixture.z_index = 0
	combat.fx.reparent($CombatFX)
	combat.fx.z_as_relative = true
	combat.fx.z_index = 0


func follow_body_trail() -> bool:
	return not preview_legacy_combat and not preview_movement_only and body_layers.is_split_visible()


func present_boss_layers(art: Node2D) -> void:
	if preview_legacy_combat:
		return
	if not art.is_visible_in_tree():
		body_layers.hide_layers()
		return
	body_layers.present(art.sprite, art.presented_pose, art.global_transform, stride._section_positions())


func valve_art(name: StringName) -> Node2D:
	var sorted := world_actors.get_node_or_null(NodePath(name))
	if sorted != null:
		return sorted.get_child(0) as Node2D
	return map.get_node("SpineArt/Fittings").get_node_or_null(NodePath(name)) as Node2D


func _prepare_breakable_valve2() -> void:
	_valve2 = map.get_node("Covers/Valve2/Body/Collision")
	_valve2_body = _valve2.get_parent() as StaticBody2D
	_valve2_layer = _valve2_body.collision_layer
	_valve2_mask = _valve2_body.collision_mask
	_valve2_original_disabled = _valve2.disabled
	_valve2_visual = valve_art(&"Valve2")
	_valve2_occluder = map.get_node("Covers/Valve2/Occluder")
	_valve2_occluder_visible = _valve2_occluder.visible
	_valve2_wreck = VALVE2_WRECK.new()
	_valve2_wreck.name = &"BrokenValve2"
	var anchor := _valve2_visual.get_parent() as Node2D
	anchor.add_child(_valve2_wreck)
	var floor: Polygon2D = map.get_node("Covers/Valve2/Volume/Side")
	var points := floor.global_transform * floor.polygon
	_valve2_wreck.global_transform = Transform2D(points[0].direction_to(points[1]),
		points[1].direction_to(points[2]), points[0].lerp(points[2], 0.5))


func cover_is_live(cover: CollisionPolygon2D) -> bool:
	return is_instance_valid(cover) and not cover.disabled and (cover != _valve2 or not valve2_broken)


func is_breakable_valve2_wall(wall: Dictionary) -> bool:
	if stage != Stage.COMBAT or _valve2_body == null or not cover_is_live(_valve2):
		return false
	return (wall.get("collider") == _valve2_body
		or wall.get("collider_id", 0) == _valve2_body.get_instance_id()
		or wall.get("rid", RID()) == _valve2_body.get_rid())


func break_valve2_from_dash(wall: Dictionary) -> bool:
	if not is_breakable_valve2_wall(wall):
		return false
	valve2_broken = true
	valve2_impact = wall.get("point", _valve_center(_valve2))
	_valve2_visual.hide()
	_valve2_occluder.hide()
	var normal: Vector2 = wall.get("normal", Vector2.LEFT)
	_valve2_wreck.scatter(-normal)
	_valve2_revision += 1
	_apply_valve2_collision.call_deferred(_valve2_revision)
	return true


func _restore_breakable_valve2() -> void:
	if not valve2_broken:
		return
	valve2_broken = false
	valve2_impact = Vector2.INF
	_valve2_visual.show()
	_valve2_occluder.visible = _valve2_occluder_visible
	_valve2_wreck.reset()
	_valve2_revision += 1
	_apply_valve2_collision.call_deferred(_valve2_revision)


func _apply_valve2_collision(revision: int) -> void:
	if revision != _valve2_revision or not is_instance_valid(_valve2_body):
		return
	_valve2_body.collision_layer = 0 if valve2_broken else _valve2_layer
	_valve2_body.collision_mask = 0 if valve2_broken else _valve2_mask
	_valve2.disabled = valve2_broken or _valve2_original_disabled
	skills.space.invalidate_cover(_valve2)
	stride.terrain.invalidate_cover(_valve2)
	if not valve2_broken:
		return
	stride._clear_route_queries()
	stride.flank_search_id += 1
	stride.flank_request.clear()
	stride.prepared_flank.clear()
	stride.failed_cover_route.clear()
	stride.failed_flank_step.clear()
	stride.failed_flank_side = -1
	stride.tried_cover_flanks.clear()
	if stride.pressure_cover == _valve2:
		stride.pressure_cover = null
		stride.pressure_target = Vector2.INF
		stride.pressure_axis = Vector2.ZERO
	if stride.flank_cover == _valve2:
		stride.flank_cover = null
		stride.flank_target = Vector2.INF
	if stride.cover_pivot.cover == _valve2:
		stride.cover_pivot.clear_cover()


func restart(_gate_battle: bool) -> void:
	_restart_at(Stage.SENTRIES)


func _restart_at(checkpoint: Stage) -> void:
	_restore_breakable_valve2()
	_clear_melee_feedback()
	if not preview_legacy_combat:
		body_layers.hide_layers()
	stride.body_chain.reset()
	if checkpoint != Stage.COMBAT:
		_restore_deck_pulse()
	if death_menu.page != MENUS.Page.CLOSED:
		death_menu.close_and_resume()
	capture_art.reset()
	skills.reset()
	stride.reset()
	suction_sound.stop()
	for parent in [sentries, enemy_shots]:
		for child in parent.get_children():
			parent.remove_child(child)
			child.queue_free()
	boss.set_physics_process(false)
	boss.visual.clear_landing()
	boss.setup(second, map, hero, covers[-1].get_parent(), false)
	exit_door.set_open(false)
	for part in boss.parts:
		part.resize_hull(part.radius * HEAVY_BODY_SCALE * boss_size_ratio)
	combat.set_seals(true)
	combat.health_bar.hide()
	sound.stop()
	pull = Vector2.ZERO
	runner.encounter_velocity = Vector2.ZERO
	sheltered = false
	entry.hide()
	entry_frame = 0
	entry_time = 0.0
	handoff_frame = -1
	dust.clear()
	stage = Stage.SENTRIES
	stage_age = 0.0
	live_ids.clear()
	if checkpoint == Stage.SENTRIES:
		wrecks.clear()
	_spawn_sentries(checkpoint != Stage.SENTRIES)
	var spawn: Vector2 = $Second/Spawn.global_position
	if checkpoint == Stage.SUCTION:
		spawn = suction_location
	elif checkpoint == Stage.COMBAT:
		spawn = $Second/CombatRetry.global_position
	hero.restore_player(spawn, hero.max_health, [&"pulse_gun"])
	hero.scatter_unlocked = true
	hero.pressure_limited = true
	hero.pressure = starting_pressure
	hero.selected_mode = hero.AttackMode.LASER
	if checkpoint == Stage.SUCTION:
		_begin_suction()
	elif checkpoint == Stage.COMBAT:
		_prepare_arrival()
		intake = _reference_to_world(INTAKE_ON_REFERENCE)
		entry_frame = ENTRY.BATTLE_READY
		entry.show_frame(ENTRY.BATTLE_READY)
		entry.show()
		_handoff()
	camera.offset = Vector2.ZERO
	shake_left = 0.0
	impact_shake = 0.0
	_update_camera()
	camera.reset_smoothing()
	_refresh_hud()


func _spawn_sentries(cleared: bool) -> void:
	for marker_name in SENTRY_MARKERS:
		var marker: Marker2D = map.get_node("Markers/" + marker_name)
		var unit = SENTRY.instantiate()
		unit.set_script(FLOATING)
		unit.entity_id = marker.object_id
		unit.position = marker.global_position
		unit.screen_detection = true
		unit.alternating_attacks = true
		unit.configure(hero, _sentry_visible, enemy_shots)
		sentries.add_child(unit)
		if cleared:
			unit.restore_combat_state({"entity_id": unit.entity_id, "health": 0})
			unit.model.head.hide()
		else:
			live_ids[unit.entity_id] = true
			unit.died.connect(_sentry_defeated.bind(unit), CONNECT_ONE_SHOT)


func _sentry_visible(unit: Node2D) -> bool:
	return unit.is_model_on_screen() and combat.cast_wall(unit.global_position, hero.global_position).is_empty()


func _sentry_defeated(entity_id: StringName, unit: Node2D) -> void:
	if stage != Stage.SENTRIES or not live_ids.erase(entity_id):
		return
	var at := unit.global_position
	wrecks.append({"at": at, "angle": unit.rotation})
	unit.model.head.hide()
	if live_ids.is_empty() and not hero.is_dead:
		_begin_suction()


func _begin_suction() -> void:
	suction_location = hero.global_position
	_prepare_arrival()
	intake = _reference_to_world(INTAKE_ON_REFERENCE)
	stage = Stage.SUCTION
	stage_age = 0.0
	entry_time = 0.0
	entry_frame = 1
	entry.show_frame(1)
	entry.show()
	suction_sound.global_position = intake
	suction_sound.play()
	var rng := RandomNumberGenerator.new()
	rng.seed = 24373
	var inlet_x := second.to_local(intake).x
	for i in 63:
		dust.append(Vector3(rng.randf_range(inlet_x - 665.0, inlet_x + 510.0),
			rng.randf_range(-170.0, 164.0), rng.randf()))


func _reference_to_world(point: Vector2) -> Vector2:
	return entry.reference_canvas_transform() * (point * 0.5)


func _prepare_arrival() -> void:
	# Movement is baked into the entry texture. Seed the hidden live body only
	# once from the final frame, using its head and tail foot anchors.
	var tail := _reference_to_world(ENTRY_TAIL_FOOT)
	var head := _reference_to_world(ENTRY_HEAD_FOOT)
	var route := Curve2D.new()
	route.add_point(tail)
	route.add_point(head)
	boss.route = route
	boss.progress = route.get_baked_length()
	boss.section_spacing = boss.progress / (boss.parts.size() - 1)
	boss._place_sections(false)
	boss.visual.update_pose(false)
	sound.stop()


func _advance_entry(dt: float) -> void:
	entry_time += dt
	var next := mini(ENTRY.BATTLE_READY, 1 + floori(entry_time * ENTRY.FPS + 0.0001))
	for i in GRIP_FEEDBACK.size():
		var event_frame := ENTRY.FIRST_GRIP if i == 0 else ENTRY.BOTH_GRIPS
		if entry_frame < event_frame and next >= event_frame:
			var at := _reference_to_world(GRIP_FEEDBACK[i])
			_play_at(IMPACT, at, -5.0, 0.80 + i * 0.13)
			combat.fx.spawn(combat.FX.ARMOR, at, 0.0, 0.22)
	if next != entry_frame:
		entry_frame = next
		entry.show_frame(next)
	if next == ENTRY.BATTLE_READY and _tail_landed():
		_handoff()


func _physics_process(dt: float) -> void:
	if not ready_for_input:
		return
	if hero.is_dead:
		runner.encounter_velocity = Vector2.ZERO
		pull = Vector2.ZERO
		return
	stage_age += dt
	match stage:
		Stage.SUCTION:
			_advance_suction(dt)
		Stage.CLIMB:
			_advance_entry(dt)
		Stage.INTAKE_CAPTURE:
			if capture_art.advance(dt):
				suction_sound.stop()
				runner.finish_intake_capture()
				_refresh_hud()
				death_menu.show_death(true, "重试将回到预警开始时")
		Stage.COMBAT:
			if preview_movement_only:
				stride.advance(dt)
			elif not preview_legacy_combat:
				skills.advance(dt)
				if stage == Stage.COMPLETE:
					body_layers.hide_layers()
			elif combat.state == combat.Step.DONE:
				stage = Stage.COMPLETE
	scrap_layer.queue_redraw()


func _advance_suction(dt: float) -> void:
	stage_age = minf(stage_age, SUCTION_SECONDS)
	entry_frame = mini(ENTRY.SUCTION_END, 1 + floori(ENTRY.SUCTION_END * stage_age / SUCTION_SECONDS))
	entry.show_frame(entry_frame)
	var foot := runner.feet.global_position
	sheltered = _cover_blocks(intake, foot)
	if sheltered:
		_clear_pull()
		return
	var strength := 0.8 * smoothstep(1.0, 4.0, stage_age) + 0.2 * smoothstep(4.0, SUCTION_SECONDS, stage_age)
	var ideal := foot.direction_to(intake) * maximum_pull * strength
	pull = pull.move_toward(ideal, dt * 600.0)
	runner.encounter_velocity = pull


func _resolve_suction_after_move() -> void:
	if stage == Stage.COMBAT and not preview_legacy_combat and not preview_movement_only and not hero.is_dead:
		skills.after_player_move()
		return
	if stage != Stage.SUCTION or hero.is_dead:
		return
	var foot := runner.feet.global_position
	sheltered = _cover_blocks(intake, foot)
	if sheltered:
		_clear_pull()
	if stage_age < SUCTION_SECONDS - 0.00001:
		return
	_clear_pull()
	if sheltered:
		stage = Stage.CLIMB
		stage_age = 0.0
		entry_frame = ENTRY.SUCTION_END + 1
		entry_time = (entry_frame - 1) / ENTRY.FPS
		entry.show_frame(entry_frame)
		suction_sound.stop()
		return
	stage = Stage.INTAKE_CAPTURE
	stage_age = 0.0
	entry_frame = ENTRY.SUCTION_END
	entry.show_frame(entry_frame)
	capture_art.begin(foot, intake, lip.global_position, second.global_transform.y.normalized())
	runner.begin_intake_capture()


func _clear_pull() -> void:
	pull = Vector2.ZERO
	runner.encounter_velocity = Vector2.ZERO


func _valve_center(cover: CollisionPolygon2D) -> Vector2:
	return cover.to_global(cover.polygon[0].lerp(cover.polygon[2], 0.5))


func _cover_blocks(from: Vector2, to: Vector2) -> bool:
	return _blocking_valve(from, to) != null


func _blocking_valve(from: Vector2, to: Vector2) -> CollisionPolygon2D:
	var first: CollisionPolygon2D
	var distance := INF
	for cover in covers:
		if not cover_is_live(cover):
			continue
		var a := cover.to_local(from)
		var b := cover.to_local(to)
		for i in cover.polygon.size():
			var hit: Variant = Geometry2D.segment_intersects_segment(a, b, cover.polygon[i],
				cover.polygon[(i + 1) % cover.polygon.size()])
			if hit == null:
				continue
			var gap := from.distance_squared_to(cover.to_global(hit))
			if gap < distance:
				distance = gap
				first = cover
	return first


func _tail_landed() -> bool:
	for part in boss.parts:
		if not combat.body_fits(part.global_position, part.radius):
			return false
	var tail = boss.parts[-1]
	var rear: Vector2 = tail.global_position - boss.axes[-1] * (tail.radius + 12.0 * boss_size_ratio)
	return second.to_local(rear).y < lip.position.y - tail.radius and combat.body_fits(rear, 9.0 * boss_size_ratio)


func _handoff() -> void:
	suction_sound.stop()
	runner.encounter_velocity = Vector2.ZERO
	stage = Stage.COMBAT
	stage_age = 0.0
	handoff_frame = Engine.get_physics_frames()
	boss._place_sections(false)
	if not preview_legacy_combat:
		_apply_deck_pulse()
		boss.hide()
		boss.set_physics_process(false)
		stride.begin(self)
		if not preview_movement_only:
			skills.begin(self)
		impact_shake = 0.14
		return
	for sprite in boss.visual.sprites:
		sprite.position = Vector2.ZERO
	boss.visual.bind_landing(entry)
	boss.show()
	combat.begin_from_landing(self)
	entry.hide()
	boss.set_physics_process(true)
	impact_shake = 0.14


func _apply_deck_pulse() -> void:
	if prior_pulse_target_mask >= 0:
		return
	var gun = runner.pulse_gun
	prior_pulse_target_mask = gun.extra_pulse_target_mask
	gun.extra_pulse_target_mask |= skills.COPPER_PULSE_LAYER


func _restore_deck_pulse() -> void:
	if prior_pulse_target_mask < 0 or not is_instance_valid(runner) or not is_instance_valid(runner.pulse_gun):
		return
	runner.pulse_gun.cancel()
	runner.pulse_gun.extra_pulse_target_mask = prior_pulse_target_mask
	prior_pulse_target_mask = -1


func _resume_after_claw(route: Curve2D) -> void:
	var claw = combat.opening_claw
	boss.route = route
	boss.progress = route.get_baked_length()
	boss.section_spacing = boss.progress / (boss.parts.size() - 1)
	boss._place_sections(true)
	boss.visual.bind_recovered(claw.recovery_canvas(), claw.clip)
	boss.modulate.a = 1.0
	claw.body.hide()


func _draw_scrap_and_dust() -> void:
	if stage not in [Stage.SENTRIES, Stage.SUCTION]:
		return
	for i in wrecks.size():
		var at: Vector2 = wrecks[i].at
		var travel := 0.0
		if stage == Stage.SUCTION:
			var finish := SUCTION_SECONDS - (wrecks.size() - 1 - i) * 0.125
			travel = smoothstep(0.17 + i * 0.16, finish, stage_age)
		if travel >= 1.0:
			continue
		var point := at.lerp(intake, travel) if stage == Stage.SUCTION else at
		point.y -= sin(travel * PI) * 27.0
		scrap_layer.draw_set_transform(scrap_layer.to_local(point), wrecks[i].angle + travel * 11.0, Vector2.ONE * lerpf(1.0, 0.18, smoothstep(0.76, 1.0, travel)))
		scrap_layer.draw_texture_rect(scrap_orb, Rect2(-18, -18, 36, 36), false, Color("#96847f"))
		scrap_layer.draw_rect(Rect2(-19, 4, 7, 3), Color("#a77359"))
	scrap_layer.draw_set_transform(Vector2.ZERO)
	if stage != Stage.SUCTION:
		return
	# Integrate a ramp instead of changing the dust phase when the wind picks up.
	var wind_clock := 0.31 * stage_age + 0.073 * stage_age * stage_age
	for grain in dust:
		var seed := second.to_global(Vector2(grain.x, grain.y))
		if not map.is_walkable_point(seed) or _cover_blocks(intake, seed):
			continue
		var phase := fposmod(grain.z + wind_clock, 1.0)
		var at := seed.lerp(intake, phase)
		if not map.is_walkable_point(at) or _cover_blocks(intake, at):
			continue
		var streak := at.direction_to(intake) * lerpf(4.0, 15.0, stage_age / SUCTION_SECONDS)
		if _cover_blocks(intake, at + streak):
			continue
		scrap_layer.draw_line(scrap_layer.to_local(at), scrap_layer.to_local(at + streak),
			Color(0.83, 0.67, 0.49, 0.53 * sin(phase * PI)), 1.5)
	for cover in covers:
		if not cover_is_live(cover):
			continue
		var center := _valve_center(cover)
		var downwind := center.direction_to(intake)
		var crosswind := downwind.orthogonal()
		var width := 0.0
		for vertex in cover.polygon:
			width = maxf(width, absf((cover.to_global(vertex) - center).dot(crosswind)))
		for side: float in [-1.0, 1.0]:
			var phase := fposmod(wind_clock * 1.6 + side * 0.18, 1.0)
			var start := center + downwind * lerpf(-44.0, 41.0, phase)
			start += crosswind * side * (width + 7.0 + 6.0 * sin(PI * phase))
			var streak := downwind * 11.0 + crosswind * side * (0.5 - phase) * 8.0
			if map.is_walkable_point(start) and not _cover_blocks(intake, start) and not _cover_blocks(intake, start + streak):
				scrap_layer.draw_line(scrap_layer.to_local(start), scrap_layer.to_local(start + streak),
					Color(0.84, 0.68, 0.50, 0.68 * sin(PI * phase)), 2.0)
	if not sheltered and pull.length_squared() > 45.0 * 45.0:
		var foot := scrap_layer.to_local(runner.feet.global_position)
		var behind := -pull.normalized() * (3.0 + 5.0 * absf(sin(stage_age * 28.0)))
		for offset: float in [-4.0, 4.0]:
			var boot := foot + Vector2(offset, 0.0)
			scrap_layer.draw_line(boot, boot + behind, Color(0.82, 0.64, 0.44, 0.66), 1.3)


func _play_at(clip: AudioStream, at: Vector2, gain: float, pitch: float) -> void:
	sound.stream = clip
	sound.global_position = at
	sound.volume_db = gain
	sound.pitch_scale = pitch
	sound.play()


func _update_camera() -> void:
	var focus := hero.global_position + FORWARD * 92.0
	var zoom := camera_zoom
	if stage in [Stage.SUCTION, Stage.CLIMB]:
		var head := intake.lerp(_reference_to_world(ENTRY_HEAD_FOOT),
			smoothstep(ENTRY.BODY_PULL, ENTRY.BATTLE_READY, float(entry_frame)))
		focus = hero.global_position.lerp(head, 0.39)
		zoom = minf(camera_zoom, 570.0 / maxf(650.0, hero.global_position.distance_to(head)))
	elif stage == Stage.INTAKE_CAPTURE or (stage == Stage.COMBAT and skills.capturing):
		var body := capture_art.global_position
		var opening := intake if stage == Stage.INTAKE_CAPTURE else skills.mouth_world
		var span := (body - opening).abs() + Vector2(244.0, 202.0)
		var fit := get_viewport_rect().size / span
		focus = body.lerp(opening, 0.5)
		zoom = minf(camera_zoom, minf(fit.x, fit.y))
	camera.position = focus
	camera.zoom = camera.zoom.lerp(Vector2.ONE * zoom, minf(1.0, get_process_delta_time() * 6.0))


func _refresh_hud() -> void:
	story_text.text = "回流清运机 · 哨机甲板"
	var opening := stage == Stage.COMBAT and stride.opening_active
	combat_text.text = "小一 %d/%d · %s" % [hero.health, hero.max_health,
		"回流清运机 %d/%d" % [combat.health, combat.combat_health] if stage == Stage.COMBAT else "哨机余数 %d" % live_ids.size()]
	if opening:
		combat_text.text = "小一 %d/%d" % [hero.health, hero.max_health]
	elif stage == Stage.COMBAT and preview_movement_only:
		combat_text.text = "小一 %d/%d · 双爪移动演练" % [hero.health, hero.max_health]
	match stage:
		Stage.SENTRIES: action_text.text = "清理甲板哨机"
		Stage.SUCTION:
			var cue := "阀体挡住吸力" if sheltered else ("强吸 · 躲到阀体背后" if stage_age >= 4.0 else "寻找阀体掩护")
			action_text.text = "%s · %.1f 秒" % [cue, SUCTION_SECONDS - stage_age]
		Stage.INTAKE_CAPTURE:
			action_text.text = "小一被卷向吸入口"
		Stage.CLIMB:
			action_text.text = "机身逐节登台" if entry_frame >= ENTRY.BODY_PULL else "双爪扣沿"
		Stage.COMBAT:
			if preview_movement_only:
				action_text.text = stride.debug_line() if stride.debug else "留意爪尖与钢板接缝"
			elif opening:
				action_text.text = "双爪撑身" if stride.state in [stride.State.LANDING, stride.State.RISE] else "开局让位 · 等待双爪落稳"
				if stride.debug:
					action_text.text += " · " + stride.debug_line()
			elif not preview_legacy_combat:
				action_text.text = "越阀横扫" if skills.over_valve else skills.LABELS[skills.active]
				if stride.debug:
					action_text.text = stride.debug_line() if skills.active == skills.Skill.NONE else skills.debug_line()
				if skills.capturing:
					action_text.text = "小一被卷向吸入口"
			elif combat.state == combat.Step.OPENING_CLAW:
				action_text.text = "重爪落点已锁定" if combat.opening_claw.locked else "重爪抬肘 · 留意落点"
			elif combat.state == combat.Step.DECK_RECOVERY:
				action_text.text = "尾段正在收回甲板"
			else:
				action_text.text = "回流清运机已登台"
		Stage.COMPLETE: action_text.text = "回流清运机已停机"
	if hero.is_dead:
		action_text.text = "信号中断" if stage == Stage.INTAKE_CAPTURE else "小一停止行动 · R 从检查点重试"
	controls_text.text = "WASD 移动 · 左键攻击 · 1/2 切换"
	shortcuts_text.text = "R 从检查点重试 · F9 跳到 Boss"
	if stage == Stage.COMBAT and not preview_legacy_combat:
		shortcuts_text.text += " · O 爪尖调试"


func _draw_floor_cues() -> void:
	pass


func _unhandled_input(event: InputEvent) -> void:
	if not ready_for_input or not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.physical_keycode == KEY_R:
		_retry_checkpoint()
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_F9 and not preview_legacy_combat:
		_restart_at(Stage.COMBAT)
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_O and not preview_legacy_combat:
		stride.debug = not stride.debug
		stride.queue_redraw()
		get_viewport().set_input_as_handled()


func _retry_checkpoint() -> void:
	var checkpoint := Stage.COMBAT if stage == Stage.COMBAT else Stage.SENTRIES
	if stage in [Stage.SUCTION, Stage.CLIMB, Stage.INTAKE_CAPTURE]:
		checkpoint = Stage.SUCTION
	_restart_at(checkpoint)


# 新增。两个计时器从同一命中拍开始，真实时间彼此独立。
func apply_melee_hit(amount: int, force_lethal := false, impact := Callable()) -> bool:
	if hero.is_dead or _applying_melee or stage != Stage.COMBAT or preview_legacy_combat or stride.opening_active:
		return false
	var transaction := _melee_feedback_epoch
	var impact_time_us := Time.get_ticks_usec()
	var health_before: int = hero.health
	_applying_melee = true
	if force_lethal:
		runner.die_from_environment()
	else:
		hero.apply_damage(amount)
	_applying_melee = false
	if transaction != _melee_feedback_epoch or hero.health >= health_before:
		return false
	if impact.is_valid():
		impact.call()
	_melee_hitstop_due_us = impact_time_us + roundi(CLAW_HITSTOP_SECONDS * 1000000.0)
	if _melee_hitstop_timer == null:
		_melee_saved_scale = Engine.time_scale
		_melee_hitstop_timer = get_tree().create_timer(CLAW_HITSTOP_SECONDS, true, false, true)
		_melee_hitstop_callback = _finish_melee_hitstop.bind(transaction)
		_melee_hitstop_timer.timeout.connect(_melee_hitstop_callback, CONNECT_ONE_SHOT)
	else:
		_melee_hitstop_timer.time_left = CLAW_HITSTOP_SECONDS
	Engine.time_scale = CLAW_HITSTOP_SCALE
	if hero.is_dead and _melee_death_timer == null:
		_melee_death_due_us = impact_time_us + 400000
		_melee_death_timer = get_tree().create_timer(0.4, true, false, true)
		_melee_death_callback = _finish_melee_death.bind(transaction)
		_melee_death_timer.timeout.connect(_melee_death_callback, CONNECT_ONE_SHOT)
	return true


# 替换现有 died 信号入口。环境非近战死亡仍走现有结算。
func _on_hero_died() -> void:
	if _applying_melee or _melee_death_timer != null or death_menu.page == MENUS.Page.DEATH:
		return
	_on_deck_death()


# 新增。
func _finish_melee_hitstop(transaction: int) -> void:
	if transaction != _melee_feedback_epoch:
		return
	# 倍率切换恰好发生在处理计时器的同一帧时，先用单调时钟核对。
	var remaining_us := _melee_hitstop_due_us - Time.get_ticks_usec()
	if remaining_us > 0:
		_melee_hitstop_timer = get_tree().create_timer(remaining_us / 1000000.0, true, false, true)
		_melee_hitstop_timer.timeout.connect(_melee_hitstop_callback, CONNECT_ONE_SHOT)
		return
	_melee_hitstop_timer = null
	_melee_hitstop_callback = Callable()
	_restore_melee_time_scale()


func _restore_melee_time_scale() -> void:
	# 本效果还持有暂停倍率时恢复原值，保留其他独立效果刚设置的倍率。
	if is_equal_approx(Engine.time_scale, CLAW_HITSTOP_SCALE):
		Engine.time_scale = _melee_saved_scale


func _finish_melee_death(transaction: int) -> void:
	if transaction != _melee_feedback_epoch:
		return
	var remaining_us := _melee_death_due_us - Time.get_ticks_usec()
	if remaining_us > 0:
		_melee_death_timer = get_tree().create_timer(remaining_us / 1000000.0, true, false, true)
		_melee_death_timer.timeout.connect(_melee_death_callback, CONNECT_ONE_SHOT)
		return
	_melee_death_timer = null
	_melee_death_callback = Callable()
	if stage == Stage.COMBAT and hero.is_dead and death_menu.page != MENUS.Page.DEATH:
		_on_deck_death()


# 新增。离场、重试或主动取消，在复活玩家或切换场景前调用。
func _clear_melee_feedback() -> void:
	_melee_feedback_epoch += 1
	_applying_melee = false
	if _melee_hitstop_timer != null:
		if _melee_hitstop_timer.timeout.is_connected(_melee_hitstop_callback):
			_melee_hitstop_timer.timeout.disconnect(_melee_hitstop_callback)
		_restore_melee_time_scale()
	if _melee_death_timer != null and _melee_death_timer.timeout.is_connected(_melee_death_callback):
		_melee_death_timer.timeout.disconnect(_melee_death_callback)
	_melee_hitstop_timer = null
	_melee_death_timer = null
	_melee_hitstop_callback = Callable()
	_melee_death_callback = Callable()
	_melee_hitstop_due_us = 0
	_melee_death_due_us = 0


func _on_deck_death() -> void:
	if stage == Stage.COMBAT and not preview_legacy_combat:
		skills.remnant.cancel_shot()
		suction_sound.stop()
		_clear_pull()
		death_menu.show_death(true, "重试将回到甲板接战时")


func _return_home() -> void:
	_clear_melee_feedback()
	_restore_deck_pulse()
	death_menu.close_and_resume()
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _exit_tree() -> void:
	_clear_melee_feedback()
	_restore_deck_pulse()
