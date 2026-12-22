extends "res://scenes/gameplay/abdomen_level.gd"

const BOSS_INTRO := preload("res://scenes/gameplay/parallel_cleaner_intro.gd")
const BOSS_ACTOR := preload("res://scenes/enemies/parallel_cleaner/boss.gd")
const ATTACK_HINTS := {
	BOSS_ACTOR.Phase.WEB_SHOT: ["小一，往旁边躲！", preload("res://assets/audio/voices/deity/a44.wav")],
	BOSS_ACTOR.Phase.REEL: ["它在把你拉过去！快找掩体！", preload("res://assets/audio/voices/deity/a45.wav")],
	BOSS_ACTOR.Phase.FLANK: ["小一，它从另一边绕过来了！", preload("res://assets/audio/voices/deity/a46.wav")],
	BOSS_ACTOR.Phase.SWEEP: ["快退开！它要横扫了！", preload("res://assets/audio/voices/deity/a47.wav")],
	BOSS_ACTOR.Phase.SLAM: ["小一，离开那里！", preload("res://assets/audio/voices/deity/a48.wav")],
}
const HINT_INTERVAL := 6.0
const BATTLE_AUDIO := preload("res://scenes/enemies/parallel_cleaner/battle_audio.gd")
const AUDIO_PREFERENCES := preload("res://scenes/ui/user_settings.gd")
const BOSS_HEALTH_HUD := preload("res://scenes/gameplay/abdomen_boss_health_hud.gd")
const DISCONNECT := preload("res://scenes/enemies/parallel_cleaner/disconnect.gd")
const VICTORY_TITLE := preload("res://scenes/gameplay/abdomen_victory_title.gd")
const APPROACH_ROUTE := preload("res://scenes/enemies/cleaner/cleaner_pathfinder.gd")
const UNPLUG_POINT := &"boss_unplug"
const UNPLUG_REACH := 112.0
const UNPLUG_STEP_LIMIT := 68.0
const UNPLUG_STANDS := [
	Vector2(-65, 4), Vector2(65, -20), Vector2(-63, -15), Vector2(63, -32),
	Vector2(-60, 24), Vector2(61, -12), Vector2(-42, 32), Vector2(52, 11),
	Vector2(42, 32),
	Vector2(-40, -35), Vector2(40, -35), Vector2(-27, 43), Vector2(27, 43),
	Vector2(-23, -41), Vector2(23, -41),
]
const WRECK_TEXTURE := preload("res://assets/sprites/enemies/parallel_cleaner/pose_02.png")
const FOOTSTEPS := preload("res://scenes/gameplay/abdomen_footsteps.gd")
const MUSIC_VOLUME_DB := -7.0
const DIALOGUE_MUSIC_VOLUME_DB := -15.0
const BOSS_MUSIC_VOLUME_DB := -8.5
const BOSS_DUCK_RELEASE := 0.265
const SILENT_MUSIC_VOLUME_DB := -80.0
const BOSS_STATE_KEY := "parallel_cleaner"
const FUSION_POINT := Vector2(774, 476)
const BOSS_ENTRANCE_SIZE := Vector2(132, 16)
const SHAKE_TIME := 0.18
const SHAKE_AMOUNT := 3.0
const SHAKE_SAMPLE_RATE := 60.0
const FATAL_HIT_FEEDBACK_TIME := 0.23

@export_range(0.8, 1.0, 0.05) var boss_art_scale := 0.85
@export_range(1, 10) var clearance_damage := 2
@export var seal_boss_room := true
@export var preview_encounter_audio := false

@onready var boss_entrance := $BossEntrance as Marker2D
@onready var boss_retry_point := $AbdomenGraybox/Checkpoints/BossApproach as Marker2D
@onready var abdomen_music: AudioStreamPlayer = $AbdomenMusic
@onready var boss_music: AudioStreamPlayer = $BossMusic

var disconnect_fx: DISCONNECT
var victory_title: VICTORY_TITLE
var unplug_point: POINT_SCRIPT
var unplug_stands := PackedVector2Array()
var execution_camera: Tween
var execution_zoom := Vector2.ZERO
var execution_offset := Vector2.ZERO
var executing_unplug := false
var prior_rig_processing := true
var prior_rig_depth := 0
var prior_execution_scale := Vector2.ONE
var freed_arm: Node2D
var freed_arm_visible := true
var music_fade: Tween
var boss_music_fade: Tween
var boss_music_duck: Tween
var boss_music_active := false
var footsteps: FOOTSTEPS
var boss_intro: BOSS_INTRO
var boss_intro_seen := false
var shown_hints := {}
var next_hint_time := 0.0
var low_health_pending := false
var boss: BOSS_ACTOR
var boss_health_hud: BOSS_HEALTH_HUD
var boss_beat := false
var boss_resume: Dictionary = {}
var boss_gate: StaticBody2D
var retry_at_boss_gate := false
var combat_debug := false
var wrecks: Array[Sprite2D] = []
var recovery_lines: Array[Line2D] = []
var wreck_starts := PackedVector2Array()
var shake_base := Vector2.ZERO
var shake_axis := Vector2.RIGHT
var shake_left := 0.0
var shake_duration := SHAKE_TIME
var shake_strength := SHAKE_AMOUNT
var shake_offsets := PackedVector2Array()


func _ready() -> void:
	await super._ready()
	shake_base = camera.offset
	player.health_changed.connect(_on_battle_health_changed)
	if _uses_encounter_audio():
		abdomen_voice.visibility_changed.connect(_update_music_mix)
		footsteps = FOOTSTEPS.new()
		footsteps.name = "XiaoyiFootsteps"
		footsteps.player = player
		add_child(footsteps)


func _uses_encounter_audio() -> bool:
	return scene_file_path == JOURNEY_SAVE.SCENE or preview_encounter_audio


func on_entry_revealed() -> void:
	super.on_entry_revealed()
	if not _uses_encounter_audio() or abdomen_music.playing:
		return
	if AudioServer.get_bus_index(AUDIO_PREFERENCES.MUSIC_BUS) < 0:
		AUDIO_PREFERENCES.apply_audio(AUDIO_PREFERENCES.read_preferences())
	abdomen_music.bus = AUDIO_PREFERENCES.MUSIC_BUS
	boss_music.bus = AUDIO_PREFERENCES.MUSIC_BUS
	abdomen_music.volume_db = MUSIC_VOLUME_DB
	abdomen_music.play()
	_set_boss_music(is_instance_valid(boss) and not boss_beat and not player.is_dead)
	if is_instance_valid(disconnect_fx) and not boss_beat:
		_silence_encounter()


func _update_music_mix(fade_seconds := 0.22) -> void:
	if is_instance_valid(music_fade):
		music_fade.kill()
	var target_db := DIALOGUE_MUSIC_VOLUME_DB if abdomen_voice.visible else MUSIC_VOLUME_DB
	if boss_music_active:
		target_db = SILENT_MUSIC_VOLUME_DB
	music_fade = abdomen_music.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	music_fade.tween_property(abdomen_music, "volume_db", target_db, fade_seconds)


func _set_boss_music(active: bool, fade_seconds := 0.22) -> void:
	if is_instance_valid(footsteps):
		footsteps.set_boss_battle(active)
	if not _uses_encounter_audio() or not abdomen_music.playing or active == boss_music_active:
		return
	boss_music_active = active
	if is_instance_valid(boss_music_fade):
		boss_music_fade.kill()
	if active:
		boss_music.volume_db = BOSS_MUSIC_VOLUME_DB
		boss_music.play()
	elif boss_music.playing:
		_clear_boss_music_duck()
		boss_music_fade = boss_music.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		boss_music_fade.tween_property(boss_music, "volume_db", SILENT_MUSIC_VOLUME_DB, 0.65)
		boss_music_fade.tween_callback(boss_music.stop)
	_update_music_mix(fade_seconds)


func _duck_boss_music(depth_db: float) -> void:
	if not boss_music_active or not boss_music.playing:
		return
	if is_instance_valid(boss_music_duck):
		boss_music_duck.kill()
	boss_music.volume_db = minf(boss_music.volume_db, BOSS_MUSIC_VOLUME_DB - depth_db)
	boss_music_duck = boss_music.create_tween().set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
	boss_music_duck.tween_property(boss_music, "volume_db", BOSS_MUSIC_VOLUME_DB, BOSS_DUCK_RELEASE)


func _clear_boss_music_duck() -> void:
	if is_instance_valid(boss_music_duck):
		boss_music_duck.kill()
		boss_music_duck = null


func _show_level_complete() -> void:
	super._show_level_complete()
	if is_level_complete:
		_remove_boss_health()
		_dismiss_victory_title()
		_set_boss_music(false, 1.2)
		abdomen_music.stream_paused = true
		boss_music.stop()


func _configure_player() -> void:
	await super._configure_player()
	if scene_file_path == JOURNEY_SAVE.SCENE:
		player.equip_revised_weapons(self)
	if exit_cleaners.size() == 2:
		player.collision_mask |= BOSS_ACTOR.CHASSIS_LAYER
		player.collision_layer |= BOSS_ACTOR.PLAYER_FEET_LAYER


func _configure_enemies() -> void:
	super._configure_enemies()
	total_enemies += int(exit_cleaners.size() == 2)


func _setup_terminal_gate() -> void:
	super._setup_terminal_gate()
	if not seal_boss_room or exit_cleaners.size() != 2:
		return
	boss_gate = _add_door(interactables_parent.to_local(boss_entrance.global_position), "p1_boss_entry_gate")
	# The fight controls this door. Loading outside the room must leave it accessible.
	interactables.erase(boss_gate)
	boss_gate.get_child(0).shape.size = BOSS_ENTRANCE_SIZE
	boss_gate.get_node("FacilityVisual").dimensions = BOSS_ENTRANCE_SIZE
	_set_boss_gate_open(true)


func _set_boss_gate_open(open: bool) -> void:
	if not is_instance_valid(boss_gate):
		return
	boss_gate.collision_layer = 0 if open else BOSS_ACTOR.WORLD
	boss_gate.set_meta("is_open", open)
	var visual = boss_gate.get_node("FacilityVisual")
	visual.set_status(open)
	visual.open_amount = 1.0 if open else 0.0


func _capture_room_snapshot() -> Dictionary:
	var snapshot := super._capture_room_snapshot()
	var progress := boss_resume.duplicate()
	progress["defeated"] = boss_beat
	if boss_beat and is_instance_valid(disconnect_fx):
		progress["wreck_position"] = JOURNEY_SAVE.SNAPSHOT.pack_vector(disconnect_fx.global_position)
		progress["wreck_mirrored"] = disconnect_fx.shell.flip_h
		progress["wreck_socket_left"] = disconnect_fx.socket_left
	progress["retry_at_entrance"] = retry_at_boss_gate
	if is_instance_valid(boss) and boss.phase == BOSS_ACTOR.Phase.AWAITING_UNPLUG:
		progress["awaiting_unplug"] = true
		progress["position"] = JOURNEY_SAVE.SNAPSHOT.pack_vector(boss.global_position)
		progress["wreck_mirrored"] = not boss.face_right
	elif is_instance_valid(boss) and boss.health > 0:
		var interrupted := boss.phase == BOSS_ACTOR.Phase.CLEARANCE
		progress["health"] = boss.health
		progress["position"] = JOURNEY_SAVE.SNAPSHOT.pack_vector(boss.global_position)
		progress["clearance_pending"] = boss.clearance_pending or interrupted
		progress["clearance_used"] = boss.clearance_used and not interrupted
	snapshot.room[BOSS_STATE_KEY] = progress
	return snapshot


func _restore_room_snapshot(snapshot: Dictionary) -> void:
	var state: Dictionary = snapshot.room
	var progress = state.get(BOSS_STATE_KEY)
	boss_beat = state.get("terminal_activated") == true or first_level_cleared
	if progress is Dictionary:
		boss_beat = boss_beat or progress.get("defeated") == true
		retry_at_boss_gate = (is_instance_valid(boss_gate) and not boss_beat
			and progress.get("retry_at_entrance") == true and snapshot.player.get("health", 1) == 0)
		if not boss_beat and (progress.get("awaiting_unplug") == true or
			(JOURNEY_SAVE.SNAPSHOT.number(progress.get("health")) and int(progress.health) > 0)):
			boss_resume = progress.duplicate()
	else:
		var doors = state.get("open_doors")
		# Old saves already past the gate keep their unlocked progression.
		boss_beat = boss_beat or (doors is Dictionary and doors.has("p1_terminal_access_gate"))
	super._restore_room_snapshot(snapshot)
	if boss_beat and exit_cleaners.size() == 2:
		dead_enemies += 1
		if progress is Dictionary and JOURNEY_SAVE.SNAPSHOT.point(progress.get("wreck_position")):
			_place_wreck(JOURNEY_SAVE.SNAPSHOT.vector(progress.wreck_position), progress.get("wreck_mirrored") == true)
			disconnect_fx.socket_left = progress.get("wreck_socket_left", true) == true
			disconnect_fx.leave_wreck()
		for cleaner in exit_cleaners:
			if cleaner.health <= 0:
				cleaner.hide()
	elif not boss_resume.is_empty():
		# Grab bindings and in-flight Boss attacks are restarted with a fresh tell.
		player.pulse_gun.cancel()
		if boss_resume.get("awaiting_unplug") == true:
			_begin_fusion()


func _remaining_cleaners() -> int:
	return super._remaining_cleaners() + int(not boss_beat and exit_cleaners.size() == 2)


func _exploration_goal() -> String:
	if is_instance_valid(victory_title) or executing_unplug:
		return ""
	if is_instance_valid(boss) and not boss_beat:
		if boss.phase == BOSS_ACTOR.Phase.AWAITING_UNPLUG:
			return "切断并联清扫者的供电"
		return "击败并联清扫者"
	return super._exploration_goal()


func _terminal_prompt() -> String:
	if is_instance_valid(boss) and not boss_beat:
		return "终端锁定 · 并联清扫者仍在供电" if boss.health == 0 else "终端锁定 · 并联清扫者仍在运行"
	return super._terminal_prompt()


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	_try_begin_fusion()
	if not is_instance_valid(disconnect_fx) or not disconnect_fx.ready_to_unplug:
		return
	if is_instance_valid(boss_gate) and boss_gate.get_meta("is_open") and _can_begin_fusion_here():
		_set_boss_gate_open(false)
	if not is_instance_valid(unplug_point):
		_offer_unplug()


func _on_enemy_died(id: StringName) -> void:
	super._on_enemy_died(id)
	if id in EXIT_CLEANER_IDS:
		_try_begin_fusion()


func _can_begin_fusion_here() -> bool:
	return Geometry2D.is_point_in_polygon(exit_combat_zone.to_local(player.global_position), exit_combat_zone.polygon)


func _try_begin_fusion() -> void:
	if not entry_ready or get_tree().paused or player.is_dead or not player.controls_enabled:
		return
	if boss_beat or is_instance_valid(boss) or exit_cleaners.size() != 2:
		return
	if exit_cleaners[0].health > 0 or exit_cleaners[1].health > 0 or not _can_begin_fusion_here():
		return
	_begin_fusion()


func _begin_fusion() -> void:
	_set_boss_gate_open(false)
	boss = BOSS_ACTOR.new()
	boss.name = "ParallelCleaner"
	boss.target = player
	boss.visual_scale = boss_art_scale
	boss.clearance_damage = clearance_damage
	boss.combat_debug = combat_debug
	var closed_doors: Array[CollisionShape2D] = []
	if is_instance_valid(boss_gate):
		for door in [boss_gate, interactables_parent.get_node_or_null("Door_p1_door_01")]:
			if door is StaticBody2D and door.get_collision_layer_value(1):
				closed_doors.append(door.get_child(0) as CollisionShape2D)
	boss.configure_arena(exit_combat_zone, closed_doors)
	var machine: Node2D = map.get_node("Walls/ExitMachine")
	boss.machine_bounds = Rect2(machine.to_global(Vector2.ZERO), machine.to_global(machine.size) - machine.to_global(Vector2.ZERO))
	boss.position = to_local(FUSION_POINT)
	add_child(boss)
	if _uses_encounter_audio():
		var battle_audio := BATTLE_AUDIO.new()
		battle_audio.name = "BattleAudio"
		boss.add_child(battle_audio)
		boss.action_sound.connect(battle_audio.play_cue)
		boss.reel_motion_changed.connect(battle_audio.set_reeling)
		boss.action_audio_reset.connect(battle_audio.clear)
		boss.clearance.event_reached.connect(battle_audio.on_clearance_event)
		battle_audio.music_duck_requested.connect(_duck_boss_music)
	_set_boss_music(true)
	shown_hints.clear()
	next_hint_time = 0.0
	low_health_pending = false
	boss.phase_changed.connect(_on_boss_phase_changed)
	boss.combat_started.connect(_show_boss_health)
	boss.disabled_for_execution.connect(_on_boss_disabled)
	boss.defeated.connect(_on_fusion_defeated)
	boss.slammed.connect(_on_slammed)
	boss.clearance.shake_requested.connect(_on_clearance_shake)
	boss.throw_landed.connect(_on_throw_landed)
	if not boss_resume.is_empty():
		_resume_fusion()
		return
	boss.body_sprite.hide()
	for i in range(exit_cleaners.size()):
		var cleaner := exit_cleaners[i]
		var model: Node2D = cleaner.get_node("CleanerModel")
		var wreck := Sprite2D.new()
		wreck.texture = model.pieces[15]
		wreck.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		wreck.scale = Vector2(model.frame_scale, model.frame_scale * 0.76)
		wreck.offset = Vector2(0, -wreck.texture.get_height() * 0.38)
		wreck.rotation = -0.22 if i == 0 else 0.13
		wreck.flip_h = i == 1
		wreck.modulate = Color(0.61, 0.59, 0.52)
		add_child(wreck)
		wreck.global_position = cleaner.global_position
		wrecks.append(wreck)
		wreck_starts.append(wreck.global_position)
		var cable := Line2D.new()
		cable.width = 2.0
		cable.default_color = Color(0.66, 0.49, 0.30, 0.8)
		add_child(cable)
		recovery_lines.append(cable)
		cleaner.hide()
	_display_notification("")

	if not boss_intro_seen and pending_interaction.is_empty():
		boss_intro_seen = true
		boss_intro = BOSS_INTRO.new()
		boss_intro.finished.connect(_close_boss_intro)
		add_child(boss_intro)
		_show_monologue("小一，小心……它们已经连在一起了。", preload("res://assets/audio/voices/deity/a41.wav"), 4.2, boss_intro, "神明")
		get_tree().paused = true


func _toggle_pause() -> void:
	if is_instance_valid(boss_intro):
		_close_boss_intro()
		return
	super._toggle_pause()


func _close_boss_intro() -> void:
	if not is_instance_valid(boss_intro):
		return
	boss_intro.hide()
	boss_intro.queue_free()
	boss_intro = null
	get_tree().paused = false


func _resume_fusion() -> void:
	var resume_at := JOURNEY_SAVE.SNAPSHOT.vector(boss_resume.get("position"), FUSION_POINT)
	if boss_resume.get("awaiting_unplug") == true:
		if boss._chassis_arena().has_point(resume_at):
			boss.global_position = resume_at
		boss.face_right = boss_resume.get("wreck_mirrored") != true
		boss.await_unplug()
		# A checkpoint can place the player outside the sealed room on Continue.
		if not _can_begin_fusion_here():
			_set_boss_gate_open(true)
	else:
		if boss._chassis_arena().has_point(resume_at) and boss._chassis_is_clear_at(resume_at):
			boss.global_position = resume_at
		boss.health = clampi(int(boss_resume.health), 1, BOSS_ACTOR.MAX_HP)
		boss.clearance_pending = boss_resume.get("clearance_pending") == true
		boss.clearance_used = boss_resume.get("clearance_used") == true
		boss._switch(BOSS_ACTOR.Phase.ASSEMBLE, 0.5)
	for cleaner in exit_cleaners:
		cleaner.hide()
	boss_resume.clear()


func _battle_hint(message: String, voice: AudioStream, urgent := false) -> void:
	if player.is_dead or not is_instance_valid(boss_health_hud) or shown_hints.has(message):
		return
	if not urgent and boss.encounter_time < next_hint_time:
		return
	shown_hints[message] = true
	next_hint_time = boss.encounter_time + HINT_INTERVAL
	_clear_monologue()
	boss_health_hud.set_tactical_prompt("神明：" + message, voice)


func _on_boss_phase_changed(previous: int, current: int) -> void:
	if current == BOSS_ACTOR.Phase.CLEARANCE:
		_battle_hint("看地面！快躲进绿色的缺口！", preload("res://assets/audio/voices/deity/a49.wav"), true)
	elif previous == BOSS_ACTOR.Phase.CLEARANCE and current == BOSS_ACTOR.Phase.STALK:
		# The safe gap takes priority over the speed change at half health.
		if not low_health_pending:
			_battle_hint("小一，当心……它的动作变快了。", preload("res://assets/audio/voices/deity/a50.wav"), true)
	elif ATTACK_HINTS.has(current):
		# Once caught, the dodge instruction is obsolete.
		var hint: Array = ATTACK_HINTS[current]
		_battle_hint(hint[0], hint[1], current == BOSS_ACTOR.Phase.REEL)


func _on_battle_health_changed(current: int, _maximum: int) -> void:
	low_health_pending = current == 1 and is_instance_valid(boss) and boss.health > 0


func _show_boss_health() -> void:
	boss_health_hud = BOSS_HEALTH_HUD.new()
	boss_health_hud.name = "ParallelCleanerHealth"
	boss_health_hud.configure(boss.health, BOSS_ACTOR.MAX_HP, BOSS_ACTOR.RAGE_HP)
	hud_canvas.add_child(boss_health_hud)
	boss.health_changed.connect(boss_health_hud.update_health)


func _remove_boss_health() -> void:
	if is_instance_valid(boss_health_hud):
		boss_health_hud.hide()
		boss_health_hud.queue_free()
		boss_health_hud = null


func _on_boss_disabled() -> void:
	_clear_monologue()
	if is_instance_valid(boss_health_hud):
		boss_health_hud.set_tactical_prompt("")
	low_health_pending = false
	_silence_encounter()
	_clear_shake()
	boss.body_sprite.show()
	_clear_wrecks()
	_place_wreck(boss.global_position, not boss.face_right)
	disconnect_fx.chassis_landed.connect(_on_chassis_landed)
	disconnect_fx.victory_cue.connect(_on_boss_victory_cue)
	if boss_resume.get("awaiting_unplug") == true:
		disconnect_fx.wait_at_socket(boss.body_sprite)
	else:
		var contact := boss.defeat_contact if boss.defeat_contact.is_finite() else boss.armor.global_position
		disconnect_fx.begin(boss.body_sprite, contact)


func _silence_encounter() -> void:
	_clear_boss_music_duck()
	if is_instance_valid(boss_music_fade):
		boss_music_fade.kill()
	boss_music.stop()
	if is_instance_valid(music_fade):
		music_fade.kill()
	abdomen_music.volume_db = SILENT_MUSIC_VOLUME_DB


func _offer_unplug() -> void:
	var feet := player.get_node("CollisionShape2D") as CollisionShape2D
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = feet.shape
	query.collision_mask = player.collision_mask
	var space := get_world_2d().direct_space_state
	unplug_stands.clear()
	var center := boss.global_position
	for offset: Vector2 in UNPLUG_STANDS:
		var at := center + offset
		if not _is_unplug_floor(at):
			continue
		query.transform = feet.global_transform.translated(at - player.global_position)
		if not space.intersect_shape(query, 1).is_empty():
			continue
		if not boss._line_clear(center, at):
			continue
		unplug_stands.append(at)
	if unplug_stands.is_empty():
		return

	unplug_point = POINT_SCRIPT.new()
	unplug_point.name = "BossUnplug"
	unplug_point.interaction_id = UNPLUG_POINT
	interactables_parent.add_child(unplug_point)
	unplug_point.hide()
	interactables.append(unplug_point)
	var stand := _unplug_stand_for(player.global_position)
	_position_unplug(stand if stand.is_finite() else unplug_stands[0])
	_show_monologue("小一，它还在动！快拔掉它背上的供电插头！", preload("res://assets/audio/voices/deity/a42.wav"), 4.0, null, "神明")


func _unplug_stand_for(origin: Vector2) -> Vector2:
	if origin.distance_squared_to(boss.global_position) > UNPLUG_REACH * UNPLUG_REACH:
		return Vector2.INF
	var closest := Vector2.INF
	var best_distance := UNPLUG_STEP_LIMIT * UNPLUG_STEP_LIMIT
	for at in unplug_stands:
		var distance := origin.distance_squared_to(at)
		if distance < best_distance and APPROACH_ROUTE.can_travel(player, origin, at):
			closest = at
			best_distance = distance
	return closest


func _position_unplug(stand: Vector2) -> void:
	unplug_point.global_position = stand
	disconnect_fx.set_stand(stand)


func _is_unplug_floor(at: Vector2) -> bool:
	for floor_piece in map.get_node("Floors").get_children():
		if Rect2(Vector2.ZERO, floor_piece.size).has_point(floor_piece.to_local(at)):
			return true
	return false


func _update_interaction() -> void:
	super._update_interaction()
	if not is_instance_valid(unplug_point):
		return
	if nearest_interactable == unplug_point:
		nearest_interactable = null
	if player == null or not player.controls_enabled or player.is_dead \
			or player.has_protocol or get_tree().paused or not pending_interaction.is_empty():
		return
	var stand := _unplug_stand_for(player.global_position)
	if stand.is_finite():
		if unplug_point.global_position != stand:
			_position_unplug(stand)
		nearest_interactable = unplug_point


func _point_prompt(id: StringName) -> String:
	if id == UNPLUG_POINT:
		return "[%s] 切断供电" % INPUT_BINDINGS.action_label(&"interact")
	return super._point_prompt(id)


func _request_story(id: StringName) -> void:
	if id != UNPLUG_POINT:
		super._request_story(id)
		return
	if not pending_interaction.is_empty() or player.has_protocol or executing_unplug:
		return
	if not is_instance_valid(unplug_point) or not disconnect_fx.ready_to_unplug:
		return
	var stand := _unplug_stand_for(player.global_position)
	if not stand.is_finite():
		return

	_position_unplug(stand)
	var step_in := player.global_position - stand
	player.global_position = stand
	_remove_unplug_point()
	_clear_monologue()
	executing_unplug = true
	player.controls_enabled = false
	player.velocity = Vector2.ZERO
	player.pulse_gun.cancel()
	_face_socket()

	execution_zoom = camera.zoom
	execution_offset = shake_base
	var focus := player.global_position.lerp(disconnect_fx.socket(), 0.52) + Vector2(0, -12)
	execution_camera = create_tween().set_parallel().set_trans(Tween.TRANS_QUAD)
	execution_camera.tween_property(camera, "zoom", execution_zoom * 1.45, 0.24)
	execution_camera.tween_method(_frame_unplug, shake_base, focus - player.global_position, 0.24)
	disconnect_fx.execute(player.global_position, freed_arm.global_position, step_in)


func _face_socket() -> void:
	var toward := player.global_position.direction_to(disconnect_fx.socket())
	robot_visual.global_position = player.global_position
	prior_rig_processing = robot_visual.is_physics_processing()
	prior_rig_depth = robot_visual.z_index
	prior_execution_scale = robot_visual.scale
	if player.global_position.y >= boss.global_position.y - 8.0:
		robot_visual.z_index += 2
	robot_visual.set_physics_process(false)
	robot_visual.current_column = 0
	robot_visual.walk_distance = 0.0
	robot_visual.gait_offset = Vector2.ZERO
	robot_visual.facing_row = posmod(roundi((toward.angle() - PI / 2.0) / (PI / 4.0)), 8)
	robot_visual.target_row = robot_visual.facing_row
	robot_visual._show_frame()
	var socket := disconnect_fx.socket()
	var left_arm: Node2D = robot_visual.arm_nodes[0]
	var right_arm: Node2D = robot_visual.arm_nodes[1]
	freed_arm = left_arm if left_arm.global_position.distance_squared_to(socket) < right_arm.global_position.distance_squared_to(socket) else right_arm
	freed_arm_visible = freed_arm.visible
	freed_arm.hide()


func _frame_unplug(offset: Vector2) -> void:
	shake_base = offset
	if shake_left > 0.0:
		_render_shake()
	else:
		camera.offset = shake_base


func _end_unplug(snap := false) -> void:
	if not executing_unplug:
		return
	executing_unplug = false
	player.controls_enabled = not player.is_dead
	robot_visual.set_physics_process(prior_rig_processing)
	robot_visual.z_index = prior_rig_depth
	robot_visual.scale = prior_execution_scale
	robot_visual.previous_position = player.global_position
	freed_arm.visible = freed_arm_visible
	freed_arm = null
	execution_camera.kill()
	if snap:
		camera.zoom = execution_zoom
		_frame_unplug(execution_offset)
	else:
		execution_camera = create_tween().set_parallel().set_trans(Tween.TRANS_QUAD)
		execution_camera.tween_property(camera, "zoom", execution_zoom, 0.32)
		execution_camera.tween_method(_frame_unplug, shake_base, execution_offset, 0.32)


func _remove_unplug_point() -> void:
	unplug_stands.clear()
	if not is_instance_valid(unplug_point):
		return
	interactables.erase(unplug_point)
	unplug_point.hide()
	unplug_point.queue_free()
	unplug_point = null


func _on_fusion_defeated() -> void:
	if boss_beat:
		return
	boss_beat = true
	boss_resume.clear()
	_set_boss_gate_open(true)
	super._on_enemy_died(&"parallel_cleaner")
	if notify_label.text == C.t_all_enemies_down:
		_display_notification("")
	_show_monologue("辛苦了，小一……你做得很好。", preload("res://assets/audio/voices/deity/a43.wav"), 2.8, null, "神明")


func _place_wreck(at: Vector2, mirrored: bool) -> void:
	disconnect_fx = DISCONNECT.new()
	add_child(disconnect_fx)
	disconnect_fx.global_position = at
	# The neutral chassis frame uses the shared 200 × 148 canvas and foot anchor.
	disconnect_fx.configure(WRECK_TEXTURE, Vector2(100, 122), boss_art_scale, mirrored)


func _on_chassis_landed() -> void:
	boss.finish_shutdown()
	_end_unplug()
	_start_shake(Vector2.DOWN, 4.0, 0.14)


func _on_boss_victory_cue() -> void:
	if player.is_dead or is_level_complete:
		return
	victory_title = VICTORY_TITLE.new()
	victory_title.name = "ParallelDisconnectVictory"
	victory_title.finished.connect(_on_victory_finished)
	add_child(victory_title)


func _on_victory_finished() -> void:
	victory_title = null
	_set_boss_music(false, 1.2)


func _dismiss_victory_title() -> void:
	if is_instance_valid(victory_title):
		victory_title.hide()
		victory_title.audio.stop()
		victory_title.queue_free()
		victory_title = null


func _on_player_died() -> void:
	_clear_monologue()
	if (is_instance_valid(boss_gate) and is_instance_valid(boss) and not boss_beat
			and (_can_begin_fusion_here() or boss.applying_feedback_hit)):
		retry_at_boss_gate = true
	if is_instance_valid(boss) and boss.applying_feedback_hit:
		var attacker := boss
		attacker.holding_fatal_feedback = true
		await get_tree().create_timer(FATAL_HIT_FEEDBACK_TIME, false, true).timeout
		if is_instance_valid(attacker) and boss == attacker and player.is_dead:
			_open_death_menu()
		return
	_open_death_menu()

func _open_death_menu() -> void:
	_remove_boss_health()
	_dismiss_victory_title()
	if executing_unplug:
		_end_unplug(true)
		disconnect_fx.wait_at_socket(boss.body_sprite)
	_set_boss_music(false)
	_clear_shake()
	if is_instance_valid(boss):
		boss.cancel_actions()
		if boss.phase not in [BOSS_ACTOR.Phase.ASSEMBLE, BOSS_ACTOR.Phase.AWAITING_UNPLUG, BOSS_ACTOR.Phase.OFFLINE]:
			boss._switch(BOSS_ACTOR.Phase.RECOVER, 0.0)
		boss.queue_redraw()
	robot_visual.show()
	if retry_at_boss_gate:
		_update_hp_bar()
		game_menus.show_death(true, "重试将回到门外存档点")
	else:
		super._on_player_died()

func _process(delta: float) -> void:
	super._process(delta)
	if abdomen_music.stream_paused and not is_level_complete:
		abdomen_music.stream_paused = false
	if not entry_ready or get_tree().paused or not is_instance_valid(boss):
		return
	if low_health_pending and boss.phase != BOSS_ACTOR.Phase.CLEARANCE and not boss.clearance_pending:
		low_health_pending = false
		_battle_hint("小一……别勉强自己。", preload("res://assets/audio/voices/deity/a51.wav"), true)
	_advance_shake(delta)
	robot_visual.visible = not boss.grab_visual.override_player()
	if executing_unplug:
		robot_visual.global_position += disconnect_fx.body_shift
		robot_visual.scale = prior_execution_scale * Vector2(1.0, disconnect_fx.body_compression)
	if wrecks.is_empty():
		return
	var closing := clampf((1.38 - boss.left) / 0.91, 0.0, 1.0) if boss.phase == BOSS_ACTOR.Phase.ASSEMBLE else 1.0
	for i in range(wrecks.size()):
		var docking := FUSION_POINT + Vector2(-21 if i == 0 else 17, 3)
		wrecks[i].global_position = wreck_starts[i].lerp(docking, smoothstep(0.0, 1.0, closing))
		recovery_lines[i].points = PackedVector2Array([to_local(wrecks[i].global_position), to_local(docking)])
	if closing >= 0.83:
		boss.body_sprite.show()
		_clear_wrecks()

func _on_slammed(at: Vector2) -> void:
	_start_shake(boss.global_position.direction_to(at), SHAKE_AMOUNT, SHAKE_TIME)

func _on_throw_landed(direction: Vector2) -> void:
	_battle_hint("小一！你还好吗？", preload("res://assets/audio/voices/deity/a52.wav"), true)
	_start_shake(direction, 2.0, 0.12)

func _on_clearance_shake(offsets: PackedVector2Array) -> void:
	if offsets.is_empty():
		_clear_shake()
	else:
		_start_shake(Vector2.ZERO, 0.0, offsets.size() / SHAKE_SAMPLE_RATE, offsets)

func _start_shake(direction: Vector2, amount: float, duration: float, offsets := PackedVector2Array()) -> void:
	shake_axis = direction
	shake_left = duration
	shake_duration = duration
	shake_strength = amount
	shake_offsets = offsets
	_render_shake()

func _advance_shake(delta: float) -> void:
	if shake_left <= 0.0:
		return
	shake_left = maxf(0.0, shake_left - delta)
	if shake_left <= 0.00001:
		_clear_shake()
		return
	_render_shake()

func _render_shake() -> void:
	if not shake_offsets.is_empty():
		var index := floori((shake_duration - shake_left) * SHAKE_SAMPLE_RATE + 0.00001)
		camera.offset = shake_base + shake_offsets[mini(index, shake_offsets.size() - 1)]
		return
	var remaining := shake_left / shake_duration
	camera.offset = shake_base + shake_axis * shake_strength * remaining * remaining * cos((1.0 - remaining) * TAU * 1.7)

func _clear_shake() -> void:
	shake_left = 0.0
	shake_offsets = PackedVector2Array()
	if is_instance_valid(camera):
		camera.offset = shake_base

func _exit_tree() -> void:
	_clear_shake()

func _clear_wrecks() -> void:
	for wreck in wrecks:
		wreck.queue_free()
	for cable in recovery_lines:
		cable.queue_free()
	wrecks.clear()
	recovery_lines.clear()
	wreck_starts.clear()

func _retry_level() -> void:
	_close_boss_intro()
	_remove_boss_health()
	_dismiss_victory_title()
	_remove_unplug_point()
	_end_unplug(true)
	if is_instance_valid(execution_camera) and execution_camera.is_running():
		execution_camera.kill()
		camera.zoom = execution_zoom
		_frame_unplug(execution_offset)
	if is_instance_valid(disconnect_fx):
		remove_child(disconnect_fx)
		disconnect_fx.queue_free()
		disconnect_fx = null
	_set_boss_music(false)
	_clear_shake()
	if is_instance_valid(boss):
		boss.cancel_actions()
		remove_child(boss)
		boss.queue_free()
		boss = null
	_clear_wrecks()
	boss_resume.clear()
	boss_beat = false
	for silk in get_tree().get_nodes_in_group("b_cleaner_webs"):
		if is_ancestor_of(silk):
			silk.set_physics_process(false)
			silk.queue_free()
	super._retry_level()
	retry_at_boss_gate = false
	_set_boss_gate_open(true)
	robot_visual.show()
	for cleaner in exit_cleaners:
		cleaner.show()


func _retry_spawn() -> Vector2:
	return boss_retry_point.global_position if retry_at_boss_gate else super._retry_spawn()


func _retry_enemy_state(enemy: Node) -> Dictionary:
	return enemy.get_combat_state() if retry_at_boss_gate and enemy.health <= 0 else super._retry_enemy_state(enemy)
