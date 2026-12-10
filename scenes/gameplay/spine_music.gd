extends AudioStreamPlayer
## Mixes the Spine exploration loop and the two encounter loops.
const PREFERENCES := preload("res://scenes/ui/user_settings.gd")
const SILENT_DB := -80.0
const FADE_IN_DB := -46.0
const FADE_SECONDS := 0.42

enum Cue { EXPLORATION, FIRST, FINAL_ARRIVAL, FINAL_COMBAT, FINISHER }

@export var first_track: AudioStream
@export var final_track: AudioStream

@onready var exploration_db := volume_db

var battle := AudioStreamPlayer.new()
var current_cue := Cue.EXPLORATION
var fade: Tween
var revealed := false


func _ready() -> void:
	battle.name = "HaulerMusic"
	add_child(battle)


func reveal() -> void:
	revealed = true
	if playing:
		return
	if AudioServer.get_bus_index(PREFERENCES.MUSIC_BUS) < 0:
		PREFERENCES.apply_audio(PREFERENCES.read_preferences())
	bus = PREFERENCES.MUSIC_BUS
	battle.bus = PREFERENCES.MUSIC_BUS
	if is_instance_valid(fade):
		fade.kill()
	current_cue = Cue.EXPLORATION
	volume_db = exploration_db
	play()


func set_cue(cue: Cue) -> void:
	if not revealed or cue == current_cue:
		return
	current_cue = cue
	if is_instance_valid(fade):
		fade.kill()
	fade = create_tween().set_parallel(true)
	if cue == Cue.EXPLORATION:
		fade.tween_property(self, "volume_db", exploration_db, FADE_SECONDS)
		fade.tween_property(battle, "volume_db", SILENT_DB, FADE_SECONDS)
		fade.chain().tween_callback(battle.stop)
		return
	if cue == Cue.FINISHER:
		fade.tween_property(self, "volume_db", SILENT_DB, FADE_SECONDS)
		fade.tween_property(battle, "volume_db", SILENT_DB, FADE_SECONDS)
		fade.chain().tween_callback(battle.stop)
		return

	var track := first_track if cue == Cue.FIRST else final_track
	if battle.stream != track or not battle.playing:
		battle.stream = track
		battle.volume_db = FADE_IN_DB
		battle.play()
	var target_db := -7.5 if cue == Cue.FIRST else (-13.0 if cue == Cue.FINAL_ARRIVAL else -6.5)
	fade.tween_property(self, "volume_db", SILENT_DB, FADE_SECONDS)
	fade.tween_property(battle, "volume_db", target_db, FADE_SECONDS)


func stop_battle() -> void:
	if current_cue == Cue.EXPLORATION and not battle.playing:
		return
	if is_instance_valid(fade):
		fade.kill()
	current_cue = Cue.EXPLORATION
	battle.stop()
	volume_db = exploration_db
