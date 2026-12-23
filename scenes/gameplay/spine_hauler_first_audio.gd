extends Node2D
## Positional SFX shared by the formal first encounter and its isolated arena.

signal cue_played(cue: StringName, at: Vector2)

const FLIGHT := preload("res://assets/audio/spine_hauler_first/fireball/flight_loop.wav")
const CUES := {
	&"entry/pipe_call": preload("res://assets/audio/spine_hauler_first/entry/pipe_call.wav"),
	&"entry/deck_grip": preload("res://assets/audio/spine_hauler_first/entry/deck_grip.wav"),
	&"entry/vault": preload("res://assets/audio/spine_hauler_first/entry/vault.wav"),
	&"entry/landing": preload("res://assets/audio/spine_hauler_first/entry/landing.wav"),
	&"entry/shockwave": preload("res://assets/audio/spine_hauler_first/entry/shockwave.wav"),
	&"armor/charge_windup": preload("res://assets/audio/spine_hauler_first/armor/charge_windup.wav"),
	&"armor/charge_lock": preload("res://assets/audio/spine_hauler_first/armor/charge_lock.wav"),
	&"armor/charge_release": preload("res://assets/audio/spine_hauler_first/armor/charge_release.wav"),
	&"armor/impact_wall": preload("res://assets/audio/spine_hauler_first/armor/impact_wall.wav"),
	&"armor/impact_valve": preload("res://assets/audio/spine_hauler_first/armor/impact_valve.wav"),
	&"armor/impact_graze": preload("res://assets/audio/spine_hauler_first/armor/impact_graze.wav"),
	&"armor/recoil": preload("res://assets/audio/spine_hauler_first/armor/recoil.wav"),
	&"armor/miss_release": preload("res://assets/audio/spine_hauler_first/armor/miss_release.wav"),
	&"damage/plate_crack": preload("res://assets/audio/spine_hauler_first/damage/plate_crack.wav"),
	&"damage/body_exposed": preload("res://assets/audio/spine_hauler_first/damage/body_exposed.wav"),
	&"damage/armor_ping": preload("res://assets/audio/spine_hauler_first/damage/armor_ping.wav"),
	&"damage/body_hit": preload("res://assets/audio/spine_hauler_first/damage/body_hit.wav"),
	&"damage/player_contact": preload("res://assets/audio/spine_hauler_first/damage/player_contact.wav"),
	&"dash/outbound_warning": preload("res://assets/audio/spine_hauler_first/dash/outbound_warning.wav"),
	&"dash/return_warning": preload("res://assets/audio/spine_hauler_first/dash/return_warning.wav"),
	&"dash/release": preload("res://assets/audio/spine_hauler_first/dash/release.wav"),
	&"dash/brake": preload("res://assets/audio/spine_hauler_first/dash/brake.wav"),
	&"dash/turn": preload("res://assets/audio/spine_hauler_first/dash/turn.wav"),
	&"tail/brace_warning": preload("res://assets/audio/spine_hauler_first/tail/brace_warning.wav"),
	&"tail/swing_scrape": preload("res://assets/audio/spine_hauler_first/tail/swing_scrape.wav"),
	&"tail/sweep_end": preload("res://assets/audio/spine_hauler_first/tail/sweep_end.wav"),
	&"tail/ignite": preload("res://assets/audio/spine_hauler_first/tail/ignite.wav"),
	&"tail/ground_fire": preload("res://assets/audio/spine_hauler_first/tail/ground_fire.wav"),
	&"tail/retract": preload("res://assets/audio/spine_hauler_first/tail/retract.wav"),
	&"fireball/charge": preload("res://assets/audio/spine_hauler_first/fireball/charge.wav"),
	&"fireball/lock": preload("res://assets/audio/spine_hauler_first/fireball/lock.wav"),
	&"fireball/launch": preload("res://assets/audio/spine_hauler_first/fireball/launch.wav"),
	&"fireball/detonate": preload("res://assets/audio/spine_hauler_first/fireball/detonate.wav"),
	&"fireball/ground_fire": preload("res://assets/audio/spine_hauler_first/fireball/ground_fire.wav"),
	&"retreat/power_drop": preload("res://assets/audio/spine_hauler_first/retreat/power_drop.wav"),
	&"retreat/reverse_crawl": preload("res://assets/audio/spine_hauler_first/retreat/reverse_crawl.wav"),
	&"retreat/pipe_lip_scrape": preload("res://assets/audio/spine_hauler_first/retreat/pipe_lip_scrape.wav"),
	&"retreat/arena_release": preload("res://assets/audio/spine_hauler_first/retreat/arena_release.wav"),
}
const VOICE_COUNT := 10
const POLY_HIT_CUES := [&"damage/armor_ping", &"damage/body_hit", &"damage/player_contact"]
const GAIN := {
	&"armor/impact_wall": -1.5,
	&"armor/impact_valve": -1.5,
	&"entry/shockwave": -9.0,
	&"armor/charge_windup": -2.0,
	&"armor/charge_lock": 0.0,
	&"damage/body_exposed": -1.0,
	&"damage/armor_ping": -10.0,
	&"damage/body_hit": -8.0,
	&"damage/player_contact": -10.0,
	&"dash/outbound_warning": -1.0,
	&"dash/return_warning": -1.0,
	&"tail/brace_warning": -1.0,
	&"tail/ignite": -9.0,
	&"tail/ground_fire": -12.0,
	&"fireball/charge": -1.0,
	&"fireball/lock": -2.0,
	&"fireball/ground_fire": -12.0,
}

var _voices: Array[AudioStreamPlayer2D] = []
var _impact: AudioStreamPlayer2D
var _flight: AudioStreamPlayer2D


func _ready() -> void:
	for i in VOICE_COUNT:
		_voices.append(_make_voice())
	_impact = _make_voice()
	_flight = _make_voice()
	_flight.stream = FLIGHT
	_flight.volume_db = -13.0


func _make_voice() -> AudioStreamPlayer2D:
	var voice := AudioStreamPlayer2D.new()
	voice.max_distance = 1400.0
	voice.attenuation = 0.55
	add_child(voice)
	return voice


func play_cue(cue: StringName, at: Vector2) -> void:
	if not can_process():
		return
	var sample: AudioStream = CUES[cue]
	# The plate-loss cue must survive a full pool of simultaneous effects.
	var available: AudioStreamPlayer2D
	if cue in [&"armor/impact_wall", &"armor/impact_valve"]:
		available = _impact
	for voice in _voices:
		if not voice.playing:
			if available == null:
				available = voice
		elif cue in POLY_HIT_CUES and voice.stream == sample and voice.get_playback_position() < 0.075:
			return
	if available == null:
		return
	available.stream = sample
	available.global_position = at
	available.volume_db = GAIN.get(cue, -4.0)
	available.play()
	cue_played.emit(cue, at)


func stop_cue(cue: StringName) -> void:
	if _impact.stream == CUES[cue]:
		_impact.stop()
	for voice in _voices:
		if voice.stream == CUES[cue]:
			voice.stop()


func start_flight(at: Vector2) -> void:
	_flight.global_position = at
	_flight.play()
	cue_played.emit(&"fireball/flight_loop", at)


func move_flight(at: Vector2) -> void:
	_flight.global_position = at


func stop_flight() -> void:
	_flight.stop()


func clear() -> void:
	_impact.stop()
	for voice in _voices:
		voice.stop()
	stop_flight()
