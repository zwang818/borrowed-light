extends SceneTree
## Exercises the Valve2 encounter through the shipped Spine scene and a disposable journey.

const LEVEL := preload("res://scenes/gameplay/spine_level.tscn")
const FLOW := preload("res://scenes/gameplay/spine_flow_state.gd")
const SAVE := preload("res://scenes/gameplay/journey_save.gd")
const SENTRY := preload("res://scenes/enemies/sentry/sentry.gd")
const TITLE_SCENE := "res://scenes/main.tscn"
const SENTRY_IDS := [&"p2_sentry_02", &"p2_sentry_03", &"p2_sentry_04", &"p2_sentry_05", &"p2_sentry_06"]
const MOVE_ACTIONS := [&"move_right", &"move_left", &"move_down", &"move_up"]
const FORM_NAMES := [&"sweep", &"lock", &"charge"]
const BODY_FLOORS := [20, 10, 0]
const SCENE_LOAD_TIMEOUT_MS := 120_000
const CHASE_VALVE_HEALTH := 2

var save_path := "user://test_spine_hauler_second_%d.json" % OS.get_process_id()
var story
var hero
var encounter
var barrage


func _initialize() -> void:
	run.call_deferred()


func expect(condition: bool, message: String) -> bool:
	if not condition:
		printerr("SPINE_HAULER_SECOND_FAIL ", message)
		SAVE.erase(save_path)
		quit(1)
	return condition


func until(condition: Callable, ticks: int) -> bool:
	for tick in ticks:
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func load_spine(data: Dictionary) -> bool:
	set_meta("journey_session", {"path": save_path, "data": data})
	story = LEVEL.instantiate()
	if not expect(story.has_method("hero"), "Formal Spine controller could not load"):
		story.free()
		return false
	root.add_child(story)
	current_scene = story
	if not expect(await until(func(): return story.story_ready, 450), "Formal Spine entry did not finish"):
		return false
	hero = story.hero()
	encounter = story.hauler_second
	if not expect(is_instance_valid(encounter), "Formal Spine has no second Hauler encounter"):
		return false
	barrage = encounter.barrage
	return expect(story.save_path == save_path and not story.isolate_progress,
		"The encounter must retain the formal journey owner")


func stand(at: Vector2) -> void:
	hero.global_position = at
	hero.velocity = Vector2.ZERO


func key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event, true)


func check_unassembled_approach() -> bool:
	var line: Marker2D = encounter.combat.near_line
	var along := line.global_transform.x.normalized()
	stand(line.to_global(Vector2(-60.0, 0.0)))
	await physics_frame
	if not expect(not story.transmission.visible,
			"The assembly hint must wait until the player touches the red line"):
		return false
	Input.action_press(MOVE_ACTIONS[0], along.x)
	Input.action_press(MOVE_ACTIONS[3], -along.y)
	for tick in 50:
		await physics_frame
	for action in MOVE_ACTIONS:
		Input.action_release(action)
	var at := line.to_local(hero.global_position)
	if not expect(hero.controls_enabled and not encounter.story_active and at.x < 0.0 and at.x > -20.0
			and hero.is_on_wall(), "Owning the blueprint without assembling it must leave a physical barrier at the red line"):
		return false
	await process_frame
	if not expect(story.transmission.visible and story.transmission._message == story.SCATTER_GATE_HINT and not paused,
			"Contact with the red line must show the assembly hint without pausing"):
		return false
	stand(line.to_global(Vector2(-60.0, 0.0)))
	var hint_ticks := ceili(story.transmission_left * Engine.physics_ticks_per_second) + 5
	if not expect(await until(func(): return not story.transmission.visible, hint_ticks),
			"The assembly hint must clear after the player leaves the red line"):
		return false
	# Recreate a journey saved beyond the red line before it had a barrier.
	stand(line.to_global(Vector2(65.0, 0.0)))
	if not expect(story._save_progress(false), "Could not save the legacy approach position"):
		return false
	var saved := SAVE.read_save(save_path)
	story.queue_free()
	await process_frame
	if not await load_spine(saved):
		return false
	var approach: Node2D = story.checkpoint_beacons[FLOW.BLUEPRINT_CHECKPOINT]
	return expect(hero.global_position.distance_to(approach.global_position) < 1.0
		and story.state.scatter_blueprint and not story.state.assembled and not encounter.story_active,
		"Continuing without the arm must move an old save past the line to the blueprint checkpoint")


func enter_encounter() -> bool:
	var marker: Marker2D = encounter.get_node("Second/Spawn")
	var along: Vector2 = encounter.second.global_transform.x.normalized()
	var camera: Camera2D = story.get_node("Camera2D")
	stand(story.checkpoint_beacons[FLOW.BLUEPRINT_CHECKPOINT].global_position + along * 30.0)
	if not expect(await until(func(): return story.transmission.visible and story.transmission._message == story.DECK_GUIDE[0], 360)
			and not encounter.story_active, "Warn about towers at the checkpoint before combat"):
		return false
	stand(marker.global_position - along * 120.0)
	await physics_frame
	await physics_frame
	if not expect(hero.controls_enabled and not encounter.story_active and not story.exit_gate.is_open,
			"Before the approach, the room must stay playable and the exit locked"):
		return false
	Input.action_press(MOVE_ACTIONS[0], along.x)
	Input.action_press(MOVE_ACTIONS[3], -along.y)
	var transition_ticks := ceili(encounter.STORY_CAMERA_BLEND_SECONDS * Engine.physics_ticks_per_second) + 1
	var kept_moving := true
	var camera_moved_smoothly := true
	for tick in 120 + transition_ticks:
		var previous_feet: Vector2 = hero.global_position
		var previous_center := camera.get_screen_center_position()
		await physics_frame
		if not encounter.story_active:
			continue
		var camera_motion := camera.get_screen_center_position() - previous_center
		camera_moved_smoothly = camera_moved_smoothly and camera_motion.dot(along) >= -0.5
		kept_moving = kept_moving and hero.controls_enabled and not paused \
			and (hero.global_position - previous_feet).dot(along) > 1.0
		transition_ticks -= 1
		if transition_ticks == 0:
			break
	for action in MOVE_ACTIONS:
		Input.action_release(action)
	if not expect(transition_ticks == 0 and encounter.stage == encounter.Stage.SENTRIES,
			"Walking up the formal deck did not start the sentry encounter"):
		return false
	if not expect(story._current_goal() == "继续探索脊柱区域", "Sentries must not reveal the boss objective"):
		return false
	if not expect(camera_moved_smoothly and kept_moving,
			"The camera must follow without jumping backward while the player walks across the boundary"):
		return false
	await process_frame
	if not expect(not encounter.panel.visible and not story.status_notice.visible and story.transmission.visible,
			"The framed briefing continues across the deck boundary without a sentry counter"):
		return false
	return expect(encounter.map == story.map and encounter.hero == hero
		and hero.health == 2 and hero.pressure == 2 and hero.selected_mode == hero.AttackMode.SCATTER,
		"Encounter entry must use the actual map and keep the story player's health, pressure and selected arm")


func deck_sentries() -> Dictionary:
	var sentries := {}
	for node in get_nodes_in_group(&"combat_enemies"):
		if node is SENTRY and node.entity_id in SENTRY_IDS and not node.is_queued_for_deletion():
			if sentries.has(node.entity_id):
				expect(false, "Duplicate formal sentry %s" % node.entity_id)
				return {}
			sentries[node.entity_id] = node
	return sentries


func take_shelter() -> bool:
	# Use positions on the actual floor behind one of the attackable valves.
	for index in encounter.chase_valves.size():
		var center: Vector2 = encounter.chase_valve_center(index)
		var away: Vector2 = encounter.intake.direction_to(center)
		for distance: float in [64.0, 80.0, 100.0]:
			var foot := center + away * distance
			if encounter.combat.body_fits(foot, encounter.combat.player_radius + 1.0) and encounter._cover_blocks(encounter.intake, foot):
				var offset: Vector2 = hero.get_node("CollisionShape2D").global_position - hero.global_position
				stand(foot - offset)
				return true
	return expect(false, "No live Valve2 cover offered a walkable spot during suction")


func wait_for_arrival_line(speaker: String, message: String) -> bool:
	var panel = story.transmission
	return expect(await until(func(): return panel.visible and panel._name == speaker and panel._message == message, 900)
		and not story.status_notice.visible and not story.boss_intro.visible and not encounter.barrage_health_bar.visible,
		"Expected only the arrival dialogue: " + message)


func clear_sentries_and_watch_entry() -> bool:
	var sentries := deck_sentries()
	if not expect(sentries.size() == SENTRY_IDS.size() and encounter.live_ids.size() == SENTRY_IDS.size(),
			"The encounter must own five live upper-deck sentries"):
		return false
	for index in [1, 2]:
		var ticks := ceili(story.DECK_VOICES[index - 1].get_length() * Engine.physics_ticks_per_second) + 15
		if not expect(await until(func(): return story.transmission._message == story.DECK_GUIDE[index], ticks)
				and story.transmission.visible and story.transmission._name == "神明"
				and not story.status_notice.visible and hero.controls_enabled, "Deck advice plays in order during combat"):
			return false
	var last_ticks := ceili(story.DECK_VOICES[2].get_length() * Engine.physics_ticks_per_second) + 15
	if not expect(await until(func(): return not story.transmission.visible, last_ticks), "The deck briefing ends"):
		return false
	hero.pressure = 0
	await process_frame
	await process_frame
	if not expect(not story.transmission.visible and not story.boss_intro.visible, "Empty ammo must not repeat the briefing"):
		return false
	var offset: Vector2 = hero.get_node("CollisionShape2D").global_position - hero.global_position
	stand(encounter.scatter_stations[1].global_position - offset)
	if not expect(await until(func(): return story.status_label.text.begins_with("补压 "), 24)
			and not story.transmission.visible, "Deck refill progress must replace the guide"):
		return false
	if not expect(await until(func(): return hero.pressure == encounter.starting_pressure, 120),
			"The deck station should refill the empty arm"):
		return false
	for id in SENTRY_IDS:
		var sentry = sentries[id]
		if not expect(sentry.target == hero and encounter.live_ids.has(id), "Sentry %s is outside the formal encounter" % id):
			return false
		sentry.apply_damage(sentry.health)
	if not expect(encounter.stage == encounter.Stage.SUCTION and encounter.live_ids.is_empty()
			and encounter.wrecks.size() == 5 and encounter.sentry_wreck_intake.remaining_count() == 35,
			"The fifth sentry did not start suction with all 35 pieces of debris"):
		return false
	if not expect(story._current_goal() == "继续探索脊柱区域", "Keep exploring during suction"):
		return false
	if not take_shelter():
		return false
	if not await wait_for_arrival_line("小一", "嗯？甲板下面有什么声音……"):
		return false
	if not await wait_for_arrival_line("神明", "小一，快躲到阀体后面！别被吸进去！"):
		return false
	if not expect(await until(func(): return encounter.stage == encounter.Stage.CLIMB, 590),
			"Hiding behind a valve did not let the player survive suction"):
		return false
	if not expect(encounter.sentry_wreck_intake.remaining_count() == 0 and not encounter.barrage_health_bar.visible,
			"Entry must consume the sentry wrecks before showing Boss health"):
		return false
	if not await wait_for_arrival_line("小一", "诶？是之前那个大家伙！"):
		return false
	if not await wait_for_arrival_line("神明", "小心，它这次的样子有些不对劲。"):
		return false
	if not await wait_for_arrival_line("小一", "嗯！我会小心的！"):
		return false
	if not expect(await until(assembled, 2100), "The health bar should follow the reply"):
		return false
	await process_frame
	await process_frame
	return expect(not story.transmission.visible and encounter.chase_health_hud.tactical_prompt == story.RADIO.BARRAGE
		and barrage.health == 30 and barrage.maximum_health == 30
		and story._current_goal() == "击败回流清运机"
		and barrage.pattern == &"sweep" and hero.controls_enabled and not story.exit_gate.is_open
		and chase_valves_restored()
		and encounter.chase_health_hud.get_parent() is CanvasLayer and hud_progress(30, 0, -1),
		"The full climb and docking must start the three-form fight with 30 HP, four intact 2 HP valves and the exit locked")


func assembled() -> bool:
	return encounter.story_active and encounter.stage == encounter.Stage.COMBAT and encounter.barrage_health_bar.visible


func hud_progress(body: int, broken_cores: int, flashing_core: int) -> bool:
	var hud = encounter.chase_health_hud
	return hud.visible and hud.health == body and hud.completed_cores == broken_cores and hud.open_core == flashing_core


func break_first_valve() -> bool:
	var damage_steps: Array[int] = []
	var count_hit := func(index: int, remaining: int, _at: Vector2):
		if index == 0:
			damage_steps.append(remaining)
	encounter.chase_valve_hit.connect(count_hit)
	stand(encounter.get_node("Second/Spawn").global_position)
	hero.invulnerability_remaining = 90.0
	var locked_on_valve := await until(func(): return barrage.demolishing and barrage.state == &"head_warning", 900)
	await process_frame
	await process_frame
	if not expect(locked_on_valve and encounter.chase_health_hud.visible
			and encounter.chase_health_hud.tactical_prompt in ["", story.RADIO.BARRAGE]
			and not story.status_notice.visible, "The valve warning does not add a retreat call"):
		return false
	var fired_at_valve := await until(func(): return barrage.demolishing and barrage.state == &"head_attack", 120)
	await process_frame
	await process_frame
	if not expect(fired_at_valve and encounter.chase_health_hud.tactical_prompt in ["", story.RADIO.BARRAGE],
			"The launch does not add a retreat call"):
		return false
	if not expect(await until(func(): return barrage.state == &"advance_warning", 2700)
			and await check_caption(story.RADIO.RETREAT[0]), "The first advance warns the player before movement"):
		return false
	var advanced := await until(func(): return barrage.chase_segment == 1 and barrage.state == &"rest", 2700)
	encounter.chase_valve_hit.disconnect(count_hit)
	if not await check_caption(""):
		return false
	return expect(advanced and damage_steps == [1, 0] and encounter.chase_valve_health(0) == 0
		and not encounter.cover_is_live(encounter.chase_valves[0]) and not hero.is_dead,
		"Two real fireball impacts must break the first live valve and advance the row once; got %s" % [damage_steps])


func checkpoint_restored() -> bool:
	if not assembled() or paused or hero.is_dead or not hero.controls_enabled or not encounter.live_ids.is_empty() \
			or barrage.health != 30 or not hud_progress(30, 0, -1) or story.state.hauler_second_cleared:
		return false
	if hero.pressure != story.state.capacity or story.state.ammo != story.state.capacity:
		return false
	return chase_valves_restored() and hero.global_position.distance_to(encounter.story_checkpoint_spawn()) < 2.0


func chase_valves_restored() -> bool:
	if encounter.chase_valves.size() != 4:
		return false
	for index in encounter.chase_valves.size():
		if encounter.chase_valve_health(index) != CHASE_VALVE_HEALTH or not encounter.cover_is_live(encounter.chase_valves[index]):
			return false
	return true


func check_retries() -> bool:
	hero.pressure = 0
	hero.pressure_changed.emit(0)
	key(KEY_P)
	await physics_frame
	if not expect(barrage.chase_segment == 1 and encounter.chase_valve_health(0) == 0,
			"P must leave the live formal encounter and the broken valve in place"):
		return false
	hero.invulnerability_remaining = 0.0
	hero.apply_damage(hero.health)
	var menus = story.menus
	if not expect(hero.is_dead and paused and menus.death_at_checkpoint,
			"Boss death must open the formal checkpoint-retry menu"):
		return false
	if not expect(await until(func(): return menus.recovery_phase == menus.RecoveryPhase.WAITING, 150),
			"The formal death menu did not finish opening"):
		return false
	var retry_button: Button
	for button: Button in menus.find_children("*", "Button", true, false):
		if button.text == "重试":
			retry_button = button
			break
	if not expect(is_instance_valid(retry_button) and retry_button.shortcut == null
			and not menus.death_retry_hint.contains("P"), "The formal death menu must offer retry without the P shortcut"):
		return false
	key(KEY_P)
	await process_frame
	if not expect(hero.is_dead and paused and menus.recovery_phase == menus.RecoveryPhase.WAITING,
			"P must leave the formal death menu open"):
		return false
	retry_button.pressed.emit()
	return expect(await until(checkpoint_restored, 120),
		"Formal menu retry must resume with the Boss mounted and all four valves intact at 2 HP")


func wait_for_scene(path: String) -> bool:
	var deadline := Time.get_ticks_msec() + SCENE_LOAD_TIMEOUT_MS
	var loading: Node
	while Time.get_ticks_msec() < deadline:
		await process_frame
		loading = root.get_node_or_null("EntryLoading")
		if loading != null and loading.get("failed") == true:
			printerr("Scene loader reported failure for ", path)
			return false
		if current_scene != null and current_scene.scene_file_path == path and loading == null:
			return true
	var active_path := current_scene.scene_file_path if current_scene != null else "<none>"
	var progress: Variant = loading.get("display_progress") if is_instance_valid(loading) else "<no loader>"
	printerr("Timed out waiting for ", path, " while at ", active_path, " with loading progress ", progress)
	return false


func continue_interrupted_fight() -> bool:
	story.menus.title_requested.emit()
	if not expect(await wait_for_scene(TITLE_SCENE), "Boss arena could not return to the actual title screen"):
		return false
	var saved := SAVE.read_save(save_path)
	if not expect(saved.get("snapshot", {}).get("room", {}).get("story_runtime", {}).get("hauler_second_combat") == true,
			"Returning to title did not save the assembled fight checkpoint"):
		return false
	var title = current_scene
	title.game_save_path = save_path
	title._continue_journey()
	if not expect(await wait_for_scene(SAVE.SPINE) and current_scene.story_ready,
			"Title Continue failed to load the encounter's actual saved Spine room"):
		return false
	story = current_scene
	hero = story.hero()
	encounter = story.hauler_second
	barrage = encounter.barrage
	return expect(checkpoint_restored() and not story.exit_gate.is_open,
		"Continuing an interrupted fight must resume against the assembled Boss with all four valves at 2 HP")


func check_scatter_hit() -> bool:
	var bank := floori(barrage.bank_points.size() * 0.5)
	var target: Vector2 = barrage.bank_points[bank]
	var forward: Vector2 = encounter.second.global_transform.x.normalized()
	var foot: Vector2 = target - forward * 65.0
	var foot_offset: Vector2 = hero.get_node("CollisionShape2D").global_position - hero.global_position
	if not expect(barrage.state == &"rest" and barrage.pattern == &"sweep" and not barrage.has_live_core()
			and encounter.combat.body_fits(foot, encounter.combat.player_radius + 1.0)
			and encounter.combat.cast_wall(foot, target).is_empty(),
			"The center bank must offer a clear, legal short-range shot in the first form"):
		return false
	stand(foot - foot_offset)
	await physics_frame
	await physics_frame
	if not expect(hero.set_attack_mode(hero.AttackMode.SCATTER), "The formal player could not ready normal scatter"):
		return false
	hero.aim_at(target)
	var muzzle: Dictionary = hero.get_shot_origin(hero.AttackMode.SCATTER)
	var hp: int = barrage.health
	var pressure: int = hero.pressure
	if not expect(pressure > 0 and not muzzle.blocked and encounter.combat.cast_wall(muzzle.position, target).is_empty(),
			"The equipped scatter muzzle must have pressure and a clear line to the center bank"):
		return false
	# The headless display mouse stays fixed. Align its world position for the real shoot action.
	var canvas := root.canvas_transform
	var cursor_world: Vector2 = hero.get_global_mouse_position()
	root.canvas_transform = canvas.translated_local(cursor_world - target)
	for pressed: bool in [true, false]:
		var shot := InputEventAction.new()
		shot.action = hero.shoot_action
		shot.pressed = pressed
		root.push_input(shot)
	root.canvas_transform = canvas
	if not expect(hero.pressure == pressure - 1 and hero.scatter_remaining > 0.0,
			"A single normal scatter click must fire exactly one pressure unit"):
		return false
	if not expect(await until(func(): return barrage.health <= hp - 3, 48),
			"The close-range center shot must remove 3 HP; got %d" % (hp - barrage.health)):
		return false
	for tick in 45:
		await physics_frame
	if not expect(barrage.health == hp - 3 and hero.pressure == pressure - 1
			and not barrage.has_live_core() and not story.exit_gate.is_open,
			"The single volley must stay capped at 3 body damage and leave copper and the exit closed"):
		return false
	print("SPINE_HAULER_SECOND_SCATTER_PASS body=%d->%d pressure=%d->%d" % [hp, barrage.health, pressure, hero.pressure])
	return expect(await until(func(): return hero.scatter_remaining <= 0.0, 12), "Normal scatter cooldown did not finish")


func check_scatter_refill_hint() -> bool:
	var hud = encounter.chase_health_hud
	var music = story.spine_music
	var music_bus := AudioServer.get_bus_index(music.bus)
	var music_setting_db := AudioServer.get_bus_volume_db(music_bus)
	var forward: Vector2 = encounter.second.global_transform.x.normalized()
	stand(encounter.get_node("Second/Spawn").global_position)
	hero.invulnerability_remaining = 90.0
	hero.pressure = 1
	if not expect(hero.set_attack_mode(hero.AttackMode.SCATTER) and hero.fire_scatter(-forward) and hero.pressure == 0,
			"The normal scatter shot must spend the final pressure unit"):
		return false
	await process_frame
	await process_frame
	if not expect(hud.refill_status.is_empty() and not hud.tactical_prompt.contains("补给")
			and not story.transmission.visible,
			"Running out during the boss must not repeat the deck refill guide"):
		return false
	var foot_offset: Vector2 = hero.get_node("CollisionShape2D").global_position - hero.global_position
	stand(encounter.scatter_stations[1].global_position - foot_offset)
	if not expect(await until(func(): return hud.refill_status.begins_with("补压 "), 24),
			"The temporary station shows refill progress in place of the guidance"):
		return false
	if not expect(await until(func(): return music.battle.playing and is_equal_approx(
			music.battle.volume_db, music._battle_mix_db + music.REFILL_DUCK_DB), 24),
			"The Boss music drops while the refill sound plays"):
		return false
	if not expect(await until(func(): return hero.pressure == encounter.starting_pressure, 120),
			"The temporary station fills the empty scatter arm"):
		return false
	if not expect(music._refill_audio_active, "The music stays quiet through the completion cue"):
		return false
	await process_frame
	await process_frame
	return expect(hud.refill_status.is_empty()
		and is_equal_approx(AudioServer.get_bus_volume_db(music_bus), music_setting_db),
		"The completion cue clears the guidance and respects the player's music setting")


func check_pulse_hit() -> bool:
	var forward: Vector2 = encounter.second.global_transform.x.normalized()
	var foot_offset: Vector2 = hero.get_node("CollisionShape2D").global_position - hero.global_position
	var target := Vector2.INF
	for bank: Vector2 in barrage.bank_points:
		var foot := bank - forward * 65.0
		if encounter.combat.body_fits(foot, encounter.combat.player_radius + 1.0) \
				and encounter.combat.cast_wall(foot, bank).is_empty():
			target = bank
			stand(foot - foot_offset)
			break
	if not expect(target.is_finite(), "No legal position offered a clear shot at the Boss body"):
		return false
	await physics_frame
	await physics_frame
	var gun = hero.pulse_gun
	var hp: int = barrage.health
	if not expect(hero.set_attack_mode(hero.AttackMode.LASER) and gun.request_fire(hero.global_position.direction_to(target)),
			"The story player's pulse could not fire from a clear position"):
		return false
	gun.release_charge(target)
	return expect(await until(func(): return barrage.health == hp - 1, 35) and gun.last_wave_damage == 1
		and is_equal_approx(gun.last_shot_reach, gun.TAP_RANGE),
		"The real uncharged pulse must remove one point from the Boss body")


func damage_body_to(floor_hp: int) -> bool:
	for shot in range(barrage.health - floor_hp):
		var bank: int = shot % barrage.bank_points.size()
		if barrage.hit_bank(bank, false, 1, 0, barrage.bank_points[bank], Vector2.UP) != 1:
			return false
	return barrage.health == floor_hp


func wait_for_barrage(condition: Callable, ticks: int) -> bool:
	for tick in ticks:
		if condition.call():
			return true
		if hero.is_dead:
			return false
		if barrage.state == &"advance_warning" and not clear_the_advance():
			return false
		await physics_frame
	return condition.call()


func clear_the_advance() -> bool:
	var stop: Vector2 = encounter.barrage_stops[barrage.chase_segment]
	var safe_x: float = stop.x - barrage.ADVANCE_FRONT - 42.0
	var foot: Vector2 = encounter.runner.feet.global_position
	var local_foot: Vector2 = encounter.second.to_local(foot)
	if local_foot.x <= safe_x:
		return true
	for y: float in [local_foot.y, -110.0, 110.0, -152.0, 152.0]:
		var target: Vector2 = encounter.second.to_global(Vector2(safe_x, y))
		if encounter.combat.body_fits(target, encounter.combat.player_radius + 1.0):
			# This integration fixture advances the gun phases. The graybox test walks the dodge.
			stand(hero.global_position + target - foot)
			return true
	return false


func check_caption(line: String, ticks := 5) -> bool:
	var hud = encounter.chase_health_hud
	return expect(await until(func(): return hud.tactical_prompt == line, ticks)
		and hud.visible and not story.transmission.visible, "Missing barrage caption: " + line)


func defeat_barrage() -> bool:
	# Shorten the damage grind using the same hit interface as pulse and scatter.
	# The real Boss timers, copper targeting and completion signals still run.
	hero.invulnerability_remaining = 180.0
	for index in FORM_NAMES.size():
		var form: StringName = FORM_NAMES[index]
		var floor_hp: int = BODY_FLOORS[index]
		if not expect(await wait_for_barrage(func(): return barrage.pattern == form and barrage.state == &"rest", 1100),
				"Could not reach %s rest: state=%s form=%s hp=%d player_dead=%s segment=%d" %
				[form, barrage.state, barrage.pattern, barrage.health, hero.is_dead, barrage.chase_segment]):
			return false
		if index > 0 and not await check_caption([story.RADIO.LOCKS, story.RADIO.LASER][index - 1], 160):
			return false
		if not expect(damage_body_to(floor_hp) and not barrage.has_live_core() and not story.exit_gate.is_open
				and hud_progress(floor_hp, index, -1),
				"%s must keep copper and the exit closed when the body first reaches %d HP" % [form, floor_hp]):
			return false
		if index == 2 and not await check_caption(story.RADIO.LAST_CORE):
			return false
		if not expect(await wait_for_barrage(func(): return barrage.has_live_core(), 1800)
				and barrage.pattern == form and barrage.state == &"open" and barrage.chase_core_health == 2
				and hud_progress(floor_hp, index, index),
				"%s must expose a separate 2 HP copper core after firing; got %s player_dead=%s" %
				[form, barrage.state, hero.is_dead]):
			return false
		if index < 2 and not await check_caption([story.RADIO.CORE, story.RADIO.SECOND_CORE][index]):
			return false
		var bank: int = barrage.active_core
		var point: Vector2 = barrage.bank_points[bank]
		if not expect(barrage.hit_bank(bank, true, 1, 0, point, Vector2.UP) == 1
				and barrage.chase_core_health == 1 and barrage.pattern == form and not story.exit_gate.is_open
				and hud_progress(floor_hp, index, index),
				"A partially damaged %s copper core must hold the phase and exit" % form):
			return false
		if index == 0:
			if not expect(await until(func(): return not barrage.has_live_core(), 180)
					and hud_progress(floor_hp, index, -1) and barrage.chase_core_health == 1,
					"The core lamp must stop flashing when the damaged core closes"):
				return false
			if not expect(await until(func(): return barrage.has_live_core(), 1800)
					and hud_progress(floor_hp, index, index) and barrage.chase_core_health == 1,
					"The reopened core must flash again with its prior damage"):
				return false
			bank = barrage.active_core
			point = barrage.bank_points[bank]
		if not expect(barrage.hit_bank(bank, true, 1, 0, point, Vector2.UP) == 1
				and hud_progress(floor_hp, index + 1, -1),
				"The second hit did not destroy the %s copper core" % form):
			return false
		if index == 0 and not await check_caption(story.RADIO.BROKEN):
			return false
		if index == 2 and not await check_caption(story.RADIO.FINISH):
			return false
		print("SPINE_HAULER_SECOND_COPPER_PASS form=%s body=%d copper=2->1->0 exit=%s" %
			[form, floor_hp, story.exit_gate.is_open])
	return await finish_barrage()


func finish_barrage() -> bool:
	var finisher = encounter.barrage_finisher
	if not expect(barrage.state == &"finisher_ready" and finisher.waiting and hero.controls_enabled
			and hud_progress(0, 3, -1) and not barrage.has_live_core()
			and not story.exit_gate.is_open and not story.state.hauler_second_cleared,
		"The final core must reveal a finishable lock while keeping the chest gate closed"):
		return false
	var lock: Vector2 = encounter.barrage_art.finisher_lock_world()
	var foot_offset: Vector2 = encounter.runner.feet.global_position - hero.global_position
	stand(lock + Vector2(-210, 42) - foot_offset)
	key(KEY_E)
	if not expect(finisher.waiting and not encounter.can_start_barrage_finisher(), "E must respect interaction range"):
		return false
	story.menus.toggle_pause()
	if not expect(paused and barrage.state == &"finisher_ready", "Pause must preserve the waiting finisher"):
		return false
	story.menus.toggle_pause()
	var near := false
	for offset: Vector2 in [Vector2(-49, 16), Vector2(-50, 28), Vector2(-49, -15), Vector2(-58, 5),
			Vector2(-43, 41), Vector2(-54, -28), Vector2(-62, 20)]:
		var candidate := lock + offset
		if encounter.combat.body_fits(candidate, encounter.barrage_foot_radius() + 1.0):
			stand(candidate - foot_offset)
			await physics_frame
			await physics_frame
			if encounter.can_start_barrage_finisher():
				near = true
				break
	if not expect(near and await until(func(): return finisher.prompt_visible, 15),
		"A walkable point on the player side of the cannon must show the interaction prompt"):
		return false
	var beats: Array[StringName] = []
	finisher.cue.connect(func(id: StringName, _at: Vector2, _pitch: float): beats.append(id))
	var final_position: Vector2 = encounter.barrage_art.global_position
	key(KEY_E)
	if not expect(barrage.state == &"finisher" and finisher.playing and not finisher.waiting
			and not hero.controls_enabled and not story.exit_gate.is_open,
		"A real E input at the lock must start the stomp with movement and opening held"):
		return false
	key(KEY_E)
	if not expect(await until(func(): return is_instance_valid(finisher._title), 260)
			and beats.count(&"state/latch_break") == 1 and beats.count(&"entry/scrap_heavy") == 4
			and not story.exit_gate.is_open and not story.state.hauler_second_cleared,
		"The finisher must stomp once and land four banks before the victory title"):
		return false
	if not expect(finisher._title.spine_style and finisher._title.audio.stream.resource_path.ends_with("disconnect_cadence.wav"),
		"The Spine title must use its red style and the original victory music"):
		return false
	return expect(await until(func(): return story.state.hauler_second_cleared and story.exit_gate.is_open, 450)
		and encounter.barrage_art.global_position.is_equal_approx(final_position)
		and story.anchor("HaulerSalvage").distance_to(lock) < 30
		and hero.controls_enabled and hero.visible and not finisher.playing and barrage.state == &"done",
		"The completed finisher must restore the player and unlock the original chest exit")


func check_saved_exit() -> bool:
	if not expect(story.transmission.visible and story.transmission._name == "神明"
			and story.transmission._message.contains("启动芯片"), "Victory should lead to the wreck"):
		return false
	story._interact("HaulerSalvage")
	story.item_acquisition.dismiss()
	if not expect(story.transmission.visible and story.transmission._name == "小一"
			and story.transmission._message == "找到了！先收好，说不定后面能派上用场。", "Picking up the chip should not imply it opens the chest gate"):
		return false
	var wreck_at: Vector2 = story.anchor("HaulerSalvage")
	var saved := SAVE.read_save(save_path)
	var valve_count: int = story.state.hauler_second_valves
	if not expect(SAVE.resume_scene(saved) == SAVE.SPINE and saved.get("spine_flow", {}).get("hauler_second_cleared") == true
			and valve_count >= 1 and int(saved.spine_flow.hauler_second_valves) == valve_count,
			"The encounter win did not persist to the owning journey"):
		return false
	story.queue_free()
	await process_frame
	await process_frame
	if not await load_spine(saved):
		return false
	stand(encounter.get_node("Second/Spawn").global_position)
	if not expect(not await until(func(): return encounter.story_active, 45) and story.state.hauler_second_cleared
			and story.exit_gate.is_open and hero.controls_enabled and story.state.hauler_second_valves == valve_count
			and encounter.barrage_art.is_visible_in_tree() and story.anchor("HaulerSalvage").is_equal_approx(wreck_at)
			and encounter.chase_valve_health(0) == 0 and not encounter.cover_is_live(encounter.chase_valves[0]),
			"Continuing a cleared journey must keep the route open and the Boss inactive"):
		return false
	stand(story.anchor("ThoraxEntry"))
	if not expect(await until(func(): return story.thorax_transfer_pending, 10) and story.state.completed,
			"The original chest route must still start its production transition"):
		return false
	var transition := get_first_node_in_group(&"achievement_toast_cover")
	if not expect(transition != null and transition.get("destination_path") == SAVE.THORAX and paused,
			"Walking out must start the actual chest cinematic"):
		return false
	var hp: int = hero.health
	var pressure: int = hero.pressure
	var mode: int = hero.selected_mode
	transition.call("_finish")
	if not expect(await wait_for_scene(SAVE.THORAX) and not paused, "The chest cinematic did not hand off to the actual room"):
		return false
	var chest = current_scene
	if not expect(chest.player.global_position.is_equal_approx(chest.spawn.global_position)
			and chest.player.health == hp and chest.player.pressure == pressure and chest.player.selected_mode == mode,
			"Chest entry must retain the formal player's health, pressure and selected arm"):
		return false
	if not expect(SAVE.resume_scene(SAVE.read_save(save_path)) == SAVE.THORAX,
			"The chest handoff did not save the destination to the owning journey"):
		return false
	chest.queue_free()
	await process_frame
	return true


func run() -> void:
	var state := FLOW.fresh()
	state.first_fall = true
	state.hatch_open = true
	state.hauler_first_cleared = true
	state.receipt_learned = true
	state.scatter_blueprint = true
	if not await load_spine({"first_level_cleared": true, "spine_flow": state}) or not await check_unassembled_approach():
		return
	story.queue_free()
	await process_frame
	state.assembled = true
	state.ammo = 2
	state.checkpoint = "return"
	if not await load_spine({"first_level_cleared": true, "spine_flow": state}):
		return
	hero.health = 2
	hero.invulnerability_remaining = 80.0
	if not expect(hero.set_attack_mode(hero.AttackMode.SCATTER) and deck_sentries().size() == SENTRY_IDS.size(),
			"The formal deck fixture must already own its five sentries and both arms"):
		return
	if not await enter_encounter():
		return
	if not await clear_sentries_and_watch_entry():
		return
	if not await break_first_valve():
		return
	if not await check_retries():
		return
	if not await continue_interrupted_fight():
		return
	if not await break_first_valve():
		return
	if not await check_scatter_hit():
		return
	if not await check_scatter_refill_hint():
		return
	if not await check_pulse_hit():
		return
	if not await defeat_barrage():
		return
	if not await check_saved_exit():
		return
	SAVE.erase(save_path)
	print("SPINE_HAULER_SECOND_PASS real deck trigger, five sentries, 35 debris, two-hit valve, P stays preview-only, formal menu retry, title Continue, one-click scatter and ordinary pulse, 30 HP and three copper gates, persisted win and chest transfer")
	quit()
