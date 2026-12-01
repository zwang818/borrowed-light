extends "res://scenes/weapons/muzzle_pulse_gun.gd"

signal wave_resolved(kind: StringName, at: Vector2, actor: Node2D, damage: int)

const WAVE := preload("res://scenes/weapons/directional_pulse/wave.gd")
const PRESENTATION := preload("res://scenes/weapons/directional_pulse/effects.gd")
const MUZZLE_SCENE := preload("res://scenes/weapons/muzzle_pulse_gun.tscn")
const ARM_RELEASE := 0.085
const TAP_RANGE := 100.0
const DEFAULT_SHOT_INTERVAL := 0.40

var directional_enabled := false
var ordnance: Node2D
var effects: PRESENTATION
var release_requested := false
var last_wave_damage := 0
var last_shot_reach := 0.0
var minimum_shot_interval := DEFAULT_SHOT_INTERVAL
var extra_pulse_target_mask := 0
var _next_shot_frame := 0
var _paused_cooldown_ticks := 0
var _buffered_direction := Vector2.ZERO
var _buffered_hold := 0.0
var _buffered_release := false


static func install(actor: Node2D, arena: Node2D):
	var prior: Node2D = actor.pulse_gun
	var mount := prior.get_parent()
	var bounds: Rect2 = prior.map_bounds
	var visibility: Callable = prior.aim_visibility
	var layer := prior.z_index
	# The character rig can hide the placeholder before the level swaps the gun.
	var barrel_visible: bool = prior.get_node("Barrel").visible
	mount.remove_child(prior)
	prior.free()
	var replacement := MUZZLE_SCENE.instantiate() as Node2D
	replacement.set_script(load("res://scenes/weapons/directional_pulse/gun.gd"))
	replacement.name = "PulseGun"
	replacement.z_index = layer
	replacement.get_node("Barrel").visible = barrel_visible
	replacement.muzzle_owner = actor
	actor.pulse_gun = replacement
	mount.add_child(replacement)
	replacement.configure_space(bounds, visibility)
	replacement.ordnance = Node2D.new()
	replacement.ordnance.name = "DirectionalPulseOrdnance"
	arena.add_child(replacement.ordnance)
	return replacement


func set_directional_enabled(enabled: bool) -> void:
	clear_ordnance()
	directional_enabled = enabled
	if enabled and not is_instance_valid(effects):
		effects = PRESENTATION.new()
		effects.name = "Effects"
		ordnance.add_child(effects)


func clear_ordnance() -> void:
	cancel()
	last_wave_damage = 0
	last_shot_reach = 0.0
	_next_shot_frame = 0
	_paused_cooldown_ticks = 0
	if not is_instance_valid(ordnance):
		return
	for wave in ordnance.get_children():
		if wave is WAVE:
			wave.set_physics_process(false)
			wave.hide()
			wave.queue_free()
	if is_instance_valid(effects):
		effects.clear()


func cancel() -> void:
	super.cancel()
	release_requested = false
	_buffered_direction = Vector2.ZERO
	_buffered_hold = 0.0
	_buffered_release = false
	if is_instance_valid(effects):
		effects.end_charge()


func refresh_muzzle_visuals() -> void:
	if not directional_enabled:
		super.refresh_muzzle_visuals()


func request_fire(direction: Vector2) -> bool:
	if directional_enabled and state == State.FIRING:
		if not _buffered_direction.is_zero_approx() or direction.is_zero_approx():
			return false
		_buffered_direction = direction.normalized()
		return true
	var accepted := super.request_fire(direction)
	if accepted and directional_enabled:
		release_requested = false
		charge_glow.hide()
		effects.set_charge(muzzle_owner.get_shot_origin(1).position, 0.0, pending_direction)
	return accepted


func release_charge(aim_point := Vector2.INF) -> void:
	if not directional_enabled:
		return
	if state == State.FIRING and not _buffered_direction.is_zero_approx():
		_buffered_release = true
	elif state == State.CHARGING and not release_requested:
		release_requested = true
		if aim_point.is_finite() and _interval_ready():
			var direction := muzzle_owner.global_position.direction_to(aim_point)
			if not direction.is_zero_approx():
				muzzle_owner.aim_at(aim_point)
				pending_direction = direction
			launch_wave(aim_point, directional_range(), charge_seconds())


func directional_range() -> float:
	return lerpf(TAP_RANGE, WAVE.REACH, charge_seconds() / CHARGE_DURATION)


func charge_seconds() -> float:
	return clampf(CHARGE_DURATION - remaining, 0.0, CHARGE_DURATION)


func advance_time(delta: float, origin: Vector2, current_direction: Vector2 = Vector2.ZERO) -> void:
	if not directional_enabled:
		super.advance_time(delta, origin, current_direction)
		return
	advance_directional_time(delta, current_direction, muzzle_owner.get_global_mouse_position())


func advance_directional_time(delta: float, current_direction: Vector2, aim_point := Vector2.INF) -> void:
	if state == State.IDLE:
		return
	if state == State.FIRING:
		if not _buffered_direction.is_zero_approx() and not _buffered_release:
			_buffered_hold = minf(CHARGE_DURATION, _buffered_hold + delta)
		remaining -= delta
		if remaining <= 0.0:
			_finish_recoil()
		return
	if not current_direction.is_zero_approx():
		pending_direction = current_direction.normalized()
	var before := charge_seconds()
	if not release_requested:
		remaining = maxf(0.0, remaining - delta)
	var held := charge_seconds()
	var muzzle: Vector2 = muzzle_owner.get_shot_origin(1).position
	effects.set_charge(muzzle, held / CHARGE_DURATION, pending_direction)
	if not WAVE.is_heavy_charge(before) and WAVE.is_heavy_charge(held):
		effects.flash_charge_ready()
	if release_requested or remaining <= 0.00001:
		# The frozen charge controls both the reach and the wave's damage.
		if _interval_ready():
			launch_wave(aim_point, directional_range(), held)


func _finish_recoil() -> void:
	var direction := _buffered_direction
	var held := _buffered_hold
	var released := _buffered_release
	cancel()
	if not direction.is_zero_approx() and request_fire(direction):
		remaining = CHARGE_DURATION - held
		release_requested = released


func _interval_ready() -> bool:
	return _cooldown_ticks() == 0


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_paused_cooldown_ticks = maxi(0, _next_shot_frame - Engine.get_physics_frames())
	elif what == NOTIFICATION_UNPAUSED:
		_next_shot_frame = Engine.get_physics_frames() + _paused_cooldown_ticks
		_paused_cooldown_ticks = 0


func _cooldown_ticks() -> int:
	if get_tree().paused:
		return _paused_cooldown_ticks
	return maxi(0, _next_shot_frame - Engine.get_physics_frames())


func shot_cooldown_left() -> float:
	return _cooldown_ticks() / float(Engine.physics_ticks_per_second)


func restore_shot_cooldown(seconds: float) -> void:
	var ticks := ceili(clampf(seconds, 0.0, minimum_shot_interval) * Engine.physics_ticks_per_second - 0.000001)
	_next_shot_frame = Engine.get_physics_frames() + ticks
	if get_tree().paused:
		_paused_cooldown_ticks = ticks


func launch_wave(aim_point: Vector2, reach: float, held := 0.0) -> void:
	if not _interval_ready():
		return
	release_requested = false
	last_wave_damage = 0
	last_shot_reach = reach
	locked_direction = pending_direction
	state = State.FIRING
	remaining = ARM_RELEASE
	restore_shot_cooldown(minimum_shot_interval)
	# The rig places the muzzle using locked_direction while firing.
	var muzzle: Dictionary = muzzle_owner.get_shot_origin(1)
	var launch_direction := LASER_TRACE.direction_from_muzzle(muzzle.position, aim_point, pending_direction)
	if not launch_direction.is_equal_approx(pending_direction):
		locked_direction = launch_direction
		muzzle = muzzle_owner.get_shot_origin(1)
		locked_direction = Vector2(muzzle.position).direction_to(aim_point)
	charge_glow.hide()
	effects.end_charge()
	state_changed.emit(&"firing")
	shot_fired.emit(muzzle.position)
	var wave := spawn_wave(muzzle.position, locked_direction, reach, not muzzle.blocked, held)
	if muzzle.blocked:
		if is_instance_valid(muzzle.target):
			var hit_normal := -locked_direction
			if muzzle.target.has_method("take_directional_pulse_contact"):
				hit_normal = muzzle.get("normal", hit_normal)
			wave.finish(muzzle.position, hit_normal, muzzle.target, &"hit")
		else:
			wave.finish(muzzle.position, muzzle.get("normal", -locked_direction), null, &"wall")
	else:
		wave.muzzle_flash = effects.muzzle_flash(muzzle.position, locked_direction)
		var rig := muzzle_owner.get_node_or_null("Facing/XiaoyiCombatVisual")
		if rig != null and "arm_nodes" in rig and not rig.arm_nodes.is_empty():
			effects.kick_arm(rig.arm_nodes[0].get_node("Art"))

func spawn_wave(at: Vector2, direction: Vector2, reach: float, show_flight := true, held := 0.0) -> WAVE:
	var wave := WAVE.new()
	wave.shooter = muzzle_owner
	wave.charge_seconds = clampf(held, 0.0, CHARGE_DURATION)
	wave.enemy_mask |= extra_pulse_target_mask
	if show_flight:
		wave.visual = effects.launch_visual(at, direction)
	wave.resolved.connect(_on_wave_resolved.bind(wave), CONNECT_ONE_SHOT)
	ordnance.add_child(wave)
	wave.launch(at, direction, map_bounds, reach)
	return wave

func restore_wave(at: Vector2, direction: Vector2, travelled: float, reach: float, held: float) -> void:
	var wave := spawn_wave(at - direction * travelled, direction, reach, true, held)
	wave.global_position = at
	wave.distance = minf(travelled, wave.floor_limit)
	wave.update_flight_visual(0.0)


func _on_wave_resolved(kind: StringName, at: Vector2, normal: Vector2, actor: Node2D, damage: int, wave: WAVE) -> void:
	last_wave_damage = damage
	if kind != &"hit" or not is_instance_valid(actor) or not actor.has_method("take_directional_pulse_contact"):
		effects.contact(kind, at, normal, wave.axis, actor, damage, wave.is_heavy_contact())
	wave_resolved.emit(kind, at, actor, damage)
