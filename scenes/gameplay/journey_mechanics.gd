extends RefCounted
## One-shots follow the owning scene's pause and lifetime.

static func play(host: Node, clip: AudioStream, db: float) -> void:
	var voice := AudioStreamPlayer.new()
	voice.stream = clip
	voice.volume_db = db
	voice.process_mode = Node.PROCESS_MODE_PAUSABLE
	host.add_child(voice)
	voice.finished.connect(voice.queue_free)
	voice.play()


static func at(host: Node2D, point: Vector2, clip: AudioStream, db: float, reach := 520.0) -> void:
	var voice := AudioStreamPlayer2D.new()
	voice.stream = clip
	voice.volume_db = db
	voice.max_distance = reach
	voice.process_mode = Node.PROCESS_MODE_PAUSABLE
	host.add_child(voice)
	voice.global_position = point
	voice.finished.connect(voice.queue_free)
	voice.play()
