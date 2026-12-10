extends AudioStreamPlayer
## Mixes the Spine exploration loop and the two encounter loops.
const PREFERENCES := preload("res://scenes/ui/user_settings.gd")
const SILENT_DB := -80.0
const FADE_IN_DB := -46.0
const FADE_SECONDS := 0.42
const REFILL_DUCK_DB := -12.0
const REFILL_DUCK_IN_SECONDS := 0.06
const REFILL_DUCK_OUT_SECONDS := 0.24

enum Cue { EXPLORATION, FIRST, FINAL_ARRIVAL, FINAL_COMBAT, FINISHER }

@export var first_track: AudioStream
@export var final_track: AudioStream

@onready var exploration_db := volume_db
@onready var _exploration_mix_db := exploration_db:
	set(value):
		_exploration_mix_db = value
		volume_db = value + _refill_duck_db

var battle := AudioStreamPlayer.new()
var current_cue := Cue.EXPLORATION
var fade: Tween
var revealed := false
var _battle_mix_db := 0.0:
	set(value):
		_battle_mix_db = value
		battle.volume_db = value + _refill_duck_db
var _refill_duck_db := 0.0:
	set(value):
		_refill_duck_db = value
		volume_db = _exploration_mix_db + value
		battle.volume_db = _battle_mix_db + value
var _refill_audio_active := false
var _refill_fade: Tween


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
	_exploration_mix_db = exploration_db
	play()


func set_cue(cue: Cue) -> void:
	if not revealed or cue == current_cue:
		return
	current_cue = cue
	if is_instance_valid(fade):
		fade.kill()
	fade = create_tween().set_parallel(true)
	if cue == Cue.EXPLORATION:
		fade.tween_property(self, "_exploration_mix_db", exploration_db, FADE_SECONDS)
		fade.tween_property(self, "_battle_mix_db", SILENT_DB, FADE_SECONDS)
		fade.chain().tween_callback(battle.stop)
		return
	if cue == Cue.FINISHER:
		fade.tween_property(self, "_exploration_mix_db", SILENT_DB, FADE_SECONDS)
		fade.tween_property(self, "_battle_mix_db", SILENT_DB, FADE_SECONDS)
		fade.chain().tween_callback(battle.stop)
		return

	var track := first_track if cue == Cue.FIRST else final_track
	if battle.stream != track or not battle.playing:
		battle.stream = track
		_battle_mix_db = FADE_IN_DB
		battle.play()
	var target_db := -7.5 if cue == Cue.FIRST else (-13.0 if cue == Cue.FINAL_ARRIVAL else -6.5)
	fade.tween_property(self, "_exploration_mix_db", SILENT_DB, FADE_SECONDS)
	fade.tween_property(self, "_battle_mix_db", target_db, FADE_SECONDS)


func set_refill_audio_active(active: bool) -> void:
	if active == _refill_audio_active or not is_inside_tree():
		return
	_refill_audio_active = active
	if is_instance_valid(_refill_fade):
		_refill_fade.kill()
	_refill_fade = create_tween()
	var target := REFILL_DUCK_DB if active else 0.0
	var seconds := REFILL_DUCK_IN_SECONDS if active else REFILL_DUCK_OUT_SECONDS
	_refill_fade.tween_property(self, "_refill_duck_db", target, seconds)


func stop_battle() -> void:
	if current_cue == Cue.EXPLORATION and not battle.playing:
		return
	if is_instance_valid(fade):
		fade.kill()
	current_cue = Cue.EXPLORATION
	battle.stop()
	_exploration_mix_db = exploration_db
