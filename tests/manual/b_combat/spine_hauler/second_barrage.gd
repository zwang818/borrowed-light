extends Node2D
## Fixed gun banks. The same wall-clipped paths drive the warning, projectiles and hits.

signal defeated
signal durability_changed(before: int, after: int, maximum: int)
signal phase_changed(kind: StringName, mode: StringName, opened: int)
signal deployment_advanced(kind: StringName, progress: float)
signal bank_changed(index: int, open: bool)
signal chase_core_changed(remaining: int)
signal attack_fired(kind: StringName)
signal sweep_bank_fired(bank: int)
signal bank_projectile_fired(kind: StringName, bank: int, at: Vector2)
signal shell_impacted(at: Vector2)
signal shell_intercepted(shell_id: int, burst_id: int, homing: bool, at: Vector2)
signal salvage_charge_changed(remaining: int)
signal salvage_intake_finished(valve_index: int)

const HEAD_FIRE := preload("second_barrage_fire.gd")
const SHELL_INTERCEPTOR := preload("second_barrage_shell_interceptor.gd")
const VENT := preload("res://assets/audio/mechanicals/08_duct_latch.wav")
const SHOT := preload("res://tests/manual/b_combat/audio/sentry_fire.wav")
const LOCK := preload("res://tests/manual/b_combat/audio/boss_floor_warning.wav")
const METAL := preload("res://tests/manual/b_combat/audio/enemy_hit.wav")
const DETONATION := preload("res://tests/manual/b_combat/audio/cleaner_attack.wav")
const LASER_SOUND := preload("res://assets/audio/pulse_laser.wav")
const BREATH_SOUND := preload("res://assets/audio/mechanicals/03_welder_pulse.wav")
const FX_DIR := "res://tests/manual/b_combat/spine_hauler/art/stationary_barrage_fx/"
const FX_NAMES := [
	"sweep_muzzle", "sweep_impact", "breach_muzzle", "breach_shell", "breach_explosion",
	"overload_charge", "overload_muzzle", "overload_laser", "overload_interrupt",
	"head_fireball", "head_fire_impact", "head_breath", "lock_break", "hatch_vent",
	"core_hit", "armor_ricochet",
]
const MAXIMUM_HEALTH := 8
const CHASE_MAXIMUM_HEALTH := 30
const CHASE_BREACH_FLOOR := 20
const CHASE_OVERLOAD_FLOOR := 10
const CHASE_CORE_HEALTH := 2
const CHASE_CORE_WINDOW := 2.0
const CHASE_SCATTER_BODY_LIMIT := 3
const CHASE_SCATTER_CORE_LIMIT := 1
const CORE_WINDOW_LIMIT := 2
const ADVANCE_WARNING := 0.8
const ADVANCE_RELEASE := 15.0 / 24.0
const ADVANCE_FRONT := 100.0
const ADVANCE_LINE_HALF_WIDTH := 9.0
const HULL_REAR := 32.0
const CHASE_STATES := [&"advance_warning", &"advance", &"advance_lock"]
const STOPPED_STATES := [&"idle", &"done", &"finisher_ready", &"finisher"]
const BREACH_HEALTH := 4
const OVERLOAD_HEALTH := 2
const LANDING_EXTENSION_SECONDS := 0.9
const CRAWL_TO_MOUNT_SECONDS := 4.8
const ASSEMBLY_SECONDS := 2.2
const BREACH_DEPLOY_SECONDS := 0.72
const SIEGE_DEPLOY_SECONDS := 1.1
const TARGET_LAYER := 4
const CORE_RADIUS := 12.0
const LATCH_RADIUS := 9.0
const SWEEP_RADIUS := 10.0
const SWEEP_RANGE := 667.0
const SWEEP_SPEED := 605.0
const CHASE_SWEEP_SPEED := 755.0
const CHASE_TRACER_LENGTH := 32.0
const BREACH_RADIUS := 8.0
const BREACH_RANGE := 745.0
const BREACH_SPEED := 565.0
const CHASE_BREACH_SPEED := 705.0
const BREACH_BLAST_RADIUS := 54.0
const BREACH_HOMING_SPEED_MULTIPLIER := 1.7
const BREACH_HOMING_RADIUS := 5.0
const BREACH_HOMING_BLAST_RADIUS := 30.0
const BREACH_HOMING_LOCK_DISTANCE := 50.0
const BREACH_HOMING_PREFERRED_BANK := 2
const BREACH_HOMING_INTERVAL := 4.0 / 30.0
const BREACH_HOMING_TRIMS := [0.0, 0.085, -0.085]
const BREACH_HOMING_TAIL_POINTS := 6
const REVIEW_ZOOM := 0.90
const LASER_RANGE := 750.0
const LASER_IGNITION := 0.045
const LASER_HOT_END := 0.48
const LASER_DURATION := 0.80
const LASER_REAIM_GAP := 0.30
const LASER_SECOND_WARNING := 0.67
const LASER_SECOND_LOCK := 0.50
const LASER_RESIDUE_SECONDS := 0.60
const LASER_RESIDUE_RADIUS := 9.0
const LASER_RESIDUE_SECTIONS := [Vector2(0.14, 0.46), Vector2(0.56, 0.94)]
const PELLETS_PER_LANE := 3
const PELLET_INTERVAL := 0.075
const CHASE_PELLET_INTERVAL := 0.06
const SWEEP_INTERVAL := 0.23
const CHASE_SWEEP_INTERVAL := 0.17
const SWEEP_TRACK_SECONDS := 0.60
const CHASE_SWEEP_TRACK_SECONDS := 0.45
const SWEEP_WARNING_SECONDS := 0.70
const BREACH_TRACK_SECONDS := 0.72
const CHASE_BREACH_TRACK_SECONDS := 0.55
const BREACH_WARNING_SECONDS := 0.78
const COUNTER_SECONDS := 2.30
const CHASE_VOLLEY_RECOVERY := 1.35
const LATCH_SECONDS := 2.65
const CHARGE_SECONDS := 2.30
const CHASE_CHARGE_SECONDS := 1.80
const CHARGE_LOCK_LEAD := 0.73
const HEAD_TRACK_SECONDS := 0.68
const HEAD_WARNING_SECONDS := 0.82
const CHASE_FIREBALL_TRACK_SECONDS := 0.80
const CHASE_FIREBALL_LOCK_SECONDS := 0.26
const COVER_HOLD_SECONDS := 2.15
const COVER_RESPONSE_COOLDOWN := 5.75
const MAX_ENGAGE_DISTANCE := 750.0
const CLOSE_BLIND_DISTANCE := 172.0
const MAX_APPROACH_DISTANCE := 184.0
const GUARANTEED_TAP_DISTANCE := 82.0
const GUN_ARC := 0.70
const SALVO_ESCAPE_OFFSETS := [56.0, -56.0, 92.0, -92.0, 0.0]
const SALVO_SHELL_ANGLES := [0.0, 0.15, -0.15, 0.32, -0.32, 0.55, -0.55, PI, -PI]

@export_range(0.0, 12.0, 0.05) var salvage_homing_turn_rate := 3.3
@export_range(0.0, 1.5, 0.01) var salvage_homing_guide_seconds := 0.60

class BankTarget extends Area2D:
	var barrage
	var bank := -1
	var weakpoint := false

	func take_directional_pulse_contact(amount: int, _shooter: Node2D, at: Vector2, normal: Vector2) -> int:
		return barrage.hit_bank(bank, weakpoint, amount, 0, at, normal)

	func receive_scatter_contact(amount: int, burst: int, at: Vector2, normal: Vector2) -> void:
		barrage.hit_bank(bank, weakpoint, amount, burst, at, normal)

	func allows_scatter_presplit() -> bool:
		return barrage._chase_enabled()

	func receive_scatter_fragment(amount: int, burst: int, fragment: int, at: Vector2, normal: Vector2) -> void:
		barrage.hit_bank(bank, weakpoint, amount, burst, at, normal, fragment)


class LatchTarget extends Area2D:
	var barrage
	var side := 0

	func take_directional_pulse_contact(amount: int, _shooter: Node2D, at: Vector2, normal: Vector2) -> int:
		if amount > 0:
			barrage._hit_latch(side, at, normal)
		return 0

	func receive_scatter_contact(amount: int, burst: int, at: Vector2, normal: Vector2) -> void:
		if amount > 0 and burst != 0:
			barrage._hit_latch(side, at, normal)


var room
var bank_points := PackedVector2Array()
var _bank_mount_offsets := PackedVector2Array()
var shot_lanes: Array[Dictionary] = []
var health := 0
var maximum_health := 0
var state: StringName = &"idle"
var pattern: StringName = &"sweep"
var active_core := -1
var chase_core_health := CHASE_CORE_HEALTH
var salvage_charge := 0
var laser_arcs: Array[Dictionary] = []
var core_spent := 0
var main_bank := -1
var attack_turns := PackedInt32Array()
var chase_segment := 0
var demolishing := false
var advance_requested := false
var _demolition_next := false
var _advance_from := Vector2.ZERO
var _advance_to := Vector2.ZERO
var _sweep_foot := Vector2.INF
var _sweep_front := 0.0
var elapsed := 0.0
var duration := 0.0
var rounds_started := 0
var lock_bank := -1
var lock_mask := 0
var head_attack_kind: StringName = &""
var aim_locked := false
var pressuring_cover := false
var _close_head_attack := false
var _player_hit := false
var _bursts: Dictionary = {}
var _armor_bursts: Dictionary = {}
var _chase_scatter: Dictionary = {}
var _targets: Array[BankTarget] = []
var _latches: Array[LatchTarget] = []
var _effect_scenes: Dictionary = {}
var _effects := Node2D.new()
var _effect_take := 0
var _head_fire := HEAD_FIRE.new()
var _charge_fx: Node2D
var _shells: Array[Dictionary] = []
var breach_empowered_bank := -1
var _breach_homing_queue: Array[Dictionary] = []
var _breach_last_fired := PackedFloat32Array()
var _breach_settle_scheduled := false
var _salvo_charge: Array[Node2D] = []
var _head_queued: StringName = &""
var _next_head: StringName = &"fireball"
var _last_head_round := 0
var _held_cover: CollisionPolygon2D
var _held_cover_at := Vector2.ZERO
var _cover_hold := 0.0
var _cover_cooldown := 0.0
var _salvage_loaded: Dictionary = {}
var _laser_beat := 0
var _laser_first_axis := Vector2.ZERO
var _laser_residue_hit := false


func _ready() -> void:
	z_index = 5
	_effects.name = &"TurretEffects"
	_effects.z_as_relative = false
	_effects.z_index = 20
	_effects.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_effects)
	_head_fire.name = &"HeadAttacks"
	add_child(_head_fire)
	_head_fire.fireball_impact.connect(func(at: Vector2): _play_at(DETONATION, at, -4.0, 0.83))
	_head_fire.fireball_wall_impact.connect(_on_demolition_impact)
	for id: String in FX_NAMES:
		var scene := load(FX_DIR + id + ".tscn") as PackedScene
		assert(scene != null, "Missing Valve2 PixelFX scene " + id)
		_effect_scenes[id] = scene


func begin(encounter, points: PackedVector2Array, assembled := false) -> void:
	reset()
	room = encounter
	_head_fire.setup(room, _spawn_fx)
	bank_points = points
	for point in bank_points:
		_bank_mount_offsets.append(room.barrage_position.to_local(point))
	maximum_health = CHASE_MAXIMUM_HEALTH if _chase_enabled() else MAXIMUM_HEALTH
	health = maximum_health
	attack_turns.resize(bank_points.size())
	_set_pattern(&"sweep")
	_place_targets()
	for index in bank_points.size():
		bank_changed.emit(index, false)
	durability_changed.emit(0, health, maximum_health)
	if assembled:
		_set_targets_live(true)
		_rest(0.0)
		return
	_enter(&"crawl_to_mount", LANDING_EXTENSION_SECONDS + CRAWL_TO_MOUNT_SECONDS)


func reset() -> void:
	cancel()
	chase_segment = 0
	_demolition_next = false
	_sweep_foot = Vector2.INF
	rounds_started = 0
	main_bank = -1
	chase_core_health = CHASE_CORE_HEALTH
	core_spent = 0
	_head_queued = &""
	head_attack_kind = &""
	_next_head = &"fireball"
	_last_head_round = 0
	_held_cover = null
	_cover_hold = 0.0
	_cover_cooldown = 0.0
	pattern = &"sweep"
	attack_turns.clear()
	bank_points = PackedVector2Array()
	_bank_mount_offsets.clear()
	health = 0
	maximum_health = 0
	room = null


func cancel() -> void:
	advance_requested = false
	_salvage_loaded.clear()
	_set_salvage_charge(0)
	_close_core()
	_clear_attacks()
	_bursts.clear()
	_armor_bursts.clear()
	_chase_scatter.clear()
	_set_targets_live(false)
	_enter(&"idle", 0.0)


func pause_round() -> void:
	if not _chase_enabled() or state in CHASE_STATES or state in STOPPED_STATES or state in [
			&"crawl_to_mount", &"assembly", &"breach_deploy", &"siege_deploy"]:
		return
	_close_core()
	_clear_attacks()
	_rest(0.3)


func _clear_attacks() -> void:
	if is_instance_valid(room) and room.barrage_audio != null:
		room.barrage_audio.stop_attacks()
	demolishing = false
	_sweep_foot = Vector2.INF
	_disarm_latches()
	_stop_charge()
	_head_fire.cancel()
	_clear_head_aim()
	_clear_shells()
	_clear_laser_round()
	shot_lanes.clear()
	main_bank = -1
	for effect: Node2D in _effects.get_children():
		effect.hide()
		effect.queue_free()


func _place_targets() -> void:
	var chase := _chase_enabled()
	var axis: PackedVector2Array = room.barrage_art.docked_axis() if chase else PackedVector2Array()
	for index in bank_points.size():
		var separation := 76.0
		if bank_points.size() > 1:
			var other := index + 1 if index + 1 < bank_points.size() else index - 1
			separation = bank_points[index].distance_to(bank_points[other])
		var armor := _target_at(index, false)
		var armor_shape := RectangleShape2D.new()
		armor_shape.size = Vector2(58.0, separation) if chase else Vector2(14.0, separation - 3.0)
		armor.get_child(0).shape = armor_shape
		armor.global_position = (room.barrage_position.to_global(Vector2(0.0, _bank_mount_offsets[index].y))
			if chase else bank_points[index] + room.second.global_transform.x * 8.0)
		armor.global_rotation = room.second.global_rotation
		if chase and (index == 0 or index == bank_points.size() - 1):
			var end_shape := armor.get_node_or_null("EndShape") as CollisionShape2D
			if end_shape == null:
				end_shape = CollisionShape2D.new()
				end_shape.name = &"EndShape"
				var circle := CircleShape2D.new()
				circle.radius = 36.0 if index == 0 else 30.0
				end_shape.shape = circle
				armor.add_child(end_shape)
			var center := axis[0] if index == 0 else axis[-1]
			end_shape.position = armor.to_local(room.barrage_art.to_global(center))
		var core := _target_at(index, true)
		var core_shape := CircleShape2D.new()
		core_shape.radius = CORE_RADIUS
		core.get_child(0).shape = core_shape
		core.global_position = room.barrage_art.core_global_position(index) if chase else bank_points[index]
	if _latches.is_empty():
		for side in 2:
			var latch := LatchTarget.new()
			latch.barrage = self
			latch.side = side
			latch.collision_layer = 0
			latch.collision_mask = 0
			latch.monitoring = false
			latch.monitorable = false
			var shape := CircleShape2D.new()
			shape.radius = LATCH_RADIUS
			var collider := CollisionShape2D.new()
			collider.shape = shape
			latch.add_child(collider)
			room.barrage_position.add_child(latch)
			_latches.append(latch)


func _target_at(index: int, core: bool) -> BankTarget:
	var slot := index * 2 + int(core)
	if slot < _targets.size():
		return _targets[slot]
	var target := BankTarget.new()
	target.barrage = self
	target.bank = index
	target.weakpoint = core
	target.name = ("CopperCore%d" if core else "GunArmor%d") % (index + 1)
	target.collision_layer = 0
	target.collision_mask = 0
	target.monitoring = false
	target.monitorable = false
	target.add_child(CollisionShape2D.new())
	room.barrage_position.add_child(target)
	_targets.append(target)
	return target


func _set_targets_live(live: bool) -> void:
	for target in _targets:
		var enabled := live and (not _chase_enabled() or not target.weakpoint
			or (target.bank == active_core and has_live_core()))
		target.set_deferred(&"collision_layer", TARGET_LAYER if enabled else 0)


func _set_pattern(mode: StringName) -> void:
	if pattern != mode:
		attack_turns.fill(0)
	pattern = mode
	var form: StringName = &"sweep"
	match mode:
		&"lock": form = &"breach"
		&"charge": form = &"overload"
	room.barrage_art.set_weapon_form(form)


func _enter(next: StringName, seconds: float) -> void:
	state = next
	elapsed = 0.0
	duration = seconds
	aim_locked = next in [&"warning", &"firing", &"head_warning", &"head_attack"]
	phase_changed.emit(state, pattern, active_core)
	queue_redraw()


func advance(delta: float) -> void:
	if state in STOPPED_STATES or not is_instance_valid(room):
		return
	if state in CHASE_STATES:
		_advance_chase(delta)
		return
	var preceding := state
	_head_fire.advance(delta)
	if state != preceding:
		return
	if state == &"idle":
		return
	elapsed += delta
	_update_cover_pressure(delta)
	if state == &"aim" or (state == &"charge" and not aim_locked):
		_track_guns()
		var lock_lead := LASER_SECOND_LOCK if _laser_beat == 1 else CHARGE_LOCK_LEAD
		if state == &"charge" and elapsed >= duration - lock_lead:
			aim_locked = true
			_reserve_laser_arcs()
			_play_warning()
			phase_changed.emit(state, pattern, active_core)
	elif state == &"head_aim":
		_track_head(delta)
	elif state == &"firing":
		match pattern:
			&"sweep":
				_play_staggered_shots(delta)
				_check_tracers(delta)
			&"lock":
				_advance_shell(delta)
			&"charge":
				_check_laser()
	elif state == &"laser_residue":
		_check_laser_residue()
	if state != preceding:
		return
	if _chase_enabled() and state == &"firing" and pattern == &"lock":
		if _shells.is_empty() and _breach_homing_queue.is_empty() and elapsed >= 0.10:
			_complete_chase_primary()
		queue_redraw()
		return
	if elapsed + 0.000001 >= duration:
		match state:
			&"crawl_to_mount":
				deployment_advanced.emit(state, 1.0)
				_enter(&"assembly", ASSEMBLY_SECONDS)
			&"assembly", &"breach_deploy", &"siege_deploy":
				deployment_advanced.emit(state, 1.0)
				_set_targets_live(true)
				_rest(0.3)
			&"rest", &"approach":
				_start_round()
			&"aim":
				_play_warning()
				_enter(&"warning", SWEEP_WARNING_SECONDS if pattern == &"sweep" else BREACH_WARNING_SECONDS)
			&"warning":
				_start_firing()
			&"firing":
				if _chase_enabled() and pattern == &"charge":
					_finish_laser_beat()
				elif _chase_enabled():
					_complete_chase_primary()
				else:
					match pattern:
						&"sweep": _begin_counter_window()
						&"lock": _finish_breach()
						&"charge": _rest(0.70)
			&"vent":
				_enter(&"open", CHASE_CORE_WINDOW if _chase_enabled() else COUNTER_SECONDS)
				if _chase_enabled():
					_targets[active_core * 2 + 1].set_deferred(&"collision_layer", TARGET_LAYER)
				bank_changed.emit(active_core, true)
				room.play_barrage_cue(&"state/core_open", _targets[active_core * 2 + 1].global_position)
			&"open":
				if _chase_enabled():
					_finish_chase_round()
				else:
					_rest(0.48)
			&"locks":
				_rest(0.48)
			&"interrupted":
				_rest(0.20)
			&"charge":
				_disarm_latches()
				_stop_charge()
				_start_firing()
			&"laser_gap":
				_laser_beat = 1
				_enter(&"charge", LASER_SECOND_WARNING)
				_track_guns()
				room.play_barrage_cue(&"laser/reaim", _muzzle_position(main_bank))
			&"laser_residue":
				laser_arcs.clear()
				_complete_chase_primary()
			&"head_aim":
				_lock_head()
			&"head_warning":
				_fire_head_attack()
			&"head_attack":
				if advance_requested:
					if health == chase_body_floor() and chase_core_health > 0:
						# A fireball can finish a valve before the main guns have earned the core window.
						demolishing = false
						_clear_head_aim()
						_begin_primary_round(_banks(), room.runner.feet.global_position)
					else:
						_begin_chase_advance()
				elif _chase_enabled() and chase_segment == room.chase_valves.size():
					_rest(maxf(0.38, _head_fire.hazard_seconds_left()))
				else:
					_rest(0.38)
			&"wait_shatter":
				if room.chase_valve_is_shattered(chase_segment):
					_begin_chase_advance()
	elif state in [&"crawl_to_mount", &"assembly", &"breach_deploy", &"siege_deploy"]:
		deployment_advanced.emit(state, elapsed / duration)
	queue_redraw()


func after_player_move() -> void:
	_check_advance_contact()
	if state == &"laser_residue":
		_check_laser_residue()
		return
	if state != &"firing":
		return
	if pattern == &"sweep":
		_check_tracers(get_physics_process_delta_time())
	elif pattern == &"charge":
		_check_laser()


func _start_round() -> void:
	var chase := _chase_enabled()
	if chase and advance_requested:
		_begin_chase_advance()
		return
	if chase and _update_chase_form():
		return
	var intact_valve: bool = chase and chase_segment < room.chase_valves.size()
	if intact_valve and _demolition_next:
		_demolition_next = false
		_start_demolition()
		return
	var banks := _banks()
	var aim := _nearest_bank(banks)
	if aim < 0:
		return
	var foot: Vector2 = room.runner.feet.global_position
	if (bank_points[aim].distance_to(foot) > MAX_ENGAGE_DISTANCE
			or room.second.to_local(foot).x >= room.barrage_position.position.x):
		if intact_valve:
			_start_demolition()
			return
		_enter(&"approach", 0.25)
		return
	_armor_bursts.clear()
	if not chase and _cover_hold >= COVER_HOLD_SECONDS and _cover_cooldown <= 0.0:
		_cover_cooldown = COVER_RESPONSE_COOLDOWN
		_begin_head_aim(&"fireball", true)
		return
	# Leave room for a main-gun round and its copper window between corner attacks.
	var blind_spot := chase and _has_close_blind_spot(foot)
	if blind_spot and rounds_started > _last_head_round:
		var kind := &"fireball" if intact_valve else &"breath"
		var muzzle: Vector2 = room.barrage_art.head_muzzle_global_position()
		var warning := _head_lock_time(kind)
		var overcharged := kind == &"fireball" and pattern == &"sweep" and salvage_charge > 0
		if _head_fire.close_attack_can_start(kind, muzzle, foot, warning, overcharged):
			if not intact_valve:
				_head_queued = &""
			_begin_head_aim(kind, false, true)
			return
	var head_round_allowed := (not chase and health <= BREACH_HEALTH) or (chase and not intact_valve)
	if not blind_spot and head_round_allowed and (not _head_queued.is_empty() or rounds_started - _last_head_round >= 2):
		var kind := &"breath" if chase else (_next_head if _head_queued.is_empty() else _head_queued)
		_head_queued = &""
		_begin_head_aim(kind, false)
		return
	_demolition_next = intact_valve
	_begin_primary_round(banks, foot)


func _has_close_blind_spot(foot: Vector2) -> bool:
	var offset: float = room.barrage_position.position.x - room.second.to_local(foot).x
	if offset <= 0.0 or offset > CLOSE_BLIND_DISTANCE or not room.combat._inside(foot):
		return false
	var reach := SWEEP_RANGE if pattern == &"sweep" else BREACH_RANGE if pattern == &"lock" else LASER_RANGE
	var forward := -Vector2(room.second.global_transform.x).normalized()
	for bank in _banks():
		var bearing := foot - _muzzle_position(bank)
		if bearing.length_squared() <= reach * reach and absf(forward.angle_to(bearing)) <= GUN_ARC:
			return false
	return room.combat.cast_wall(room.barrage_art.head_muzzle_global_position(), foot).is_empty()


func _begin_primary_round(banks: Array[int], foot: Vector2) -> void:
	_player_hit = false
	rounds_started += 1
	main_bank = _select_attack_bank(banks, foot)
	var chase := _chase_enabled()
	if chase and pattern == &"lock":
		_prepare_breach_round()
	if pattern != &"sweep":
		# A warning uses this bank's turn even when the player cancels the shot.
		attack_turns[main_bank] = rounds_started
		_arm_latches(main_bank)
	match pattern:
		&"charge":
			_clear_laser_round()
			if not chase:
				_charge_fx = _spawn_fx("overload_charge", _muzzle_position(main_bank), _limited_direction(main_bank, foot))
			if not room.play_barrage_cue(&"laser/charge", _muzzle_position(main_bank)):
				_play_at(VENT, bank_points[main_bank], -5.0, 0.76)
			_enter(&"charge", CHASE_CHARGE_SECONDS if chase else CHARGE_SECONDS)
		&"lock":
			room.play_barrage_cue(&"breach/aim", _muzzle_position(main_bank))
			_enter(&"aim", CHASE_BREACH_TRACK_SECONDS if chase else BREACH_TRACK_SECONDS)
		&"sweep":
			room.play_barrage_cue(&"sweep/aim", _muzzle_position(main_bank))
			active_core = main_bank if not chase and _can_reach_core(main_bank, foot) else -1
			_enter(&"aim", CHASE_SWEEP_TRACK_SECONDS if chase else SWEEP_TRACK_SECONDS)
			if active_core >= 0:
				bank_changed.emit(active_core, true)
	_track_guns()


func _chase_enabled() -> bool:
	return is_instance_valid(room) and room.barrage_chase_enabled and not room.chase_valves.is_empty()


func complete_salvage_intake(valve_index: int) -> void:
	if not _chase_enabled() or _salvage_loaded.has(valve_index):
		return
	_salvage_loaded[valve_index] = true
	_set_salvage_charge(1)
	salvage_intake_finished.emit(valve_index)


func _set_salvage_charge(value: int) -> void:
	if salvage_charge == value:
		return
	salvage_charge = value
	salvage_charge_changed.emit(value)


func _spend_salvage() -> bool:
	if salvage_charge == 0:
		return false
	_set_salvage_charge(0)
	return true


func update_mount_points() -> void:
	for bank in bank_points.size():
		bank_points[bank] = room.barrage_position.to_global(_bank_mount_offsets[bank])


func _start_demolition() -> void:
	_player_hit = false
	demolishing = true
	var at: Vector2 = room.chase_valve_center(chase_segment)
	if pattern == &"lock":
		_begin_primary_round(_banks(), at)
		return
	head_attack_kind = &"fireball"
	_head_fire.fireball_overcharged = pattern == &"sweep" and salvage_charge > 0
	var mouth: Vector2 = room.barrage_art.head_muzzle_global_position()
	if not _head_fire.prepare_demolition(mouth, at):
		_rest(0.50)
		return
	room.barrage_art.set_head_aim(_head_fire.aim_axis, true)
	_play_at(LOCK, mouth, -8.0, 0.91)
	_enter(&"head_warning", HEAD_WARNING_SECONDS)


func _on_demolition_impact(wall: Dictionary, at: Vector2) -> void:
	if (not _chase_enabled() or advance_requested or state not in [&"head_attack", &"firing"]
			or chase_segment >= room.chase_valves.size()):
		return
	advance_requested = room.damage_chase_valve(chase_segment, wall, at, int(wall.get("projectile_id", 0)))


func _begin_chase_advance() -> void:
	if not room.chase_valve_is_shattered(chase_segment):
		_close_core()
		_enter(&"wait_shatter", 0.0)
		return
	advance_requested = false
	_demolition_next = false
	_close_core()
	_clear_attacks()
	_advance_from = room.barrage_position.position
	chase_segment += 1
	_advance_to = room.barrage_stops[chase_segment]
	_enter(&"advance_warning", ADVANCE_WARNING)
	room.present_barrage_advance(_advance_from, 0.0, _advance_from.x - _advance_to.x)


func _advance_chase(delta: float) -> void:
	_check_advance_contact()
	if state == &"idle":
		return
	elapsed += delta
	var progress := clampf(elapsed / duration, 0.0, 1.0)
	var travel := _advance_from.x - _advance_to.x
	match state:
		&"advance_warning":
			room.present_barrage_advance(_advance_from, ADVANCE_RELEASE * progress, travel)
			if progress == 1.0:
				_enter(&"advance", room.barrage_art.advance_brake_time(travel) - ADVANCE_RELEASE)
		&"advance":
			var seconds := ADVANCE_RELEASE + duration * progress
			var distance: float = room.barrage_art.advance_motion_distance(seconds, travel)
			var next := _advance_to if progress == 1.0 else _advance_from - Vector2(distance, 0.0)
			if next.x < room.barrage_position.position.x:
				_sweep_foot = room.second.to_local(room.runner.feet.global_position)
				_sweep_front = room.barrage_position.position.x - ADVANCE_FRONT
			room.present_barrage_advance(next, seconds, travel)
			room.barrage_salvage.advance(delta, true)
			if progress == 1.0:
				_enter(&"advance_lock", room.barrage_art.advance_end_time(travel) - seconds)
		&"advance_lock":
			var seconds: float = room.barrage_art.advance_end_time(travel) - duration * (1.0 - progress)
			room.present_barrage_advance(_advance_to, seconds, travel)
			room.barrage_salvage.advance(delta, true, travel < 300.0)
			if progress == 1.0 and not room.barrage_salvage.collecting():
				room.barrage_art.end_advance()
				_set_targets_live(true)
				if chase_segment == room.chase_valves.size():
					_head_queued = &"breath"
				_finish_chase_round()
	queue_redraw()


func _check_advance_contact() -> void:
	if not _sweep_foot.is_finite():
		return
	var foot: Vector2 = room.second.to_local(room.runner.feet.global_position)
	var prior := _sweep_foot
	var from := prior.x - _sweep_front
	var to: float = foot.x - room.barrage_position.position.x + ADVANCE_FRONT
	_sweep_foot = Vector2.INF
	var radius: float = room.barrage_foot_radius()
	var low := -ADVANCE_LINE_HALF_WIDTH - radius
	var high := ADVANCE_FRONT + HULL_REAR + radius
	if maxf(from, to) < low or minf(from, to) > high:
		return
	var enter := 0.0
	var leave := 1.0
	if not is_equal_approx(from, to):
		var front := inverse_lerp(from, to, low)
		var rear := inverse_lerp(from, to, high)
		enter = maxf(0.0, minf(front, rear))
		leave = minf(1.0, maxf(front, rear))
	var contact: float = room.barrage_floor_contact(prior, foot, enter, leave)
	if contact < INF:
		var at: Vector2 = room.second.to_global(prior.lerp(foot, contact))
		room.apply_melee_hit(1, true, _player_impact.bind(at, -room.second.global_transform.x))


func _update_cover_pressure(delta: float) -> void:
	_cover_cooldown = move_toward(_cover_cooldown, 0.0, delta)
	if state in [&"crawl_to_mount", &"assembly", &"breach_deploy", &"siege_deploy"]:
		return
	var foot: Vector2 = room.runner.feet.global_position
	var bank := _nearest_bank(_banks())
	var cover: CollisionPolygon2D = room._blocking_valve(_muzzle_position(bank), foot) if bank >= 0 else null
	if cover != _held_cover or foot.distance_squared_to(_held_cover_at) > 38.0 * 38.0:
		_held_cover = cover
		_held_cover_at = foot
		_cover_hold = 0.0
	if cover != null:
		_cover_hold = minf(_cover_hold + delta, COVER_HOLD_SECONDS)


func _select_attack_bank(banks: Array[int], foot: Vector2) -> int:
	var open_lanes: Array[int] = []
	var reach := SWEEP_RANGE if pattern == &"sweep" else BREACH_RANGE if pattern == &"lock" else LASER_RANGE
	for bank in banks:
		var muzzle := _muzzle_position(bank)
		var axis := _limited_direction(bank, foot)
		var aim_at := Geometry2D.get_closest_point_to_segment(foot, muzzle, muzzle + axis * reach)
		if foot.distance_to(aim_at) <= room.combat.player_radius and room.combat.cast_wall(muzzle, foot).is_empty():
			open_lanes.append(bank)
	var choices := open_lanes if not open_lanes.is_empty() else banks
	if pattern == &"sweep":
		return _nearest_bank(choices)
	var oldest := choices[0]
	for bank in choices:
		if attack_turns[bank] < attack_turns[oldest] or (attack_turns[bank] == attack_turns[oldest]
				and bank_points[bank].distance_squared_to(foot) < bank_points[oldest].distance_squared_to(foot)):
			oldest = bank
	return oldest


func _track_guns() -> void:
	var foot: Vector2 = room.runner.feet.global_position
	shot_lanes.clear()
	match pattern:
		&"sweep":
			var banks := _banks()
			if rounds_started % 2 == 0:
				banks.reverse()
			var chase := _chase_enabled()
			var stagger := CHASE_SWEEP_INTERVAL if chase else SWEEP_INTERVAL
			var cross: Vector2 = room.second.global_transform.y.normalized()
			for i in banks.size():
				var bank := banks[i]
				var spacing := (bank_points[bank] - bank_points[main_bank]).dot(cross) * 0.42
				var axis := _limited_direction(bank, foot + cross * spacing)
				var lane := _make_lane(bank, axis, i * stagger, SWEEP_RANGE, SWEEP_RADIUS)
				lane.speed = CHASE_SWEEP_SPEED if chase else SWEEP_SPEED
				lane.pellet_interval = CHASE_PELLET_INTERVAL if chase else PELLET_INTERVAL
				shot_lanes.append(lane)
		&"lock":
			if _chase_enabled():
				_track_breach_salvo(foot)
				return
			var axis := _limited_direction(main_bank, foot)
			_add_lane(main_bank, axis, 0.0, BREACH_RANGE, BREACH_RADIUS)
		&"charge":
			if _chase_enabled():
				_track_laser_salvo(foot)
				return
			var axis := _limited_direction(main_bank, foot)
			_build_charge_lanes(main_bank, axis)
			if is_instance_valid(_charge_fx):
				_charge_fx.global_rotation = axis.angle()


func _salvo_bearing(foot: Vector2) -> Vector2:
	var cross: Vector2 = room.second.global_transform.y.normalized()
	var anchor := 0
	var smallest_offset := INF
	for bank in bank_points.size():
		var offset := absf((_muzzle_position(bank) - foot).dot(cross))
		if offset < smallest_offset:
			anchor = bank
			smallest_offset = offset
	return _limited_direction(anchor, foot)


func _prepare_breach_round() -> void:
	breach_empowered_bank = -1
	if salvage_charge <= 0:
		return
	breach_empowered_bank = BREACH_HOMING_PREFERRED_BANK
	if demolishing and breach_empowered_bank == main_bank:
		breach_empowered_bank = (main_bank + 1) % bank_points.size()


func _track_breach_salvo(foot: Vector2) -> void:
	var bearing := _salvo_bearing(foot)
	var demolition_lane := {}
	var valve: StaticBody2D
	if demolishing and chase_segment < room.chase_valves.size():
		var target: Vector2 = room.chase_valve_center(chase_segment)
		var axis := _muzzle_position(main_bank).direction_to(target)
		demolition_lane = _make_lane(main_bank, axis, 0.0, BREACH_RANGE, BREACH_RADIUS)
		valve = room.chase_valves[chase_segment].get_parent() as StaticBody2D
	var escape := _breach_escape_point(foot, demolition_lane)
	for bank in bank_points.size():
		if bank == main_bank and not demolition_lane.is_empty():
			shot_lanes.append(demolition_lane)
		elif bank == breach_empowered_bank:
			var lane := _make_lane(bank, _limited_direction(bank, foot), 0.0, BREACH_RANGE, BREACH_HOMING_RADIUS)
			lane.homing = true
			shot_lanes.append(lane)
		else:
			shot_lanes.append(_breach_salvo_lane(bank, bearing, escape, valve))


func _breach_escape_point(foot: Vector2, demolition_lane: Dictionary) -> Vector2:
	var cross: Vector2 = room.second.global_transform.y.normalized()
	var toward_middle := -1.0 if room.second.to_local(foot).y > 0.0 else 1.0
	for offset: float in SALVO_ESCAPE_OFFSETS:
		var at := foot + cross * offset * toward_middle
		if (demolition_lane.is_empty() or _shell_escape_clearance(demolition_lane, at) > 4.0) and _walk_clear(foot, at):
			return at
	return Vector2.INF


func _breach_salvo_lane(bank: int, bearing: Vector2, escape: Vector2, valve: StaticBody2D) -> Dictionary:
	var along := -Vector2(room.second.global_transform.x).normalized()
	var center := along.angle_to(bearing)
	var best := {}
	var best_score := -INF
	for offset: float in SALVO_SHELL_ANGLES:
		var axis := along.rotated(clampf(center + offset, -GUN_ARC, GUN_ARC))
		var lane := _make_lane(bank, axis, 0.0, BREACH_RANGE, BREACH_RADIUS)
		var score := _shell_escape_clearance(lane, escape)
		var hits_valve: bool = valve != null and lane.wall.get("collider") == valve
		if score > 4.0 and not hits_valve:
			return lane
		if hits_valve:
			score -= 64.0
		if best.is_empty() or score > best_score:
			best = lane
			best_score = score
	return best


func _shell_escape_clearance(lane: Dictionary, at: Vector2) -> float:
	if not at.is_finite():
		return 1000.0
	var closest := Geometry2D.get_closest_point_to_segment(at, lane.from, lane.to)
	var blast_at := _breach_blast_origin(lane.to, lane.wall)
	var player_radius: float = room.combat.player_radius
	return minf(at.distance_to(closest) - BREACH_RADIUS, at.distance_to(blast_at) - BREACH_BLAST_RADIUS) - player_radius


func _track_laser_salvo(foot: Vector2) -> void:
	# Parallel beams keep the transverse gun spacing all the way to the target.
	# One gun follows the player. Moving off its line leaves a free corridor.
	var bearing := _salvo_bearing(foot)
	if _laser_beat == 1:
		bearing = _second_laser_bearing(bearing)
	if _salvo_charge.is_empty():
		_salvo_charge.resize(bank_points.size())
	for bank in bank_points.size():
		var lane := _make_lane(bank, bearing, 0.0, LASER_RANGE, 6.0)
		shot_lanes.append(lane)
		if not is_instance_valid(_salvo_charge[bank]):
			_salvo_charge[bank] = _spawn_fx("overload_charge", lane.from, bearing)
		_salvo_charge[bank].global_rotation = bearing.angle()


func _limited_direction(bank: int, target: Vector2) -> Vector2:
	var along := -Vector2(room.second.global_transform.x).normalized()
	var from := _muzzle_position(bank)
	if target.is_equal_approx(from):
		return along
	return along.rotated(clampf(along.angle_to(from.direction_to(target)), -GUN_ARC, GUN_ARC))


func _muzzle_position(bank: int) -> Vector2:
	return room.barrage_art.muzzle_global_position(bank, pattern == &"charge")


func _build_charge_lanes(bank: int, aim: Vector2) -> void:
	for offset: float in [-0.12, 0.0, 0.12]:
		var main := is_zero_approx(offset)
		_add_lane(bank, aim.rotated(offset), 0.0, LASER_RANGE, 6.0 if main else 4.0, 1.0 if main else 0.64)


func _add_lane(bank: int, aim: Vector2, delay: float, reach: float, radius: float, power := 1.0) -> void:
	var lane := _make_lane(bank, aim, delay, reach, radius, power)
	if Vector2(lane.from).distance_squared_to(lane.to) > 1.0:
		shot_lanes.append(lane)


func _make_lane(bank: int, aim: Vector2, delay: float, reach: float, radius: float, power := 1.0) -> Dictionary:
	var from := _muzzle_position(bank)
	var to := from + aim * reach
	var wall: Dictionary = _cast_laser_wall(from, to) if pattern == &"charge" else room.combat.cast_wall(from, to)
	return {
		"bank": bank, "from": from, "to": wall.get("position", to), "radius": radius, "direction": aim,
		"delay": delay, "wall": wall, "power": power,
	}


func _cast_laser_wall(from: Vector2, to: Vector2) -> Dictionary:
	if not _chase_enabled():
		return room.combat.cast_wall(from, to)
	var local_from: Vector2 = room.combat.to_local(from)
	var local_to: Vector2 = room.combat.to_local(to)
	var near_x: float = room.combat.near_line.position.x
	var far_x: float = room.combat.far_line.position.x
	var clipped_x := clampf(local_to.x, near_x, far_x)
	var limit := to
	var endpoint := {}
	if not is_equal_approx(clipped_x, local_to.x) and not is_equal_approx(local_from.x, local_to.x):
		limit = from.lerp(to, clampf(inverse_lerp(local_from.x, local_to.x, clipped_x), 0.0, 1.0))
		endpoint = {"position": limit}
	var excluded: Array[RID] = []
	for cover: CollisionPolygon2D in room.chase_valves:
		excluded.append(cover.get_parent().get_rid())
	var query := PhysicsRayQueryParameters2D.create(from, limit, 1, excluded)
	query.hit_from_inside = true
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	return endpoint if hit.is_empty() else hit


func _start_firing() -> void:
	if pattern == &"lock":
		_fire_breach()
		return
	if pattern == &"charge":
		_fire_laser()
		return
	_close_core()
	var seconds := 0.12
	for lane in shot_lanes:
		var length: float = Vector2(lane.from).distance_to(lane.to)
		seconds = maxf(seconds, lane.delay + length / lane.speed + (PELLETS_PER_LANE - 1) * lane.pellet_interval)
		if is_zero_approx(lane.delay):
			_fire_sweep_muzzle(lane)
	_enter(&"firing", seconds)
	attack_fired.emit(&"sweep")


func _play_warning() -> void:
	if not shot_lanes.is_empty():
		var cue: StringName
		match pattern:
			&"sweep": cue = &"sweep/lock"
			&"lock": cue = &"breach/lock"
			_: cue = &"laser/lock" if _laser_beat == 0 else &"laser/reaim_lock"
		if not room.play_barrage_cue(cue, _muzzle_position(main_bank)):
			_play_at(LOCK, shot_lanes[0].from, -7.0, 0.85)
	if pattern == &"lock" and _chase_enabled():
		for lane in shot_lanes:
			if lane.get("homing", false):
				continue
			var origin := _breach_blast_origin(lane.to, lane.wall)
			lane.blast_floor = room.combat.area_polygon(origin, BREACH_BLAST_RADIUS)


func _play_staggered_shots(delta: float) -> void:
	var previous := elapsed - delta
	var chase := _chase_enabled()
	for lane in shot_lanes:
		var ignition: float = lane.delay
		if ignition > 0.0 and previous < ignition and ignition <= elapsed:
			_fire_sweep_muzzle(lane)
		if not chase or lane.wall.is_empty():
			continue
		var first_contact := ignition + Vector2(lane.from).distance_to(lane.to) / float(lane.speed)
		for i in PELLETS_PER_LANE:
			var contact := first_contact + i * float(lane.pellet_interval)
			if previous < contact and contact <= elapsed:
				var normal: Vector2 = lane.wall.get("normal", -Vector2(lane.direction))
				_sweep_impact(lane.to, normal if not normal.is_zero_approx() else -Vector2(lane.direction))


func _fire_sweep_muzzle(lane: Dictionary) -> void:
	_spawn_fx("sweep_muzzle", lane.from, lane.direction)
	if not room.play_barrage_cue(&"sweep/burst", lane.from, 0.94 + float(lane.bank) * 0.038):
		_play_at(SHOT, lane.from, -6.0, 0.96 if _chase_enabled() else 0.80)
	sweep_bank_fired.emit(lane.bank)


func _check_tracers(delta: float) -> void:
	if _player_hit or room.hero.is_dead or not room.hero.controls_enabled:
		return
	var foot: Vector2 = room.runner.feet.global_position
	var feedback := _sweep_impact if _chase_enabled() else _player_impact
	for lane in shot_lanes:
		var radius: float = room.combat.player_radius + lane.radius
		var from: Vector2 = lane.from
		var to: Vector2 = lane.to
		var length := from.distance_to(to)
		var direction := from.direction_to(to)
		var speed: float = lane.speed
		for i in PELLETS_PER_LANE:
			var time: float = elapsed - lane.delay - i * lane.pellet_interval
			if time < 0.0 or (time - delta) * speed > length:
				continue
			var a := from + direction * clampf((time - delta) * speed, 0.0, length)
			var b := from + direction * clampf(time * speed, 0.0, length)
			var point := Geometry2D.get_closest_point_to_segment(foot, a, b)
			if foot.distance_squared_to(point) > radius * radius or not room.combat.cast_wall(from, foot).is_empty():
				continue
			_player_hit = room.apply_melee_hit(1, false, feedback.bind(point, -direction))
			return


func _fire_breach() -> void:
	_set_latches_available(false)
	if shot_lanes.is_empty():
		_enter(&"firing", 0.15)
		return
	var speed := CHASE_BREACH_SPEED if _chase_enabled() else BREACH_SPEED
	var duration_after_shot := 0.24
	for lane in shot_lanes:
		duration_after_shot = maxf(duration_after_shot, Vector2(lane.from).distance_to(lane.to) / speed + 0.24)
	_enter(&"firing", duration_after_shot)
	_breach_last_fired.resize(bank_points.size())
	_breach_last_fired.fill(-INF)
	for lane in shot_lanes:
		if lane.get("homing", false) and _spend_salvage():
			_launch_breach_shell(lane, 0)
			for i in range(1, BREACH_HOMING_TRIMS.size()):
				_breach_homing_queue.append({"lane": lane, "round": i, "time": i * BREACH_HOMING_INTERVAL})
		else:
			_launch_breach_shell(lane)
	if not room.play_barrage_cue(&"breach/volley", _muzzle_position(main_bank)):
		_play_at(SHOT, shot_lanes[0].from, -2.0, 0.49)
	attack_fired.emit(&"breach")


func _launch_breach_shell(lane: Dictionary, pulse := -1) -> void:
	var homing := pulse >= 0
	var from: Vector2 = lane.from
	var direction: Vector2 = lane.direction
	if homing:
		direction = direction.rotated(BREACH_HOMING_TRIMS[pulse])
	var muzzle := _spawn_fx("breach_muzzle", from, direction)
	var casing := _spawn_fx("breach_shell", from, direction)
	casing.scale = Vector2.ONE * (0.60 if homing else 1.0) / REVIEW_ZOOM
	var projectile_id := casing.get_instance_id()
	var radius := BREACH_HOMING_RADIUS if homing else BREACH_RADIUS
	var speed := CHASE_BREACH_SPEED if _chase_enabled() else BREACH_SPEED
	var shell := {"point": from, "target": lane.to, "direction": direction, "visual": casing,
		"wall": lane.wall, "projectile_id": projectile_id, "radius": radius,
		"homing": homing, "guiding": homing, "age": 0.0, "remaining": BREACH_RANGE,
		"speed": speed * BREACH_HOMING_SPEED_MULTIPLIER if homing else speed}
	if _chase_enabled():
		var interceptor := SHELL_INTERCEPTOR.new()
		interceptor.radius = radius
		interceptor.intercept = _intercept_breach_shell.bind(projectile_id)
		interceptor.present_step(from, from)
		_effects.add_child(interceptor)
		shell.interceptor = interceptor
	if homing:
		muzzle.scale *= 0.68
		muzzle.modulate = Color("#ffcb8c")
		casing.modulate = Color("#ffc59b")
		shell.trail = PackedVector2Array([from])
		_play_at(SHOT, from, -8.0, 0.82)
	_shells.append(shell)
	_breach_last_fired[lane.bank] = elapsed
	bank_projectile_fired.emit(&"breach_homing" if homing else &"breach", lane.bank, from)


func _advance_shell(delta: float) -> void:
	for index in range(_shells.size() - 1, -1, -1):
		if state != &"firing" or index >= _shells.size():
			return
		_advance_shell_at(index, delta)
	while not _breach_homing_queue.is_empty() and _breach_homing_queue[0].time <= elapsed + 0.000001:
		var pulse: Dictionary = _breach_homing_queue.pop_front()
		_launch_breach_shell(pulse.lane, pulse.round)


func _advance_shell_at(index: int, delta: float) -> void:
	var shell := _shells[index]
	if shell.has("pending"):
		return
	var from: Vector2 = shell.point
	var target: Vector2 = shell.target
	var step: float = shell.speed * delta
	if step <= 0.0:
		return
	if shell.homing:
		_guide_breach_shell(shell, delta)
	var direction: Vector2 = shell.direction
	var next := from.move_toward(target, step)
	var reached := next.is_equal_approx(target)
	if shell.homing:
		var distance := minf(shell.remaining, step)
		next = from + direction * distance
		shell.remaining -= distance
		reached = shell.remaining <= 0.00001
	var wall: Dictionary = room.combat.cast_wall(from, next + direction * (0.30 if reached else 0.0))
	if reached and wall.is_empty() and not _chase_enabled():
		wall = shell.wall
	var end: Vector2 = wall.get("position", next)
	if not room.hero.is_dead and room.hero.controls_enabled:
		var foot: Vector2 = room.runner.feet.global_position
		var radius: float = room.combat.player_radius + shell.radius
		var contact := 0.0 if from.distance_squared_to(foot) <= radius * radius else (
			Geometry2D.segment_intersects_circle(from, end, foot, radius))
		if contact >= 0.0 and (wall.is_empty() or contact < 0.999):
			var point := from.lerp(end, contact)
			if room.combat.cast_wall(point, foot).is_empty():
				_resolve_breach_contact(index, from, point, step, {}, true)
				return
	if reached or not wall.is_empty():
		_resolve_breach_contact(index, from, end, step, wall, false)
		return
	_present_breach_shell_step(shell, from, next, 1.0)


func _guide_breach_shell(shell: Dictionary, delta: float) -> void:
	if not shell.guiding:
		return
	var from: Vector2 = shell.point
	var foot: Vector2 = room.runner.feet.global_position
	var guide_step := minf(delta, salvage_homing_guide_seconds - float(shell.age))
	if guide_step <= 0.0 or room.hero.is_dead or from.distance_to(foot) <= BREACH_HOMING_LOCK_DISTANCE:
		shell.guiding = false
		return
	var direction: Vector2 = shell.direction
	var turn := salvage_homing_turn_rate * guide_step
	direction = direction.rotated(clampf(direction.angle_to(from.direction_to(foot)), -turn, turn))
	shell.direction = direction
	shell.age += delta
	var limit := from + direction * minf(shell.speed * delta, shell.remaining)
	if shell.age >= salvage_homing_guide_seconds or Geometry2D.segment_intersects_circle(
			from, limit, foot, BREACH_HOMING_LOCK_DISTANCE) >= 0.0:
		shell.guiding = false


func _present_breach_shell_step(shell: Dictionary, from: Vector2, at: Vector2, fraction: float) -> void:
	shell.point = at
	var interceptor: SHELL_INTERCEPTOR = shell.get("interceptor")
	if is_instance_valid(interceptor):
		interceptor.present_step(from, at, fraction)
	var casing: Node2D = shell.visual
	if is_instance_valid(casing):
		casing.global_position = at
		casing.global_rotation = Vector2(shell.direction).angle()
	if shell.homing:
		var trail: PackedVector2Array = shell.trail
		trail.append(at)
		if trail.size() > BREACH_HOMING_TAIL_POINTS:
			trail.remove_at(0)
		shell.trail = trail


func _resolve_breach_contact(index: int, from: Vector2, at: Vector2, step: float, wall: Dictionary, direct: bool) -> void:
	if not _chase_enabled():
		_impact_shell(index, at, wall, direct)
		return
	var shell := _shells[index]
	_present_breach_shell_step(shell, from, at, clampf(from.distance_to(at) / step, 0.0, 1.0))
	shell.pending = {"at": at, "wall": wall, "direct": direct}
	# Scatter fragments step later in the tick. Only earlier contacts can stop this impact.
	if not _breach_settle_scheduled:
		_breach_settle_scheduled = true
		_settle_breach_contacts.call_deferred()


func _settle_breach_contacts() -> void:
	_breach_settle_scheduled = false
	if state != &"firing" or pattern != &"lock":
		return
	for index in range(_shells.size() - 1, -1, -1):
		if index >= _shells.size():
			return
		var pending: Dictionary = _shells[index].get("pending", {})
		if not pending.is_empty():
			_impact_shell(index, pending.at, pending.wall, pending.direct)


func _impact_shell(index: int, at: Vector2, wall: Dictionary, direct: bool) -> void:
	var shell := _retire_breach_shell(index)
	var direction: Vector2 = shell.direction
	var radius := BREACH_HOMING_BLAST_RADIUS if shell.homing else BREACH_BLAST_RADIUS
	var origin := _breach_blast_origin(at, wall)
	var foot: Vector2 = room.runner.feet.global_position
	var in_blast: bool = (not room.hero.is_dead and room.hero.controls_enabled
		and foot.distance_to(origin) <= radius + room.combat.player_radius
		and room.combat.cast_wall(origin, foot).is_empty())
	var explosion := _spawn_fx("breach_explosion", at, Vector2.RIGHT)
	explosion.scale = Vector2.ONE * (0.56 if shell.homing else 1.0) / REVIEW_ZOOM
	if shell.homing or not room.play_barrage_cue(&"breach/impact", at):
		_play_at(DETONATION, at, -8.0 if _chase_enabled() else -3.0, 0.65)
	shell_impacted.emit(at)
	if (direct or in_blast) and not _player_hit:
		_player_hit = room.apply_melee_hit(1, false, _player_impact.bind(at, -direction))
	if not shell.homing and _chase_enabled() and not advance_requested and chase_segment < room.chase_valves.size():
		var contact := _breach_valve_contact(wall, origin, radius)
		if not contact.is_empty():
			contact.projectile_id = shell.projectile_id
			contact.projectile_kind = &"breach"
			_on_demolition_impact(contact, contact.position)


func _breach_valve_contact(direct_wall: Dictionary, blast: Vector2, radius: float) -> Dictionary:
	var valve: CollisionPolygon2D = room.chase_valves[chase_segment]
	var body := valve.get_parent() as StaticBody2D
	if direct_wall.get("collider") == body:
		return direct_wall.duplicate()
	# A blast can reach the exposed face. An intervening wall or valve still blocks it.
	var closest := radius * radius
	var hit := {}
	var points := valve.global_transform * valve.polygon
	for index in points.size():
		var edge := Geometry2D.get_closest_point_to_segment(blast, points[index], points[(index + 1) % points.size()])
		var distance := blast.distance_squared_to(edge)
		if distance > closest:
			continue
		var contact: Dictionary = room.combat.cast_wall(blast, edge + blast.direction_to(edge) * 0.5)
		if contact.get("collider") == body:
			closest = distance
			hit = contact
	return hit


func _intercept_breach_shell(burst: int, at: Vector2, normal: Vector2, projectile_id: int) -> bool:
	if state != &"firing" or pattern != &"lock" or not _chase_enabled():
		return false
	for index in _shells.size():
		if _shells[index].projectile_id == projectile_id:
			var shell := _retire_breach_shell(index)
			var fire := _spawn_fx("breach_explosion", at, -Vector2(shell.direction))
			fire.scale = Vector2.ONE * (0.38 if shell.homing else 0.52)
			fire.modulate = Color("#ffce90")
			_spawn_fx("lock_break", at, normal)
			if shell.homing or not room.play_barrage_cue(&"breach/intercept", at):
				_play_at(METAL, at, -4.0, 1.16)
				_play_at(DETONATION, at, -10.0, 1.19)
			shell_intercepted.emit(projectile_id, burst, shell.homing, at)
			return true
	return false


func _retire_breach_shell(index: int) -> Dictionary:
	var shell := _shells[index]
	_shells.remove_at(index)
	var interceptor: SHELL_INTERCEPTOR = shell.get("interceptor")
	if is_instance_valid(interceptor):
		interceptor.retire()
	var casing: Node2D = shell.visual
	if is_instance_valid(casing):
		casing.hide()
		casing.queue_free()
	return shell


func _breach_blast_origin(at: Vector2, wall: Dictionary) -> Vector2:
	return at + Vector2(wall.get("normal", Vector2.ZERO))


func _clear_shells() -> void:
	while not _shells.is_empty():
		_retire_breach_shell(_shells.size() - 1)
	breach_empowered_bank = -1
	_breach_homing_queue.clear()
	_breach_last_fired.clear()
	_breach_settle_scheduled = false


func _finish_breach() -> void:
	shot_lanes.clear()
	_set_latches_available(true)
	_play_at(VENT, bank_points[main_bank], -5.0, 1.08)
	_enter(&"locks", LATCH_SECONDS)


func _fire_laser() -> void:
	var scene: PackedScene = _effect_scenes.overload_laser
	var salvo := _chase_enabled()
	if salvo and not shot_lanes.is_empty():
		if _laser_beat == 0:
			_laser_first_axis = shot_lanes[0].direction
		else:
			_player_hit = false
			if not laser_arcs.is_empty():
				_spend_salvage()
	_enter(&"firing", LASER_DURATION)
	for lane in shot_lanes:
		var from: Vector2 = lane.from
		var target: Vector2 = lane.to
		var length := from.distance_to(target)
		if length > 0.0:
			var beam = scene.instantiate()
			beam.configure(length, lane.power)
			if salvo:
				beam.beam_length = length
			_install_fx(beam, from, lane.direction)
		if salvo:
			_spawn_fx("overload_muzzle", from, lane.direction)
			bank_projectile_fired.emit(&"laser", lane.bank, from)
	if not shot_lanes.is_empty():
		var lane := shot_lanes[0]
		if not salvo:
			_spawn_fx("overload_muzzle", lane.from, lane.direction)
		var cue := &"laser/first" if _laser_beat == 0 else &"laser/second"
		if not room.play_barrage_cue(cue, _muzzle_position(main_bank)):
			_play_at(LASER_SOUND, lane.from, -3.5, 0.84)
	attack_fired.emit(&"laser")


func _check_laser() -> void:
	if (_player_hit or elapsed < LASER_IGNITION or elapsed > LASER_HOT_END
			or room.hero.is_dead or not room.hero.controls_enabled):
		return
	var foot: Vector2 = room.runner.feet.global_position
	for lane in shot_lanes:
		var from: Vector2 = lane.from
		var contact := Geometry2D.get_closest_point_to_segment(foot, from, lane.to)
		var radius: float = room.combat.player_radius + lane.radius
		if foot.distance_squared_to(contact) <= radius * radius and _cast_laser_wall(from, foot).is_empty():
			_player_hit = room.apply_melee_hit(1, false, _player_impact.bind(contact, -lane.direction))
			return


func _finish_laser_beat() -> void:
	room.play_barrage_cue(&"laser/off", _muzzle_position(main_bank), 1.0 if _laser_beat == 0 else 1.12)
	shot_lanes.clear()
	if _laser_beat == 0:
		_enter(&"laser_gap", LASER_REAIM_GAP)
	elif not laser_arcs.is_empty():
		_enter(&"laser_residue", LASER_RESIDUE_SECONDS)
	else:
		_complete_chase_primary()


func _second_laser_bearing(bearing: Vector2) -> Vector2:
	var separation := _laser_first_axis.angle_to(bearing)
	var change := 0.15
	if absf(separation) >= change:
		return bearing
	var straight := -Vector2(room.second.global_transform.x).normalized()
	var first := straight.angle_to(_laser_first_axis)
	var offset := change if separation >= 0.0 else -change
	if absf(first + offset) > GUN_ARC:
		offset = -offset
	return straight.rotated(first + offset)


func _reserve_laser_arcs() -> void:
	if _laser_beat != 1 or salvage_charge == 0:
		return
	for lane in shot_lanes:
		if lane.bank not in [1, 2]:
			continue
		var start: Vector2 = lane.from
		var end: Vector2 = lane.to
		for span in LASER_RESIDUE_SECTIONS:
			laser_arcs.append({"bank": lane.bank, "from": start.lerp(end, span.x),
				"to": start.lerp(end, span.y)})


func _check_laser_residue() -> void:
	if _laser_residue_hit or room.hero.is_dead or not room.hero.controls_enabled:
		return
	var foot: Vector2 = room.runner.feet.global_position
	if not room.combat._inside(foot) or not room.map.is_walkable_point(foot):
		return
	var radius: float = room.combat.player_radius + LASER_RESIDUE_RADIUS
	for arc in laser_arcs:
		var contact := Geometry2D.get_closest_point_to_segment(foot, arc.from, arc.to)
		if foot.distance_squared_to(contact) <= radius * radius and room.combat.cast_wall(contact, foot).is_empty():
			_laser_residue_hit = room.apply_melee_hit(1, false, _player_impact.bind(contact, contact.direction_to(foot)))
			return


func _clear_laser_round() -> void:
	_laser_beat = 0
	_laser_first_axis = Vector2.ZERO
	_laser_residue_hit = false
	laser_arcs.clear()


func _begin_head_aim(kind: StringName, pressure: bool, close_attack := false) -> void:
	_head_fire.clear_tracking()
	_head_fire.fireball_overcharged = _chase_enabled() and pattern == &"sweep" and kind == &"fireball" and salvage_charge > 0
	head_attack_kind = kind
	pressuring_cover = pressure
	_close_head_attack = close_attack
	_last_head_round = rounds_started
	_next_head = &"breath" if kind == &"fireball" else &"fireball"
	var tracks_fireball := _chase_enabled() and head_attack_kind == &"fireball"
	_enter(&"head_aim", CHASE_FIREBALL_TRACK_SECONDS if tracks_fireball else HEAD_TRACK_SECONDS)
	_track_head(0.0)


func _track_head(delta: float) -> void:
	var at: Vector2 = room.barrage_art.head_muzzle_global_position()
	_head_fire.track(head_attack_kind, at, room.runner.feet.global_position, delta, pressuring_cover)
	room.barrage_art.set_head_aim(_head_fire.aim_axis, false)


func _lock_head() -> void:
	var warning := _head_lock_time(head_attack_kind)
	if not _head_fire.lock_target(warning if _close_head_attack else 0.0):
		_rest(0.32)
		return
	room.barrage_art.set_head_aim(_head_fire.aim_axis, true)
	var at: Vector2 = room.barrage_art.head_muzzle_global_position()
	_play_at(LOCK, at, -8.0, 0.91)
	_enter(&"head_warning", warning)


func _head_lock_time(kind: StringName) -> float:
	return CHASE_FIREBALL_LOCK_SECONDS if _chase_enabled() and kind == &"fireball" else HEAD_WARNING_SECONDS


func _clear_head_aim() -> void:
	pressuring_cover = false
	_close_head_attack = false
	_head_fire.clear_tracking()
	if is_instance_valid(room):
		room.barrage_art.set_head_aim(Vector2.ZERO, false)


func _fire_head_attack() -> void:
	var seconds := _head_fire.launch()
	if seconds <= 0.0:
		_rest(0.32)
		return
	var at: Vector2 = room.barrage_art.head_muzzle_global_position()
	if head_attack_kind == &"breath":
		_play_at(BREATH_SOUND, at, -4.0, 0.61)
	else:
		if _head_fire.fireball_overcharged:
			_spend_salvage()
		_play_at(SHOT, at, -7.0, 0.78)
	_enter(&"head_attack", maxf(seconds, 0.20))
	attack_fired.emit(head_attack_kind)


func _arm_latches(bank: int) -> void:
	lock_bank = bank
	lock_mask = 3
	for latch in _latches:
		latch.global_position = room.barrage_art.latch_global_position(bank, latch.side)
	_set_latches_available(true)


func _set_latches_available(available: bool) -> void:
	for latch in _latches:
		var armed := available and (lock_mask & (1 << latch.side)) != 0
		latch.set_deferred(&"collision_layer", TARGET_LAYER if armed else 0)
	room.barrage_art.set_latches(lock_bank if available else -1, lock_mask if available else 0)


func _disarm_latches() -> void:
	if lock_bank < 0:
		return
	lock_bank = -1
	lock_mask = 0
	_set_latches_available(false)


func _hit_latch(side: int, at: Vector2, normal: Vector2) -> void:
	var bit := 1 << side
	if lock_bank < 0 or (lock_mask & bit) == 0 or state not in [&"aim", &"warning", &"locks", &"charge"]:
		return
	lock_mask &= ~bit
	_latches[side].set_deferred(&"collision_layer", 0)
	room.barrage_art.set_latches(lock_bank, lock_mask)
	_spawn_fx("lock_break", at, normal)
	if not room.play_barrage_cue(&"state/latch_break", at, 0.95 + side * 0.1):
		_play_at(METAL, at, -7.0, 1.4 + side * 0.11)
	if lock_mask != 0:
		return
	var bank := lock_bank
	var interrupted := state != &"locks"
	_disarm_latches()
	shot_lanes.clear()
	if interrupted:
		_stop_charge()
		var muzzle := _muzzle_position(bank)
		_spawn_fx("overload_interrupt", muzzle, -room.second.global_transform.x)
		if room.barrage_audio != null:
			room.barrage_audio.stop_attacks()
			room.play_barrage_cue(&"state/cancel", muzzle)
	if _chase_enabled():
		_finish_chase_round(COUNTER_SECONDS)
		return
	active_core = bank
	_begin_vent_sound()
	_enter(&"vent", 0.22)


func _stop_charge() -> void:
	if is_instance_valid(_charge_fx):
		_charge_fx.hide()
		_charge_fx.queue_free()
	_charge_fx = null
	for effect in _salvo_charge:
		if is_instance_valid(effect):
			effect.hide()
			effect.queue_free()
	_salvo_charge.clear()


func _spawn_fx(id: String, at: Vector2, direction: Vector2 = Vector2.RIGHT) -> Node2D:
	var scene: PackedScene = _effect_scenes[id]
	var effect := scene.instantiate() as Node2D
	_install_fx(effect, at, direction)
	return effect


func _install_fx(effect: Node2D, at: Vector2, direction: Vector2) -> void:
	effect.position = _effects.to_local(at)
	effect.rotation = direction.angle() - _effects.global_rotation
	if effect is PfxEffect:
		effect.show_actor = false
		effect.take = _effect_take
		_effect_take += 1
		effect.finished.connect(effect.queue_free, CONNECT_ONE_SHOT)
	_effects.add_child(effect)


func _play_at(clip: AudioStream, at: Vector2, gain: float, pitch: float) -> void:
	if DisplayServer.get_name() != "headless":
		room._play_at(clip, at, gain, pitch)


func _player_impact(at: Vector2, normal: Vector2) -> void:
	_spawn_fx("armor_ricochet", at, normal)


func _sweep_impact(at: Vector2, normal: Vector2) -> void:
	_spawn_fx("sweep_impact", at, normal)
	room.play_barrage_cue(&"sweep/impact", at)


func _begin_counter_window() -> void:
	shot_lanes.clear()
	active_core = _choose_core(_banks(), main_bank)
	if active_core < 0:
		_enter(&"approach", 0.55)
		return
	_begin_vent_sound()
	_enter(&"vent", 0.24)


func chase_body_floor() -> int:
	match pattern:
		&"sweep": return CHASE_BREACH_FLOOR
		&"lock": return CHASE_OVERLOAD_FLOOR
	return 0


func _complete_chase_primary() -> void:
	if health == chase_body_floor():
		shot_lanes.clear()
		_disarm_latches()
		var candidates := _banks()
		active_core = _choose_core(candidates, main_bank)
		if active_core < 0:
			active_core = _nearest_bank(candidates)
		_begin_vent_sound()
		_enter(&"vent", 0.24)
		return
	_finish_chase_round(CHASE_VOLLEY_RECOVERY)


func _finish_chase_round(recovery := 0.46) -> void:
	if advance_requested:
		_begin_chase_advance()
	elif not _update_chase_form():
		_rest(recovery)


func _update_chase_form() -> bool:
	if chase_core_health > 0 or pattern == &"charge":
		return false
	_close_core()
	_clear_attacks()
	chase_core_health = CHASE_CORE_HEALTH
	_set_pattern(&"lock" if pattern == &"sweep" else &"charge")
	chase_core_changed.emit(chase_core_health)
	_demolition_next = false
	if pattern == &"lock":
		_enter(&"breach_deploy", BREACH_DEPLOY_SECONDS)
	else:
		_enter(&"siege_deploy", SIEGE_DEPLOY_SECONDS)
	return true


func _begin_vent_sound() -> void:
	var at := _targets[active_core * 2 + 1].global_position
	_spawn_fx("hatch_vent", at, Vector2(-0.4, -0.9))
	if not room.play_barrage_cue(&"state/vent", at):
		_play_at(VENT, at, -5.0, 1.12)


func _close_core() -> void:
	core_spent = 0
	if active_core < 0:
		return
	var previous := active_core
	active_core = -1
	if _chase_enabled():
		_targets[previous * 2 + 1].set_deferred(&"collision_layer", 0)
	bank_changed.emit(previous, false)


func _rest(seconds: float) -> void:
	demolishing = false
	_close_core()
	_disarm_latches()
	_stop_charge()
	_clear_head_aim()
	_clear_laser_round()
	shot_lanes.clear()
	_enter(&"rest", seconds)


func _banks() -> Array[int]:
	var banks: Array[int] = []
	for index in bank_points.size():
		banks.append(index)
	return banks


func _nearest_bank(candidates: Array[int]) -> int:
	var closest := -1
	var distance := INF
	var foot: Vector2 = room.runner.feet.global_position
	for index in candidates:
		var candidate := bank_points[index].distance_squared_to(foot)
		if candidate < distance:
			distance = candidate
			closest = index
	return closest


func _choose_core(candidates: Array[int], preferred: int) -> int:
	var reachable: Array[int] = []
	var foot: Vector2 = room.runner.feet.global_position
	for index in candidates:
		if _can_reach_core(index, foot):
			reachable.append(index)
	return preferred if preferred in reachable else _nearest_bank(reachable)


func _can_reach_core(bank: int, foot: Vector2) -> bool:
	var target := _targets[bank * 2 + 1].global_position
	var relative: Vector2 = room.second.to_local(foot) - room.second.to_local(target)
	if relative.x > 0.0 or foot.distance_to(target) > MAX_APPROACH_DISTANCE + GUARANTEED_TAP_DISTANCE:
		return false
	if (relative.x <= -24.0 and foot.distance_to(target) <= GUARANTEED_TAP_DISTANCE
			and room.combat.cast_wall(foot, target).is_empty()):
		return true
	for distance: float in [68.0, 47.0]:
		for side: float in [0.0, -35.0, 35.0, -57.0, 57.0]:
			var point: Vector2 = target + room.second.global_transform.basis_xform(Vector2(-distance, side))
			if (foot.distance_to(point) <= MAX_APPROACH_DISTANCE
					and room.combat.cast_wall(point, target).is_empty() and _walk_clear(foot, point)):
				return true
	return false


func _walk_clear(from: Vector2, to: Vector2) -> bool:
	if not room.combat.cast_wall(from, to).is_empty():
		return false
	var steps := maxi(1, ceili(from.distance_to(to) / 15.0))
	for i in range(1, steps + 1):
		var point := from.lerp(to, float(i) / float(steps))
		if not room.combat.body_fits(point, room.combat.player_radius):
			return false
	return true


func has_live_core() -> bool:
	if _chase_enabled():
		return active_core >= 0 and state == &"open" and chase_core_health > 0
	return active_core >= 0 and (state == &"open"
		or (pattern == &"sweep" and state in [&"aim", &"warning"]))


func hit_bank(index: int, weakpoint: bool, amount: int, burst: int, at: Vector2, normal: Vector2,
		fragment := -1) -> int:
	if (state in STOPPED_STATES or state in [&"crawl_to_mount", &"assembly"]
			or index < 0 or index >= bank_points.size() or not is_instance_valid(room)):
		return 0
	if _chase_enabled():
		return _hit_chase_bank(index, weakpoint, amount, burst, fragment, at, normal)
	if state in [&"breach_deploy", &"siege_deploy"]:
		return 0
	if not weakpoint or not has_live_core() or index != active_core or amount <= 0:
		_armor_contact(at, normal, burst)
		return 0
	if burst != 0:
		if _bursts.has(burst):
			return 0
		_bursts[burst] = true
	var damage := mini(amount, 1) if burst != 0 else amount
	var dealt := mini(health, mini(damage, CORE_WINDOW_LIMIT - core_spent))
	if dealt <= 0:
		return 0
	var previous := health
	var interrupted := pattern == &"sweep" and state in [&"aim", &"warning"]
	core_spent += dealt
	health -= dealt
	var exhausted := core_spent == CORE_WINDOW_LIMIT
	var strong := dealt > 1 or exhausted
	if strong:
		room.play_core_hitstop(normal)
	durability_changed.emit(previous, health, maximum_health)
	if health <= 0:
		_finish_victory()
	elif previous > OVERLOAD_HEALTH and health <= OVERLOAD_HEALTH:
		_close_core()
		_clear_attacks()
		_set_targets_live(false)
		_set_pattern(&"charge")
		_head_queued = &"breath"
		_enter(&"siege_deploy", SIEGE_DEPLOY_SECONDS)
	elif previous > BREACH_HEALTH and health <= BREACH_HEALTH:
		_close_core()
		_clear_attacks()
		_set_targets_live(false)
		_set_pattern(&"lock")
		_head_queued = &"fireball"
		_enter(&"breach_deploy", BREACH_DEPLOY_SECONDS)
	elif interrupted:
		_close_core()
		shot_lanes.clear()
		_spawn_fx("overload_interrupt", _muzzle_position(index), -room.second.global_transform.x)
		_enter(&"interrupted", 0.42)
	elif exhausted:
		_rest(0.6)
	var sparks := _spawn_fx("core_hit", at, normal)
	if strong:
		sparks.scale = Vector2.ONE * 1.23
	_play_at(METAL, at, -4.0 if strong else -7.0, 0.92)
	return dealt


func _hit_chase_bank(index: int, weakpoint: bool, amount: int, burst: int, fragment: int,
		at: Vector2, normal: Vector2) -> int:
	if amount <= 0 or (weakpoint and (not has_live_core() or index != active_core)):
		return 0
	var available := chase_core_health if weakpoint else maxi(health - chase_body_floor(), 0)
	var damage := mini(amount, available)
	var audible := true
	if burst != 0:
		if not _chase_scatter.has(burst):
			_chase_scatter[burst] = {"form": pattern, "fragments": {}, "body": 0, "core": 0, "audible": true}
		var tally: Dictionary = _chase_scatter[burst]
		if tally.form != pattern or tally.fragments.has(fragment):
			return 0
		tally.fragments[fragment] = true
		var pool := "core" if weakpoint else "body"
		var limit := CHASE_SCATTER_CORE_LIMIT if weakpoint else CHASE_SCATTER_BODY_LIMIT
		damage = mini(damage, mini(1, limit - int(tally[pool])))
		tally[pool] += damage
		audible = tally.audible
		tally.audible = false
	if damage <= 0:
		_spawn_fx("armor_ricochet", at, normal)
		if audible:
			_play_at(METAL, at, -12.0, 1.39)
		return 0
	return (_hit_chase_core(damage, at, normal, audible) if weakpoint
		else _hit_chase_body(damage, at, normal, audible))


func _hit_chase_body(damage: int, at: Vector2, normal: Vector2, audible: bool) -> int:
	var previous := health
	health = maxi(chase_body_floor(), health - damage)
	durability_changed.emit(previous, health, maximum_health)
	_spawn_fx("core_hit", at, normal)
	if audible:
		_play_at(METAL, at, -7.0, 0.95)
	return previous - health


func _hit_chase_core(damage: int, at: Vector2, normal: Vector2, audible: bool) -> int:
	var dealt := mini(chase_core_health, damage)
	chase_core_health -= dealt
	var broken := chase_core_health == 0
	chase_core_changed.emit(chase_core_health)
	if broken:
		room.play_core_hitstop(normal)
		if pattern == &"charge":
			_offer_finisher()
		elif advance_requested:
			_close_core()
		else:
			_finish_chase_round()
	var sparks := _spawn_fx("core_hit", at, normal)
	if broken:
		sparks.scale = Vector2.ONE * 1.23
		if not room.play_barrage_cue(&"state/core_break", at):
			_play_at(METAL, at, -4.0, 1.16)
	elif audible:
		_play_at(METAL, at, -7.0, 1.16)
	return dealt


func _offer_finisher() -> void:
	_quiet_barrage()
	_enter(&"finisher_ready", 0.0)


func begin_finisher() -> bool:
	if state != &"finisher_ready":
		return false
	_enter(&"finisher", 0.0)
	return true


func complete_finisher() -> void:
	if state == &"finisher":
		_finish_victory()


func _quiet_barrage() -> void:
	advance_requested = false
	_set_salvage_charge(0)
	_close_core()
	_clear_attacks()
	_set_targets_live(false)


func _finish_victory() -> void:
	_quiet_barrage()
	_enter(&"done", 0.0)
	defeated.emit()


func _armor_contact(at: Vector2, normal: Vector2, burst: int) -> void:
	_spawn_fx("armor_ricochet", at, normal)
	if burst == 0 or not _armor_bursts.has(burst):
		_play_at(METAL, at, -12.0, 1.39)
	if burst != 0:
		_armor_bursts[burst] = true


func warning_banks() -> PackedInt32Array:
	var indices := PackedInt32Array()
	if state not in [&"aim", &"warning", &"charge"]:
		return indices
	for lane in shot_lanes:
		if not indices.has(lane.bank):
			indices.append(lane.bank)
	return indices


func firing_banks() -> PackedInt32Array:
	var indices := PackedInt32Array()
	if state != &"firing":
		return indices
	if _chase_enabled() and pattern == &"lock":
		for bank in _breach_last_fired.size():
			if elapsed - _breach_last_fired[bank] <= 0.10:
				indices.append(bank)
		return indices
	if _chase_enabled() and pattern == &"charge":
		for lane in shot_lanes:
			if elapsed <= LASER_HOT_END:
				indices.append(lane.bank)
		return indices
	for lane in shot_lanes:
		var pellet_interval: float = lane.get("pellet_interval", PELLET_INTERVAL)
		if elapsed >= lane.delay and elapsed <= lane.delay + (PELLETS_PER_LANE - 1) * pellet_interval + 0.05:
			if not indices.has(lane.bank):
				indices.append(lane.bank)
	return indices


func _draw() -> void:
	if state in [&"advance_warning", &"advance"]:
		var x: float = room.barrage_position.position.x - ADVANCE_FRONT
		var deck_to_draw: Transform2D = global_transform.affine_inverse() * room.second.global_transform
		var tint := Color(1.0, 0.10, 0.09, 0.50 if state == &"advance" else 0.25)
		for strip: PackedVector2Array in room.barrage_deck_strip(x - ADVANCE_LINE_HALF_WIDTH, x + ADVANCE_LINE_HALF_WIDTH):
			draw_colored_polygon(deck_to_draw * strip, tint)
	elif state in [&"aim", &"warning", &"charge"]:
		for lane in shot_lanes:
			var a := to_local(lane.from)
			var b := to_local(lane.to)
			var strength := 0.20 + 0.10 * sin(elapsed * 11.0) if aim_locked else 0.10
			if lane.get("homing", false):
				_draw_breach_homing_hint(a, b, strength)
				continue
			var width: float = lane.radius * 2.0
			if pattern == &"lock":
				width = 25.0
			if aim_locked and lane.has("blast_floor"):
				var blast := PackedVector2Array()
				for point: Vector2 in lane.blast_floor:
					blast.append(to_local(point))
				if blast.size() >= 3:
					draw_colored_polygon(blast, Color(0.93, 0.18, 0.14, strength * 0.65))
					blast.append(blast[0])
					draw_polyline(blast, Color(1.0, 0.38, 0.26, strength + 0.26), 1.5)
			draw_line(a, b, Color(0.93, 0.18, 0.14, strength), width)
			if aim_locked:
				var edge := a.direction_to(b).orthogonal() * (width * 0.5)
				var ink := Color(1.0, 0.38, 0.26, strength + 0.38)
				draw_line(a - edge, b - edge, ink, 1.5)
				draw_line(a + edge, b + edge, ink, 1.5)
			else:
				draw_dashed_line(a, b, Color(1.0, 0.60, 0.32, 0.52), 1.5, 13.0, false)
	elif state == &"firing" and pattern == &"sweep":
		var chase := _chase_enabled()
		for lane in shot_lanes:
			_draw_tracers(lane, chase)
	elif state == &"firing" and pattern == &"lock":
		_draw_breach_homing_trails()
	if state == &"laser_residue" or (state == &"charge" and aim_locked and not laser_arcs.is_empty()):
		_draw_laser_arcs(state == &"laser_residue")


func _draw_breach_homing_hint(from: Vector2, to: Vector2, strength: float) -> void:
	var axis := from.direction_to(to)
	var across := axis.orthogonal()
	var length := minf(148.0, from.distance_to(to))
	var tip := from + axis * length
	var amber := Color(1.0, 0.67, 0.31, strength + 0.40)
	draw_line(from, tip, Color(0.98, 0.45, 0.20, strength * 0.48), 12.0)
	draw_dashed_line(from, tip, amber, 1.5, 8.0, false)
	for i in BREACH_HOMING_TRIMS.size():
		var at := from + axis * minf(length, 16.0 + float(i) * 11.0)
		draw_line(at - across * 4.0 - axis * 3.0, at, amber, 2.0)
		draw_line(at + across * 4.0 - axis * 3.0, at, amber, 2.0)


func _draw_breach_homing_trails() -> void:
	for shell in _shells:
		if not shell.homing:
			continue
		var trail: PackedVector2Array = shell.trail
		for i in range(1, trail.size()):
			var fade := float(i) / float(trail.size())
			var from := to_local(trail[i - 1]).round()
			var to := to_local(trail[i]).round()
			draw_line(from, to, Color(0.88, 0.36, 0.15, fade * 0.8), 3.0)
			draw_line(from, to, Color(1.0, 0.78, 0.45, fade), 1.5)


func _draw_laser_arcs(active: bool) -> void:
	var fade := 1.0 - smoothstep(LASER_RESIDUE_SECONDS - 0.16, LASER_RESIDUE_SECONDS, elapsed) if active else 0.8
	var flicker_tick := floori(elapsed * 25.0)
	for arc in laser_arcs:
		var from := to_local(arc.from)
		var to := to_local(arc.to)
		var across := from.direction_to(to).orthogonal()
		var tint := Color(1.0, 0.46, 0.19, fade)
		var edge := across * LASER_RESIDUE_RADIUS
		draw_line(from, to, Color(0.90, 0.24, 0.11, fade * 0.30), LASER_RESIDUE_RADIUS * 2.0)
		if not active:
			draw_dashed_line(from - edge, to - edge, tint, 2.0, 8.0, false)
			draw_dashed_line(from + edge, to + edge, tint, 2.0, 8.0, false)
			continue
		var rail := PackedVector2Array([from.round()])
		var steps := maxi(2, ceili(from.distance_to(to) / 13.0))
		for i in range(1, steps):
			var at := from.lerp(to, float(i) / steps)
			var sway := sin(float(i * 7 + flicker_tick * 2 + int(arc.bank))) * 3.5
			var joint := (at + across * sway).round()
			rail.append(joint)
			if (i + flicker_tick) % 3 == 0:
				var fork: Vector2 = joint + across * signf(sway) * 5.0
				draw_line(joint, fork + from.direction_to(to) * 4.0, tint, 1.5)
		rail.append(to.round())
		draw_polyline(rail, tint, 4.0)
		draw_polyline(rail, Color(1.0, 0.88, 0.58, fade), 1.4)


func _draw_tracers(lane: Dictionary, chase: bool) -> void:
	var from := to_local(lane.from)
	var to := to_local(lane.to)
	var length := from.distance_to(to)
	var direction := from.direction_to(to)
	var tail_length := CHASE_TRACER_LENGTH if chase else 12.0
	for i in PELLETS_PER_LANE:
		var distance: float = (elapsed - lane.delay - i * lane.pellet_interval) * lane.speed
		if distance < 0.0 or distance > length + tail_length:
			continue
		var head_distance := minf(length, distance)
		var tail_distance := maxf(0.0, distance - tail_length)
		var head := from + direction * head_distance
		var tail := from + direction * tail_distance
		if chase:
			_draw_sweep_round(tail, head, direction, head_distance, distance <= length)
		else:
			draw_line(tail, head, Color(0.85, 0.16, 0.09, 0.8), SWEEP_RADIUS * 1.15)
			draw_line(tail, head, Color("#ffb27a"), 3.0)
			draw_rect(Rect2(head - Vector2.ONE, Vector2.ONE * 3.0), Color("#fff4c7"))


func _draw_sweep_round(tail: Vector2, head: Vector2, axis: Vector2, traveled: float, active: bool) -> void:
	draw_line(tail.round(), head.round(), Color("#823b32a6"), 5.0)
	draw_line(tail.lerp(head, 0.36).round(), head.round(), Color("#d16c42"), 3.0)
	draw_line(tail.lerp(head, 0.65).round(), head.round(), Color("#ffbd72"), 1.5)
	if active:
		var shell := (head - axis * minf(8.0, traveled)).round()
		draw_line(shell, head.round(), Color("#452a27"), 7.0)
		draw_line(shell, head.round(), Color("#bd6944"), 4.0)
		draw_line((head - axis * minf(3.0, traveled)).round(), head.round(), Color("#ffe3a5"), 2.5)
		draw_rect(Rect2(head.round() - Vector2.ONE, Vector2(2.0, 2.0)), Color("#fff2c8"))
