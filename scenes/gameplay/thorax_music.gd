extends AudioStreamPlayer
## Keep the exploration timeline running under combat so returning to the
## console doesn't replay the opening notes after every attempt.
const SETTINGS := preload("res://scenes/ui/user_settings.gd")
const EXPLORE_DB := -9.0
const BATTLE_DB := -7.0

var battle: AudioStreamPlayer
var fighting := false
var fade: Tween


func _ready() -> void:
	name = "ThoraxMusic"
	process_mode = Node.PROCESS_MODE_PAUSABLE
	if AudioServer.get_bus_index(SETTINGS.MUSIC_BUS) < 0:
		SETTINGS.apply_audio(SETTINGS.read_preferences())
	bus = SETTINGS.MUSIC_BUS
	stream = preload("res://assets/audio/thorax_cathedral.wav")
	volume_db = EXPLORE_DB
	play()


func bind_boss(room: Node) -> void:
	battle = AudioStreamPlayer.new()
	battle.name = "MainframeMusic"
	battle.stream = preload("res://assets/audio/thorax_mainframe.wav")
	battle.bus = bus
	battle.volume_db = -80.0
	add_child(battle)
	room.encounter_started.connect(_switch.bind(true))
	room.encounter_reset.connect(_switch.bind(false))
	room.player_failed.connect(_switch.bind(false))
	room.passage_opened.connect(_switch.bind(false))


func _switch(active: bool) -> void:
	if active == fighting:
		return
	fighting = active
	if fade:
		fade.kill()
	if active:
		battle.play()
	var seconds := 0.24 if active else 0.85
	fade = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade.tween_property(self, "volume_linear", 0.0 if active else db_to_linear(EXPLORE_DB), seconds)
	fade.tween_property(battle, "volume_linear", db_to_linear(BATTLE_DB) if active else 0.0, seconds)
	if not active:
		fade.chain().tween_callback(battle.stop)


func begin_seal() -> void:
	if fade:
		fade.kill()
	fade = create_tween()
	fade.tween_property(self, "volume_linear", 0.0, 0.85)


func end_seal(immediate: bool) -> void:
	if fighting:
		return
	if fade:
		fade.kill()
	if immediate:
		volume_db = EXPLORE_DB
		return
	fade = create_tween()
	fade.tween_interval(0.85)
	fade.tween_property(self, "volume_linear", db_to_linear(EXPLORE_DB), 2.4)
