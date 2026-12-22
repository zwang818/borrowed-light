extends Control
## CG01–46 contains both synchronization and the wasteland epilogue.
signal synchronized
signal finished

const FILM := preload("res://assets/video/core_ending.ogv")
const SYNC_AT := 69.0
var video := VideoStreamPlayer.new()
var music := AudioStreamPlayer.new()
var committed := false
var connected := false
var shutdown := false
var reprise := false
var cue := AudioStreamPlayer.new()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(black)
	video.expand = true
	video.stream = FILM
	add_child(video)
	resized.connect(_fit)
	_fit()
	video.finished.connect(_end)
	music.stream = preload("res://assets/audio/title_bgm.wav")
	music.bus = preload("res://scenes/ui/user_settings.gd").MUSIC_BUS
	music.volume_db = -65
	add_child(music)
	cue.volume_db = -7
	add_child(cue)
	music.play()
	video.play()

func _fit() -> void:
	var source := Vector2(1920, 1080)
	video.size = source * minf(size.x / source.x, size.y / source.y)
	video.position = (size - video.size) / 2

func _process(_delta: float) -> void:
	var t := video.stream_position
	# The source has no audio. Keep the power-off and wake-up separated by silence.
	if not connected and t >= 13:
		connected = true
		cue.stream = preload("res://assets/audio/mechanicals/06_terminal_power.wav")
		cue.play()
	if not shutdown and t >= 72:
		shutdown = true
		cue.stream = preload("res://assets/audio/mechanicals/xiaoyi_shutdown.wav")
		cue.play()
	if not reprise and t >= 79:
		reprise = true
		music.play()
	var fade := smoothstep(0, 3, t) * (1 - smoothstep(58, 64, t))
	if reprise:
		fade = smoothstep(79, 85, t) * (1 - smoothstep(123, 130, t))
	music.volume_db = linear_to_db(maxf(0.0001, 0.27 * fade))
	if not committed and t >= SYNC_AT:
		synchronized.emit()

func _end() -> void:
	music.stop()
	finished.emit()
