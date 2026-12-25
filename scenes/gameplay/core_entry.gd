extends Node2D

const SAVE := preload("res://scenes/gameplay/journey_save.gd")
const FLOW := preload("res://scenes/gameplay/thorax_salvage.gd")
const KEYS := preload("res://scenes/gameplay/input_bindings.gd")
const SETTINGS := preload("res://scenes/ui/user_settings.gd")
const SYNC_SECONDS := 2.0
const TALK := [
	"神明：小一……你回来了。",
	"小一：嗯！我来接你了。",
	"神明：……辛苦你了。",
	"小一：没有啦。就是……比我想的远了一点。",
	"神明：还记得你传给我的那颗种子吗？",
	"小一：记得呀。从石缝里钻出来的那颗！",
	"神明：不知道现在……长成什么样了。",
	"小一：那我们出去看看吧！",
	"小一：这次不用传给你了，你可以自己看。",
	"神明：……",
	"神明：是啊。终于……可以自己看了。",
	"小一：对了，我要怎么带你出去呀？",
	"神明：小一，把你胸前的接口打开吧。",
	"小一：这样就可以了吗？",
	"神明：嗯。剩下的……交给我就好。",
	"神明：……谢谢你，小一。",
]
const VOICES := [
	preload("res://assets/audio/voices/deity/a53.wav"),
	preload("res://assets/audio/voices/xiaoyi/x83.wav"),
	preload("res://assets/audio/voices/deity/a54.wav"),
	preload("res://assets/audio/voices/xiaoyi/x84.wav"),
	preload("res://assets/audio/voices/deity/a55.wav"),
	preload("res://assets/audio/voices/xiaoyi/x85.wav"),
	preload("res://assets/audio/voices/deity/a56.wav"),
	preload("res://assets/audio/voices/xiaoyi/x86.wav"),
	preload("res://assets/audio/voices/xiaoyi/x87.wav"),
	null, # 神明沉默，保留这一页字幕。
	preload("res://assets/audio/voices/deity/a57.wav"),
	preload("res://assets/audio/voices/xiaoyi/x88.wav"),
	preload("res://assets/audio/voices/deity/a58.wav"),
	preload("res://assets/audio/voices/xiaoyi/x89.wav"),
	preload("res://assets/audio/voices/deity/a59.wav"),
	preload("res://assets/audio/voices/deity/a60.wav"),
]
enum Phase { WALK, TALKING, ARM, SYNC, RETRY, SKY }
var music := AudioStreamPlayer.new()
var film: Control
var phase := Phase.WALK
var transfer_payload: Dictionary
var menus := preload("res://scenes/gameplay/game_menus.gd").new()
var initialized := false
var completed := false
var replay_prompt := false
var index := 0
var held := 0.0
var released := false
var save_error := false
var hint_clock := 0.0
var continue_hint: Label
@onready var cradle = $Cradle
@onready var player = $Cradle/Stage/Feet
@onready var panel := $HUD/Panel
@onready var speech: AudioStreamPlayer = $Sound
@onready var caption := $HUD/Panel/Line

func _ready() -> void:
	KEYS.ensure_actions()
	if AudioServer.get_bus_index(SETTINGS.MUSIC_BUS) < 0:
		SETTINGS.apply_audio(SETTINGS.read_preferences())
	music.bus = SETTINGS.MUSIC_BUS
	music.stream = preload("res://assets/audio/core_sanctuary.wav")
	music.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(music)
	if transfer_payload.is_empty() and get_tree().has_meta("journey_session"):
		transfer_payload = get_tree().get_meta("journey_session")
		get_tree().remove_meta("journey_session")
	var data: Dictionary = transfer_payload.get("data", {})
	menus.bind_achievement_journey(transfer_payload.get("path", ""), data)
	add_child(menus)
	menus.restart_level_requested.connect(_reload_room)
	menus.title_requested.connect(_home)
	var pause := preload("res://scenes/gameplay/pause_input.gd").new()
	pause.target = self
	pause.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(pause)
	if data.get("scene") == SAVE.CORE:
		var room: Dictionary = data.snapshot.room
		completed = room.get("synchronized", false)
		replay_prompt = completed
		if room.get("cradle", false):
			player.position = SAVE.SNAPSHOT.vector(data.snapshot.player.global_position, cradle.START)
	var close := preload("res://scenes/gameplay/journey_window_close.gd").new()
	close.save_before_exit = _save
	add_child(close)
	caption.add_theme_font_override("font", preload("res://assets/fonts/lxgw_wenkai.ttf"))
	continue_hint = Label.new()
	continue_hint.name = "ContinueHint"
	continue_hint.text = "[空格] 继续"
	continue_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	continue_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	continue_hint.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	continue_hint.anchor_left = 0.0
	continue_hint.anchor_right = 1.0
	continue_hint.anchor_top = 1.0
	continue_hint.anchor_bottom = 1.0
	continue_hint.offset_top = -26.0
	continue_hint.offset_bottom = -5.0
	continue_hint.add_theme_font_override("font", preload("res://assets/fonts/lxgw_wenkai.ttf"))
	continue_hint.add_theme_color_override("font_color", Color("e6dff2"))
	continue_hint.add_theme_constant_override("outline_size", 2)
	continue_hint.add_theme_color_override("font_outline_color", Color("110e24aa"))
	continue_hint.hide()
	panel.add_child(continue_hint)
	_resize()
	get_viewport().size_changed.connect(_resize)
	panel.hide()
	initialized = true

func _resize() -> void:
	var height := get_viewport_rect().size.y
	var font_size := clampi(int(height / 29), 15, 38)
	caption.add_theme_font_size_override("font_size", font_size)
	if is_instance_valid(continue_hint):
		var hint_size := clampi(int(height / 48), 11, 17)
		continue_hint.add_theme_font_size_override("font_size", hint_size)
		continue_hint.offset_top = -(hint_size + 12.0)
	panel.queue_redraw()

func is_entry_ready() -> bool:
	return initialized

func finish_flow_transfer(payload: Dictionary) -> bool:
	return FLOW.phase(payload.data) == FLOW.OPEN and _save()

func _say(text: String) -> void:
	panel.visible = not text.is_empty() or save_error
	if is_instance_valid(continue_hint):
		continue_hint.visible = phase == Phase.TALKING and not save_error and not text.is_empty()
	var message := "存档失败，请检查磁盘空间后重试。" if save_error else text
	if caption.text == message:
		return
	caption.text = message
	caption.modulate = Color("ffdda1") if message.begins_with("神明：") else Color("e2eeff")
	_resize()

func _show_line() -> void:
	speech.stop()
	_say(TALK[index])
	speech.stream = VOICES[index]
	if speech.stream != null:
		speech.volume_linear = 0.94 if TALK[index].begins_with("神明：") else 0.79
		if index == TALK.size() - 1:
			speech.volume_linear *= 0.94
		speech.play()

func _enter(next: Phase) -> void:
	speech.stop()
	phase = next
	cradle.locked = phase != Phase.WALK
	$HUD/Panel/Progress.anchor_right = 0
	_say("")

func _update_music(delta: float) -> void:
	if phase not in [Phase.WALK, Phase.TALKING, Phase.ARM]:
		return
	if not music.playing:
		music.volume_db = -80.0
		music.play()
	var target := db_to_linear(-6.0 if phase == Phase.WALK else -10.0)
	# Fade under the hold gesture. Releasing it brings back the same playback.
	if phase == Phase.ARM:
		target *= 1.0 - smoothstep(0.0, SYNC_SECONDS, held)
	music.volume_linear = move_toward(music.volume_linear, target, delta * 0.45)

func _process(delta: float) -> void:
	if get_tree().root.has_node("EntryLoading"):
		return
	_update_music(delta)
	var tap := Input.is_action_just_pressed("interact")
	var key := KEYS.action_label(&"interact")
	match phase:
		Phase.WALK:
			if player.position.distance_to(Vector2(836, 473)) < 105:
				_say("[%s]　%s" % [key, "回看终章" if replay_prompt else "靠近神明"])
				if tap:
					save_error = false
					cradle.facing = 4
					index = 0
					_enter(Phase.TALKING)
					_show_line()
			else:
				_say("")
		Phase.TALKING:
			hint_clock += delta
			if is_instance_valid(continue_hint):
				continue_hint.modulate.a = 0.62 + 0.24 * (0.5 + 0.5 * sin(hint_clock * 2.6))
			if Input.is_action_just_pressed("dialogue_next"):
				index += 1
				if index == TALK.size():
					_enter(Phase.ARM)
					released = false
					held = 0
				else:
					_show_line()
		Phase.ARM:
			_say("按住 [%s]　开放胸前接口，开始同步" % key)
			if not Input.is_action_pressed("interact"):
				released = true
				held = 0
			elif released:
				held += delta
			$HUD/Panel/Progress.anchor_right = minf(1, held / SYNC_SECONDS)
			if held >= SYNC_SECONDS:
				music.stop()
				_enter(Phase.SYNC)
				film = preload("res://scenes/gameplay/core_wasteland.gd").new()
				$HUD.add_child(film)
				$HUD.move_child(panel, -1)
				film.synchronized.connect(_commit)
				film.finished.connect(_film_finished)
		Phase.RETRY:
			_say("通关记录未保存　[%s] 重试" % key)
			if tap:
				_commit()

func _film_finished() -> void:
	if not film.committed:
		_restart()
		_say("同步中断，请再次靠近神明。")
		return
	_finish()

func _commit() -> void:
	var previous := completed
	completed = true
	menus.unlock_achievement("core_ending_sync")
	if not previous and not _save():
		completed = false
		save_error = false
		film.process_mode = Node.PROCESS_MODE_DISABLED
		_enter(Phase.RETRY)
		return
	film.committed = true
	film.process_mode = Node.PROCESS_MODE_INHERIT
	_enter(Phase.SKY)

func _reload_room() -> void:
	speech.stop()
	var data: Dictionary = transfer_payload.get("data", {}).duplicate(true)
	data.scene = SAVE.CORE
	data.snapshot = _snapshot(cradle.START)
	data.achievements = menus.saved_achievement_ids()
	preload("res://scenes/gameplay/spine_flow_loading.gd").restart_level(
		self, SAVE.CORE, transfer_payload.get("path", ""), data)

func commit_level_restart() -> bool:
	_reset_room()
	return _save()

func _restart() -> void:
	_reset_room()
	menus.close_and_resume()

func _reset_room() -> void:
	if is_instance_valid(film):
		film.process_mode = Node.PROCESS_MODE_DISABLED
		film.hide()
		film.queue_free()
		film = null
	# Retry starts a fresh encounter without revoking a saved ending.
	replay_prompt = false
	index = 0
	held = 0.0
	released = false
	save_error = false
	cradle.reset_room()
	_enter(Phase.WALK)

func _toggle_pause() -> void:
	menus.toggle_pause()

func _snapshot(pos: Vector2) -> Dictionary:
	return {"player": {"global_position": SAVE.SNAPSHOT.pack_vector(pos), "health": 5},
		"room": {"cradle": true, "synchronized": completed}, "enemies": {}}

func _save() -> bool:
	var path: String = transfer_payload.get("path", "")
	if path.is_empty():
		return true
	var data: Dictionary = transfer_payload.data.duplicate(true)
	var pos: Vector2 = cradle.START if completed else player.position
	data.snapshot = _snapshot(pos)
	data.achievements = menus.saved_achievement_ids()
	save_error = SAVE.write_save(path, data, SAVE.CORE) != OK
	if save_error:
		_say("")
	return not save_error

func _home() -> void:
	if _save():
		_finish()

func _finish() -> void:
	music.stop()
	speech.stop()
	if is_instance_valid(film):
		film.video.stop()
	preload("res://scenes/ui/intro_cutscene/entry_loading.gd").return_home(get_tree())
