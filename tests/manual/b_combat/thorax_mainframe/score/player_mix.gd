extends Node
## These voices belong to this one arena instance. The regular journey keeps its resources.
const HOLD := preload("pilot/pilot_hold.wav")
const TAP := preload("pilot/pilot_tap.wav")
const SPLIT := preload("pilot/pilot_split.wav")
const TORCH := preload("pilot/pilot_thermal.wav")
const HURT := preload("pilot/pilot_hurt.wav")
const STRIKE := preload("sfx/shot.wav")
const COCK := preload("music/escapement.wav")

var _player
var _score
var _hp := 0
var _burn := AudioStreamPlayer.new()
var _hurt := AudioStreamPlayer.new()
var _scatter := AudioStreamPlayer.new()
var _field_scatter: AudioStreamPlayer
var _originals := {}
var _offline := false


func bind(room: Node) -> void:
	name = "PilotMix"
	_player = room.player
	_score = room.music
	_offline = DisplayServer.get_name() == "headless"
	_scatter.name = "BattleScatter"
	_scatter.stream = SPLIT
	_scatter.volume_db = -8.0
	add_child(_scatter)
	_player.pulse_gun.shot_fired.connect(_tap)
	_player.pressure_changed.connect(_split)
	_hp = _player.health
	_player.health_changed.connect(_on_health)
	_hurt.stream = HURT
	_hurt.volume_db = -8.0
	add_child(_hurt)
	_burn.stream = TORCH
	_burn.volume_db = -17.5
	add_child(_burn)
	room.encounter_started.connect(_start)
	_score.cleared.connect(_reset)
	set_physics_process(false)


func _start() -> void:
	if not _originals.is_empty():
		return
	var gun = _player.pulse_gun
	# Save the actual voices at the console, including any local overrides.
	_swap(gun.get_node("Audio/Charge"), HOLD, -15.0)
	_swap(gun.get_node("Audio/Laser"), TAP, -8.5)
	_swap(gun.effects.impact_voice, STRIKE, gun.effects.impact_voice.volume_db)
	_swap(gun.effects.charge_voice, COCK, -14.0)
	gun.effects.charge_voice.pitch_scale = 1.0
	# The field player creates this node lazily on its first scatter shot.
	_field_scatter = _player.scatter_audio
	if _field_scatter != null:
		_field_scatter.stop()
	_player.scatter_audio = _scatter
	_hp = _player.health
	set_physics_process(not _offline)


func _swap(voice, stream: AudioStream, volume: float) -> void:
	_originals[voice] = {"stream":voice.stream, "volume":voice.volume_db, "pitch":voice.pitch_scale}
	voice.stop()
	voice.stream = stream
	voice.volume_db = volume


func _tap(_at: Vector2) -> void:
	_score.answer(&"servo")


func _split(_amount: int) -> void:
	if _scatter.playing:
		_score.answer(&"fan")


func _on_health(hp: int, _max_hp: int) -> void:
	if hp < _hp and _score.fighting and not _offline:
		_hurt.play()
	_hp = hp


func _reset() -> void:
	set_physics_process(false)
	_burn.stop()
	_hurt.stop()
	_scatter.stop()
	if _player.scatter_audio == _scatter:
		_player.scatter_audio = _field_scatter
	_field_scatter = null
	for voice in _originals:
		var prior: Dictionary = _originals[voice]
		voice.stop()
		voice.stream = prior.stream
		voice.volume_db = prior.volume
		voice.pitch_scale = prior.pitch
	_originals.clear()
	_hp = _player.health


func _physics_process(delta: float) -> void:
	if _player.is_spraying():
		if not _burn.playing:
			_burn.volume_linear = 0.0
			_burn.play()
			_score.answer(&"coil")
		_burn.volume_linear = move_toward(_burn.volume_linear, 0.14, delta * 2.2)
	elif _burn.playing:
		_burn.volume_linear = move_toward(_burn.volume_linear, 0.0, delta * 1.2)
		if _burn.volume_linear < 0.001:
			_burn.stop()
