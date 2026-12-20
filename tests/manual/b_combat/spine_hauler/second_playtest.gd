extends "playtest.gd"
## Upper-deck encounter with the authored climb and fixed gun-bank fight.

signal story_defeated(broken_valves: int)
signal refill_audio_active_changed(active: bool)

const SENTRY := preload("res://scenes/enemies/sentry/sentry.tscn")
const FLOATING := preload("res://tests/manual/b_combat/floating_sentry.gd")
const PULL_PLAYER := preload("second_player.gd")
const COMBAT := preload("second_combat.gd")
const SENTRY_HEADS := preload("res://tests/manual/b_combat/art/sentry/head_16dir_a.png")
const IMPACT := preload("res://tests/manual/b_combat/audio/enemy_hit.wav")
const SUCTION := preload("art/second_encounter/suction/intake_wind.wav")
const INTAKE_CAPTURE := preload("suction_capture.gd")
const SENTRY_WRECK_INTAKE := preload("sentry_wreck_intake.gd")
const SENTRY_INTAKE_VFX := preload("sentry_intake_vfx.gd")
const SENTRY_INTAKE_CLANG := preload("res://assets/audio/mechanicals/02_shell_hit.wav")
const SENTRY_INTAKE_VENT := preload("res://assets/audio/mechanicals/08_duct_latch.wav")
const SENTRY_INTAKE_TAIL := 0.40
const MENUS := preload("res://scenes/gameplay/game_menus.gd")
const CLAW_STRIDE := preload("claw_stride.gd")
const PHASE_ONE_PALETTE := preload("phase_one_palette.tres")
const SCATTER_STATION := preload("second_scatter_station.gd")
const BARRAGE := preload("second_barrage.gd")
const BARRAGE_AUDIO := preload("res://scenes/gameplay/spine_hauler_second_audio.gd")
const BARRAGE_ART := preload("second_barrage_art.gd")
const BARRAGE_SALVAGE := preload("second_barrage_salvage.gd")
const BOSS_HEALTH_BAR := preload("res://scenes/enemies/boss_health_bar.gd")
const CHASE_HEALTH_HUD := preload("res://scenes/gameplay/spine_hauler_health_hud.gd")
const RETREAT_TO_NEXT_SECTION := "小一，退到下一段。"
const LEAVE_FIRE_LINE := "侧移，离开炮线。"
const BREAK_LOCKS := "打断两侧的锁。"
const IMMEDIATE_HINT_STATES := [&"advance_warning", &"advance", &"warning", &"firing",
	&"head_warning", &"head_attack", &"laser_residue", &"open", &"breach_deploy", &"siege_deploy", &"finisher_ready"]
const EMPTY_SCATTER_HINT := "神明：小一，去阀体后面的临时脊液补给处补能。"
const EMPTY_SCATTER_HINT_SECONDS := 4.0
const FINISHER := preload("res://scenes/gameplay/spine_hauler_finisher.gd")
const BARRAGE_RETRY_KEY := KEY_P
const DEPLOY_SERVO := preload("res://assets/audio/mechanicals/07_duct_slide.wav")
const DEPLOY_LATCH := preload("res://assets/audio/mechanicals/01_connector_seat.wav")
const CRAWL_GRIP := preload("res://assets/audio/mechanicals/02_gripper_extend.wav")
const SIEGE_SERVO := preload("res://assets/audio/mechanicals/04_compressor_spinup.wav")
const SPLIT_LAYERS := preload("art/second_encounter/split/hauler_split_layers.gd")
const VALVE2_WRECK := preload("second_valve2_wreck.gd")
const CHASE_VALVE_ART := preload("second_barrage_valve_art.gd")
const SENTRY_MARKERS := [&"ExitSentry", &"Sentry03", &"Sentry04", &"Sentry05", &"Sentry06"]
const ENTRY := preload("heavy_entry_art.gd")
const REFILL_CHARGING := preload("res://assets/audio/spine_hauler_second/refill/charging.wav")
const REFILL_COMPLETE := preload("res://assets/audio/spine_hauler_second/refill/complete.wav")
const INTAKE_ON_REFERENCE := Vector2(756, 646)
const SUCTION_SECONDS := 5.0
const STORY_CAMERA_BLEND_SECONDS := 0.5
const PLAYER_BARRIER_LAYER := 6
const ENTRY_HEAD_FOOT := Vector2(1102, 203)
const ENTRY_TAIL_FOOT := Vector2(750, 376)
const GRIP_FEEDBACK := [Vector2(691, 473), Vector2(807, 409)]
const HEAVY_BODY_SCALE := 1.12
const TURN_CLEARANCE := 64.0
const TURN_END := 1136.0
const CLAW_HITSTOP_SCALE := 0.05
const CLAW_HITSTOP_SECONDS := 0.07
const SCATTER_REFILL_SECONDS := 1.25
const CHASE_SCATTER_STATION_GAP := 76.0
const BARRAGE_BANK_ROWS := [-108.0, -36.0, 36.0, 108.0]
const BARRAGE_DECK_MIN_Y := -207.0
const BARRAGE_DECK_MAX_Y := 197.0
const BARRAGE_BODY_FRONT := 42.0
# The planted claws reach 89 px forward in the advance sheets.
const BARRAGE_HEAD_FRONT := 96.0
const BARRAGE_HEAD_FOOT_HALF_SPAN := 36.0
const FINISHER_REACH := 68.0
const BARRAGE_HEALTH_PHASES: Array[int] = [BARRAGE.OVERLOAD_HEALTH, BARRAGE.BREACH_HEALTH]
const CHASE_HEALTH_PHASES: Array[int] = [BARRAGE.CHASE_OVERLOAD_FLOOR, BARRAGE.CHASE_BREACH_FLOOR]
# Center above the opaque bounds of the last docking frame.
const BARRAGE_HEALTH_OFFSET := Vector2(-19, -76)
const BARRAGE_HEALTH_SCALE := 1.5
# Leave clearance for the raised forearm silhouette through the rear turn and docking.
const BARRAGE_GATE_OFFSET := 224.0

enum Stage { SENTRIES, SUCTION, CLIMB, COMBAT, COMPLETE, INTAKE_CAPTURE }

@export var maximum_pull := 136.0
@export_range(0.5, 1.0, 0.01) var boss_size_ratio := 0.91
@export var preview_legacy_combat := false
@export var phase_one_pixel_palette := false
@export var stationary_barrage := false
@export var barrage_chase_enabled := false
@export var preview_exposed_copper_core := false
@export var preview_remnant_laser := false
@export var preview_hide_boss_health := false
@export_range(1.5, 6.0, 0.1) var battle_suction_seconds := 3.0
@export_range(70.0, 250.0, 1.0) var crawl_stop_distance := 158.0
@export_range(95.0, 320.0, 1.0) var crawl_start_distance := 202.0

@onready var second: Node2D = $Second
@onready var combat: COMBAT = $Second/Combat
@onready var lip: Marker2D = $Second/SteelLip
@onready var entry: ENTRY = $EntryArt
@onready var world_actors: Node2D = $WorldActors
@onready var body_layers := SPLIT_LAYERS.new()
@onready var barrage_position: Marker2D = $Second/BarragePosition
@onready var scatter_stations: Array[SCATTER_STATION] = [
	$Second/Valve3ScatterStation, $Second/Valve4ScatterStation,
]

var runner: PULL_PLAYER
var story_active := false
var _story_bound := false
var _story_sentries: Array[Node2D] = []
var _story_player_callback: Callable
var _story_player_mask: int
var _story_camera_smoothing := false
var _story_camera_speed := 0.0
var _story_camera_entry_offset := Vector2.ZERO
var _story_camera_blend_left := 0.0
var stage := Stage.SENTRIES
var stage_age := 0.0
var _trial_logging := false
var _trial_state := ""
var _refilling_station: SCATTER_STATION
var _refill_elapsed := 0.0
var _refill_hint_left := 0.0
var _refill_hint_during_charge := false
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
var _refill_sound := AudioStreamPlayer.new()
var capture_art := INTAKE_CAPTURE.new()
var sentry_wreck_intake: SENTRY_WRECK_INTAKE
var sentry_intake_vfx: SENTRY_INTAKE_VFX
var _sentry_intake_hits: AudioStreamPlayer2D
var death_menu: MENUS
var stride := CLAW_STRIDE.new()
var skills := preload("second_skills.gd").new()
var barrage: BARRAGE
var barrage_audio: BARRAGE_AUDIO
var barrage_art: BARRAGE_ART
var barrage_salvage: BARRAGE_SALVAGE
var barrage_health_bar: CanvasItem
var chase_health_hud: CHASE_HEALTH_HUD
var barrage_finisher: FINISHER
var _barrage_health_flash := 0.0
var _barrage_barrier: CollisionPolygon2D
var barrage_contact_span: Vector2
var _barrage_perimeter := PackedVector2Array()
var _barrage_head_band_end := 0.0
var _barrage_hint := ""
var _barrage_shutdown: Tween
var preview_movement_only := false
var preview_low_sweep_valve := false
var live_ids: Dictionary = {}
var wrecks: Array[Dictionary] = []
var covers: Array[CollisionPolygon2D] = []
signal chase_valve_broken(index: int, at: Vector2)
signal chase_valve_hit(index: int, remaining: int, at: Vector2)
const CHASE_VALVE_MAX_HEALTH := 2
const CHASE_VALVE_NAMES := ["Valve3", "Valve4", "Valve2", "Valve1"]
var chase_valves: Array[CollisionPolygon2D] = []
var barrage_stops := PackedVector2Array()
var _chase_fixtures: Array[Dictionary] = []
var _barrage_origin := Vector2.ZERO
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
var _core_shake_axis := Vector2.ZERO
var _core_shake_left := 0.0


func _enter_tree() -> void:
	if _story_bound:
		return
	super._enter_tree()
	if preview_legacy_combat:
		return
	_configure_deck($Map, true)


func prepare_story_map(story_map: Node2D) -> void:
	_configure_deck(story_map, false)


func bind_story(story_map: Node2D, player: PULL_PLAYER, story_camera: Camera2D,
		story_exit: Node2D, story_menus: MENUS, scatter_capacity: int) -> void:
	_story_bound = true
	map = story_map
	hero = player
	camera = story_camera
	exit_door = story_exit
	death_menu = story_menus
	starting_pressure = scatter_capacity


func _configure_deck(deck_map: Node2D, move_exit: bool) -> void:
	$Second/Combat/FarLine.position.x = TURN_END
	var deck_to_map: Transform2D = deck_map.transform.affine_inverse() * $Second.transform
	if preview_low_sweep_valve:
		_add_low_valve(deck_to_map * Vector2(680.0, -16.0))
	var door := deck_map.get_node("Markers/Door") as Node2D
	if move_exit:
		var door_at: Vector2 = deck_to_map.affine_inverse() * door.position
		door_at.x = $Second/BarragePosition.position.x + BARRAGE_GATE_OFFSET if uses_stationary_barrage() else TURN_END + 24.0
		door.position = deck_to_map * door_at
	if uses_stationary_barrage():
		door.footprint.y = 472.0
		var valve3_offset := Vector2(426.0, 0.0)
		deck_map.get_node("Covers/Valve3").position += deck_to_map.basis_xform(valve3_offset)
		$Second/Valve3ScatterStation.position += valve3_offset
	for name: String in ["SpineSegment05", "SpineSegment06"]:
		var deck := deck_map.get_node("Floors/" + name)
		var top := deck.get_node("Top") as Polygon2D
		var underside := deck.get_node("Volume/Underside") as Polygon2D
		top.polygon = _wider_deck(top.polygon, deck_to_map)
		underside.polygon = _wider_deck(underside.polygon, deck_to_map, 20.0)
		for line: Line2D in [top.get_node("Rim")] + top.get_node("Ribs").get_children():
			line.points = _wider_deck(line.points, deck_to_map)
	var boundary := deck_map.get_node("Boundaries/Perimeter00/Collision") as CollisionPolygon2D
	boundary.polygon = _wider_deck(boundary.polygon, deck_to_map)
	var outline := boundary.polygon.duplicate()
	outline.append(outline[0])
	deck_map.get_node("BoundaryDebug/Perimeter00").points = outline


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
	if not _story_bound:
		_bind_preview_nodes()
	runner = hero as PULL_PLAYER
	# Scale the entry about the steel lip so both grips stay on its line.
	var grip_center: Vector2 = GRIP_FEEDBACK[0].lerp(GRIP_FEEDBACK[1], 0.5)
	var deck_anchor := _reference_to_world(grip_center)
	entry.scale *= boss_size_ratio
	entry.global_position += deck_anchor - _reference_to_world(grip_center)
	process_physics_priority = -10
	for container in [sentries, enemy_shots, scrap_layer, sound, suction_sound, capture_art, stride, skills]:
		add_child(container)
	_refill_sound.name = &"ScatterRefillSound"
	add_child(_refill_sound)
	_refill_sound.finished.connect(_on_refill_sound_finished)
	if not _story_bound:
		camera.position_smoothing_enabled = true
		camera.position_smoothing_speed = 7.0
		death_menu = MENUS.new()
		death_menu.name = "DeathMenu"
		if uses_stationary_barrage():
			_set_death_retry_shortcut()
		$HUD.add_child(death_menu)
		runner.protocol_after_move = _after_runner_move
		death_menu.retry_requested.connect(_retry_checkpoint)
		death_menu.title_requested.connect(_return_home)
	stride.opening_finished.connect(_refresh_hud)
	hero.died.connect(_on_hero_died)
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
		if phase_one_pixel_palette:
			entry.material = PHASE_ONE_PALETTE
			stride.art.use_phase_one_palette = true
			skills.art.use_phase_one_palette = true
		_prepare_sorted_actors()
		_prepare_breakable_valve2()
		if uses_stationary_barrage():
			_prepare_barrage()
		if not chase_valves.is_empty():
			_prepare_sentry_intake()
	if _story_bound:
		boss.hide()
		boss.set_physics_process(false)
		runner.pressure_changed.connect(_on_scatter_pressure_changed)
		combat.preview_near_line = true
		combat.queue_redraw()
		_build_hud()
		combat_text.hide()
		controls_text.hide()
		shortcuts_text.hide()
		panel.hide()
		_update_scatter_station_display()
		return
	await super._ready()


func _set_death_retry_shortcut() -> void:
	var retry_event := InputEventKey.new()
	retry_event.physical_keycode = BARRAGE_RETRY_KEY
	death_menu.death_retry_shortcut = Shortcut.new()
	death_menu.death_retry_shortcut.events = [retry_event]


func story_trigger_reached(world_position: Vector2) -> bool:
	return second.to_local(world_position).x >= $Second/Spawn.position.x


func lock_story_approach(safe_approach: Vector2) -> void:
	var seal := combat.boundary_shapes[0]
	var seam := seal.shape as RectangleShape2D
	var feet := runner.feet.shape as CircleShape2D
	var clearance := seam.size.x * 0.5 + feet.radius + runner.safe_margin
	# Old journeys could save on or past the red line before assembly.
	if seal.to_local(runner.feet.global_position).x >= -clearance:
		runner.global_position = safe_approach
		runner.velocity = Vector2.ZERO
		runner.reset_physics_interpolation()
	# Reuse the entrance seal while leaving sight lines and projectiles clear.
	var wall := combat.barriers[0]
	wall.collision_layer = 0
	wall.set_collision_layer_value(PLAYER_BARRIER_LAYER, true)
	runner.set_collision_mask_value(PLAYER_BARRIER_LAYER, true)
	seal.set_deferred("disabled", false)


func touches_story_approach_seal() -> bool:
	var wall := combat.barriers[0]
	for index in runner.get_slide_collision_count():
		if runner.get_slide_collision(index).get_collider() == wall:
			return true
	return false


func story_checkpoint_spawn() -> Vector2:
	return second.to_global(second.to_local(chase_valve_center(0)) + Vector2(-82.0, 0.0))


func owns_story_checkpoint() -> bool:
	return story_active and stage == Stage.COMBAT


func story_status_text() -> String:
	if _shows_chase_health():
		return ""
	return action_text.text if is_instance_valid(action_text) and action_text.visible else ""


func _shows_chase_health() -> bool:
	return stage == Stage.COMBAT and is_instance_valid(chase_health_hud) and chase_health_hud.visible


func warm_story_resources() -> void:
	if not _story_bound or DisplayServer.get_name() == "headless" or not is_inside_tree():
		return
	var warmup := CanvasLayer.new()
	warmup.name = &"HaulerSecondWarmup"
	warmup.layer = 1
	warmup.process_mode = Node.PROCESS_MODE_ALWAYS
	var holder := Node2D.new()
	holder.position = Vector2(24.0, 24.0)
	holder.scale = Vector2(0.05, 0.05)
	holder.modulate = Color(1.0, 1.0, 1.0, 0.01)
	warmup.add_child(holder)

	var station := SCATTER_STATION.new()
	holder.add_child(station)

	var palette_probe := Sprite2D.new()
	palette_probe.texture = entry.texture if entry.texture != null else SENTRY_HEADS
	palette_probe.material = PHASE_ONE_PALETTE
	holder.add_child(palette_probe)

	if sentry_wreck_intake != null:
		var intake_probe := Sprite2D.new()
		intake_probe.texture = SENTRY_HEADS
		intake_probe.material = sentry_wreck_intake._mouth_material()
		holder.add_child(intake_probe)

	var sheets: Array[Texture2D] = [
		CHASE_VALVE_ART.ATLAS,
		BARRAGE_ART.LANDING_EXTENSION,
		BARRAGE_ART.SKULL_CRAWL,
		BARRAGE_ART.CLAW_LEFT,
		BARRAGE_ART.CLAW_RIGHT,
		BARRAGE_ART.BAY_CRAWL,
		BARRAGE_ART.TAIL_CRAWL,
		BARRAGE_ART.JOINT_CRAWL,
		BARRAGE_ART.HEAD_DOCK,
		BARRAGE_ART.BAY_DOCK,
		BARRAGE_ART.TAIL_POSES,
		BARRAGE_ART.COUPLER_POSES,
		BARRAGE_ART.BAY_STATES,
		BARRAGE_ART.BAY_RECOIL,
		BARRAGE_ART.BREACH_BANK,
		BARRAGE_ART.WEAPON_CHANGE,
		BARRAGE_ART.SIEGE_READY,
		BARRAGE_ART.SIEGE_OPEN,
		BARRAGE_ART.SIEGE_RECOIL,
		BARRAGE_ART.SIEGE_HATCH,
		BARRAGE_ART.ADVANCE_HEAD,
		BARRAGE_ART.ADVANCE_LONG_HEAD,
		BARRAGE_ART.ADVANCE_EXTENDED_HEAD,
		BARRAGE_ART.ADVANCE_CANNONS,
	]
	for sheet in sheets:
		var sprite := Sprite2D.new()
		sprite.texture = sheet
		holder.add_child(sprite)

	if barrage != null:
		for scene: PackedScene in barrage._effect_scenes.values():
			var effect := scene.instantiate() as Node2D
			if effect == null:
				continue
			if effect is PfxEffect:
				effect.show_actor = false
			holder.add_child(effect)

	add_child(warmup)
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(warmup):
		remove_child(warmup)
		warmup.free()


func begin_story(roster: Array[Node2D], resume_checkpoint := false) -> void:
	if not _story_bound or story_active or stage == Stage.COMPLETE:
		return
	_story_sentries = roster.duplicate()
	_story_player_callback = runner.protocol_after_move
	_story_player_mask = runner.collision_mask
	_story_camera_smoothing = camera.position_smoothing_enabled
	_story_camera_speed = camera.position_smoothing_speed
	story_active = true
	ready_for_input = true
	runner.protocol_after_move = _after_runner_move
	runner.set_collision_mask_value(PLAYER_BARRIER_LAYER, true)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 7.0
	if resume_checkpoint:
		_restart_at(Stage.COMBAT, true)
	else:
		_restart_at(Stage.SENTRIES, false, true)
	if runner.pressure == 0:
		_on_scatter_pressure_changed(0)


func retry_story() -> void:
	if story_active:
		_retry_checkpoint()


func abort_story_for_checkpoint() -> void:
	if not _story_bound or not story_active:
		return
	if is_instance_valid(barrage_finisher) and (barrage_finisher.waiting or barrage_finisher.playing):
		barrage.cancel()
	_clear_melee_feedback()
	suction_sound.stop()
	_clear_pull()
	if sentry_wreck_intake != null:
		sentry_wreck_intake.reset()
		sentry_intake_vfx.reset()
		sentry_intake_vfx.hide()
		_sentry_intake_hits.stop()
	for child in enemy_shots.get_children():
		enemy_shots.remove_child(child)
		child.queue_free()
	for unit in _story_sentries:
		if is_instance_valid(unit):
			var on_defeated := _sentry_defeated.bind(unit)
			if unit.died.is_connected(on_defeated):
				unit.died.disconnect(on_defeated)
			unit.show()
	live_ids.clear()
	wrecks.clear()
	combat.set_seals(false)
	_release_story_control()


func retain_story_wreck(offset_x: float) -> void:
	# The cannon line advances only along the deck's local X axis.
	barrage_art.position.x = clampf(offset_x, barrage_stops[-1].x - _barrage_origin.x, 0.0)
	barrage_art.present_finisher(BARRAGE_ART.FINISH_TAIL + 1.0)
	barrage_art.z_index = 0
	barrage_art.show()


func show_story_victory(broken_valves: int) -> void:
	stage = Stage.COMPLETE
	combat.preview_near_line = false
	combat.queue_redraw()
	exit_door.set_open(true)
	for index in mini(broken_valves, _chase_fixtures.size()):
		var fixture := _chase_fixtures[index]
		fixture.health = 0
		fixture.shattered = true
		fixture.visual.hide()
		fixture.occluder.hide()
		fixture.art.hide()
		_sync_chase_valve.call_deferred(index)


func _release_story_control() -> void:
	story_active = false
	ready_for_input = false
	_reset_scatter_refill()
	combat.preview_near_line = stage != Stage.COMPLETE
	combat.queue_redraw()
	panel.hide()
	runner.protocol_after_move = _story_player_callback
	runner.collision_mask = _story_player_mask
	camera.position_smoothing_enabled = _story_camera_smoothing
	camera.position_smoothing_speed = _story_camera_speed


func uses_stationary_barrage() -> bool:
	return stationary_barrage and not preview_legacy_combat and not preview_movement_only


func _prepare_sentry_intake() -> void:
	sentry_wreck_intake = SENTRY_WRECK_INTAKE.new()
	sentry_wreck_intake.name = &"SentryWreckIntake"
	sentry_wreck_intake.z_index = 6
	add_child(sentry_wreck_intake)
	sentry_wreck_intake.piece_entered.connect(_on_sentry_piece_entered)
	sentry_intake_vfx = SENTRY_INTAKE_VFX.new()
	sentry_intake_vfx.name = &"SentryIntakeEffects"
	sentry_intake_vfx.z_index = 7
	sentry_intake_vfx.hide()
	add_child(sentry_intake_vfx)
	sentry_intake_vfx.pressure_released.connect(_on_sentry_intake_release)
	_sentry_intake_hits = AudioStreamPlayer2D.new()
	_sentry_intake_hits.stream = SENTRY_INTAKE_CLANG
	_sentry_intake_hits.max_polyphony = 4
	_sentry_intake_hits.max_distance = 1300
	add_child(_sentry_intake_hits)


func _prepare_barrage() -> void:
	_barrage_origin = barrage_position.position
	if barrage_chase_enabled:
		_prepare_chase_fixtures()
		_prepare_chase_scatter_stations()
		barrage_audio = BARRAGE_AUDIO.new()
		barrage_audio.name = &"BarrageAudio"
		add_child(barrage_audio)
	barrage = BARRAGE.new()
	barrage.name = "Barrage"
	barrage.z_index = 5
	add_child(barrage)
	barrage_art = BARRAGE_ART.new()
	barrage_art.name = "BarrageArt"
	barrage_art.z_index = 9
	second.add_child(barrage_art)
	var banks := PackedVector2Array()
	for row: float in BARRAGE_BANK_ROWS:
		banks.append(barrage_position.position + Vector2(0.0, row))
	barrage_art.configure(banks, BARRAGE_DECK_MIN_Y, BARRAGE_DECK_MAX_Y)
	barrage_art.hide()
	if barrage_chase_enabled:
		barrage_salvage = BARRAGE_SALVAGE.new()
		barrage_salvage.name = &"BarrageSalvage"
		add_child(barrage_salvage)
		barrage_salvage.configure(second, barrage_art)
		barrage_salvage.intake_started.connect(_on_salvage_intake_started)
		barrage_salvage.intake_completed.connect(barrage.complete_salvage_intake)
		barrage.salvage_charge_changed.connect(_refresh_salvage_lamps)
		barrage_finisher = FINISHER.new()
		barrage_finisher.name = &"BarrageFinisher"
		barrage_finisher.configure(barrage_art, camera, hero)
		barrage_finisher.cue.connect(play_barrage_cue)
		barrage_finisher.finished.connect(barrage.complete_finisher)
		add_child(barrage_finisher)
	if barrage_chase_enabled:
		var health_canvas := CanvasLayer.new()
		health_canvas.name = &"BarrageHealthCanvas"
		health_canvas.layer = 2
		add_child(health_canvas)
		chase_health_hud = CHASE_HEALTH_HUD.new()
		chase_health_hud.name = &"BarrageHealth"
		chase_health_hud.configure(BARRAGE.CHASE_MAXIMUM_HEALTH, CHASE_HEALTH_PHASES)
		health_canvas.add_child(chase_health_hud)
		barrage_health_bar = chase_health_hud
	else:
		var world_health := Node2D.new()
		world_health.name = &"BarrageHealth"
		world_health.top_level = true
		world_health.z_as_relative = false
		world_health.z_index = 21
		world_health.hide()
		world_health.draw.connect(_draw_barrage_health)
		add_child(world_health)
		barrage_health_bar = world_health
	barrage_position.draw.connect(_draw_barrage_rails)
	barrage_position.queue_redraw()
	barrage_art.claw_planted.connect(func(at: Vector2):
		var contact := second.to_global(at)
		if not play_barrage_cue(&"entry/crawl_step", contact):
			_play_at(CRAWL_GRIP, contact, -13.0, 0.84))
	barrage.bank_changed.connect(barrage_art.set_bank_state)
	barrage.chase_core_changed.connect(_on_barrage_core_changed)
	barrage.phase_changed.connect(_on_barrage_phase_changed)
	barrage.deployment_advanced.connect(_present_barrage_deployment)
	barrage.durability_changed.connect(_on_barrage_durability_changed)
	barrage.defeated.connect(_on_barrage_defeated)
	barrage_art.advance_contact.connect(_on_advance_contact)
	_prepare_barrage_hull()
	var near_span := barrage_deck_edges(combat.near_line.position.x)
	if is_finite(near_span.x) and is_finite(near_span.y):
		combat.line_y_span = near_span
		combat.queue_redraw()


func _prepare_barrage_hull() -> void:
	var boundary := map.get_node("Boundaries/Perimeter00/Collision") as CollisionPolygon2D
	_barrage_perimeter = (second.global_transform.affine_inverse() * boundary.global_transform) * boundary.polygon
	var first_x := _barrage_origin.x - BARRAGE.ADVANCE_FRONT - BARRAGE.ADVANCE_LINE_HALF_WIDTH
	if not barrage_stops.is_empty():
		first_x = barrage_stops[-1].x - BARRAGE.ADVANCE_FRONT - BARRAGE.ADVANCE_LINE_HALF_WIDTH
	var last_x := _barrage_origin.x + BARRAGE.HULL_REAR
	var first_span := barrage_deck_edges(first_x)
	var last_span := barrage_deck_edges(last_x)
	barrage_contact_span = Vector2(minf(first_span.x, last_span.x), maxf(first_span.y, last_span.y))
	for vertex in _barrage_perimeter:
		if vertex.x > first_x and vertex.x < last_x:
			barrage_contact_span.x = minf(barrage_contact_span.x, vertex.y)
			barrage_contact_span.y = maxf(barrage_contact_span.y, vertex.y)

	# This layer blocks the player while leaving shots and stage probes clear.
	var wall := AnimatableBody2D.new()
	wall.name = "BarrageHull"
	# The room commits the art, hull and relative player sweep in the same physics step.
	wall.sync_to_physics = false
	wall.collision_layer = 32
	wall.collision_mask = 0
	wall.position = barrage_position.position
	second.add_child(wall)
	_barrage_barrier = CollisionPolygon2D.new()
	_barrage_barrier.disabled = true
	var span := barrage_contact_span
	_barrage_head_band_end = barrage_art.current_axis()[0].y + BARRAGE_HEAD_FOOT_HALF_SPAN
	if barrage_chase_enabled:
		_barrage_barrier.polygon = PackedVector2Array([
			Vector2(-BARRAGE_HEAD_FRONT, span.x), Vector2(BARRAGE.HULL_REAR, span.x),
			Vector2(BARRAGE.HULL_REAR, span.y), Vector2(-BARRAGE_BODY_FRONT, span.y),
			Vector2(-BARRAGE_BODY_FRONT, _barrage_head_band_end),
			Vector2(-BARRAGE_HEAD_FRONT, _barrage_head_band_end),
		])
	else:
		_barrage_barrier.polygon = PackedVector2Array([
			Vector2(-32.0, span.x), Vector2(BARRAGE.HULL_REAR, span.x),
			Vector2(BARRAGE.HULL_REAR, span.y), Vector2(-32.0, span.y),
		])
	wall.add_child(_barrage_barrier)


func barrage_deck_edges(at_x: float) -> Vector2:
	var span := Vector2(INF, -INF)
	for i in _barrage_perimeter.size():
		var a := _barrage_perimeter[i]
		var b := _barrage_perimeter[(i + 1) % _barrage_perimeter.size()]
		if at_x < minf(a.x, b.x) or at_x > maxf(a.x, b.x):
			continue
		if is_equal_approx(a.x, b.x):
			span.x = minf(span.x, minf(a.y, b.y))
			span.y = maxf(span.y, maxf(a.y, b.y))
		else:
			var y := lerpf(a.y, b.y, inverse_lerp(a.x, b.x, at_x))
			span.x = minf(span.x, y)
			span.y = maxf(span.y, y)
	return span if span.is_finite() else Vector2(BARRAGE_DECK_MIN_Y, BARRAGE_DECK_MAX_Y)


func barrage_deck_strip(near: float, far: float) -> Array[PackedVector2Array]:
	var top := barrage_contact_span.x - 1.0
	var bottom := barrage_contact_span.y + 1.0
	var strip := PackedVector2Array([Vector2(near, top), Vector2(far, top),
		Vector2(far, bottom), Vector2(near, bottom)])
	return Geometry2D.intersect_polygons(strip, _barrage_perimeter)


func barrage_foot_radius() -> float:
	var shape := runner.feet.shape as CircleShape2D
	var scale_factor := runner.feet.global_scale.abs()
	return shape.radius * maxf(scale_factor.x, scale_factor.y) + runner.safe_margin


func barrage_floor_contact(from: Vector2, to: Vector2, enter: float, leave: float) -> float:
	var start := from.lerp(to, enter)
	if Geometry2D.is_point_in_polygon(start, _barrage_perimeter):
		return enter
	var finish := from.lerp(to, leave)
	var delta := finish - start
	var length_squared := delta.length_squared()
	if is_zero_approx(length_squared):
		return INF
	var first := INF
	for i in _barrage_perimeter.size():
		var a := _barrage_perimeter[i]
		var b := _barrage_perimeter[(i + 1) % _barrage_perimeter.size()]
		var hit: Variant = Geometry2D.segment_intersects_segment(start, finish, a, b)
		if hit != null:
			var fraction := (Vector2(hit) - start).dot(delta) / length_squared
			first = minf(first, lerpf(enter, leave, clampf(fraction, 0.0, 1.0)))
	return first


func _prepare_chase_fixtures() -> void:
	for name: String in CHASE_VALVE_NAMES:
		var fixture := map.get_node("Covers/" + name)
		var body := fixture.get_node("Body") as StaticBody2D
		var cover := body.get_node("Collision") as CollisionPolygon2D
		chase_valves.append(cover)
		var visual := valve_art(name)
		var occluder := fixture.get_node("Occluder") as LightOccluder2D
		var art := CHASE_VALVE_ART.new()
		art.name = &"DamageAtlas"
		visual.get_parent().add_child(art)
		art.global_transform = Transform2D(0.0, visual.global_position)
		art.break_impact.connect(_on_chase_valve_break_impact.bind(chase_valves.size() - 1))
		_chase_fixtures.append({"body": body, "layer": body.collision_layer, "mask": body.collision_mask,
			"disabled": cover.disabled, "visual": visual, "occluder": occluder, "shadow": occluder.visible,
			"art": art, "health": CHASE_VALVE_MAX_HEALTH, "shattered": false, "revision": 0, "projectiles": {}})

	# Measure from the row once so its front keeps the same gap at each stop.
	var row_offset := _barrage_origin.x - second.to_local(chase_valve_center(0)).x
	barrage_stops.append(_barrage_origin)
	for index in range(1, chase_valves.size()):
		var reference_x := second.to_local(chase_valve_center(index)).x
		barrage_stops.append(Vector2(reference_x + row_offset, _barrage_origin.y))
	var final_reference := second.to_local($Second/BarrageChase/FinalArena.global_position)
	barrage_stops.append(Vector2(final_reference.x + row_offset, _barrage_origin.y))


func _prepare_chase_scatter_stations() -> void:
	for index in chase_valves.size():
		var station_name := "%sScatterStation" % CHASE_VALVE_NAMES[index]
		var station := second.get_node_or_null(station_name) as SCATTER_STATION
		if station == null:
			station = SCATTER_STATION.new()
			station.name = station_name
			station.z_index = scatter_stations[0].z_index
			second.add_child(station)
			scatter_stations.append(station)
		var valve_at := second.to_local(chase_valve_center(index))
		station.position = valve_at + Vector2.LEFT * CHASE_SCATTER_STATION_GAP


func chase_valve_center(index: int) -> Vector2:
	return _valve_center(chase_valves[index])


func chase_valve_health(index: int) -> int:
	return int(_chase_fixtures[index].health) if index >= 0 and index < _chase_fixtures.size() else 0


func chase_valve_is_shattered(index: int) -> bool:
	return index >= 0 and index < _chase_fixtures.size() and bool(_chase_fixtures[index].shattered)


func chase_valve_clip(index: int) -> StringName:
	return _chase_fixtures[index].art.clip if index >= 0 and index < _chase_fixtures.size() else &""


func damage_chase_valve(index: int, wall: Dictionary, at: Vector2, projectile_id: int = 0) -> bool:
	if stage != Stage.COMBAT or barrage == null or index != barrage.chase_segment or chase_valve_health(index) == 0:
		return false
	if wall.get("projectile_kind", &"") not in [&"fireball", &"breach"]:
		return false
	var fixture := _chase_fixtures[index]
	var body: StaticBody2D = fixture.body
	if wall.get("collider") != body and wall.get("rid", RID()) != body.get_rid():
		return false
	var impact_id := projectile_id if projectile_id != 0 else int(wall.get("projectile_id", 0))
	if impact_id == 0 or fixture.projectiles.has(impact_id):
		return false
	fixture.projectiles[impact_id] = true
	var remaining := chase_valve_health(index) - 1
	fixture.health = remaining
	fixture.revision += 1
	fixture.visual.hide()
	fixture.art.take_hit(remaining, at)
	chase_valve_hit.emit(index, remaining, at)
	return remaining == 0


func _on_chase_valve_break_impact(at: Vector2, index: int) -> void:
	_finalize_chase_valve_shatter.call_deferred(index, _chase_fixtures[index].revision, at)


func _finalize_chase_valve_shatter(index: int, revision: int, at: Vector2) -> void:
	var fixture := _chase_fixtures[index]
	if fixture.revision != revision or fixture.health != 0 or fixture.shattered:
		return
	fixture.shattered = true
	fixture.occluder.hide()
	_sync_chase_valve(index)
	barrage_salvage.register_wreck(index, fixture.art.global_position)
	chase_valve_broken.emit(index, at)
	if stage == Stage.COMBAT:
		_play_at(IMPACT, at, -5.0, 0.78)
		impact_shake = maxf(impact_shake, 0.17)


func _on_salvage_intake_started(index: int) -> void:
	_chase_fixtures[index].art.hide()
	_play_at(CRAWL_GRIP, _chase_fixtures[index].art.global_position, -11.0, 0.72)


func _refresh_salvage_lamps(_remaining: int) -> void:
	if is_instance_valid(barrage_salvage):
		barrage_salvage.set_salvage_charge(barrage.salvage_charge > 0 and not get_tree().paused
			and barrage.state not in [&"idle", &"done", &"breach_deploy", &"siege_deploy"])


func _sync_chase_valve(index: int) -> void:
	var fixture := _chase_fixtures[index]
	var broken := chase_valve_is_shattered(index)
	fixture.body.collision_layer = 0 if broken else fixture.layer
	fixture.body.collision_mask = 0 if broken else fixture.mask
	chase_valves[index].disabled = broken or bool(fixture.disabled)
	skills.space.invalidate_cover(chase_valves[index])
	stride.terrain.invalidate_cover(chase_valves[index])


func present_barrage_advance(at: Vector2, seconds: float, travel: float) -> void:
	barrage_position.position = at
	barrage_art.position = at - _barrage_origin
	_barrage_barrier.get_parent().position = at
	barrage.update_mount_points()
	barrage_art.present_advance(seconds, travel)
	_place_barrage_health()


func _place_barrage_health() -> void:
	if barrage_chase_enabled:
		return
	var head := barrage_art.to_global(barrage_art.current_axis()[0])
	(barrage_health_bar as Node2D).global_position = (head + BARRAGE_HEALTH_OFFSET).round()


func _seal_barrage_hull() -> void:
	_barrage_barrier.set_deferred("disabled", false)
	if not barrage_chase_enabled:
		return
	var foot := second.to_local(runner.feet.global_position)
	var radius := barrage_foot_radius()
	var depth := BARRAGE_HEAD_FRONT if foot.y - radius <= _barrage_head_band_end else BARRAGE_BODY_FRONT
	if foot.x + radius <= barrage_position.position.x - depth:
		return
	# A player caught inside the mounting area starts on the playable side.
	runner.global_position += $Second/BarrageRetry.global_position - runner.feet.global_position
	runner.velocity = Vector2.ZERO
	runner.reset_physics_interpolation()


func _on_advance_contact(at: Vector2, _claw: int) -> void:
	barrage._spawn_fx("armor_ricochet", at, Vector2.UP)
	_play_at(CRAWL_GRIP, at, -9.0, 0.82)
	impact_shake = 0.10


func _draw_barrage_health() -> void:
	var final_phase := barrage.health <= BARRAGE.OVERLOAD_HEALTH
	BOSS_HEALTH_BAR.draw_pips(barrage_health_bar, Vector2.ZERO, barrage.maximum_health,
		barrage.health, BARRAGE_HEALTH_PHASES, BARRAGE_HEALTH_SCALE, final_phase,
		_barrage_health_flash / BOSS_HEALTH_BAR.FLASH_SECONDS)


func _on_barrage_durability_changed(before: int, after: int, maximum: int) -> void:
	var threshold := barrage.chase_body_floor() if barrage_chase_enabled else BARRAGE.OVERLOAD_HEALTH
	if before > threshold and after <= threshold and (barrage_chase_enabled or after > 0):
		if barrage_chase_enabled and barrage.state == &"rest":
			_barrage_hint = "等铜芯亮起。"
		elif not barrage_chase_enabled:
			_barrage_health_flash = BOSS_HEALTH_BAR.FLASH_SECONDS
	if barrage_chase_enabled:
		_sync_chase_health()
	else:
		barrage_health_bar.queue_redraw()
	_trace_trial_damage(before, after, maximum)


func _on_barrage_core_changed(remaining: int) -> void:
	barrage_art.set_chase_core_health(remaining)
	_sync_chase_health()


func _sync_chase_health() -> void:
	if chase_health_hud == null or preview_hide_boss_health:
		return
	if barrage.state in [&"idle", &"crawl_to_mount", &"assembly", &"finisher", &"done"]:
		return
	var form := 0
	match barrage.pattern:
		&"lock": form = 1
		&"charge": form = 2
	chase_health_hud.update_round(barrage.health, barrage.chase_body_floor(), form,
		barrage.chase_core_health, barrage.has_live_core())


func _draw_barrage_rails() -> void:
	# Recessed guides give each arriving carriage a visible destination.
	for row: float in BARRAGE_BANK_ROWS:
		for side: float in [-1.0, 1.0]:
			var slot := Vector2(-5.0, row + side * 19.0)
			var rear := Vector2(BARRAGE_ART.REAR_DOCK_OFFSET, slot.y)
			barrage_position.draw_line(slot, rear, Color("#49332f"), 3.0)
			barrage_position.draw_line(slot + Vector2.DOWN, rear + Vector2.DOWN, Color("#866b59"), 1.0)
			barrage_position.draw_rect(Rect2(rear - Vector2(3, 3), Vector2(6, 6)), Color("#56433a"))
			barrage_position.draw_line(rear - Vector2(2, 0), rear + Vector2(2, 0), Color("#aa8157"), 2.0)


func _on_barrage_phase_changed(kind: StringName, mode: StringName, opened: int) -> void:
	_refresh_salvage_lamps(barrage.salvage_charge)
	barrage_art.set_chase_core_health(barrage.chase_core_health if barrage_chase_enabled else -1)
	barrage_art.set_barrage_state(kind, mode, opened)
	if barrage_chase_enabled:
		match kind:
			&"idle":
				barrage_finisher.cancel()
				chase_health_hud.reset()
			&"finisher_ready":
				_reset_scatter_refill()
				barrage_salvage.reset()
				barrage_position.remove_from_group("combat_enemies")
				barrage_finisher.offer()
				_sync_chase_health()
			&"finisher":
				chase_health_hud.hide()
			_:
				_sync_chase_health()
	else:
		barrage_health_bar.visible = (not preview_hide_boss_health and barrage.health > 0
			and kind not in [&"idle", &"crawl_to_mount", &"assembly", &"done"])
		if barrage_health_bar.visible:
			_place_barrage_health()
			barrage_health_bar.queue_redraw()
		else:
			_barrage_health_flash = 0.0
	match kind:
		&"advance_warning", &"advance", &"advance_lock": _barrage_hint = "小一，退向甲板入口。"
		&"laser_gap": _barrage_hint = LEAVE_FIRE_LINE
		&"laser_residue": _barrage_hint = "从放电空档通过。"
		&"rest":
			_barrage_hint = "听，炮阵停下了。轮到你了，小一。" if barrage_chase_enabled else ""
			if barrage_chase_enabled and barrage.health == barrage.chase_body_floor():
				_barrage_hint = "等铜芯亮起。"
		&"crawl_to_mount":
			_barrage_hint = "它正往甲板上来。小一，先让开。"
			barrage_art.begin_crawl(PackedVector2Array([
				second.to_local(_reference_to_world(ENTRY_HEAD_FOOT)),
				second.to_local(_reference_to_world(ENTRY_TAIL_FOOT)),
			]))
			barrage_art.modulate.a = 0.0
		&"assembly":
			_barrage_hint = "听见落锁了吗？炮阵要成形了。"
			barrage_art.begin_docked_assembly()
			if not play_barrage_cue(&"entry/assembly", barrage_position.global_position):
				_play_at(DEPLOY_SERVO, barrage_position.global_position, -4.5, 0.87)
		&"breach_deploy":
			_barrage_hint = "它换了炮。留意炮身两侧的锁。"
			barrage_art.begin_breach()
			if not play_barrage_cue(&"breach/deploy", barrage_position.global_position):
				_play_at(DEPLOY_SERVO, barrage_position.global_position, -4.5, 0.77)
		&"siege_deploy":
			_barrage_hint = "炮架高起来了。接下来有两轮激光。"
			barrage_art.begin_siege()
			if not play_barrage_cue(&"laser/deploy", barrage_position.global_position):
				_play_at(SIEGE_SERVO, barrage_position.global_position, -4.5, 0.83)
		&"approach", &"idle": _barrage_hint = "找空档接近。"
		&"aim":
			if barrage.demolishing:
				_barrage_hint = RETREAT_TO_NEXT_SECTION
			elif mode == &"lock":
				_barrage_hint = BREAK_LOCKS
			else:
				_barrage_hint = "打亮起的铜芯。" if opened >= 0 else LEAVE_FIRE_LINE
		&"warning", &"firing":
			_barrage_hint = RETREAT_TO_NEXT_SECTION if barrage.demolishing else LEAVE_FIRE_LINE
		&"locks": _barrage_hint = BREAK_LOCKS
		&"vent": _barrage_hint = "等铜芯亮起。"
		&"open":
			_barrage_hint = "打亮起的铜芯。" if barrage_chase_enabled else "靠近，用点射。"
		&"interrupted": _barrage_hint = "听见了吗？这轮炮停了。"
		&"charge":
			_barrage_hint = LEAVE_FIRE_LINE if barrage.aim_locked or barrage._laser_beat == 1 else BREAK_LOCKS
		&"head_aim", &"head_warning", &"head_attack":
			if barrage.demolishing:
				_barrage_hint = RETREAT_TO_NEXT_SECTION
			elif barrage.head_attack_kind == &"breath":
				_barrage_hint = "向侧面闪开。"
			else:
				_barrage_hint = "离开地上的落点。"
		&"finisher_ready": _barrage_hint = "小一，靠近亮起的锁臂。"
		_: _barrage_hint = ""
	if _trial_logging:
		_log_trial("barrage %s / %s core=%d" % [kind, mode, opened])


func _present_barrage_deployment(kind: StringName, progress: float) -> void:
	if kind == &"crawl_to_mount":
		if progress <= 0.0:
			return
		if entry.visible:
			entry.hide()
			barrage_art.modulate.a = 1.0
			var at := second.to_global(barrage_art.current_axis()[0])
			if not play_barrage_cue(&"entry/extend", at):
				_play_at(DEPLOY_SERVO, at, -8.0, 0.94)
		var extension_seconds := BARRAGE.LANDING_EXTENSION_SECONDS
		var seconds := progress * barrage.duration
		if seconds < extension_seconds:
			barrage_art.present_landing_extension(seconds / extension_seconds)
		else:
			if barrage_art.landing_extension_progress < 1.0:
				_barrage_hint = "它正在向闸门移动。炮口还没就位。"
			barrage_art.present_crawl((seconds - extension_seconds) / BARRAGE.CRAWL_TO_MOUNT_SECONDS)
		return
	elif kind == &"assembly":
		barrage_art.present_assembly(progress)
	elif kind == &"breach_deploy":
		barrage_art.present_breach(progress)
	else:
		barrage_art.present_siege(progress)
	if progress >= 1.0:
		if not play_barrage_cue(&"entry/latch", barrage_position.global_position):
			_play_at(DEPLOY_LATCH, barrage_position.global_position, -3.0, 0.84)
		impact_shake = 0.12


func _on_barrage_defeated() -> void:
	if stage != Stage.COMBAT:
		return
	stage = Stage.COMPLETE
	if chase_health_hud != null and chase_health_hud.visible:
		chase_health_hud.finish()
	if barrage_audio != null:
		barrage_audio.clear()
	if is_instance_valid(barrage_salvage):
		barrage_salvage.reset()
	barrage_art.end_advance()
	barrage_art.set_emissions(PackedInt32Array(), PackedInt32Array())
	barrage_position.remove_from_group("combat_enemies")
	_barrage_barrier.set_deferred("disabled", true)
	combat.set_seals(false)
	impact_shake = 0.23
	if not _story_bound:
		_barrage_shutdown = create_tween()
		_barrage_shutdown.tween_property(barrage_art, "modulate:a", 0.0, 0.55)
		_barrage_shutdown.tween_callback(barrage_art.hide)
	if _story_bound:
		_release_story_control()
		exit_door.unlock()
		var broken_valves := 0
		for fixture in _chase_fixtures:
			if fixture.health <= 0:
				fixture.art.reset()
				broken_valves += 1
		story_defeated.emit(broken_valves)
	else:
		exit_door.set_open(true)


func can_start_barrage_finisher() -> bool:
	if stage != Stage.COMBAT or not is_instance_valid(barrage_finisher) or not barrage_finisher.waiting:
		return false
	if hero.is_dead or not hero.controls_enabled or get_tree().paused:
		return false
	var foot: Vector2 = runner.feet.global_position
	var lock := barrage_art.finisher_lock_world()
	return (foot.distance_squared_to(lock) <= FINISHER_REACH * FINISHER_REACH
		and combat.cast_wall(foot, lock).is_empty())


func try_start_barrage_finisher() -> bool:
	if not can_start_barrage_finisher() or not barrage.begin_finisher():
		return false
	barrage_finisher.begin()
	return true


func _prepare_sorted_actors() -> void:
	if not _story_bound:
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
	var index := chase_valves.find(cover)
	if index >= 0:
		return not chase_valve_is_shattered(index) and not bool(_chase_fixtures[index].disabled)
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


func _restart_at(checkpoint: Stage, assembled := false, preserve_player := false) -> void:
	var previous_view_center := camera.get_screen_center_position()
	assembled = assembled and not chase_valves.is_empty()
	if _trial_logging:
		_trial_state = ""
		_log_trial("restart %s" % Stage.keys()[checkpoint])
	_restore_breakable_valve2()
	_clear_melee_feedback()
	if barrage_audio != null:
		barrage_audio.clear()
	if barrage != null:
		barrage.reset()
		if barrage_chase_enabled:
			barrage_salvage.reset()
			barrage_position.position = _barrage_origin
			barrage_art.position = Vector2.ZERO
			barrage_art.end_advance()
			_barrage_barrier.get_parent().position = _barrage_origin
			for index in _chase_fixtures.size():
				var fixture := _chase_fixtures[index]
				fixture.health = CHASE_VALVE_MAX_HEALTH
				fixture.shattered = false
				fixture.revision += 1
				fixture.projectiles.clear()
				fixture.visual.show()
				fixture.occluder.visible = fixture.shadow
				fixture.art.reset()
				_sync_chase_valve.call_deferred(index)
		if barrage_position.is_in_group("combat_enemies"):
			barrage_position.remove_from_group("combat_enemies")
		if _barrage_shutdown != null:
			_barrage_shutdown.kill()
			_barrage_shutdown = null
		barrage_art.modulate.a = 1.0
		barrage_art.hide()
		_barrage_barrier.set_deferred("disabled", checkpoint != Stage.COMBAT)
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
	if sentry_wreck_intake != null:
		sentry_wreck_intake.reset()
		sentry_intake_vfx.reset()
		sentry_intake_vfx.hide()
		_sentry_intake_hits.stop()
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
	entry.modulate.a = 1.0
	entry_frame = 0
	entry_time = 0.0
	handoff_frame = -1
	dust.clear()
	stage = Stage.SENTRIES
	stage_age = 0.0
	live_ids.clear()
	if checkpoint == Stage.SENTRIES:
		wrecks.clear()
	elif checkpoint == Stage.SUCTION and sentry_wreck_intake != null:
		for snapshot in wrecks:
			sentry_wreck_intake.add_wreck(snapshot)
	if _story_bound:
		_prepare_story_sentries(checkpoint != Stage.SENTRIES, not preserve_player)
	else:
		_spawn_sentries(checkpoint != Stage.SENTRIES)
	var spawn: Vector2 = $Second/Spawn.global_position
	if checkpoint == Stage.SUCTION:
		spawn = suction_location
	elif checkpoint == Stage.COMBAT:
		spawn = $Second/BarrageRetry.global_position if uses_stationary_barrage() else $Second/CombatRetry.global_position
		if assembled and barrage_chase_enabled:
			spawn = story_checkpoint_spawn()
	if not preserve_player:
		hero.restore_player(spawn, hero.max_health, [&"pulse_gun"])
		hero.scatter_unlocked = true
		hero.pressure_limited = true
		hero.pressure = starting_pressure
		hero.selected_mode = hero.AttackMode.LASER
		if _story_bound:
			hero.pressure_changed.emit(hero.pressure)
	_reset_scatter_refill()
	if checkpoint == Stage.SUCTION or (checkpoint == Stage.SENTRIES and _story_bound and live_ids.is_empty()):
		_begin_suction()
	elif checkpoint == Stage.COMBAT:
		_prepare_arrival()
		if not assembled:
			intake = _reference_to_world(INTAKE_ON_REFERENCE)
			entry_frame = ENTRY.BATTLE_READY
			entry.show_frame(ENTRY.BATTLE_READY)
			entry.show()
		_handoff(assembled)
	camera.offset = Vector2.ZERO
	shake_left = 0.0
	impact_shake = 0.0
	if preserve_player:
		# Seed smoothing at the old screen center, then blend the lead as the player moves.
		_story_camera_entry_offset = previous_view_center - hero.global_position
		_story_camera_blend_left = STORY_CAMERA_BLEND_SECONDS
		camera.global_position = previous_view_center
	else:
		_story_camera_blend_left = 0.0
		_update_camera()
	camera.reset_smoothing()
	_refresh_hud()


func _prepare_story_sentries(cleared: bool, reset_sentries: bool) -> void:
	for unit in _story_sentries:
		if not is_instance_valid(unit):
			continue
		var snapshot: Dictionary = unit.get_combat_state()
		if cleared:
			if snapshot.health != 0:
				snapshot.health = 0
				snapshot.alive = false
				unit.restore_combat_state(snapshot)
			unit.hide()
			continue
		if reset_sentries:
			snapshot.health = unit.max_health
			snapshot.alive = true
			unit.restore_combat_state(snapshot)
			unit.show()
		unit.configure(hero, _sentry_visible, enemy_shots)
		if unit.health == 0:
			_record_sentry_wreck(unit.entity_id, unit)
			continue
		live_ids[unit.entity_id] = true
		var on_defeated := _sentry_defeated.bind(unit)
		if not unit.died.is_connected(on_defeated):
			unit.died.connect(on_defeated)


func _spawn_sentries(cleared: bool) -> void:
	if cleared and sentry_wreck_intake != null:
		return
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
	_record_sentry_wreck(entity_id, unit, true)
	if live_ids.is_empty() and not hero.is_dead:
		_begin_suction()


func _record_sentry_wreck(entity_id: StringName, unit: Node2D, animate_collapse := false) -> void:
	var snapshot := {"entity_id": entity_id, "at": unit.global_position, "angle": unit.global_rotation}
	if sentry_wreck_intake == null:
		unit.model.head.hide()
	else:
		var head: Sprite2D = unit.model.head
		var tile := head.texture.get_size() / Vector2(head.hframes, head.vframes)
		snapshot.head_region = Rect2(Vector2(head.frame_coords) * tile, tile)
		snapshot.head_angle = unit.model.aim_angle
		unit.hide()
		sentry_wreck_intake.add_wreck(snapshot, animate_collapse)
	wrecks.append(snapshot)


func _on_sentry_piece_entered(_entity_id: StringName, _piece_id: StringName, at: Vector2, inbound: Vector2,
		mass: float) -> void:
	sentry_intake_vfx.piece_entered(at, inbound, mass)
	var cue := &"entry/scrap_heavy" if mass >= 0.72 else &"entry/scrap_light"
	if play_barrage_cue(cue, at, lerpf(1.12, 0.83, mass)):
		return
	if mass >= 0.72:
		_sentry_intake_hits.global_position = at
		_sentry_intake_hits.volume_db = lerpf(-16.0, -10.0, mass)
		_sentry_intake_hits.pitch_scale = lerpf(1.09, 0.79, mass)
		_sentry_intake_hits.play()


func _on_sentry_intake_release(at: Vector2, _clip_time: float) -> void:
	if not play_barrage_cue(&"entry/vent", at):
		_play_at(SENTRY_INTAKE_VENT, at, -12.0, 0.87)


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
	if not play_barrage_cue(&"entry/suction", intake):
		suction_sound.global_position = intake
		suction_sound.play()
	if sentry_wreck_intake != null:
		sentry_wreck_intake.begin(self, intake)
		sentry_intake_vfx.setup({"intake": intake, "deck": second, "piles": wrecks, "room": self})
		sentry_intake_vfx.show()
	dust.clear()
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
			var cue := &"entry/grip_left" if i == 0 else &"entry/grip_right"
			if not play_barrage_cue(cue, at):
				_play_at(IMPACT, at, -5.0, 0.80 + i * 0.13)
			combat.fx.spawn(combat.FX.ARMOR, at, 0.0, 0.22)
	if entry_frame < ENTRY.BODY_PULL and next >= ENTRY.BODY_PULL:
		play_barrage_cue(&"entry/body_pull", _reference_to_world(GRIP_FEEDBACK[1]))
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
			_advance_sentry_intake_tail()
			_advance_entry(dt)
		Stage.INTAKE_CAPTURE:
			_advance_sentry_intake_tail()
			if capture_art.advance(dt):
				suction_sound.stop()
				runner.finish_intake_capture()
				_refresh_hud()
				var hint := "重试将回到预警开始时"
				if not _story_bound and uses_stationary_barrage():
					hint = "按 P 回到预警开始时"
				death_menu.show_death(true, hint)
		Stage.COMBAT:
			if uses_stationary_barrage():
				barrage.advance(dt)
				barrage_art.set_emissions(barrage.warning_banks(), barrage.firing_banks(), barrage.shot_lanes)
			elif preview_movement_only:
				stride.advance(dt)
			elif not preview_legacy_combat:
				skills.advance(dt)
				if _trial_logging:
					_trace_trial_state()
				if stage == Stage.COMPLETE:
					body_layers.hide_layers()
			elif combat.state == combat.Step.DONE:
				stage = Stage.COMPLETE
	scrap_layer.queue_redraw()


func _advance_suction(dt: float) -> void:
	stage_age = minf(stage_age, SUCTION_SECONDS)
	entry_frame = mini(ENTRY.SUCTION_END, 1 + floori(ENTRY.SUCTION_END * stage_age / SUCTION_SECONDS))
	entry.show_frame(entry_frame)
	if sentry_wreck_intake != null:
		sentry_wreck_intake.sample(stage_age)
		sentry_intake_vfx.sample(stage_age)
	var foot := runner.feet.global_position
	sheltered = _cover_blocks(intake, foot)
	if sheltered:
		_clear_pull()
		return
	var strength := 0.8 * smoothstep(1.0, 4.0, stage_age) + 0.2 * smoothstep(4.0, SUCTION_SECONDS, stage_age)
	var ideal := foot.direction_to(intake) * maximum_pull * strength
	pull = pull.move_toward(ideal, dt * 600.0)
	runner.encounter_velocity = pull


func _advance_sentry_intake_tail() -> void:
	if sentry_intake_vfx == null or not sentry_intake_vfx.visible:
		return
	sentry_intake_vfx.sample(SUCTION_SECONDS + minf(stage_age, SENTRY_INTAKE_TAIL))
	if stage_age >= SENTRY_INTAKE_TAIL:
		sentry_intake_vfx.reset()
		sentry_intake_vfx.hide()


func _after_runner_move() -> void:
	_resolve_suction_after_move()
	_update_scatter_refill(get_physics_process_delta_time())


func _on_scatter_pressure_changed(remaining: int) -> void:
	if remaining > 0:
		_refill_hint_left = 0.0
		_refill_hint_during_charge = false
	else:
		show_refill_hint()


func show_refill_hint(dry_fire := false) -> bool:
	if not story_active or stage == Stage.COMPLETE or runner.is_dead or scatter_stations.is_empty():
		return false
	_refill_hint_left = EMPTY_SCATTER_HINT_SECONDS
	_refill_hint_during_charge = dry_fire and _refilling_station != null
	return true


func _update_scatter_refill(dt: float) -> void:
	var nearby: SCATTER_STATION
	if not runner.is_dead and runner.controls_enabled and runner.scatter_unlocked and runner.pressure < starting_pressure:
		for station in scatter_stations:
			if station.USE_RECT.has_point(station.to_local(runner.feet.global_position)):
				nearby = station
				break
	if nearby != _refilling_station:
		_refill_sound.stop()
		_refilling_station = nearby
		_refill_elapsed = 0.0
		_refill_hint_during_charge = false
		if nearby != null:
			_refill_sound.stream = REFILL_CHARGING
			_refill_sound.volume_db = 5.0
			_refill_sound.play()
		refill_audio_active_changed.emit(nearby != null)
	if _refilling_station != null:
		_refill_elapsed += dt
		if _refill_elapsed + 0.000001 >= SCATTER_REFILL_SECONDS:
			runner.pressure = starting_pressure
			_reset_scatter_refill(true)
			runner.pressure_changed.emit(runner.pressure)
			return
	_update_scatter_station_display()


func _reset_scatter_refill(completed := false) -> void:
	_refill_sound.stop()
	_refilling_station = null
	_refill_elapsed = 0.0
	_refill_hint_left = 0.0
	_refill_hint_during_charge = false
	if completed:
		_refill_sound.stream = REFILL_COMPLETE
		_refill_sound.volume_db = 6.0
		_refill_sound.play()
	else:
		refill_audio_active_changed.emit(false)
	_update_scatter_station_display()


func _on_refill_sound_finished() -> void:
	if _refilling_station == null:
		refill_audio_active_changed.emit(false)


func _update_scatter_station_display() -> void:
	var fraction := float(runner.pressure) / maxf(1.0, starting_pressure)
	for station in scatter_stations:
		station.set_pressure(fraction, _refill_elapsed / SCATTER_REFILL_SECONDS if station == _refilling_station else -1.0)


func _resolve_suction_after_move() -> void:
	if stage == Stage.COMBAT and uses_stationary_barrage():
		barrage.after_player_move()
		return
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
		if uses_stationary_barrage():
			_seal_barrage_hull()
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
	play_barrage_cue(&"entry/capture", intake)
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


func _handoff(assembled := false) -> void:
	suction_sound.stop()
	runner.encounter_velocity = Vector2.ZERO
	stage = Stage.COMBAT
	stage_age = 0.0
	handoff_frame = Engine.get_physics_frames()
	boss._place_sections(false)
	if uses_stationary_barrage():
		_seal_barrage_hull()
		boss.hide()
		boss.set_physics_process(false)
		var targets := PackedVector2Array()
		for row: float in BARRAGE_BANK_ROWS:
			targets.append(second.to_global(barrage_position.position + Vector2(-30.0, row)))
		barrage_art.show()
		barrage_position.add_to_group("combat_enemies")
		if assembled:
			barrage_art.begin_docked_assembly()
			barrage_art.present_assembly(1.0)
		else:
			play_barrage_cue(&"entry/landing", _reference_to_world(ENTRY_HEAD_FOOT))
		barrage.begin(self, targets, assembled)
		impact_shake = 0.0 if assembled else 0.22
		return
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
	for i in (wrecks.size() if sentry_wreck_intake == null else 0):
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


func play_barrage_cue(cue: StringName, at: Vector2, pitch := 1.0) -> bool:
	if barrage_audio == null:
		return false
	barrage_audio.play_cue(cue, at, pitch)
	return true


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
		if stage == Stage.SUCTION and sentry_wreck_intake != null:
			var frame := Rect2(hero.global_position, Vector2.ZERO).expand(intake)
			for at in sentry_wreck_intake.framing_points():
				frame = frame.expand(at)
			frame = frame.grow_individual(108, 92, 76, 79)
			var fit := get_viewport_rect().size / frame.size
			var weight := 1.0 - smoothstep(3.4, 4.85, stage_age)
			focus = focus.lerp(frame.get_center(), weight)
			zoom = lerpf(zoom, minf(zoom, minf(fit.x, fit.y)), weight)
	elif stage == Stage.INTAKE_CAPTURE or (stage == Stage.COMBAT and skills.capturing):
		var body := capture_art.global_position
		var opening := intake if stage == Stage.INTAKE_CAPTURE else skills.mouth_world
		var span := (body - opening).abs() + Vector2(244.0, 202.0)
		var fit := get_viewport_rect().size / span
		focus = body.lerp(opening, 0.5)
		zoom = minf(camera_zoom, minf(fit.x, fit.y))
	elif stage == Stage.COMBAT and uses_stationary_barrage():
		if barrage.state in [&"advance_warning", &"advance", &"advance_lock"]:
			var retreat := hero.global_position - second.global_transform.x.normalized() * 160.0
			var frame := Rect2(hero.global_position, Vector2.ZERO).expand(retreat)
			for part: Vector2 in barrage_art.current_axis():
				frame = frame.expand(barrage_art.to_global(part))
			frame = frame.grow_individual(92, 126, 104, 84)
			var fit := get_viewport_rect().size / frame.size
			focus = frame.get_center()
			zoom = minf(camera_zoom, minf(fit.x, fit.y))
		elif barrage.state in [&"crawl_to_mount", &"assembly"]:
			var frame := Rect2(hero.global_position, Vector2.ZERO)
			for part: Vector2 in barrage_art.current_axis():
				frame = frame.expand(second.to_global(part))
			frame = frame.grow_individual(96, 100, 86, 66)
			var fit := get_viewport_rect().size / frame.size
			focus = frame.get_center()
			zoom = minf(camera_zoom, minf(fit.x, fit.y))
		else:
			focus = hero.global_position + (barrage_position.global_position - hero.global_position).limit_length(420.0) * 0.45
	if _story_camera_blend_left > 0.0:
		_story_camera_blend_left = maxf(0.0, _story_camera_blend_left - get_process_delta_time())
		var weight := smoothstep(0.0, STORY_CAMERA_BLEND_SECONDS, _story_camera_blend_left)
		focus = focus.lerp(hero.global_position + _story_camera_entry_offset, weight)
	camera.position = focus
	camera.zoom = camera.zoom.lerp(Vector2.ONE * zoom, minf(1.0, get_process_delta_time() * 6.0))


func _refresh_hud() -> void:
	story_text.text = "回流清运机 · 哨机甲板"
	action_text.visible = uses_stationary_barrage() or not (_trial_logging and stage == Stage.COMBAT and not hero.is_dead and not stride.debug)
	var opening := stage == Stage.COMBAT and stride.opening_active
	var hp := barrage.health if uses_stationary_barrage() else combat.health
	var maximum := barrage.maximum_health if uses_stationary_barrage() else combat.combat_health
	combat_text.text = "小一 %d/%d · %s" % [hero.health, hero.max_health,
		"回流清运机 %d/%d" % [hp, maximum] if stage in [Stage.COMBAT, Stage.COMPLETE] else "哨机余数 %d" % live_ids.size()]
	if opening or (stage == Stage.COMBAT and (preview_hide_boss_health or uses_stationary_barrage())):
		combat_text.text = "小一 %d/%d" % [hero.health, hero.max_health]
	elif stage == Stage.COMBAT and preview_movement_only:
		combat_text.text = "小一 %d/%d · 双爪移动演练" % [hero.health, hero.max_health]
	combat_text.text += " · 散射压力 %d/%d" % [hero.pressure, starting_pressure]
	if _refilling_station != null:
		combat_text.text += " · 补压 %d%%" % int(_refill_elapsed / SCATTER_REFILL_SECONDS * 100.0)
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
			if uses_stationary_barrage():
				action_text.text = _barrage_hint
			elif preview_movement_only:
				action_text.text = stride.debug_line() if stride.debug else "留意爪尖与钢板接缝"
			elif opening:
				action_text.text = "双爪撑身" if stride.state in [stride.State.LANDING, stride.State.RISE] else "开局让位 · 等待双爪落稳"
				if stride.debug:
					action_text.text += " · " + stride.debug_line()
			elif not preview_legacy_combat:
				action_text.text = "越阀横扫" if skills.over_valve else skills.LABELS[skills.active]
				match skills.counter_kind:
					&"opening": action_text.text = "货厢泄压"
					&"sweep": action_text.text = "爪齿扣住甲板"
					&"dash": action_text.text = "双爪撑地刹停"
					&"valve2": action_text.text = "阀体破裂 · 机身停稳"
					&"kneel": action_text.text = "前爪失力"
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
		Stage.COMPLETE: action_text.text = "炮阵断电 · 出口开启" if uses_stationary_barrage() else "回流清运机已停机"
	var retry_hint := "从死亡菜单重试"
	if not _story_bound:
		retry_hint = "P 从检查点重置" if uses_stationary_barrage() else "R 从检查点重试"
	if hero.is_dead:
		action_text.text = "信号中断" if stage == Stage.INTAKE_CAPTURE else "小一停止行动 · " + retry_hint
	controls_text.text = "WASD 移动 · 左键攻击 · 1/2 切换"
	shortcuts_text.text = retry_hint
	if uses_stationary_barrage():
		controls_text.text = "WASD 移动 · 左键攻击"
		shortcuts_text.text = "1 脉冲 · 2 散射 · R 速切 · " + retry_hint
	if stage == Stage.COMBAT and not preview_legacy_combat and not uses_stationary_barrage():
		shortcuts_text.text += " · O 爪尖调试"
	if _story_bound:
		if stage == Stage.SENTRIES and not hero.is_dead:
			action_text.text = "清理甲板哨机 · 剩余 %d" % live_ids.size()
		if stage == Stage.COMBAT and uses_stationary_barrage() and not hero.is_dead and not _barrage_hint.is_empty():
			action_text.text = "神明：" + action_text.text
		var refill := ""
		if _refilling_station != null:
			refill = "补压 %d%%" % int(_refill_elapsed / SCATTER_REFILL_SECONDS * 100.0)
			if _refill_hint_during_charge:
				refill = "神明：小一，保持接入。 · " + refill
		elif _refill_hint_left > 0.0 and not hero.is_dead:
			refill = EMPTY_SCATTER_HINT
		if _shows_chase_health():
			var interrupt := hero.is_dead or barrage.demolishing or barrage.state in IMMEDIATE_HINT_STATES \
				or _barrage_hint == BREAK_LOCKS or (barrage.state == &"charge" and barrage.aim_locked)
			chase_health_hud.set_tactical_prompt("" if hero.is_dead else action_text.text, interrupt)
			chase_health_hud.set_refill_status("" if hero.is_dead else refill)
		elif not refill.is_empty():
			action_text.text = refill if action_text.text.is_empty() else "%s\n%s" % [action_text.text, refill]


func _draw_floor_cues() -> void:
	pass


func _input(event: InputEvent) -> void:
	if (not _story_bound and ready_for_input and uses_stationary_barrage() and event is InputEventKey
			and event.pressed and not event.echo and event.physical_keycode == BARRAGE_RETRY_KEY):
		get_viewport().set_input_as_handled()
		_retry_checkpoint()


func _unhandled_input(event: InputEvent) -> void:
	if (not _story_bound and event.is_action_pressed(&"interact") and not event.is_echo()
			and try_start_barrage_finisher()):
		get_viewport().set_input_as_handled()
		return
	if _story_bound or not ready_for_input or not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.physical_keycode == KEY_F9 and not preview_legacy_combat and not preview_movement_only:
		_start_combat_trial()
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_R and not uses_stationary_barrage():
		_retry_checkpoint()
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_O and not preview_legacy_combat and not uses_stationary_barrage():
		stride.debug = not stride.debug
		stride.queue_redraw()
		get_viewport().set_input_as_handled()


func _start_combat_trial() -> void:
	if not _trial_logging:
		_trial_logging = true
		hero.pulse_gun.wave_resolved.connect(_trace_trial_pulse)
		combat.durability_changed.connect(_trace_trial_damage)
		combat.scatter_contact.connect(func(at: Vector2, _normal: Vector2, damage: int):
			_log_trial("scatter shell at=%s damage=%d" % [at, damage]))
		stride.first_visible_reply.connect(func(_ticks: int, seconds: float, motion: String):
			_log_trial("reply %s %.3fs" % [motion, seconds]))
		stride.reply_budget_missed.connect(func(_ticks: int, seconds: float):
			_log_trial("late_reply %.3fs" % seconds))
	stride.debug = false
	_restart_at(Stage.COMBAT)


func _log_trial(event: String) -> void:
	print("HAULER_TRIAL ", Engine.get_physics_frames(), " ", event)


func _trace_trial_state() -> void:
	var state := "%s %s %s" % [stride.State.keys()[stride.state], skills.Skill.keys()[skills.active], skills.counter_kind]
	if state != _trial_state:
		_trial_state = state
		_log_trial("state %s" % state)


func _trace_trial_damage(before: int, after: int, _maximum: int) -> void:
	if _trial_logging:
		_log_trial("durability %d -> %d" % [before, after])


func _trace_trial_pulse(kind: StringName, _at: Vector2, actor: Node2D, damage: int) -> void:
	var target: String = actor.name if is_instance_valid(actor) else str(kind)
	_log_trial("pulse %s damage=%d" % [target, damage])


func _retry_checkpoint() -> void:
	var checkpoint := Stage.COMBAT if stage == Stage.COMBAT else Stage.SENTRIES
	if stage == Stage.COMPLETE and uses_stationary_barrage():
		checkpoint = Stage.COMBAT
	if stage in [Stage.SUCTION, Stage.CLIMB, Stage.INTAKE_CAPTURE]:
		checkpoint = Stage.SUCTION
	_restart_at(checkpoint, checkpoint == Stage.COMBAT and not chase_valves.is_empty())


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
	_begin_impact_stop(impact_time_us, CLAW_HITSTOP_SECONDS)
	if hero.is_dead and _melee_death_timer == null:
		_melee_death_due_us = impact_time_us + 400000
		_melee_death_timer = get_tree().create_timer(0.4, true, false, true)
		_melee_death_callback = _finish_melee_death.bind(transaction)
		_melee_death_timer.timeout.connect(_melee_death_callback, CONNECT_ONE_SHOT)
	return true


func play_core_hitstop(normal: Vector2) -> void:
	_begin_impact_stop(Time.get_ticks_usec(), 0.060)
	_core_shake_axis = -normal.normalized() if not normal.is_zero_approx() else Vector2.DOWN
	_core_shake_left = 0.12


func _process(dt: float) -> void:
	if _story_bound and not story_active:
		return
	if _refill_hint_left > 0.0:
		_refill_hint_left = maxf(0.0, _refill_hint_left - dt)
	super._process(dt)
	if is_instance_valid(barrage_finisher):
		barrage_finisher.advance(dt, can_start_barrage_finisher())
	if stage == Stage.COMBAT and barrage_chase_enabled and is_instance_valid(barrage) and barrage.state == &"advance":
		var progress := clampf(barrage.elapsed / barrage.duration, 0.0, 1.0)
		var envelope := sin(PI * progress)
		camera.offset += Vector2(sin(barrage.elapsed * 69.0) * 0.75, sin(barrage.elapsed * 92.0) * 1.35) * envelope
	if _barrage_health_flash > 0.0:
		_barrage_health_flash = maxf(0.0, _barrage_health_flash - dt)
		barrage_health_bar.queue_redraw()
	if _core_shake_left > 0.0 and ready_for_input:
		var fraction := _core_shake_left / 0.12
		camera.offset += _core_shake_axis * (3.5 / camera.zoom.x) * fraction * cos((1.0 - fraction) * TAU)
		_core_shake_left = maxf(0.0, _core_shake_left - dt)


func _begin_impact_stop(at_us: int, seconds: float) -> void:
	# Both directions of damage share one time-scale owner, including simultaneous hits.
	_melee_hitstop_due_us = maxi(_melee_hitstop_due_us, at_us + roundi(seconds * 1000000.0))
	var remaining := maxf(0.000001, (_melee_hitstop_due_us - Time.get_ticks_usec()) / 1000000.0)
	if _melee_hitstop_timer == null:
		_melee_saved_scale = Engine.time_scale
		_melee_hitstop_timer = get_tree().create_timer(remaining, true, false, true)
		_melee_hitstop_callback = _finish_melee_hitstop.bind(_melee_feedback_epoch)
		_melee_hitstop_timer.timeout.connect(_melee_hitstop_callback, CONNECT_ONE_SHOT)
	else:
		_melee_hitstop_timer.time_left = remaining
	Engine.time_scale = CLAW_HITSTOP_SCALE


# 替换现有 died 信号入口。环境非近战死亡仍走现有结算。
func _on_hero_died() -> void:
	if _story_bound and not story_active:
		return
	_reset_scatter_refill()
	if barrage_audio != null:
		barrage_audio.clear()
	if stage == Stage.COMBAT and uses_stationary_barrage():
		barrage.cancel()
		if is_instance_valid(barrage_salvage):
			barrage_salvage.reset()
		barrage_art.set_emissions(PackedInt32Array(), PackedInt32Array())
	elif stage == Stage.COMBAT and not preview_legacy_combat:
		skills.cancel_counter()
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
	_core_shake_left = 0.0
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
		if not uses_stationary_barrage():
			skills.remnant.cancel_shot()
		suction_sound.stop()
		_clear_pull()
		var hint := "重试将回到甲板接战时"
		if not _story_bound and uses_stationary_barrage():
			hint = "按 P 回到甲板接战时"
		death_menu.show_death(true, hint)
	elif _story_bound and stage != Stage.INTAKE_CAPTURE:
		suction_sound.stop()
		_clear_pull()
		var hint := "" if stage == Stage.SENTRIES else "重试将回到预警开始时"
		death_menu.show_death(true, hint)


func _notification(what: int) -> void:
	if not is_instance_valid(barrage_salvage) or stage != Stage.COMBAT:
		return
	if what == NOTIFICATION_PAUSED and not hero.is_dead:
		barrage.pause_round()
		barrage_art.set_emissions(PackedInt32Array(), PackedInt32Array())
		_refresh_salvage_lamps(barrage.salvage_charge)
	elif what == NOTIFICATION_UNPAUSED:
		_refresh_salvage_lamps(barrage.salvage_charge)


func _return_home() -> void:
	_clear_melee_feedback()
	_restore_deck_pulse()
	death_menu.close_and_resume()
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _exit_tree() -> void:
	if story_active:
		_release_story_control()
	_clear_melee_feedback()
	_restore_deck_pulse()
