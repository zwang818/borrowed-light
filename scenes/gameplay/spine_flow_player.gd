extends "res://scenes/player/xiaoyi_journey_player.gd"
## Each accepted scatter shot spends one pressure unit when ammo is limited.
signal pressure_changed(remaining: int)
signal scatter_empty
const DRY_FIRE_SOUND := preload("res://assets/audio/mechanicals/scatter_dry_fire.wav")
var pressure_limited := false
var pressure := 0
var protocol_after_move: Callable
var _dry_fire_audio: AudioStreamPlayer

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
			_play_dry_fire()
			scatter_empty.emit()
		return false
	var fired := super.fire_scatter(direction)
	if fired and pressure_limited:
		pressure -= 1
		pressure_changed.emit(pressure)
	return fired

func _play_dry_fire() -> void:
	if _dry_fire_audio == null:
		_dry_fire_audio = AudioStreamPlayer.new()
		_dry_fire_audio.name = &"ScatterDryFireSound"
		_dry_fire_audio.stream = DRY_FIRE_SOUND
		add_child(_dry_fire_audio)
	_dry_fire_audio.play()

func restore_player(location: Vector2, checkpoint_health: int, retained_weapons: Array) -> void:
	super.restore_player(location, checkpoint_health, retained_weapons)
	if _dry_fire_audio != null:
		_dry_fire_audio.stop()
