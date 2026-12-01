extends RefCounted

const GUN := preload("res://scenes/weapons/directional_pulse/gun.gd")
const WAVE := GUN.WAVE


static func click(player: Node2D, aim: Vector2) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = player.get_viewport().get_canvas_transform() * aim
	mouse.pressed = true
	player.get_viewport().push_input(mouse, true)
	var release := mouse.duplicate() as InputEventMouseButton
	release.pressed = false
	player.get_viewport().push_input(release, true)


static func place_at_edge(player: Node2D, aim: Vector2, target: Node2D, fits := Callable()) -> bool:
	var start := player.global_position
	var outward := aim.direction_to(start)
	var gun = player.pulse_gun
	var probe := WAVE.new()
	player.get_parent().add_child(probe)
	probe.set_physics_process(false)
	for offset: float in [0.0, 0.25, -0.25, 0.50, -0.50, 0.85, -0.85, 1.3, -1.3]:
		for radius in range(105, 226, 2):
			var point := aim + outward.rotated(offset) * radius
			if fits.is_valid() and not fits.call(point):
				continue
			player.global_position = point
			player.aim_at(aim)
			var muzzle := _muzzle(player, aim)
			if muzzle.blocked:
				continue
			var start_at: Vector2 = muzzle.position
			var direction := start_at.direction_to(aim)
			probe.global_position = start_at
			probe.global_rotation = direction.angle()
			var motion := direction * GUN.TAP_RANGE
			var space := player.get_world_2d().direct_space_state
			var wall := probe.first_contact(space, motion, WAVE.WALL_LAYER)
			var hit := probe.first_contact(space, motion, WAVE.ENEMY_LAYER | gun.extra_pulse_target_mask)
			if (not hit.is_empty() and hit.fraction >= 0.96 and (wall.is_empty() or hit.fraction < wall.fraction)
					and WAVE.TRACE.damage_receiver(instance_from_id(hit.collider_id)) == target):
				probe.free()
				return true
	probe.free()
	player.global_position = start
	return false


static func _muzzle(player: Node2D, aim: Vector2) -> Dictionary:
	var gun = player.pulse_gun
	var state: int = gun.state
	var direction: Vector2 = gun.locked_direction
	gun.state = gun.State.FIRING
	gun.locked_direction = player.global_position.direction_to(aim)
	var muzzle: Dictionary = player.get_shot_origin(1)
	gun.locked_direction = WAVE.TRACE.direction_from_muzzle(muzzle.position, aim, gun.locked_direction)
	muzzle = player.get_shot_origin(1)
	gun.state = state
	gun.locked_direction = direction
	return muzzle
