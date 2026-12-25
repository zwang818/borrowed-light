extends Control
## CG01–46 contains both synchronization and the wasteland epilogue.
signal synchronized
signal finished

const FILM := preload("res://assets/video/core_ending.ogv")
# Frame 1668 at 24 fps is the first “同步完成” caption.
const SYNC_AT := 69.5
const END_AT := 134.25 # 3222 frames at 24 fps
var video := VideoStreamPlayer.new()
var committed := false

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
	# The film contains the full mix, including speech, BGM and mechanical cues.
	video.finished.connect(_end)
	video.play()
	video.paused = get_tree().paused

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		video.set_deferred(&"paused", true)
	elif what == NOTIFICATION_UNPAUSED:
		video.set_deferred(&"paused", false)

func _fit() -> void:
	var source := Vector2(1920, 1080)
	video.size = source * minf(size.x / source.x, size.y / source.y)
	video.position = (size - video.size) / 2

func _process(_delta: float) -> void:
	var t := video.stream_position
	if not committed and t >= SYNC_AT:
		synchronized.emit()
	# Theora can keep waiting for its audio buffer after the final frame.
	if committed and t >= END_AT:
		_end()

func _end() -> void:
	if not is_processing():
		return
	set_process(false)
	video.stop()
	finished.emit()
