extends Node2D
## Scoped to ordinary enemies in the first two journey scenes.
const HIT := preload("res://assets/audio/journey_mechanics/armor_hit.wav")
const BREAK := preload("res://assets/audio/journey_mechanics/armor_break.wav")
const LOCK := preload("res://assets/audio/journey_mechanics/target_lock.wav")

var _unit
var _impact := AudioStreamPlayer2D.new()
var _lock: AudioStreamPlayer2D
var _tracking := false
var _cooldown := 0.0


func _ready() -> void:
	_unit = get_parent()
	_impact.max_distance = 620.0
	add_child(_impact)
	_unit.health_changed.connect(_health_changed)
	if _unit is StaticBody2D:
		_lock = AudioStreamPlayer2D.new()
		_lock.stream = LOCK
		_lock.volume_db = -13.0
		_lock.max_distance = 680.0
		_lock.panning_strength = 1.6
		add_child(_lock)


func _health_changed(hp: int, _maximum: int) -> void:
	# Both enemies also emit health_changed on restore, with the hit flash cleared.
	if _unit.hurt_flash <= 0.0:
		_impact.stop()
		_cooldown = 0.0
		if _lock:
			_lock.stop()
			_tracking = false
		return
	if hp > 0 and _cooldown > 0.0:
		return
	_cooldown = 0.09
	_impact.stream = BREAK if hp == 0 else HIT
	_impact.volume_db = -11.0 if hp == 0 else -15.0
	_impact.pitch_scale = 1.09 if _lock else 0.94
	_impact.play()


func _physics_process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	if not _lock:
		return
	var tracking: bool = _unit.state == _unit.State.WARNING and _unit.is_visible_in_tree()
	if tracking != _tracking:
		_tracking = tracking
		if tracking:
			_lock.play()
		else:
			_lock.stop()
