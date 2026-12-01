extends "res://scenes/player/xiaoyi_journey_player.gd"
## Each accepted scatter shot spends one pressure unit when ammo is limited.
signal pressure_changed(remaining: int)
signal scatter_empty
var pressure_limited := false
var pressure := 0
var protocol_after_move: Callable

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if protocol_after_move.is_valid():
		protocol_after_move.call()

func update_combat_mode() -> void:
	super.update_combat_mode()
	if has_protocol:
		attack_mode = AttackMode.UNARMED

func has_scatter_ammo() -> bool:
	return not pressure_limited or pressure > 0

func fire_scatter(direction: Vector2) -> bool:
	if not has_scatter_ammo():
		if scatter_unlocked and attack_mode == AttackMode.SCATTER and controls_enabled and not is_dead and not has_protocol:
			scatter_empty.emit()
		return false
	var fired := super.fire_scatter(direction)
	if fired and pressure_limited:
		pressure -= 1
		pressure_changed.emit(pressure)
	return fired
