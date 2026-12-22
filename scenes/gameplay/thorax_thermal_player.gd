extends "res://scenes/gameplay/thorax_player.gd"
## Optional thermal equipment for the chest player's existing right-arm rig.

signal generator_ignition_burst(tank: Node2D)
signal generator_ignition_finished(tank: Node2D, success: bool)

enum IgnitionResult { ACCEPTED, NOT_EQUIPPED, INVALID_TARGET, EMPTY, OUT_OF_RANGE, BLOCKED, BUSY, ALREADY_RUNNING }
enum GeneratorState { EMPTY, FILLED, RUNNING }
enum ThermalAction { IDLE, MOUNTING, IGNITING, SPRAY_START, SPRAY_HOLD, SPRAY_END }

const ACTOR := preload("res://scenes/weapons/thermal_module/thermal_actor_visual.gd")
const FX := preload("res://scenes/weapons/thermal_module/thermal_fx.gd")
const WORLD_MASK := 1
const SPRAY_MASK := WORLD_MASK | 4
const TIME_EPSILON := 0.00001

class Burn:
	var receiver: Node2D
	var anchor: Node2D
	var remaining: float
	var until_tick: float

@export_range(1.0, 300.0, 1.0) var spray_range := 116.0
@export_range(1.0, 300.0, 1.0) var ignition_range := 116.0
@export_range(0.05, 15.0, 0.05) var burn_duration := 2.0
@export_range(0.05, 5.0, 0.05) var burn_interval := 0.5
@export_range(1, 20, 1) var burn_damage := 1

var thermal_action := ThermalAction.IDLE
var last_thermal_trace: Dictionary = {}
var thermal_fx: FX
var _equipped := false
var _selected := false
var _trigger_held := false
var _aim_screen := Vector2.INF
var _elapsed := 0.0
var _stream_active := false
var _torch: AudioStreamPlayer
var _vent: AudioStreamPlayer
var _tank: Node2D
var _ignition_pending := false
var _ignition_launched := false
var _burst_age := 0.0
var _ignition_point := Vector2.INF
var _burns: Dictionary[int, Burn] = {}


func _ready() -> void:
	super._ready()
	thermal_fx = FX.new()
	thermal_fx.name = "ThermalFX"
	add_child(thermal_fx)
	died.connect(_cancel_active)


func equip_thermal_module(play_mount: bool = true) -> bool:
	if _equipped:
		return true
	if not scatter_unlocked:
		return false
	_equipped = true
	if play_mount:
		pulse_gun.cancel()
		_begin(ThermalAction.MOUNTING)
	return true


func has_thermal_module() -> bool:
	return _equipped


func select_thermal_mode() -> bool:
	if not _equipped or not _can_operate() or not _has_thermal_rig():
		return false
	if _selected:
		return true
	pulse_gun.cancel()
	_selected = true
	_trigger_held = false
	update_combat_mode()
	_present()
	return true


func is_thermal_selected() -> bool:
	return _selected


func is_spraying() -> bool:
	return _stream_active


func has_active_thermal_burns() -> bool:
	return not _burns.is_empty()


func try_ignite_generator(tank: Node2D) -> int:
	if not _equipped:
		return IgnitionResult.NOT_EQUIPPED
	if not _valid_tank(tank):
		return IgnitionResult.INVALID_TARGET
	if not _can_operate() or not _has_thermal_rig() or thermal_action != ThermalAction.IDLE:
		return IgnitionResult.BUSY
	var result := _validate_tank(tank, global_position)
	if result != IgnitionResult.ACCEPTED:
		return result
	pulse_gun.cancel()
	_tank = tank
	_ignition_pending = true
	_ignition_launched = false
	_burst_age = 0.0
	_ignition_point = tank.get_generator_ignition_point()
	_trigger_held = false
	_begin(ThermalAction.IGNITING)
	return IgnitionResult.ACCEPTED


func reset_thermal_combat(clear_equipment: bool = false) -> void:
	_selected = false
	_cancel_active()
	_burns.clear()
	if is_instance_valid(thermal_fx):
		thermal_fx.reset()
	if clear_equipment:
		_equipped = false


func restore_player(location: Vector2, checkpoint_health: int, retained_weapons: Array) -> void:
	reset_thermal_combat()
	super.restore_player(location, checkpoint_health, retained_weapons)


func set_attack_mode(mode: int) -> bool:
	if not super.set_attack_mode(mode):
		return false
	_selected = false
	_cancel_active()
	update_combat_mode()
	return true


func update_combat_mode() -> void:
	super.update_combat_mode()
	var thermal_pose := _can_operate() and (_selected or thermal_action != ThermalAction.IDLE)
	if thermal_pose:
		attack_mode = AttackMode.SCATTER
	if is_instance_valid(aim_guide) and aim_guide.is_physics_processing() == thermal_pose:
		aim_guide.reset_hint()
		aim_guide.set_physics_process(not thermal_pose)


func can_fire_pulse() -> bool:
	return not _selected and thermal_action == ThermalAction.IDLE and super.can_fire_pulse()


func fire_scatter(direction: Vector2) -> bool:
	if _selected or thermal_action != ThermalAction.IDLE:
		return false
	return super.fire_scatter(direction)


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_aim_screen = event.position
	if event.is_action_released(shoot_action):
		_trigger_held = false
		if _selected:
			return
	super._input(event)


func _unhandled_input(event: InputEvent) -> void:
	if (_selected or thermal_action != ThermalAction.IDLE) and event.is_action_pressed(shoot_action):
		if _selected and _can_operate() and thermal_action in [ThermalAction.IDLE, ThermalAction.SPRAY_END]:
			_trigger_held = true
			_begin(ThermalAction.SPRAY_START)
		get_viewport().set_input_as_handled()
		return
	super._unhandled_input(event)


func _notification(what: int) -> void:
	super._notification(what)
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		_aim_screen = Vector2.INF
		_cancel_active()


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	_advance_burns(delta)
	if not _can_operate():
		if thermal_action != ThermalAction.IDLE:
			_cancel_active()
		return
	if _ignition_pending and not _valid_tank(_tank):
		_cancel_active()
		return
	_elapsed += delta
	match thermal_action:
		ThermalAction.IDLE:
			if _selected:
				_present()
		ThermalAction.MOUNTING:
			_present()
			if _elapsed >= ACTOR.thermal_action_seconds(&"quick_mount"):
				_begin(ThermalAction.IDLE)
		ThermalAction.IGNITING:
			_advance_ignition(delta)
		ThermalAction.SPRAY_START, ThermalAction.SPRAY_HOLD:
			_advance_spray()
		ThermalAction.SPRAY_END:
			_aim_spray()
			_present()
			_draw_stream(false)
			if _elapsed >= ACTOR.thermal_action_seconds(&"spray_end"):
				_begin(ThermalAction.IDLE)


func _begin(action: ThermalAction) -> void:
	thermal_action = action
	_elapsed = 0.0
	update_combat_mode()
	_present()


func _present() -> void:
	if not _has_thermal_rig():
		return
	var clip: StringName
	match thermal_action:
		ThermalAction.MOUNTING: clip = &"quick_mount"
		ThermalAction.IGNITING: clip = &"tank_ignite"
		ThermalAction.SPRAY_START: clip = &"spray_start"
		ThermalAction.SPRAY_HOLD: clip = &"spray_hold"
		ThermalAction.SPRAY_END: clip = &"spray_end"
		_: clip = &"thermal_idle" if _selected else &""
	var rig := _thermal_rig()
	if clip != &"" and Engine.is_in_physics_frame():
		rig.sync_thermal_gait(get_physics_process_delta_time())
	var target := Vector2.INF
	if thermal_action == ThermalAction.IGNITING:
		target = _ignition_point
	elif thermal_action in [ThermalAction.SPRAY_START, ThermalAction.SPRAY_HOLD, ThermalAction.SPRAY_END]:
		target = _spray_aim()
	rig.set_thermal_pose(clip, _elapsed, target)


func setup_movement_feedback(rig: ACTOR, boss_battle := false) -> void:
	rig.sparks_enabled = false
	rig.dust_color = Color(0.48, 0.48, 0.48, 0.65)
	var steps := preload("res://scenes/gameplay/abdomen_footsteps.gd").new()
	steps.name = "XiaoyiFootsteps"
	steps.player = self
	add_child(steps)
	steps.set_boss_battle(boss_battle)
	# PilotMix already supplies the sustained flame during the mainframe fight.
	if not boss_battle:
		_torch = AudioStreamPlayer.new()
		_torch.stream = preload("res://assets/audio/journey_mechanics/torch_loop.wav")
		_torch.volume_db = -16.5
		add_child(_torch)
	_vent = AudioStreamPlayer.new()
	_vent.stream = preload("res://assets/audio/journey_mechanics/torch_vent.wav")
	_vent.volume_db = -13.0
	add_child(_vent)


func _thermal_rig() -> ACTOR:
	return get_node_or_null("Facing/XiaoyiCombatVisual") as ACTOR


func _has_thermal_rig() -> bool:
	var rig := _thermal_rig()
	return is_instance_valid(rig) and rig.preparation_complete


func _can_operate() -> bool:
	return is_inside_tree() and not is_dead and controls_enabled and not has_protocol and not is_paralyzed()


func _advance_ignition(delta: float) -> void:
	if not _has_thermal_rig():
		_cancel_active()
		return
	if _ignition_pending:
		_ignition_point = _tank.get_generator_ignition_point()
		if not _ignition_point.is_finite():
			_cancel_active()
			return
	aim_at(_ignition_point)
	_present()
	if _ignition_pending:
		var nozzle := _thermal_rig().thermal_muzzle_world_position()
		if not _ignition_launched and _elapsed + TIME_EPSILON >= ACTOR.thermal_cue_seconds(&"tank_ignite", &"ignition_burst"):
			if not nozzle.is_finite() or _validate_tank(_tank, nozzle) != IgnitionResult.ACCEPTED:
				_cancel_active()
				return
			_ignition_launched = true
			thermal_fx.start_ignition(nozzle, _ignition_point)
			generator_ignition_burst.emit(_tank)
		elif _ignition_launched:
			_burst_age += delta
			if nozzle.is_finite():
				thermal_fx.update_ignition(nozzle, _ignition_point)
			if _burst_age + TIME_EPSILON >= FX.ignition_arrival_seconds():
				_finish_ignition(nozzle)
	if thermal_action == ThermalAction.IGNITING and _elapsed >= ACTOR.thermal_action_seconds(&"tank_ignite"):
		_begin(ThermalAction.IDLE)


func _finish_ignition(nozzle: Vector2) -> void:
	var tank := _tank
	_tank = null
	_ignition_pending = false
	var success := (nozzle.is_finite() and _can_operate()
		and _validate_tank(tank, nozzle) == IgnitionResult.ACCEPTED and bool(tank.try_start_generator()))
	if success:
		thermal_fx.play_tank_contact(_ignition_point, tank)
	else:
		thermal_fx.cancel_ignition()
	generator_ignition_finished.emit(tank, success)


func _valid_tank(tank: Node2D) -> bool:
	return (is_instance_valid(tank) and not tank.is_queued_for_deletion() and tank.is_inside_tree()
		and tank.get_tree() == get_tree() and tank.get_world_2d() == get_world_2d()
		and tank.has_method("get_generator_state") and tank.has_method("get_generator_ignition_point")
		and tank.has_method("try_start_generator"))


func _validate_tank(tank: Node2D, origin: Vector2) -> IgnitionResult:
	if not _valid_tank(tank):
		return IgnitionResult.INVALID_TARGET
	match tank.get_generator_state():
		GeneratorState.EMPTY: return IgnitionResult.EMPTY
		GeneratorState.RUNNING: return IgnitionResult.ALREADY_RUNNING
		GeneratorState.FILLED: pass
		_: return IgnitionResult.INVALID_TARGET
	var port: Vector2 = tank.get_generator_ignition_point()
	if not port.is_finite():
		return IgnitionResult.INVALID_TARGET
	if global_position.distance_to(port) > ignition_range or origin.distance_to(port) > ignition_range:
		return IgnitionResult.OUT_OF_RANGE
	if not _ray(global_position, origin, WORLD_MASK).is_empty() or not _ray(origin, port, WORLD_MASK).is_empty():
		return IgnitionResult.BLOCKED
	return IgnitionResult.ACCEPTED


func _aim_spray() -> void:
	aim_at(_spray_aim())


func _spray_aim() -> Vector2:
	if _aim_screen.is_finite():
		return get_canvas_transform().affine_inverse() * _aim_screen
	return get_global_mouse_position()


func _advance_spray() -> void:
	_aim_spray()
	if not _trigger_held:
		if _torch:
			_torch.stop()
		if _stream_active and _vent:
			_vent.play()
		_stream_active = false
		thermal_fx.stop_stream()
		_begin(ThermalAction.SPRAY_END)
		return
	_present()
	if thermal_action == ThermalAction.SPRAY_START and _elapsed + TIME_EPSILON < ACTOR.thermal_cue_seconds(&"spray_start", &"stream_begin"):
		return
	_draw_stream(true)
	if thermal_action == ThermalAction.SPRAY_START and _elapsed >= ACTOR.thermal_action_seconds(&"spray_start"):
		_begin(ThermalAction.SPRAY_HOLD)


func _draw_stream(effective: bool) -> void:
	var rig := _thermal_rig()
	if rig == null:
		return
	var muzzle := rig.thermal_muzzle_world_position()
	if not muzzle.is_finite():
		return
	var direction := rig.thermal_aim_world_direction()
	if direction.is_zero_approx():
		direction = aim_direction
	var endpoint := muzzle + direction * spray_range
	var hit := _ray(global_position, muzzle, SPRAY_MASK)
	if hit.is_empty():
		hit = _ray(muzzle, endpoint, SPRAY_MASK)
		endpoint = hit.get("position", endpoint)
	else:
		# If the rig reaches through a wall, keep the whole stream on this side.
		endpoint = hit.position
		muzzle = endpoint
	var receiver := hit.get("collider") as Node2D
	last_thermal_trace = {"origin": muzzle, "endpoint": endpoint, "collider": receiver}
	if effective and not _stream_active:
		_stream_active = true
		if _vent:
			_vent.stop()
		if _torch:
			_torch.play()
		thermal_fx.start_stream(muzzle, endpoint)
	else:
		thermal_fx.update_stream(muzzle, endpoint)
	if effective and not muzzle.is_equal_approx(endpoint):
		_refresh_burn(receiver)


func _ray(from: Vector2, to: Vector2, mask: int) -> Dictionary:
	if from.is_equal_approx(to):
		return {}
	var query := PhysicsRayQueryParameters2D.create(from, to, mask, [get_rid()])
	query.collide_with_areas = true
	query.hit_from_inside = true
	return get_world_2d().direct_space_state.intersect_ray(query)


func _refresh_burn(receiver: Node2D) -> void:
	if (not is_instance_valid(receiver) or not receiver.has_method("accepts_thermal_burn")
			or not receiver.has_method("apply_thermal_burn_damage") or not receiver.accepts_thermal_burn()):
		return
	var id := receiver.get_instance_id()
	if not _burns.has(id):
		var state := Burn.new()
		state.receiver = receiver
		state.anchor = receiver.get_thermal_burn_anchor() if receiver.has_method("get_thermal_burn_anchor") else receiver
		if not is_instance_valid(state.anchor):
			state.anchor = receiver
		state.until_tick = maxf(burn_interval, 0.01)
		_burns[id] = state
		thermal_fx.start_core_burn(state.anchor, state.anchor.global_position)
	_burns[id].remaining = burn_duration


func _advance_burns(delta: float) -> void:
	for id in _burns.keys():
		var state := _burns[id]
		if not is_instance_valid(state.receiver) or state.receiver.is_queued_for_deletion():
			_remove_burn(id, state)
			continue
		state.until_tick -= minf(delta, state.remaining)
		state.remaining = maxf(0.0, state.remaining - delta)
		while state.until_tick <= TIME_EPSILON:
			state.until_tick += maxf(burn_interval, 0.01)
			state.receiver.apply_thermal_burn_damage(burn_damage)
			if not _burns.has(id) or not is_instance_valid(state.receiver) or state.receiver.is_queued_for_deletion():
				break
		if _burns.has(id) and state.remaining <= TIME_EPSILON:
			_remove_burn(id, state)


func _remove_burn(id: int, state: Burn) -> void:
	_burns.erase(id)
	if is_instance_valid(state.anchor):
		thermal_fx.stop_core_burn(state.anchor)


func _cancel_active() -> void:
	if _torch:
		_torch.stop()
	if _vent:
		_vent.stop()
	var notify := _ignition_pending
	var tank := _tank if is_instance_valid(_tank) and not _tank.is_queued_for_deletion() else null
	_tank = null
	_ignition_pending = false
	_ignition_launched = false
	_trigger_held = false
	_stream_active = false
	last_thermal_trace.clear()
	if is_instance_valid(thermal_fx):
		thermal_fx.cancel_ignition()
		thermal_fx.stop_stream()
	if is_node_ready():
		_begin(ThermalAction.IDLE)
	if notify:
		generator_ignition_finished.emit(tank, false)
