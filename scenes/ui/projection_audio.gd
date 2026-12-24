extends RefCounted
## One short UI voice per owner. It survives panel hiding, never a scene change.
const PREFS := preload("res://scenes/ui/user_settings.gd")
const UNFOLD := preload("res://assets/audio/projection/unfold.wav")
const FOLD := preload("res://assets/audio/projection/fold.wav")
const SCAN := preload("res://assets/audio/projection/scan.wav")
const SELECT := preload("res://assets/audio/projection/selector.wav")
const RECEIVE := preload("res://assets/audio/projection/receive.wav")
const REJECT := preload("res://assets/audio/projection/reject.wav")
const LOSS := preload("res://assets/audio/projection/signal_loss.wav")
const RECONNECT := preload("res://assets/audio/projection/reconnect.wav")


static func play(host: Node, clip: AudioStream, db: float) -> void:
	var voice := host.get_node_or_null("ProjectionAudio") as AudioStreamPlayer
	if voice == null:
		if AudioServer.get_bus_index(PREFS.UI_BUS) < 0:
			PREFS.apply_audio(PREFS.read_preferences())
		voice = AudioStreamPlayer.new()
		voice.name = "ProjectionAudio"
		voice.bus = PREFS.UI_BUS
		voice.process_mode = Node.PROCESS_MODE_ALWAYS
		host.add_child(voice)
	elif voice.playing and voice.stream == clip and clip in [SELECT, REJECT]:
		return
	voice.stream = clip
	voice.volume_db = db
	voice.play()


static func reject(host: Node) -> void:
	play(host, REJECT, -16.0)
