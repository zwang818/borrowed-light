extends "res://scenes/gameplay/abdomen_boss_level.gd"

const TEST_PULSE := preload("res://tests/manual/b_combat/parallel_cleaner/test_pulse.gd")
const PULSE_SCENE := preload("res://scenes/weapons/muzzle_pulse_gun.tscn")
const PLAYTEST_ENTRY := Vector2(640, 679)
var legacy_ray_diagnostics := false
var prototype_ready := false
var pulse_trace: Node2D
var pulse_trace_start := Vector2.ZERO
var pulse_trace_end := Vector2.ZERO
var pulse_trace_kind: StringName


func _configure_player() -> void:
	if not legacy_ray_diagnostics:
		await super._configure_player()
		player.equip_revised_weapons(self)
		pulse_trace = Node2D.new()
		pulse_trace.z_index = 9
		pulse_trace.draw.connect(_draw_pulse_trace)
		add_child(pulse_trace)
		player.pulse_gun.shot_fired.connect(func(at: Vector2):
			pulse_trace_start = at
			pulse_trace_kind = &""
			pulse_trace.queue_redraw())
		player.pulse_gun.wave_resolved.connect(func(kind: StringName, at: Vector2, _actor: Node2D, _damage: int):
			pulse_trace_end = at
			pulse_trace_kind = kind
			pulse_trace.queue_redraw())
		return
	var parent: Node = player.pulse_gun.get_parent()
	var prior: Node = player.pulse_gun
	parent.remove_child(prior)
	prior.free()
	var gun := PULSE_SCENE.instantiate()
	gun.set_script(TEST_PULSE)
	gun.name = "PulseGun"
	gun.muzzle_owner = player
	player.pulse_gun = gun
	parent.add_child(gun)
	await super._configure_player()

func _ready() -> void:
	await super._ready()
	game_menus.bind_achievement_journey("parallel_cleaner_playtest")
	notify_bg.offset_top = 74
	notify_bg.offset_bottom = 120
	notify_label.add_theme_font_size_override("font_size", 19)
	blueprint_known = true
	pulse_learned = true
	player.learn_pulse()
	player.global_position = PLAYTEST_ENTRY
	camera.global_position = PLAYTEST_ENTRY
	camera.reset_smoothing()
	current_objective = Objective.KILL_ENEMIES
	for cleaner in enemies:
		if cleaner.is_in_group("cleaners") and not cleaner is EXIT_CLEANER:
			cleaner.apply_damage(cleaner.max_health)
			enemy_baselines[cleaner.entity_id] = cleaner.get_combat_state()
			cleaner.hide()
	prototype_ready = true
	_show_notification("出口战试玩 · 左臂脉冲已装配 · B 合体 · R 重试", 4.6)

func _input(event: InputEvent) -> void:
	if prototype_ready and event is InputEventKey and event.pressed and not event.echo and not get_tree().paused:
		if event.physical_keycode in [KEY_O, KEY_F8]:
			set_combat_debug(not combat_debug)
			_show_notification("Boss 碰撞 / 射线诊断：" + ("开" if combat_debug else "关"), 1.6)
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode == KEY_R:
			_retry_level()
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode == KEY_B and not is_instance_valid(boss) and not boss_beat:
			for cleaner in exit_cleaners:
				if cleaner.health > 0:
					cleaner.apply_damage(cleaner.max_health)
			get_viewport().set_input_as_handled()
			return
	super._input(event)

func set_combat_debug(active: bool) -> void:
	combat_debug = active
	if legacy_ray_diagnostics:
		player.pulse_gun.trace_debug = active
	else:
		pulse_trace.queue_redraw()
	if is_instance_valid(boss):
		boss.combat_debug = active
		boss.debug_shapes.queue_redraw()

func _draw_pulse_trace() -> void:
	if combat_debug and not pulse_trace_kind.is_empty():
		var end := pulse_trace.to_local(pulse_trace_end)
		pulse_trace.draw_dashed_line(pulse_trace.to_local(pulse_trace_start), end, Color.CHARTREUSE, 1.0, 5.0)
		pulse_trace.draw_circle(end, 5.0, Color.YELLOW if pulse_trace_kind != &"end" else Color.AQUAMARINE, false, 1.5)

func _can_begin_fusion_here() -> bool:
	return prototype_ready


func _retry_level() -> void:
	is_level_complete = false
	super._retry_level()
	pulse_trace_kind = &""
	if is_instance_valid(pulse_trace):
		pulse_trace.queue_redraw()
	robot_visual.show()
	dead_enemies = 0
	for enemy in enemies:
		enemy.visible = enemy.health > 0
		if enemy.health <= 0:
			dead_enemies += 1
	player.global_position = PLAYTEST_ENTRY
	camera.global_position = PLAYTEST_ENTRY
	camera.reset_smoothing()

func _show_level_complete() -> void:
	is_level_complete = true
	player.controls_enabled = false
	player.pulse_gun.cancel()
	_show_notification("并联清扫者试玩通关 · R 重试", 9.0)
