extends SceneTree

const ROOM := preload("res://scenes/gameplay/abdomen_level.tscn")
const LEVEL := preload("res://scenes/gameplay/abdomen_boss_level.gd")
const BOSS := preload("res://scenes/enemies/parallel_cleaner/boss.gd")
const SAVE := preload("res://scenes/gameplay/journey_save.gd")
const PATH := "user://abdomen-boss-journey-check.json"
const BATTLE_ENTRY := Vector2(855, 533)
const INSIDE_BOSS_DOOR := Vector2(640, 626)
const STEP := 1.0 / 60.0
const TAP := preload("res://tests/manual/b_combat/directional_pulse/tap_probe.gd")

func _initialize() -> void:
	call_deferred("run")


func until(predicate: Callable, frames := 180) -> bool:
	for i in range(frames):
		if predicate.call():
			return true
		await physics_frame
	return predicate.call()


func load_room(data: Dictionary = {}, resume := false) -> LEVEL:
	if not data.is_empty():
		set_meta("journey_session", {"path": PATH, "data": data, "resume_at_checkpoint": resume})
	var level := ROOM.instantiate() as LEVEL
	assert(level != null)
	root.add_child(level)
	current_scene = level
	assert(await until(func(): return level.entry_ready))
	level.game_menus.bind_achievement_journey(PATH)
	level.player.set_physics_process(false)
	for enemy in level.enemies:
		enemy.set_physics_process(false)
	return level


func clear_cleaners(level: LEVEL) -> void:
	for enemy in level.enemies:
		if enemy.is_in_group("cleaners"):
			enemy.apply_damage(enemy.health)


func enter_exit_room(level: LEVEL) -> void:
	level.player.global_position = BATTLE_ENTRY
	level.camera.global_position = BATTLE_ENTRY
	level.camera.reset_smoothing()


func check_boss_door(level: LEVEL, open: bool) -> void:
	assert(level.boss_gate.get_meta("is_open") == open)
	assert(level.boss_gate.get_node("FacilityVisual").open_amount == (1.0 if open else 0.0))
	var outside := level.boss_retry_point.global_position
	var query := PhysicsRayQueryParameters2D.create(INSIDE_BOSS_DOOR, outside, BOSS.WORLD)
	var hit := level.get_world_2d().direct_space_state.intersect_ray(query)
	if open:
		assert(hit.is_empty(), "Open door must allow crossing the threshold")
	else:
		assert(hit.get("collider") == level.boss_gate, "The new door must physically block the threshold")


func check_doorway_attacks(level: LEVEL, boss: BOSS) -> void:
	var exit_door := level.interactables_parent.get_node("Door_p1_door_01") as StaticBody2D
	var original := boss.global_position
	for door in [level.boss_gate, exit_door]:
		var inside := Vector2.UP if door == level.boss_gate else Vector2.DOWN
		var collider := door.get_child(0) as CollisionShape2D
		var half_width := (collider.shape as RectangleShape2D).size.x * 0.5
		for side in [-1.0, 1.0]:
			var entrance: Vector2 = door.global_position + Vector2.RIGHT * (half_width * 0.6 * side)
			level.player.global_position = entrance + inside * 46.0
			var contact := level.player.move_and_collide(-inside * 60.0)
			assert(contact != null and contact.get_collider() == door)
			var feet := level.player.global_position
			assert(not Geometry2D.is_point_in_polygon(level.exit_combat_zone.to_local(feet), level.exit_combat_zone.polygon))
			boss.global_position = feet + inside * 72.0
			level.camera.global_position = feet
			level.camera.reset_smoothing()
			level.camera.force_update_scroll()
			boss.sweep_cooldown = 0.0
			boss.slam_cooldown = 8.0
			boss.web_cooldown = 8.0
			boss._recover(false, 0.1)
			assert(boss._can_see_player(), "The player stopped by the inside face must be a valid target")
			boss.set_physics_process(true)
			assert(await until(func(): return boss.phase == BOSS.Phase.SWEEP, 30))
			assert(boss.action_frame == 0)
			if side > 0.0:
				var before: int = level.player.health
				assert(await until(func(): return level.player.health < before, 75), "The sweep must reach the inside of the closed door")
				level.player.restore_player(feet, level.player.max_health, [&"pulse_gun"])
			boss.set_physics_process(false)
			boss.cancel_actions()
		level.player.global_position = door.global_position - inside * 30.0
		assert(not boss._in_arena(level.player.global_position))
		assert(not boss._line_clear(boss.global_position, level.player.global_position))
	boss.global_position = original
	boss.sweep_cooldown = 0.0
	boss.slam_cooldown = 0.0
	boss.web_cooldown = 0.0
	boss._switch(BOSS.Phase.STALK, 0.0)
	enter_exit_room(level)
	print("BOSS_JOURNEY_DOORWAY_PASS: all four inside positions trigger warnings, both gates allow inside hits, outside stays excluded")


func check_exit_duct(level: LEVEL, boss: BOSS) -> void:
	const ARRIVAL_DUCT := &"duct_arrival"
	const EXIT_DUCT := &"duct_exit"
	var original := boss.global_position
	var preferred_landing: Variant = level._duct_landing(EXIT_DUCT)
	assert(preferred_landing is Vector2)
	boss.global_position = preferred_landing
	await physics_frame
	var safe_landing: Variant = level._duct_landing(EXIT_DUCT)
	assert(safe_landing is Vector2 and safe_landing != preferred_landing)
	level.unlocked_ducts[ARRIVAL_DUCT] = true
	level.unlocked_ducts[EXIT_DUCT] = true
	level.player.global_position = level.ducts[ARRIVAL_DUCT].point.global_position
	level._try_interact()
	assert(paused and level.pending_interaction == ARRIVAL_DUCT)
	level._travel_duct(level.interaction_token, EXIT_DUCT)
	assert(level.player.global_position.is_equal_approx(safe_landing))
	assert(await until(func(): return not paused))
	var hatch = level.ducts[EXIT_DUCT].point
	boss.global_position = hatch.global_position + Vector2(0, -55)
	level.player.global_position = hatch.global_position
	level.camera.global_position = hatch.global_position
	level.camera.reset_smoothing()
	await physics_frame
	boss._lock_at_player()
	boss._resolve_grab()
	assert(boss.held and not level.player.controls_enabled)
	level._try_interact()
	assert(not paused and level.pending_interaction.is_empty())
	boss.cancel_actions()
	boss._switch(BOSS.Phase.STALK, 0.0)
	level._try_interact()
	assert(paused and level.pending_interaction == EXIT_DUCT)
	level.finish_interaction(level.interaction_token, false)
	assert(await until(func(): return not paused))
	boss.global_position = original
	enter_exit_room(level)
	print("BOSS_JOURNEY_DUCT_PASS: solid chassis blocks pipe landing and a held player cannot interact")


func check_close_taps(level: LEVEL, boss: BOSS) -> void:
	var player := level.player
	var gun = player.pulse_gun
	var ticks: Array[int] = []
	var hits: Array[int] = []
	var origins: Array[Vector2] = []
	var contacts: Array[Vector2] = []
	var on_shot := func(at: Vector2):
		ticks.append(Engine.get_physics_frames())
		origins.append(at)
	var on_hit := func(_kind: StringName, at: Vector2, actor: Node2D, damage: int):
		if actor == boss:
			hits.append(damage)
			contacts.append(at)
	gun.shot_fired.connect(on_shot)
	gun.wave_resolved.connect(on_hit)
	var before := boss.health
	for i in 78:
		var target := boss.armor.global_position
		var direction := player.global_position.direction_to(target)
		player.aim_at(target)
		if ticks.size() < 3:
			TAP.click(player, target)
		gun.advance_directional_time(STEP, direction, target)
		if hits.size() == 3 and gun.shot_cooldown_left() <= 0.0:
			break
		await physics_frame
	assert(hits == [1, 1, 1] and boss.health == before - 3)
	assert(ticks.size() == 3 and ticks[1] - ticks[0] == 24 and ticks[2] - ticks[1] == 24)
	var near := player.global_position
	var aim := boss.armor.global_position
	assert(TAP.place_at_edge(player, aim, boss))
	var previous := boss.health
	TAP.click(player, aim)
	assert(await until(func(): return hits.size() == 4, 20))
	assert(hits[-1] == 1 and boss.health == previous - 1)
	var edge_distance := (contacts[-1] - origins[-1]).dot(origins[-1].direction_to(aim))
	assert(edge_distance >= 95.0 and edge_distance <= 101.0)
	player.global_position = near
	for i in 25:
		gun.advance_directional_time(STEP, player.global_position.direction_to(aim), aim)
		await physics_frame
	gun.shot_fired.disconnect(on_shot)
	gun.wave_resolved.disconnect(on_hit)
	print("ABDOMEN_TAP_PASS interval=0.40 close damage=1,1,1 edge=%.2f damage=1" % edge_distance)


func fight_and_save(level: LEVEL) -> Dictionary:
	assert(not level.pulse_learned and not is_instance_valid(level.boss))
	check_boss_door(level, true)
	assert(level._remaining_cleaners() == 4 and level.terminal_gate.collision_layer == 1)
	var shortcut := InputEventKey.new()
	shortcut.physical_keycode = KEY_B
	shortcut.pressed = true
	level._input(shortcut)
	assert(level._remaining_cleaners() == 4 and not is_instance_valid(level.boss))
	level.journey_save_path = PATH
	var confirm := func(_id: StringName, _payload: Dictionary, token: int):
		level.finish_interaction(token, true)
	level.interaction_requested.connect(confirm)
	level._request_story(&"pulse_blueprint")
	assert(await until(func(): return level.item_acquisition.visible, 370))
	assert(level.blueprint_known and paused)
	level.item_acquisition.dismiss()
	level._request_story(&"pulse_workbench")
	assert(level.blueprint_submission.visible and paused)
	level.blueprint_submission._confirm.pressed.emit()
	assert(await until(func(): return level.pulse_learned and not paused, 20))
	level.interaction_requested.disconnect(confirm)
	assert(level.player.pulse_gun_equipped)
	var beacon := level.checkpoint_beacons[SAVE.ABDOMEN_BOSS_CHECKPOINT]
	level.player.global_position = beacon.global_position
	assert(await until(func(): return beacon.activated))
	assert(SAVE.read_save(PATH).abdomen_checkpoint == SAVE.ABDOMEN_BOSS_CHECKPOINT)
	level.exit_cleaners[0].apply_damage(level.exit_cleaners[0].health)
	assert(not is_instance_valid(level.boss))
	clear_cleaners(level)
	assert(level._remaining_cleaners() == 1 and not is_instance_valid(level.boss))
	assert(level.terminal_gate.collision_layer == 1)
	enter_exit_room(level)
	assert(await until(func(): return is_instance_valid(level.boss)))
	var boss := level.boss
	assert(boss.phase == BOSS.Phase.ASSEMBLE)
	assert(level.boss_health_hud == null)
	await physics_frame
	check_boss_door(level, false)
	level.player.global_position = INSIDE_BOSS_DOOR
	var crossing := level.player.move_and_collide(Vector2(0, 80))
	assert(crossing != null and crossing.get_collider() == level.boss_gate)
	enter_exit_room(level)
	assert(not level.notify_label.visible and not level.notify_bg.visible)
	assert(level.monologue._name == "神明" and level.monologue._message.contains("连在一起"))
	assert(await until(func(): return not boss.chassis.disabled, 480))
	assert(level.boss_health_hud.health == BOSS.MAX_HP)
	assert(level.boss_health_hud.max_health == BOSS.MAX_HP and level.boss_health_hud.phase_threshold == BOSS.RAGE_HP)
	boss.set_physics_process(false)
	await check_doorway_attacks(level, boss)
	await check_exit_duct(level, boss)
	await check_close_taps(level, boss)
	boss.apply_damage(boss.health - 12)
	boss._switch(BOSS.Phase.STALK, 0.0)
	for i in range(3):
		await physics_frame
	var player := level.player
	player.apply_web_slow(0.30, 0.60)
	boss._update_ground_silk(STEP)
	assert(is_equal_approx(player.web_movement_factor(), 0.60), "Boss ticks must preserve ordinary cleaner silk.")
	player.web_slow_remaining = 0.0
	player.web_speed_factor = 1.0
	var target := boss.armor.global_position
	var direction := player.global_position.direction_to(target)
	player.aim_at(target)
	var gun = player.pulse_gun
	assert(gun.directional_enabled)
	assert(gun.request_fire(direction))
	for i in range(70):
		await physics_frame
		gun.advance_directional_time(STEP, direction, target)
		if boss.health < 12:
			break
	assert(boss.health == 10 and gun.last_wave_damage == 2,
		"Production pulse must deal two damage at the near fighting position")
	assert(boss.clearance_pending)
	boss.set_physics_process(true)
	assert(await until(func(): return boss.clearance.active))
	assert(await until(func(): return boss.clearance.clock >= 0.42))
	assert(level.boss_health_hud.tactical_prompt == "神明：看地面！快躲进绿色的缺口！")
	assert(not is_instance_valid(level.monologue))
	assert(not boss.leftover_silk.is_empty() and level.terminal_gate.collision_layer == 1)
	assert(level._save_journey() == OK)
	var data := SAVE.read_save(PATH)
	assert(data.snapshot.room.parallel_cleaner.health == 10 and data.snapshot.room.parallel_cleaner.clearance_pending)
	print("BOSS_JOURNEY_FIGHT_PASS: normal route locks terminal, fuses actual pair, production pulse enters clearance, save records active encounter")
	return data


func defeat_player_after_resume(level: LEVEL) -> Dictionary:
	assert(level.player.global_position.is_equal_approx(level.checkpoint_beacons[SAVE.ABDOMEN_BOSS_CHECKPOINT].global_position))
	assert(not is_instance_valid(level.boss) and level.boss_resume.health == 10)
	check_boss_door(level, true)
	enter_exit_room(level)
	assert(await until(func(): return is_instance_valid(level.boss)))
	var boss := level.boss
	assert(boss.health == 10 and boss.clearance_pending and boss.leftover_silk.is_empty())
	assert(await until(func(): return boss.clearance.active))
	check_boss_door(level, false)
	level.player.invulnerability_remaining = 0.0
	assert(boss._apply_feedback_hit(level.player.health))
	assert(await until(func(): return paused, 60))
	assert(level.retry_at_boss_gate and level.game_menus.death_retry_hint == "重试将回到门外存档点")
	assert(not boss.clearance.active and boss.leftover_silk.is_empty() and level.camera.offset == level.shake_base)
	assert(level._save_journey() == OK)
	var saved := SAVE.read_save(PATH)
	assert(saved.snapshot.room.parallel_cleaner.retry_at_entrance)
	return saved


func retry_boss_death(level: LEVEL) -> void:
	assert(paused and level.player.is_dead and level.retry_at_boss_gate)
	var menus = level.game_menus
	assert(await until(func(): return menus.recovery_phase == menus.RecoveryPhase.WAITING))
	menus._request_retry()
	assert(await until(func(): return menus.recovery_phase == menus.RecoveryPhase.IDLE))
	assert(not paused and not is_instance_valid(level.boss))
	assert(level.player.global_position.is_equal_approx(level.boss_retry_point.global_position))
	assert(level.player.health == level.player.max_health and level.player.pulse_gun_equipped)
	assert(level.exit_cleaners[0].health == 0 and level.exit_cleaners[1].health == 0)
	assert(level._remaining_cleaners() == 1 and level.dead_enemies == 3)
	assert(level.terminal_gate.collision_layer == 1)
	await physics_frame
	check_boss_door(level, true)
	print("BOSS_JOURNEY_RETRY_PASS: death retry returns to the Boss checkpoint with the pair already defeated")


func knock_boss_down(level: LEVEL) -> Dictionary:
	assert(level.player.move_and_collide(INSIDE_BOSS_DOOR - level.player.global_position) == null)
	assert(level.player.global_position.is_equal_approx(INSIDE_BOSS_DOOR))
	assert(await until(func(): return is_instance_valid(level.boss)))
	assert(level.boss.health == BOSS.MAX_HP)
	assert(await until(func(): return level.boss.phase != BOSS.Phase.ASSEMBLE, 480))
	check_boss_door(level, false)

	var boss := level.boss
	boss.health = 1
	boss.set_physics_process(false)
	var near_wall := Vector2(984, 512)
	level.player.global_position = Vector2(883, 554)
	assert(boss._chassis_is_clear_at(near_wall))
	boss.global_position = near_wall
	boss.face_right = false
	await physics_frame
	var aim := boss.armor.global_position
	assert(TAP.place_at_edge(level.player, aim, boss))
	# Capture the contact from a real production pulse.
	var hits: Array[Vector2] = []
	level.player.pulse_gun.wave_resolved.connect(func(_kind, at, actor, damage):
		if actor == boss and damage == 1:
			hits.append(at))
	level.player.set_physics_process(true)
	TAP.click(level.player, aim)
	assert(await until(func(): return is_instance_valid(level.unplug_point)))
	assert(level.monologue._name == "神明" and level.monologue._message.contains("供电插头"))
	level.player.set_physics_process(false)
	var fx := level.disconnect_fx
	assert(hits.size() == 1 and fx.to_global(fx.hit_at).is_equal_approx(hits[0]))
	assert(boss.phase == BOSS.Phase.AWAITING_UNPLUG and boss.health == 0)
	assert(level.boss_health_hud.health == 0 and level.boss_health_hud.tactical_prompt.is_empty())
	assert(not level._is_unplug_floor(boss.global_position + Vector2(58, 4)))
	assert(level.unplug_point.global_position.x < boss.global_position.x and fx.socket().x < boss.global_position.x)
	assert(fx.shell.flip_h and fx.fixture.visible and not level.unplug_point.visible)
	assert(not boss.chassis.disabled and boss.armor.collision_layer == 0)
	var player_start := level.player.global_position
	level.player.global_position = level.unplug_point.global_position
	var chassis_contact := level.player.move_and_collide(boss.global_position - level.player.global_position, true)
	assert(chassis_contact != null and chassis_contact.get_collider() == boss)
	level.player.global_position = player_start
	assert(level.player.controls_enabled and Engine.time_scale == 1.0)
	assert(not level.boss_music.playing and level.abdomen_music.volume_db < -60.0)
	await create_timer(0.4).timeout
	assert(not level.boss_health_hud.is_visible() and fx.fixture.visible)
	boss.apply_damage(30)
	level._try_interact()
	assert(not fx.executing and not level.boss_beat and level._remaining_cleaners() == 1)
	check_boss_door(level, false)
	assert(level.terminal_gate.collision_layer == 1)
	assert(level._save_journey() == OK)
	print("BOSS_UNPLUG_WAIT_PASS: real pulse, zero HP, no repeat damage, terminal stays locked")
	return SAVE.read_save(PATH)


func finish_room(level: LEVEL) -> Dictionary:
	assert(await until(func(): return is_instance_valid(level.unplug_point)))
	var fx := level.disconnect_fx
	assert(fx.ready_to_unplug and level.boss.phase == BOSS.Phase.AWAITING_UNPLUG and fx.fixture.visible)
	assert(level.boss_health_hud == null)
	assert(not level.boss_beat and not level.boss_music.playing)
	level.player.global_position = level.boss.global_position + Vector2(-94, 25)
	level._update_interaction()
	level._update_world_prompts()
	assert(level.nearest_interactable == level.unplug_point and level.interact_label.visible)
	assert(level.player.global_position.distance_to(level.unplug_point.global_position) > level.C.interaction_range)
	var enemies_down := level.dead_enemies
	var rig_scale := level.robot_visual.scale
	var use := InputEventAction.new()
	use.action = &"interact"
	use.pressed = true
	level._input(use)
	level._input(use)
	assert(fx.executing and not level.player.controls_enabled)
	assert(fx.approach_offset.length() > level.C.interaction_range)
	assert(is_zero_approx(float(fx.fold.get_shader_parameter("standby_glow"))))
	assert(await until(func(): return fx.execution_time >= 1.42))
	assert(fx.fold.get_shader_parameter("right_drop") < 0.0 and fx.body_compression < 1.0)
	assert(not level.boss_beat and not level.player.controls_enabled)
	assert(is_instance_valid(fx.tension_audio) and fx.tension_audio.playing)
	assert(fx.socket().distance_to(level.player.global_position) > 20.0)
	var during_pull := level._capture_room_snapshot()
	assert(during_pull.room.parallel_cleaner.awaiting_unplug)
	assert(await until(func(): return fx.execution_time >= fx.UNPLUG))
	assert(not is_instance_valid(fx.tension_audio) and not level.boss_beat)
	assert(await until(func(): return level.boss_beat))
	assert(level.monologue._name == "神明" and level.monologue._message.contains("辛苦了"))
	assert(level.player.controls_enabled and Engine.time_scale == 1.0 and level.shake_left > 0)
	assert(level.robot_visual.scale.is_equal_approx(rig_scale))
	assert(level.dead_enemies == enemies_down + 1)
	assert(level.victory_title == null)
	check_boss_door(level, true)
	assert(level._remaining_cleaners() == 0 and level.terminal_gate.collision_layer == 0)
	assert(await until(func(): return not fx.executing))
	assert(fx.shell.visible and fx.fixture.visible and not fx.is_processing() and not level.boss.body_sprite.visible)
	assert(level.boss.chassis.disabled)
	var title := level.victory_title
	assert(is_instance_valid(title) and title.audio.playing and level.player.controls_enabled)
	assert(await until(func(): return title.surface.modulate.a < 0.75))
	assert(title.surface.modulate.a > 0.0 and level.abdomen_music.volume_db < -60.0)
	assert(await until(func(): return level.victory_title == null))
	assert(await until(func(): return level.abdomen_music.volume_db >= -9.0))
	assert(level.terminal.get_node("FacilityVisual").access_open)
	print("BOSS_UNPLUG_FINISH_PASS: restored at socket, one interaction, lands before unlock")
	assert(level._save_journey() == OK)
	var won := SAVE.read_save(PATH)
	level.player.global_position = level._terminal_access_position()
	level._try_interact()
	assert(level.terminal.get_node("FacilityVisual").powered)
	level.player.global_position = level._terminal_access_position()
	level._try_interact()
	assert(paused and level.pending_interaction == level.TERMINAL_REQUEST)
	assert(level.abdomen_voice.visible)
	for page in level.abdomen_voice._page_count():
		level.abdomen_voice._advance()
	assert(await until(func(): return is_instance_valid(level.interaction_sheet._code_input)))
	assert(level.monologue._message.contains("还差后面两位"))
	var code_hint := level.interaction_sheet.panel.find_child("TerminalCodeHint", true, false) as Label
	assert(is_instance_valid(code_hint) and code_hint.is_visible_in_tree())
	assert(code_hint.text.contains("图纸台") and code_hint.text.contains("小制造室"))
	assert(code_hint.text.contains("Esc") and not code_hint.text.contains(level.TERMINAL_CODE))
	level.interaction_sheet._code_input.text = level.TERMINAL_CODE
	level.interaction_sheet._advance_or_finish()
	assert(await until(func(): return not paused and level.terminal_activated, 240))
	var final_door := level.interactables_parent.get_node("Door_p1_door_01") as StaticBody2D
	assert(final_door.collision_layer == 0)
	level.player.global_position = level.final_exit.global_position
	assert(await until(func(): return level.is_level_complete))
	assert(SAVE.read_save(PATH).first_level_cleared)
	var transition: Node
	for child in root.get_children():
		if "destination_path" in child and child.destination_path == SAVE.SPINE:
			transition = child
			break
	assert(is_instance_valid(transition))
	var entry: Dictionary = get_meta("spine_entry")
	assert(entry.path == PATH and entry.health == level.player.health)
	transition.video.stop()
	transition._finish()
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == SAVE.SPINE \
			and current_scene.is_entry_ready() and not paused and not root.has_node("EntryLoading"):
			break
	assert(current_scene != null and current_scene.scene_file_path == SAVE.SPINE
		and current_scene.is_entry_ready() and not paused and not root.has_node("EntryLoading"))
	print("BOSS_JOURNEY_EXIT_PASS: defeating Boss opens terminal, 0417 opens exit, save and real transition reach Spine")
	return won


func dispose_room(level: Node) -> void:
	set_deferred("current_scene", null)
	level.queue_free()
	await process_frame
	await process_frame


func run() -> void:
	SAVE.erase(PATH)
	var level := await load_room()
	var active := await fight_and_save(level)
	if active.is_empty():
		quit(1)
		return
	await dispose_room(level)
	level = await load_room(active, true)
	var dead := await defeat_player_after_resume(level)
	if dead.is_empty():
		quit(1)
		return
	await retry_boss_death(level)
	await dispose_room(level)
	level = await load_room(dead, true)
	await retry_boss_death(level)
	var waiting := await knock_boss_down(level)
	if waiting.is_empty():
		quit(1)
		return
	var at := level.boss.global_position
	await dispose_room(level)
	level = await load_room(waiting, true)
	assert(level.boss.global_position.is_equal_approx(at))
	check_boss_door(level, true)
	assert(level.player.move_and_collide(INSIDE_BOSS_DOOR - level.player.global_position) == null)
	assert(await until(func(): return not level.boss_gate.get_meta("is_open")))
	var won := await finish_room(level)
	if won.is_empty():
		quit(1)
		return
	await dispose_room(current_scene)
	level = await load_room(won, true)
	assert(level.boss_beat and level._remaining_cleaners() == 0 and level.terminal_gate.collision_layer == 0)
	check_boss_door(level, true)
	assert(is_instance_valid(level.disconnect_fx) and not level.disconnect_fx.is_processing())
	assert(level.disconnect_fx.global_position == SAVE.SNAPSHOT.vector(won.snapshot.room.parallel_cleaner.wreck_position))
	await dispose_room(level)
	won.snapshot.room.erase("parallel_cleaner")
	level = await load_room(won, true)
	assert(level.boss_beat and not is_instance_valid(level.boss) and level.terminal_gate.collision_layer == 0)
	print("BOSS_JOURNEY_SAVE_COMPAT_PASS: defeated Boss stays cleared, older unlocked saves keep their terminal access")
	await dispose_room(level)
	SAVE.erase(PATH)
	print("BOSS_JOURNEY_PASS")
	quit()
