extends Node2D
## Position and mix the approved C cues for the four-valve encounter.

signal cue_played(cue: StringName, at: Vector2)

const CUES := {
	&"entry/suction": preload("res://assets/audio/spine_hauler_second/entry/suction.wav"),
	&"entry/scrap_light": preload("res://assets/audio/spine_hauler_second/entry/scrap_light.wav"),
	&"entry/scrap_heavy": preload("res://assets/audio/spine_hauler_second/entry/scrap_heavy.wav"),
	&"entry/vent": preload("res://assets/audio/spine_hauler_second/entry/vent.wav"),
	&"entry/capture": preload("res://assets/audio/spine_hauler_second/entry/capture.wav"),
	&"entry/grip_left": preload("res://assets/audio/spine_hauler_second/entry/grip_left.wav"),
	&"entry/grip_right": preload("res://assets/audio/spine_hauler_second/entry/grip_right.wav"),
	&"entry/body_pull": preload("res://assets/audio/spine_hauler_second/entry/body_pull.wav"),
	&"entry/landing": preload("res://assets/audio/spine_hauler_second/entry/landing.wav"),
	&"entry/extend": preload("res://assets/audio/spine_hauler_second/entry/extend.wav"),
	&"entry/crawl_step": preload("res://assets/audio/spine_hauler_second/entry/crawl_step.wav"),
	&"entry/assembly": preload("res://assets/audio/spine_hauler_second/entry/assembly.wav"),
	&"entry/latch": preload("res://assets/audio/spine_hauler_second/entry/latch.wav"),
	&"sweep/aim": preload("res://assets/audio/spine_hauler_second/sweep/aim.wav"),
	&"sweep/lock": preload("res://assets/audio/spine_hauler_second/sweep/lock.wav"),
	&"sweep/burst": preload("res://assets/audio/spine_hauler_second/sweep/burst.wav"),
	&"sweep/impact": preload("res://assets/audio/spine_hauler_second/sweep/impact.wav"),
	&"breach/deploy": preload("res://assets/audio/spine_hauler_second/breach/deploy.wav"),
	&"breach/aim": preload("res://assets/audio/spine_hauler_second/breach/aim.wav"),
	&"breach/lock": preload("res://assets/audio/spine_hauler_second/breach/lock.wav"),
	&"breach/volley": preload("res://assets/audio/spine_hauler_second/breach/volley.wav"),
	&"breach/impact": preload("res://assets/audio/spine_hauler_second/breach/impact.wav"),
	&"breach/intercept": preload("res://assets/audio/spine_hauler_second/breach/intercept.wav"),
	&"laser/deploy": preload("res://assets/audio/spine_hauler_second/laser/deploy.wav"),
	&"laser/charge": preload("res://assets/audio/spine_hauler_second/laser/charge.wav"),
	&"laser/lock": preload("res://assets/audio/spine_hauler_second/laser/lock.wav"),
	&"laser/first": preload("res://assets/audio/spine_hauler_second/laser/first.wav"),
	&"laser/second": preload("res://assets/audio/spine_hauler_second/laser/second.wav"),
	&"laser/reaim": preload("res://assets/audio/spine_hauler_second/laser/reaim.wav"),
	&"laser/reaim_lock": preload("res://assets/audio/spine_hauler_second/laser/reaim_lock.wav"),
	&"laser/off": preload("res://assets/audio/spine_hauler_second/laser/off.wav"),
	&"state/latch_break": preload("res://assets/audio/spine_hauler_second/state/latch_break.wav"),
	&"state/cancel": preload("res://assets/audio/spine_hauler_second/state/cancel.wav"),
	&"state/vent": preload("res://assets/audio/spine_hauler_second/state/vent.wav"),
	&"state/core_open": preload("res://assets/audio/spine_hauler_second/state/core_open.wav"),
	&"state/core_break": preload("res://assets/audio/spine_hauler_second/state/core_break.wav"),
	&"state/shutdown": preload("res://assets/audio/spine_hauler_second/state/shutdown.wav"),
}
const GAIN := {
	&"entry/scrap_light": -12.0, &"entry/scrap_heavy": -7.0,
	&"entry/crawl_step": -11.0, &"entry/body_pull": -8.0,
	&"sweep/aim": -9.0, &"sweep/lock": -1.0, &"sweep/impact": -12.0,
	&"breach/lock": -1.0, &"breach/impact": -7.5, &"breach/intercept": -4.0,
	&"laser/lock": -1.0, &"laser/reaim": -1.0, &"laser/reaim_lock": -1.0,
	&"laser/off": -8.0, &"state/core_open": -2.0,
}
const MIN_FRAME_GAP := {&"entry/scrap_light": 5, &"entry/scrap_heavy": 3, &"entry/crawl_step": 2,
	&"sweep/impact": 2, &"breach/impact": 2, &"breach/intercept": 2}
const VOICE_COUNT := 12
const ATTACK_GROUPS := [&"sweep", &"breach", &"laser"]

var voices: Array[AudioStreamPlayer2D] = []
var _last_frame := {}


func _ready() -> void:
	for i in VOICE_COUNT:
		var voice := AudioStreamPlayer2D.new()
		voice.max_distance = 1500.0
		voice.attenuation = 0.55
		add_child(voice)
		voices.append(voice)


func play_cue(cue: StringName, at: Vector2, pitch := 1.0) -> void:
	if not can_process():
		return
	var frame := Engine.get_physics_frames()
	if frame - int(_last_frame.get(cue, -100)) < int(MIN_FRAME_GAP.get(cue, 0)):
		return
	var available: AudioStreamPlayer2D
	var replaceable: AudioStreamPlayer2D
	var oldest := frame + 1
	for voice in voices:
		if not voice.playing:
			available = voice
			break
		var voice_frame: int = voice.get_meta(&"frame", frame)
		if MIN_FRAME_GAP.has(voice.get_meta(&"cue", &"")):
			voice_frame -= 1000000
		if voice_frame < oldest:
			oldest = voice_frame
			replaceable = voice
	# Contacts may drop under load. The next attack or state cue can reclaim a voice.
	if available == null and not MIN_FRAME_GAP.has(cue):
		available = replaceable
	if available == null:
		return
	available.stop()
	available.stream = CUES[cue]
	available.set_meta(&"cue", cue)
	available.set_meta(&"frame", frame)
	available.global_position = at
	available.volume_db = GAIN.get(cue, -4.5)
	available.pitch_scale = pitch
	available.play()
	_last_frame[cue] = frame
	cue_played.emit(cue, at)


func stop_cue(cue: StringName) -> void:
	for voice in voices:
		if voice.get_meta(&"cue", &"") == cue:
			voice.stop()


func stop_attacks() -> void:
	for voice in voices:
		if StringName(String(voice.get_meta(&"cue", &"")).get_slice("/", 0)) in ATTACK_GROUPS:
			voice.stop()


func clear() -> void:
	for voice in voices:
		voice.stop()
	_last_frame.clear()
