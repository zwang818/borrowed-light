extends "res://scenes/gameplay/spine_flow_player.gd"

var encounter_velocity := Vector2.ZERO
var intake_captured := false

@onready var feet: CollisionShape2D = $CollisionShape2D


func map_movement_direction(direction: Vector2) -> Vector2:
	return super.map_movement_direction(direction) + encounter_velocity / maxf(1.0, move_speed)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key: Key = event.physical_keycode
		if key in [KEY_1, KEY_2, KEY_KP_1, KEY_KP_2]:
			var mode := AttackMode.LASER if key in [KEY_1, KEY_KP_1] else AttackMode.SCATTER
			if set_attack_mode(mode):
				inspection_remaining = 0.0
				holster_remaining = HOLSTER_DELAY
				update_combat_mode()
			get_viewport().set_input_as_handled()
			return
	super._unhandled_input(event)


func get_shot_origin(mode: int) -> Dictionary:
	var muzzle := super.get_shot_origin(mode)
	if mode != AttackMode.LASER or not ("extra_pulse_target_mask" in pulse_gun):
		return muzzle
	var mask: int = pulse_gun.extra_pulse_target_mask
	if mask == 0 or global_position.is_equal_approx(muzzle.position):
		return muzzle
	var query := PhysicsRayQueryParameters2D.create(global_position, muzzle.position, mask)
	query.hit_from_inside = true
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and (not muzzle.blocked or global_position.distance_squared_to(hit.position)
			< global_position.distance_squared_to(muzzle.position)):
		return {"position": hit.position, "blocked": true, "target": hit.collider, "normal": hit.normal}
	return muzzle


func begin_intake_capture() -> void:
	intake_captured = true
	controls_enabled = false
	encounter_velocity = Vector2.ZERO
	velocity = Vector2.ZERO
	pulse_gun.cancel()
	_clear_revised_weapons()
	if is_instance_valid(scatter_audio):
		scatter_audio.stop()
	hide()


func apply_damage(amount: int) -> void:
	if not intake_captured:
		super.apply_damage(amount)


func finish_intake_capture() -> void:
	if intake_captured:
		die_from_environment()


func die_from_environment() -> void:
	if not is_dead:
		invulnerability_remaining = 0.0
		super.apply_damage(health)


func restore_player(location: Vector2, checkpoint_health: int, retained_weapons: Array) -> void:
	intake_captured = false
	encounter_velocity = Vector2.ZERO
	show()
	super.restore_player(location, checkpoint_health, retained_weapons)
