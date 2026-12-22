extends RefCounted
## Advance past battle in tests focused on the terminal, UI or achievements.

static func clear_exit_encounter(level: Node2D) -> bool:
	var start: Vector2 = level.player.global_position
	level.player.global_position = Vector2(855, 533)
	for enemy in level.enemies:
		enemy.apply_damage(enemy.health)
	# The fusion card pauses combat. Zero HP now exposes the power socket.
	for i in 600:
		await level.get_tree().physics_frame
		if is_instance_valid(level.unplug_point):
			level.player.global_position = level.unplug_point.global_position
			level._try_interact()
		elif is_instance_valid(level.boss) and not level.boss.chassis.disabled and level.boss.health > 0:
			level.boss.apply_damage(level.boss.health)
		if level.boss_beat and not is_instance_valid(level.victory_title) and not level.executing_unplug:
			level.player.global_position = start
			return level.terminal_gate.collision_layer == 0
	level.player.global_position = start
	return false
