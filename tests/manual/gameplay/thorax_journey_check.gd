extends SceneTree

const SAVE := preload("res://scenes/gameplay/journey_save.gd")
const FLOW := preload("res://scenes/gameplay/spine_flow_state.gd")
const TRANSITION := preload("res://scenes/ui/intro_cutscene/level_transition.gd")
const PANEL_INPUTS := preload("res://tests/manual/b_combat/thorax_interactions/panel_inputs.gd")
const PATH := "user://test_thorax_journey.json"
const THORAX_CARD := "res://assets/loading/thorax.png"
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		printerr("FAIL: ", message)


func check_thorax_loading() -> void:
	var loader = root.get_node_or_null("EntryLoading")
	var uses_card: bool = loader != null and loader.background.texture != null \
		and loader.background.texture.resource_path == THORAX_CARD and loader.thorax_copy != null
	check(uses_card, "Third-level loading uses its illustrated card and live copy")
	if uses_card:
		check(loader.thorax_copy.visible and loader.thorax_copy.get_node("Heading").text == "机械胸腔",
			"The chapter title appears with the illustration")
		var description: Label = loader.thorax_copy.get_node("Description")
		var font := description.get_theme_font("font")
		for character in description.text.replace("\n", ""):
			check(font.has_char(character.unicode_at(0)), "Loading copy has bundled glyphs")


func continue_journey(path: String) -> Node:
	var title = load("res://scenes/main.tscn").instantiate()
	title.game_save_path = PATH
	title.settings_path = "user://test_thorax_settings.cfg"
	root.add_child(title)
	current_scene = title
	title._continue_journey()
	if path == SAVE.THORAX:
		check_thorax_loading()
	if await wait_for(func(): return (current_scene != null and current_scene.scene_file_path == path
			and not root.has_node("EntryLoading"))):
		return current_scene
	check(false, "Continue did not reach " + path)
	return null


func wait_for(condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 45000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if condition.call():
			return true
	return false


func reach_exit(spine: Node) -> TRANSITION:
	spine.hero().global_position = spine.anchor("ThoraxEntry")
	await physics_frame
	await process_frame
	return get_first_node_in_group(&"achievement_toast_cover") as TRANSITION


func run() -> void:
	Engine.time_scale = 3.0
	var state := FLOW.sanitize({"first_fall": true, "hatch_open": true, "receipt_learned": true,
		"assembled": true, "ammo": 3, "checkpoint": "return", "baseline": {"exit": true}})
	state.erase("hauler_second_cleared")
	state.erase("hauler_second_valves")
	check(SAVE.write_save(PATH, {"blueprint_known": true, "pulse_learned": true, "workshop_seen": false,
		"first_level_cleared": true, "ducts": [], "explored": [], "spine_flow": state}) == OK,
		"Create an older second-level save with the exit open")
	var spine = await continue_journey(SAVE.SPINE)
	if spine == null:
		quit(1)
		return
	check(spine.state.hauler_second_cleared and spine.exit_gate.is_open,
		"An already opened exit in an older save retains access to the third level")
	spine.hero().health = 2
	spine.hero().set_attack_mode(spine.hero().AttackMode.SCATTER)
	var transition := await reach_exit(spine)
	check(transition != null and paused and transition.video.is_playing(), "Walking to the official exit starts the cinematic")
	if transition == null:
		quit(1)
		return
	transition.destination_loader.payload.path = PATH + "/invalid.json"
	check(transition.video.stream.resource_path == "res://assets/video/spine_to_thorax.ogv",
		"The spine exit plays the thorax film")
	check(is_equal_approx(transition.video.size.aspect(), 16.0 / 9.0), "Keep the 16:9 film aspect ratio")
	var shots := {}
	var played := await wait_for(func():
		if is_instance_valid(transition.video) and transition.video.is_playing():
			var seconds: float = transition.video.stream_position
			shots[0 if seconds < 3.2 else 1 if seconds < 6.8 else 2] = true
		var loading = root.get_node_or_null("EntryLoading")
		return loading != null and loading.failed)
	check(played and shots.size() == 3, "All three cinematic shots play before loading")
	check(current_scene == spine and SAVE.resume_scene(SAVE.read_save(PATH)) == SAVE.SPINE,
		"A failed destination save restores the source room and its usable save")
	if not played:
		quit(1)
		return
	root.get_node("EntryLoading")._cancel()
	await process_frame
	await process_frame
	check(not paused and spine.hero().controls_enabled, "Returning from a failed handoff restores player controls")
	spine.hero().global_position = spine.anchor("ThoraxEntry") - spine.F * 130.0
	await physics_frame
	await process_frame
	transition = await reach_exit(spine)
	if transition == null:
		printerr("FAIL: Reentering the exit did not retry the transfer")
		quit(1)
		return
	transition._finish()
	check_thorax_loading()
	if not await wait_for(func(): return (current_scene != null and current_scene.scene_file_path == SAVE.THORAX
			and not root.has_node("EntryLoading"))):
		printerr("FAIL: Thorax handoff did not complete")
		quit(1)
		return
	var thorax = current_scene
	check(not paused and thorax.player.global_position.is_equal_approx(thorax.spawn.global_position), "Player lands at A's entrance")
	check(thorax.player.health == 2 and thorax.player.pressure == 3 and thorax.player.scatter_unlocked
		and thorax.player.pulse_gun_equipped and thorax.player.selected_mode == thorax.player.AttackMode.SCATTER,
		"Health, both arms, selected arm and remaining ammo survive the handoff")
	var saved := SAVE.read_save(PATH)
	check(SAVE.resume_scene(saved) == SAVE.THORAX and "spine_complete" in saved.achievements,
		"The playable landing commits a third-level save with the second-level achievement")
	# The left side is story-gated. Calibrate the available near breaker from
	# its walkable side at ordinary speed rather than pulling the first marker.
	Engine.time_scale = 1.0
	var marker: Marker2D = thorax.map.get_node("Markers/RightNearSwitch")
	thorax.player.global_position = marker.global_position + Vector2.DOWN * 44
	await physics_frame
	PANEL_INPUTS.key(self, KEY_E)
	check(thorax.calibrator.is_open() and not thorax.lighting.is_switch_on(marker.object_id),
		"First use opens the calibrator before supplying power")
	check(await PANEL_INPUTS.close_breaker(self, thorax.calibrator) and thorax.lighting.is_switch_on(marker.object_id),
		"The three contacts energize the right-near circuit")
	var switch_id: String = marker.object_id
	var saved_position: Vector2 = thorax.player.global_position
	thorax.queue_free()
	await process_frame
	thorax = await continue_journey(SAVE.THORAX)
	if thorax != null:
		check(switch_id in thorax._calibrated and thorax.lighting.is_switch_on(switch_id)
			and thorax.player.pressure == 3 and thorax.player.health == 2
			and thorax.player.global_position.is_equal_approx(saved_position),
			"Continue restores the third-level location, lighting and player state")
		thorax.player.pressure = 0
		thorax.player.health = 1
		thorax.player.set_attack_mode(thorax.player.AttackMode.LASER)
		thorax.menus.toggle_pause()
		thorax.menus.restart_level_requested.emit()
		if await wait_for(func(): return current_scene != null and not root.has_node("EntryLoading") and not paused):
			var fresh = current_scene
			check(fresh.player.global_position.is_equal_approx(fresh.spawn.global_position) and
				fresh.player.health == 2 and fresh.player.pressure == 3 and
				fresh.player.selected_mode == fresh.player.AttackMode.SCATTER and fresh.lighting.lit_switch_ids().is_empty(),
				"Pause restart restores the original Spine handoff even after Continue")
			fresh.queue_free()
		else:
			check(false, "Pause restart did not return to Thorax")
		await process_frame
	SAVE.erase(PATH)
	print("THORAX JOURNEY CHECK: ", "PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)
