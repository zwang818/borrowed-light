extends Node2D
## Standalone left-chest fixture. The panel owns real time, the deck uses world time.
const PANEL := "res://power_calibrator/calibrator.tscn"
const MEMORY := preload("res://power_calibrator/breaker_memory.gd")
const CLOCK := preload("res://scenes/levels/thorax/timed_lighting.gd")
const VISUAL := preload("res://scenes/weapons/thermal_module/thermal_actor_visual.gd")
const SPAWN := Vector2(505,990)
const VIEW := Vector2(640,360)
const SFX := {
	&"unlatch": [preload("res://assets/audio/mechanicals/03_bulkhead_unlock.wav"), 1.36, -14.0],
	&"slide": [preload("res://assets/audio/mechanicals/07_duct_slide.wav"), 1.43, -16.0],
	&"stop": [preload("res://assets/audio/mechanicals/08_duct_latch.wav"), 0.88, -13.0],
	&"slot_live": [preload("res://assets/audio/mechanicals/06_terminal_power.wav"), 1.40, -20.0],
	&"clamp": [preload("res://assets/audio/mechanicals/08_duct_latch.wav"), 1.21, -9.0],
	&"lamp_on": [preload("res://assets/audio/mechanicals/01_connector_seat.wav"), 1.48, -14.0],
	&"miss": [preload("res://assets/audio/mechanicals/scatter_dry_fire.wav"), 0.86, -9.0],
	&"sparks": [preload("res://assets/audio/mechanicals/disconnect_contact.wav"), 1.31, -11.0],
	&"relay": [preload("res://assets/audio/mechanicals/01_connector_seat.wav"), 1.12, -14.0],
	&"fill": [preload("res://assets/audio/mechanicals/06_terminal_power.wav"), 0.88, -11.0],
	&"release": [preload("res://assets/audio/mechanicals/02_gripper_extend.wav"), 1.30, -15.0],
	&"power_on": [preload("res://assets/audio/mechanicals/02_shell_hit.wav"), 0.72, -5.0],
	&"settle": [preload("res://assets/audio/mechanicals/10_arm_assembly_complete.wav"), 1.10, -14.0],
	&"shut": [preload("res://assets/audio/mechanicals/08_duct_latch.wav"), 1.0, -12.0]
}
@onready var map = $Map
@onready var lighting = $Map/Lighting
@onready var breaker = $Map/Markers/LeftNearSwitch
@onready var player = $Player
@onready var cleaner = $Cleaner
@onready var bus = $Bus
@onready var pipe = $Pipe
@onready var hint: Label = $HUD/Dock/Plate/Help

var panel
var entry_ready := false
var progress_file := "user://power_calibrator_playtest.cfg"
var unlocked := false
var powered := false
var light_age := 0.0
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _locks := 0


func _ready() -> void:
	# Keep only the local P shortcut and UI sounds alive through the hold.
	for child in get_children():
		child.process_mode = Node.PROCESS_MODE_PAUSABLE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_fit_view()
	get_viewport().size_changed.connect(_fit_view)
	for marker in map.get_node("Markers").get_children():
		marker.show_guide = false
	for i in 8:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
	# The player's real chest rig stays occupied at the breaker. No player input leaks through.
	player.controls_enabled = false
	player.facing.get_node("Body").hide()
	player.facing.get_node("DirectionIndicator").hide()
	var actor := VISUAL.new()
	actor.name = "XiaoyiCombatVisual"
	actor.display_height = 60.0
	actor.enhanced_gait = true
	actor.relaxed_walk_arms = true
	actor.dynamic_walk_preview = true
	player.facing.add_child(actor)
	while not actor.preparation_complete:
		await get_tree().process_frame
	bus.configure(self, cleaner, $Player/PersonalLight.texture)
	cleaner.attack_contact.connect(_on_contact)
	cleaner.encounter_state_changed.connect(_on_actor_state)
	player.died.connect(_on_failure)
	panel = _make_panel()
	add_child(panel)
	panel.allow_emergency_release = true
	panel.enable_interaction_time()
	panel.attempted.connect(func(i, ok):
		if ok: _locks = i + 1)
	panel.powered.connect(_commit_power)
	panel.closed.connect(_on_closed)
	panel.cue.connect(_on_cue)
	unlocked = MEMORY.unlocked(progress_file, breaker.object_id)
	lighting.register_timed_switch(breaker.object_id)
	lighting.switch_timing_changed.connect(_on_timing_changed)
	reset_playtest()
	entry_ready = true


func _make_panel() -> CanvasLayer:
	return load(PANEL).instantiate()


func _fit_view() -> void:
	var size := get_viewport_rect().size
	var zoom := minf(size.x / VIEW.x, size.y / VIEW.y)
	$Camera.zoom = Vector2.ONE * zoom
	hint.add_theme_font_size_override("font_size", maxi(11, roundi(11 * zoom)))
	$HUD/Dock.offset_top = -42.0 * zoom
	$HUD/Dock.offset_bottom = -7.0 * zoom


func reset_playtest() -> void:
	for voice in _voices:
		voice.stop()
	panel.reset_panel()
	_locks = 0
	powered = false
	light_age = 0.0
	lighting.reset_lighting()
	bus.reset()
	player.restore_player(SPAWN, player.max_health, [])
	player.controls_enabled = false
	player.aim_at(breaker.global_position)
	cleaner.configure(player, pipe.global_position, Rect2(430,930,640,210), map.get_node("Floors/Deck"))
	cleaner.configure_patrol(pipe.global_position + Vector2.LEFT * 54.0)
	cleaner.set_zone_lit(false)
	cleaner.stalk_speed = 59.7
	cleaner.retreat_speed = 292.0
	cleaner.activation_distance = 473.0
	pipe.set_warning(false)
	_refresh_hint()


func _physics_process(delta: float) -> void:
	if not entry_ready or get_tree().paused:
		return
	if powered:
		light_age += delta
	if not player.is_dead and not panel.is_open() and not lighting.can_pull_switch(breaker.object_id):
		_refresh_hint()
	var alpha := smoothstep(0.0,0.27,light_age)
	$Player/PersonalLight.energy = lerpf(1.04, 0.45, alpha)
	$Cleaner/BodySprite.material.set_shader_parameter("exposure",alpha)


func _unhandled_key_input(event: InputEvent) -> void:
	if not entry_ready or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_E:
			if not player.is_dead and not panel.is_open() and lighting.can_pull_switch(breaker.object_id) and lighting.switch_near(player.global_position) == breaker:
				if unlocked:
					if _commit_power():
						_on_cue(&"power_on", -1)
				elif panel.open_panel(_locks):
					cleaner.activation_distance = 473.0
					_refresh_hint()
		KEY_P:
			if event.shift_pressed:
				unlocked = false
				MEMORY.store(progress_file, breaker.object_id, false)
			reset_playtest()
		_:
			return
	get_viewport().set_input_as_handled()


func _on_actor_state(state: StringName) -> void:
	pipe.set_warning(state == &"emerging" or state == &"entering_pipe")
	if state == &"retreat":
		print("CALIBRATOR_RETREAT seconds_lit=", snappedf(light_age,0.001))
	if powered and state == &"waiting":
		_refresh_hint()


func _on_contact(_point: Vector2) -> void:
	if not powered and not player.is_dead:
		player.apply_night_cleaner_hit()


func _on_failure() -> void:
	for voice in _voices:
		voice.stop()
	panel.reset_panel()
	_refresh_hint()


func _commit_power() -> bool:
	if powered or player.is_dead or lighting.switch_near(player.global_position) != breaker:
		return false
	if not lighting.pull_switch(player.global_position):
		return false
	# Store the unlock only after the real breaker accepted the first F17.
	if not unlocked:
		unlocked = true
		MEMORY.store(progress_file, breaker.object_id, true)
	powered = true
	light_age = 0.0
	bus.energize()
	cleaner.activation_distance = 473.0
	# The ordinary patrol's built-in LIGHT_RESISTANCE delays retreat by one second.
	cleaner.set_zone_lit(true)
	player.aim_at(cleaner.global_position)
	_refresh_hint()
	print("CALIBRATOR_POWER_ON frame=", Engine.get_physics_frames())
	return true


func _on_timing_changed(id: StringName, phase: int) -> void:
	if id != StringName(breaker.object_id):
		return
	if phase in [CLOCK.Phase.COOLDOWN, CLOCK.Phase.READY] and powered:
		powered = false
		light_age = 0.0
		bus.reset()
		cleaner.set_zone_lit(false)
		player.aim_at(breaker.global_position)
	_refresh_hint()


func _on_closed(_success: bool) -> void:
	_refresh_hint()


func _on_cue(event: StringName, reel: int) -> void:
	if DisplayServer.get_name() == "headless" and not OS.get_cmdline_args().has("--write-movie"):
		return
	if not SFX.has(event):
		return
	var data: Array = SFX[event]
	var channel := _voices[_next_voice]
	_next_voice = (_next_voice+1) % _voices.size()
	channel.stop()
	channel.stream = data[0]
	channel.pitch_scale = data[1] + maxf(0, reel) * 0.08
	channel.volume_db = data[2]
	channel.play()


func _refresh_hint() -> void:
	if player.is_dead:
		hint.text = "小一停机     P  重试"
	elif powered or not lighting.can_pull_switch(breaker.object_id):
		var id := StringName(breaker.object_id)
		var seconds := ceili(lighting.timed_clock.seconds_remaining(id))
		if lighting.is_switch_on(id):
			hint.text = "左胸照明  %d 秒     P  重试" % seconds
		else:
			hint.text = "电闸冷却  %d 秒" % seconds
	elif panel.is_open():
		hint.text = "空格 / 左键  扣合      Esc  收回"
	elif unlocked:
		hint.text = "E  直接开启照明     Shift + P  重新校准"
	else:
		hint.text = "E  打开脊液供电校准器      P  重试"
