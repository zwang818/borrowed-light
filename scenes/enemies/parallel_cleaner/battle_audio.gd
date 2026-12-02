extends AudioStreamPlayer

signal music_duck_requested(depth_db: float)

const CUES := {
	&"web-launch": preload("res://assets/audio/parallel_cleaner/web-launch.wav"),
	&"web-bind": preload("res://assets/audio/parallel_cleaner/web-bind.wav"),
	&"web-release": preload("res://assets/audio/parallel_cleaner/web-release.wav"),
	&"pinch-preload": preload("res://assets/audio/parallel_cleaner/pinch-preload.wav"),
	&"pinch-contact": preload("res://assets/audio/parallel_cleaner/pinch-contact.wav"),
	&"sweep-servo": preload("res://assets/audio/parallel_cleaner/sweep-servo.wav"),
	&"sweep-air": preload("res://assets/audio/parallel_cleaner/sweep-air.wav"),
	&"sweep-contact": preload("res://assets/audio/parallel_cleaner/sweep-contact.wav"),
	&"slam-warning": preload("res://assets/audio/parallel_cleaner/slam-warning.wav"),
	&"slam-impact": preload("res://assets/audio/parallel_cleaner/slam-impact.wav"),
	&"throw-windup": preload("res://assets/audio/parallel_cleaner/throw-windup.wav"),
	&"throw-lock": preload("res://assets/audio/parallel_cleaner/throw-lock.wav"),
	&"throw-lift": preload("res://assets/audio/parallel_cleaner/throw-lift.wav"),
	&"throw-release": preload("res://assets/audio/parallel_cleaner/throw-release.wav"),
	&"throw-land": preload("res://assets/audio/parallel_cleaner/throw-land.wav"),
	&"throw-skid": preload("res://assets/audio/parallel_cleaner/throw-skid.wav"),
	&"clearance-warning": preload("res://assets/audio/parallel_cleaner/clearance-warning.wav"),
	&"clearance-inner": preload("res://assets/audio/parallel_cleaner/clearance-inner.wav"),
	&"clearance-outer": preload("res://assets/audio/parallel_cleaner/clearance-outer.wav"),
	&"clearance-finisher-windup": preload("res://assets/audio/parallel_cleaner/clearance-finisher-windup.wav"),
	&"clearance-finisher": preload("res://assets/audio/parallel_cleaner/clearance-finisher.wav"),
}
const REEL := preload("res://assets/audio/parallel_cleaner/web-reel-loop.wav")
const CLEARANCE_CUES := {
	&"begin_clearance_warning": &"clearance-warning",
	&"inner_sweep_contact": &"clearance-inner",
	&"outer_sweep_contact": &"clearance-outer",
	&"begin_finisher_warning": &"clearance-finisher-windup",
	&"ground_contact": &"clearance-finisher",
}
const DUCK_DEPTH := {
	&"web-bind": 0.75, &"web-release": 1.0, &"pinch-contact": 2.0,
	&"sweep-contact": 2.0, &"slam-impact": 2.65, &"throw-lock": 1.55,
	&"throw-land": 2.5, &"clearance-inner": 1.6, &"clearance-outer": 1.8,
	&"clearance-finisher": 2.8,
}

var voices: AudioStreamPlaybackPolyphonic
var reel_voice := -1


func _ready() -> void:
	var polyphonic := AudioStreamPolyphonic.new()
	polyphonic.polyphony = 12
	stream = polyphonic
	volume_db = -1.5


func _start_playback() -> void:
	if not is_instance_valid(voices):
		play()
		voices = get_stream_playback() as AudioStreamPlaybackPolyphonic


func play_cue(cue: StringName) -> void:
	var sample: AudioStream = CUES[cue]
	_start_playback()
	if voices.play_stream(sample) >= 0 and DUCK_DEPTH.has(cue):
		music_duck_requested.emit(DUCK_DEPTH[cue])


func set_reeling(moving: bool) -> void:
	if moving:
		_start_playback()
		reel_voice = voices.play_stream(REEL, 0.0, -2.0)
	elif reel_voice >= 0:
		voices.stop_stream(reel_voice)
		reel_voice = -1


func on_clearance_event(event: StringName) -> void:
	if CLEARANCE_CUES.has(event):
		play_cue(CLEARANCE_CUES[event])


func clear() -> void:
	reel_voice = -1
	voices = null
	stop()
