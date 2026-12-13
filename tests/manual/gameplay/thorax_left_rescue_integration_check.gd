extends SceneTree
## Drives the formal journey through the Spine exit and the left Thorax rescue.

const SAVE := preload("res://scenes/gameplay/journey_save.gd")
const FLOW := preload("res://scenes/gameplay/spine_flow_state.gd")
const ROUTE := preload("res://scenes/enemies/cleaner/cleaner_pathfinder.gd")
const TITLE := "res://scenes/main.tscn"
const MOVE_ACTIONS := [&"move_left", &"move_right", &"move_up", &"move_down"]
const ESCORT_NEAR_FOOT := Vector2(520, 997)
const ESCORT_CORNER_BAIT := Vector2(515, 862)
const ESCORT_CORNER_EVADE := Vector2(451, 876)
const ESCORT_JOIN := Vector2(527, 917)
const ESCORT_BYPASS := [Vector2(450, 920), Vector2(444, 850), Vector2(473, 830),
	Vector2(557, 830), Vector2(579, 778), Vector2(696, 730)]

var save_path := "user://test_thorax_left_rescue_%d.json" % OS.get_process_id()
var room
var player: CharacterBody2D
var rescue
var phase: Dictionary
var capture_dir := ""
var use_far_breaker := true


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var arguments := OS.get_cmdline_user_args()
	read_capture_arguments(arguments)
	use_far_breaker = "escort_lure" not in arguments
	var passed := expect(capture_dir.is_empty() or (DirAccess.dir_exists_absolute(capture_dir) and DisplayServer.get_name() != "headless"),
		"Frame capture needs an existing directory and a visible renderer")
	if passed:
		passed = await enter_from_spine()
		if passed:
			print("THORAX_RESCUE_SPINE_HANDOFF_PASS")
	if passed:
		passed = await check_legacy_thorax()
		if passed:
			print("THORAX_RESCUE_LEGACY_AND_CONTROLS_PASS")
	if passed:
		passed = await check_wake_and_dialogue()
		if passed:
			print("THORAX_RESCUE_DIALOGUE_AND_WAKE_PASS")
	if passed:
		passed = await check_escort_retry()
		if passed:
			print("THORAX_RESCUE_ESCORT_RETRY_PASS")
	if passed:
		passed = await cross_dual_cleaners() and await seal_and_collect()
		if passed:
			print("THORAX_RESCUE_SEAL_AND_TAKE_PASS")
	if passed:
		passed = await check_socket_continue()
	stop_moving()
	paused = false
	if is_instance_valid(current_scene):
		current_scene.queue_free()
		await process_frame
	SAVE.erase(save_path)
	print("THORAX_LEFT_RESCUE_INTEGRATION_", "PASS" if passed else "FAIL")
	quit(0 if passed else 1)


func expect(condition: bool, message: String) -> bool:
	if not condition:
		printerr("THORAX_LEFT_RESCUE_FAIL ", message)
	return condition


func capture(name: String) -> bool:
	if capture_dir.is_empty():
		return true
	RenderingServer.viewport_set_update_mode(root.get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_ALWAYS)
	await process_frame
	RenderingServer.force_draw(false)
	var image := root.get_texture().get_image()
	var path := capture_dir.path_join("thorax_left_rescue_" + name + ".png")
	if not expect(not image.is_empty() and image.save_png(path) == OK, "Could not capture " + name):
		return false
	print("THORAX_RESCUE_CAPTURE ", path)
	return true


func read_capture_arguments(arguments: PackedStringArray) -> void:
	var option := maxi(arguments.find("capture"), arguments.find("--capture"))
	if option >= 0 and option + 1 < arguments.size():
		capture_dir = arguments[option + 1]


func wait_for_scene(path: String) -> bool:
	var deadline := Time.get_ticks_msec() + 150000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var loading = root.get_node_or_null("EntryLoading")
		if loading != null and loading.failed:
			report_loading("failed", path, loading)
			return false
		if current_scene != null and current_scene.scene_file_path == path and loading == null:
			return true
	report_loading("timeout", path, root.get_node_or_null("EntryLoading"))
	return false


func report_loading(result: String, expected: String, loading: Node) -> void:
	var active := current_scene.scene_file_path if current_scene != null else "none"
	if loading == null:
		printerr("THORAX_RESCUE_LOADING ", result, " expected=", expected, " current=", active, " loader=none")
		return
	printerr("THORAX_RESCUE_LOADING ", result, " expected=", expected, " current=", active,
		" target=", loading.target_path, " progress=", loading.progress_target,
		" sources_ready=", loading.sources_ready, " switching=", loading.switching, " status=", loading.caption.text)


func until(condition: Callable, ticks: int) -> bool:
	for tick in ticks:
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func press(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		root.push_input(event, true)
	await physics_frame


func choice(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = keycode
		event.pressed = pressed
		root.push_input(event, true)
	await physics_frame


func click(button: Button) -> void:
	await process_frame
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = button.get_global_rect().get_center()
		event.pressed = pressed
		root.push_input(event, true)
	await physics_frame


func menu_button(owner: Node, caption: String) -> Button:
	for button: Button in owner.find_children("*", "Button", true, false):
		if button.text == caption and button.is_visible_in_tree() and not button.disabled:
			return button
	return null


func continue_from_title(path: String) -> bool:
	if not is_instance_valid(current_scene):
		var title = load(TITLE).instantiate()
		title.settings_path = "user://test_thorax_left_rescue.settings"
		root.add_child(title)
		current_scene = title
	if not expect(current_scene.scene_file_path == TITLE, "Continue must start on the formal title screen"):
		return false
	current_scene.game_save_path = save_path
	current_scene._refresh_archive()
	if not expect(current_scene.start_button.text == "继续旅程", "A valid saved journey must be available on the title button"):
		return false
	current_scene.start_button.pressed.emit()
	return expect(await wait_for_scene(path), "Continue did not load the saved scene: " + path)


func use_current_thorax() -> bool:
	room = current_scene
	player = room.player
	rescue = room.get("left_rescue")
	if not expect(room.entry_ready and is_instance_valid(rescue), "The production Thorax scene has no ready rescue controller"):
		return false
	phase = rescue.Phase
	return true


func enter_from_spine() -> bool:
	var state := FLOW.sanitize({"first_fall": true, "hatch_open": true, "receipt_learned": true,
		"assembled": true, "ammo": 3, "checkpoint": "return", "baseline": {"exit": true}})
	state.erase("hauler_second_cleared")
	state.erase("hauler_second_valves")
	var old := {"first_level_cleared": true, "blueprint_known": true, "pulse_learned": true,
		"workshop_seen": false, "ducts": [], "explored": [], "spine_flow": state}
	if not expect(SAVE.write_save(save_path, old) == OK, "Could not create the older open-gate Spine save"):
		return false
	if not await continue_from_title(SAVE.SPINE):
		return false
	var spine = current_scene
	var xiaoyi = spine.hero()
	if not expect(spine.state.hauler_second_cleared and spine.exit_gate.is_open,
			"An older Spine save with an open exit must keep the gate open"):
		return false
	var exit: Vector2 = spine.anchor("ThoraxEntry")
	var forward: Vector2 = spine.F.normalized()
	xiaoyi.global_position = exit - forward * 105.0
	xiaoyi.health = 2
	if not expect(xiaoyi.set_attack_mode(xiaoyi.AttackMode.SCATTER), "Body transfer fixture could not select the unlocked scatter arm"):
		return false
	await ticks(2)
	for tick in 120:
		var gap: float = xiaoyi.global_position.distance_to(exit)
		if spine.thorax_transfer_pending or gap > 125.0 or xiaoyi.is_dead:
			break
		set_move(xiaoyi.global_position.direction_to(exit))
		await physics_frame
	stop_moving()
	if not expect(spine.thorax_transfer_pending and paused and has_group(&"achievement_toast_cover"),
			"Walking the original exit must start the production chest cinematic"):
		return false
	if not expect(await wait_for_scene(SAVE.THORAX), "The original Spine cinematic did not land at the production chest"):
		return false
	if not use_current_thorax():
		return false
	return expect(player.global_position.distance_to(room.spawn.global_position) < 2.0
		and player.health == 2 and player.pressure == 3 and player.selected_mode == player.AttackMode.SCATTER
		and player.pulse_gun_equipped and player.scatter_unlocked and player.controls_enabled,
		"The actual handoff must retain both arms, health, pressure and controls at the chest entrance")


func check_legacy_thorax() -> bool:
	var lighting_switch = room.map.get_node("Markers/RightNearSwitch")
	if not expect(await walk_near(lighting_switch.global_position, 39.0), "Could not walk to the first ordinary lighting switch"):
		return false
	await physics_frame
	var cue = room.breaker_points[lighting_switch]
	if not expect(room.breaker_points.size() == 4 and cue.visible and cue._rectangle_focused, "Ready breaker shows the gold E cue"):
		return false
	if not await capture("breaker"):
		return false
	await press(&"interact")
	await physics_frame
	if not expect(not cue.visible, "A powered breaker has no interaction cue"):
		return false
	var circuit: String = lighting_switch.object_id
	var old := SAVE.read_save(save_path)
	if not expect(room.lighting.is_switch_on(circuit) and old.snapshot.room.lit_switches.has(circuit),
			"Ordinary world interaction should still light and save the first circuit"):
		return false
	old.snapshot.room = {"lit_switches": old.snapshot.room.lit_switches}
	if not expect(SAVE.write_save(save_path, old, SAVE.THORAX) == OK, "Could not seed the exact pre-rescue Thorax room snapshot"):
		return false
	room.queue_free()
	await process_frame
	if not await continue_from_title(SAVE.THORAX) or not use_current_thorax():
		return false
	if not expect(rescue.phase == phase.INSPECT and room.lighting.is_switch_on(circuit)
			and player.health == 2 and player.pressure == 3 and player.selected_mode == player.AttackMode.SCATTER,
			"A Thorax snapshot with only lit_switches must retain the player and light while starting at INSPECT"):
		return false
	await press(&"inventory")
	if not expect(room.inventory.visible, "Normal inventory opens in Thorax"):
		return false
	await press(&"inventory")
	await press(&"pause")
	var did_pause: bool = paused and room.menus.page == room.menus.Page.PAUSE
	await press(&"pause")
	if not expect(did_pause and not paused and not room.inventory.visible and player.controls_enabled,
			"The real inventory and pause keys return normal movement controls"):
		return false
	await press(&"shoot")
	return expect(player.pressure == 2 and player.scatter_remaining > 0.0,
		"The ordinary shoot input must still fire the retained scatter arm and spend one pressure")


func set_move(direction: Vector2) -> void:
	var strengths := [-direction.x, direction.x, -direction.y, direction.y]
	for index in MOVE_ACTIONS.size():
		if strengths[index] > 0.01:
			Input.action_press(MOVE_ACTIONS[index], strengths[index])
		else:
			Input.action_release(MOVE_ACTIONS[index])


func stop_moving() -> void:
	set_move(Vector2.ZERO)


func walk_near(goal: Vector2, reach := 44.0) -> bool:
	if not goal.is_finite():
		return false
	for attempt in 20:
		if player.global_position.distance_to(goal) <= reach and ROUTE.has_clear_line(player, player.global_position, goal):
			return true
		if player.is_dead:
			return false
		await physics_frame
		var stop_distance := minf(0.65 * reach, reach - 6.0)
		var near := goal.move_toward(player.global_position, stop_distance)
		var route := PackedVector2Array([near])
		if not ROUTE.can_travel(player, player.global_position, near) or not ROUTE.has_clear_line(player, near, goal):
			route = ROUTE.find_route(player, goal, stop_distance)
		if route.is_empty():
			break
		for point in route:
			if not await walk_segment(point):
				break
	print("THORAX_RESCUE_WALK_STALLED current=", player.global_position, " goal=", goal, " phase=", rescue.phase)
	return false


func walk_segment(point: Vector2) -> bool:
	var distance := player.global_position.distance_to(point)
	for tick in range(ceili(distance / 2.0) + 65):
		if player.global_position.distance_to(point) <= 5.5 or player.is_dead:
			break
		set_move(player.global_position.direction_to(point))
		await physics_frame
	stop_moving()
	return not player.is_dead and player.global_position.distance_to(point) <= 5.5


func walk_local(point: Vector2, reach := 15.0) -> bool:
	return await walk_near(room.map.to_global(point), reach)


func pull_near_escort_breaker() -> bool:
	if not expect(await walk_local(ESCORT_NEAR_FOOT), "Reach the left-near breaker from the escort lane"):
		return false
	var near: String = room.map.get_node("Markers/LeftNearSwitch").object_id
	if not room.lighting.is_switch_on(near):
		await press(&"interact")
	return expect(room.lighting.is_switch_on(near), "The native E action must power the left-near breaker")


func walk_to_far_breaker() -> bool:
	for point: Vector2 in ESCORT_BYPASS:
		if not expect(await walk_local(point, 22.0), "Walk the western bypass to the far breaker"):
			return false
	var far = room.map.get_node("Markers/LeftFarSwitch")
	if not expect(await walk_near(far.global_position, 60.0), "Reach a legal position at the left-far breaker"):
		return false
	if not room.lighting.is_switch_on(far.object_id):
		await press(&"interact")
	return expect(room.lighting.is_switch_on(far.object_id), "The native E action must power the left-far breaker")


func lead_to_corner_cover() -> bool:
	var route := room.map.get_node("RouteWaypoints/TwinEscort") as Node2D
	for index in range(2, 4):
		var point := route.get_child(index) as Marker2D
		if not expect(await walk_near(point.global_position, 14.0), "Return to the twin and lead her to the next escort marker"):
			return false
		if not expect(await until(func(): return rescue.snapshot().escort_checkpoint >= index + 1, 310),
				"The twin must catch up to each marker before the player leaves the leash"):
			return false
	return expect(await walk_local(ESCORT_CORNER_BAIT, 8.0), "Reach the real corner warning lane")


func cross_dual_cleaners() -> bool:
	var encounter = room.night_encounter
	var blocker = encounter.blocker
	if not expect(is_instance_valid(encounter.cleaner) and is_instance_valid(blocker) and encounter.cleaner != blocker,
			"The formal escort must use both real night cleaners"):
		return false
	if not await pull_near_escort_breaker():
		return false
	if not await lead_to_corner_cover():
		return false
	if not expect(await until(corner_cover_reached, 300),
			"The formal blocker must make the twin take cover at the authored marker"):
		return false
	if not await capture("escort_cover"):
		return false
	if use_far_breaker:
		if not await check_blocker_damage(blocker):
			return false
		if not await walk_to_far_breaker():
			return false
		if not expect(await until(func(): return blocker.get_encounter_state() == &"waiting", 260),
				"The far breaker must suppress the formal corner blocker"):
			return false
	else:
		var contact_count := [0]
		var contact := func(_at: Vector2): contact_count[0] += 1
		blocker.attack_contact.connect(contact)
		var read := await until(func(): return blocker.get_escort_frame() == 3 and within_cleaner_telegraph(blocker), 260)
		var avoided := read and await walk_local(ESCORT_CORNER_EVADE)
		var yielded := avoided and await until(func(): return not blocker.is_holding_escort_corner(), 220)
		blocker.attack_contact.disconnect(contact)
		if not expect(yielded and contact_count[0] == 0, "Lure the formal corner sweep empty and clear the route without the far breaker"):
			return false
	if not expect(await walk_local(ESCORT_JOIN) and await until(func(): return rescue.escort_cover_state == rescue.CoverState.NONE, 260),
			"Return to the previous route before continuing to the chamber"):
		return false
	var far = room.map.get_node("Markers/LeftFarSwitch")
	if not expect(use_far_breaker or not room.lighting.is_switch_on(far.object_id), "The alternate formal escort must leave the far breaker unused"):
		return false
	print("THORAX_FORMAL_ESCORT_STRATEGY_PASS ", "far_breaker" if use_far_breaker else "lure_without_far_breaker")
	return true


func check_blocker_damage(blocker: Node2D) -> bool:
	if not expect(await until(func(): return blocker.get_escort_frame() == 3 and within_cleaner_telegraph(blocker), 260),
			"The actual blocker must lock a sweep at the player position"):
		return false
	var health_before: int = player.health
	var contacts := [0]
	var on_contact := func(_at: Vector2): contacts[0] += 1
	blocker.attack_contact.connect(on_contact)
	var struck := await until(func(): return contacts[0] > 0, 70)
	var damaged: bool = struck and player.health == health_before - 1 and player.is_paralyzed()
	var has_arc := damaged and await until(func(): return blocker.escort_arc_remaining() > 0.0, 25)
	var arc_cleared := false
	if has_arc:
		# Expose any duplicate contact instead of letting player invulnerability hide it.
		player.invulnerability_remaining = 0.0
		arc_cleared = await until(func(): return blocker.escort_arc_remaining() <= 0.0, 75)
	blocker.attack_contact.disconnect(on_contact)
	return expect(arc_cleared and contacts[0] == 1 and player.health == health_before - 1,
		"The blocker sweep takes one heart and paralyzes, and its residual arc cannot hit again")


func within_cleaner_telegraph(actor: Node2D) -> bool:
	for area: PackedVector2Array in actor.escort_threat_areas():
		if Geometry2D.is_point_in_polygon(player.global_position, area):
			return true
	return false


func corner_cover_reached() -> bool:
	var at: Node2D = room.night_encounter.get_node("EscortBattle/TwinEscortCover")
	return rescue.escort_cover_state == rescue.CoverState.HOLD and rescue.twin.global_position.distance_to(at.global_position) <= 3.0


func advance_to(next: int, message: String, reach := 44.0) -> bool:
	if not expect(await walk_near(rescue.get_objective_position(), reach), "Reach " + message):
		return false
	await press(&"interact")
	return expect(await until(func(): return rescue.phase == next, 300), message + " (phase=" + str(rescue.phase) + ")")


func check_wake_and_dialogue() -> bool:
	var twin: Node2D = rescue.twin
	var pose: AnimatedSprite2D = twin.get_node("AnimatedSprite2D")
	var resting_position := twin.global_position
	if not expect(twin.visible and pose.animation == &"damaged_sit" and not rescue.right_control_powered,
			"The original damaged single-arm scene must be visible with the right control line off"):
		return false
	if not expect(await walk_near(rescue.get_objective_position()), "Approach the damaged twin in the formal map"):
		return false
	await physics_frame
	if not expect(room.switch_prompt.visible and room.switch_prompt.label.text.ends_with("检查受损的机器人")
			and room.switch_prompt.size.is_equal_approx(Vector2(392, 34)), "Inspection uses the shared action strip"):
		return false
	if not expect(rescue.interaction_cue.visible and rescue.interaction_cue._rectangle_focused
			and not rescue.get_node("TwinObjective").visible, "Gold E cue replaces the twin diamond"):
		return false
	if not await capture("inspect"):
		return false
	if not await advance_to(phase.POWER_SWITCH, "inspect the damaged twin"):
		return false
	if not await advance_to(phase.WAKING, "pull the dedicated backup supply lever"):
		return false
	if not expect(rescue.phase == phase.WAKING and resting_position.is_equal_approx(twin.global_position),
			"Applying backup power must start a visible restart while she remains seated"):
		return false
	if not expect(await until(func(): return rescue.phase == phase.TALK_READY, 300) and pose.animation == &"wake_up",
			"The twin's wake-up animation must complete before dialogue can open"):
		return false
	if not await advance_to(phase.TALK, "open the twin dialogue"):
		return false
	var dialogue: Control = rescue.get_node("DialogueLayer/TwinDialogue")
	var xiaoyi_portrait: TextureRect = dialogue.get_node("%XiaoyiPortrait")
	var twin_portrait: TextureRect = dialogue.get_node("%TwinPortrait")
	var line: Label = dialogue.get_node("%Line")
	var previous_line := line.text
	var lamps = room.lighting.lit_switch_ids()
	var selected: int = player.selected_mode
	if not expect(rescue.is_dialogue_open() and not player.controls_enabled
			and not room.switch_prompt.is_visible_in_tree() and not room.status.is_visible_in_tree()
			and xiaoyi_portrait.is_visible_in_tree() and twin_portrait.is_visible_in_tree(),
			"Both portraits must display and the dialogue must take movement focus"):
		return false
	await press(&"inventory")
	await press(&"switch_arm")
	if not expect(not room.inventory.visible and player.selected_mode == selected and rescue.is_dialogue_open(),
			"Dialogue must retain focus against the native inventory and switch-arm actions"):
		return false
	await press(&"interact")
	if not expect(line.text != previous_line and room.lighting.lit_switch_ids() == lamps,
			"Interact must advance live dialogue without changing ordinary lights"):
		return false
	if not await read_choices(dialogue):
		return false
	if not await capture("dialogue"):
		return false
	await choice(KEY_2)
	if not expect(rescue.phase == phase.TALK_READY and not rescue.is_dialogue_open()
			and player.controls_enabled and player.selected_mode == selected, "Choice 2 defers without changing the selected arm"):
		return false
	if not await advance_to(phase.TALK, "reopen the deferred escort choice") or not await read_choices(dialogue):
		return false
	var choices: Control = dialogue.get_node("%Choices")
	var pressure: int = player.pressure
	await click(choices.get_child(1))
	if not expect(rescue.phase == phase.TALK_READY and player.pressure == pressure and player.scatter_remaining <= 0.0,
			"A real mouse click on the dialogue choice must defer without firing the selected scatter arm"):
		return false
	if not await advance_to(phase.TALK, "return after the mouse-click choice") or not await read_choices(dialogue):
		return false
	await choice(KEY_1)
	if not expect(rescue.phase == phase.STANDING and pose.animation == &"stand_up" and player.selected_mode == selected,
			"Choice 1 starts the single-arm stand-up without changing the selected arm"):
		return false
	if not capture_dir.is_empty():
		if not expect(await until(func(): return pose.frame >= 1, 45) and rescue.phase == phase.STANDING,
				"The stand-up pose must play its intermediate frames") or not await capture("stand_up"):
			return false
	return expect(await until(func(): return rescue.phase == phase.ESCORT, 230)
		and player.controls_enabled and not rescue.is_dialogue_open(), "The stand-up must return control and start the escort")


func read_choices(dialogue: Control) -> bool:
	var choices: Control = dialogue.get_node("%Choices")
	for page in 10:
		if choices.is_visible_in_tree():
			return true
		if not rescue.is_dialogue_open():
			break
		await press(&"interact")
	return expect(false, "The native dialogue input must expose both escort choices")


func check_escort_retry() -> bool:
	var rest: Vector2 = rescue.twin.global_position
	var distance_check: Vector2 = room.map.to_global(Vector2(893, 1477))
	if not expect(await walk_near(distance_check, 12.0), "Walk ahead far enough that the twin must wait"):
		return false
	if not expect(await until(func(): return rescue.escort_waiting, 90), "The escorted twin must wait when the player leaves the leash"):
		return false
	var standing: Vector2 = rescue.twin.global_position
	await ticks(27)
	if not expect(rescue.twin.global_position.distance_to(standing) < 2.0 and player.global_position.distance_to(standing) > 220.0,
			"The twin must stay at her ground point while the player is beyond the leash"):
		return false
	if not expect(await walk_near(standing), "Return to the twin with normal movement"):
		return false
	var route: Node2D = room.map.get_node("RouteWaypoints/TwinEscort")
	for index in 2:
		var waypoint: Node2D = route.get_child(index)
		if not expect(await walk_near(waypoint.global_position, 12.0), "Walk the first two actual escort markers"):
			return false
		await ticks(46)
	if not expect(rescue.twin.global_position.distance_to(rest) > 85.0
			and await until(func(): return rescue.snapshot().escort_checkpoint >= 1, 130),
			"Returning to the leash must resume following and advance a safe escort checkpoint"):
		return false
	var saved_checkpoint: int = rescue.snapshot().escort_checkpoint
	var retry_position: Vector2 = rescue.retry_position()
	var lamps = room.lighting.lit_switch_ids()
	var pressure: int = player.pressure
	player.invulnerability_remaining = 0.0
	player.apply_damage(player.health - 1)
	player.invulnerability_remaining = 0.0
	var encounter: Node2D = room.night_encounter
	var contacts := [0]
	encounter.cleaner.attack_contact.connect(func(_at: Vector2): contacts[0] += 1, CONNECT_ONE_SHOT)
	if not expect(await until(func(): return player.is_dead, 430) and contacts[0] == 1,
			"A real pursuer strike must take the last heart at the escort checkpoint"):
		return false
	var menus = room.menus
	if not expect(paused and encounter.attack_owner == null and not player.is_paralyzed()
			and await until(func(): return menus.recovery_phase == menus.RecoveryPhase.WAITING, 210),
			"An escort death must open the real journey retry menu"):
		return false
	var retry := menu_button(menus, "重试")
	if not expect(retry != null, "The death menu must offer an enabled Retry button"):
		return false
	retry.pressed.emit()
	var recovered := await until(func():
		if not capture_dir.is_empty() and menus.recovery_phase == menus.RecoveryPhase.RESTORING:
			RenderingServer.force_draw(false)
		return not paused and not player.is_dead and player.controls_enabled, 300)
	if not expect(recovered
			and rescue.phase == phase.ESCORT and rescue.snapshot().escort_checkpoint == saved_checkpoint
			and player.global_position.distance_to(retry_position) < 16.0,
			"Retry must restore the safe escort checkpoint without replaying inspection or wake-up"):
		return false
	return expect(not rescue.is_dialogue_open() and room.lighting.lit_switch_ids() == lamps and player.pressure == pressure
		and player.pulse_gun_equipped and player.scatter_unlocked, "Escort retry must preserve ordinary lights, arms and pressure")


func seal_and_collect() -> bool:
	var chamber = room.map.get_node("Art/LeftIsolationChamber")
	var cabinet = room.map.get_node("Art/LeftBridgeCabinet")
	for leg in 32:
		if rescue.phase == phase.MEET_AT_CHAMBER:
			break
		if not expect(await walk_near(rescue.get_objective_position(), 17.0), "Follow the actual left-chest escort route"):
			return false
		await ticks(42)
	if not expect(rescue.phase == phase.MEET_AT_CHAMBER and not chamber.is_target_inside() and not cabinet.is_unlocked(),
			"Reaching the safe position must wait for a player-driven farewell with the cabinet locked"):
		return false
	if not await advance_to(phase.FAREWELL, "open the farewell dialogue"):
		return false
	for page in 9:
		if not rescue.is_dialogue_open():
			break
		await press(&"interact")
	if not expect(await until(func(): return rescue.phase == phase.SEAL, 360)
			and chamber.is_target_inside() and not chamber.is_sealed() and not cabinet.is_unlocked(),
			"The twin must enter while the chamber waits for an explicit seal and the cabinet stays locked"):
		return false
	if not expect(await walk_near(rescue.get_objective_position()) and not chamber.contains_interior(player.global_position),
			"Reach the outside sealing console while the player stays outside the chamber"):
		return false
	await press(&"interact")
	if not expect(rescue.phase == phase.SEALING and not cabinet.is_unlocked(),
			"The seal input starts the chamber sequence before the chest light has gone dark"):
		return false
	if not expect(await until(func(): return rescue.phase == phase.TAKE_BRIDGE, 350) and rescue.core_extinguished
			and chamber.is_sealed() and cabinet.is_unlocked() and not cabinet.is_taken(),
			"The chest light must go dark before the sealed chamber releases the left bridge"):
		return false
	if not await walk_near(rescue.get_objective_position()):
		return false
	await press(&"interact")
	if not expect(rescue.is_dialogue_open() and not rescue.has_left_bridge, "Cabinet dialogue before pickup"):
		return false
	await press(&"interact")
	if not expect(room.item_acquisition.visible, "Award after dialogue"):
		return false
	room.item_acquisition.dismiss()
	var saved := SAVE.read_save(save_path)
	return expect(cabinet.is_taken() and rescue.has_left_bridge and not rescue.right_control_powered
		and saved.snapshot.room.get("thorax_twin", {}).get("phase") == "SEAT_BRIDGE",
		"Taking the left bridge must save the pickup and leave the right control line off")


func return_to_title() -> bool:
	await press(&"pause")
	var button := menu_button(room.menus, "返回首页")
	if not expect(button != null and paused, "The live Thorax pause menu must offer Return to Title"):
		return false
	button.pressed.emit()
	return expect(await wait_for_scene(TITLE), "Exiting to the title must save the formal Thorax journey")


func check_socket_continue() -> bool:
	if not await return_to_title():
		return false
	var picked_up := SAVE.read_save(save_path)
	if not expect(picked_up.snapshot.room.get("thorax_twin", {}).get("phase") == "SEAT_BRIDGE",
			"Title exit must persist the bridge as carried"):
		return false
	if not await continue_from_title(SAVE.THORAX) or not use_current_thorax():
		return false
	var cabinet = room.map.get_node("Art/LeftBridgeCabinet")
	if not expect(rescue.phase == phase.SEAT_BRIDGE and rescue.has_left_bridge and cabinet.is_taken()
			and not rescue.right_control_powered and restored_lighting_matches(picked_up.snapshot.room),
			"Continuing a carried bridge must restore the empty cabinet and keep the right control line off"):
		return false
	var power_events: Array[bool] = []
	room.right_control_power_changed.connect(func(powered: bool): power_events.append(powered))
	var console: Node2D = room.map.get_node("Markers/CoreMaintenanceConsole")
	if not expect(await walk_near(console.global_position), "Walk to the distinct central maintenance console"):
		return false
	await press(&"interact")
	if not expect(rescue.has_left_bridge and not right_bridge_energized() and power_events.is_empty(),
			"The maintenance console must leave the bridge carried until the player reaches the real socket"):
		return false
	var socket: Node2D = room.map.get_node("Markers/LeftBridgeSocket")
	if not expect(await walk_near(socket.global_position), "Walk to the actual central left bridge socket"):
		return false
	await press(&"interact")
	if not expect(room.item_submission.visible, "Confirm left bridge submission"):
		return false
	room.item_submission._confirm.pressed.emit()
	if not expect(await until(func(): return rescue.phase == phase.COMPLETE, 110)
			and not rescue.has_left_bridge and right_bridge_energized() and power_events == [true],
			"Using the central socket must seat the bridge and emit exactly one true right-control event"):
		return false
	if not await capture("circuit"):
		return false
	await press(&"interact")
	if not expect(power_events == [true], "Repeated socket interaction must not emit a second power event"):
		return false
	if not await return_to_title():
		return false
	var completed := SAVE.read_save(save_path)
	if not expect(completed.snapshot.room.get("thorax_twin", {}).get("phase") == "COMPLETE",
			"The save must persist the inserted bridge milestone"):
		return false
	var restore_events: Array[bool] = []
	var observe_restore := func(node: Node):
		if node.scene_file_path == SAVE.THORAX and node.has_signal(&"right_control_power_changed"):
			node.connect(&"right_control_power_changed", func(powered: bool): restore_events.append(powered))
	node_added.connect(observe_restore)
	var restored := await continue_from_title(SAVE.THORAX)
	node_added.disconnect(observe_restore)
	if not restored or not use_current_thorax():
		return false
	await press(&"interact")
	var blocker: CollisionShape2D = room.map.get_node("CoreGateBlocker/Collision")
	return expect(rescue.phase == phase.COMPLETE and right_bridge_energized() and not rescue.has_left_bridge
		and restore_events.is_empty() and not blocker.disabled and restored_lighting_matches(completed.snapshot.room),
		"Continuing must silently restore right control power, retain lights, and leave the final core gate closed")


func restored_lighting_matches(saved: Dictionary) -> bool:
	var timed: Array[String] = []
	for name in ["LeftNearSwitch", "LeftFarSwitch", "RightNearSwitch", "RightFarSwitch"]:
		timed.append(room.map.get_node("Markers/" + name).object_id)
	var saved_lamps: Array = saved.get("lit_switches", [])
	var current_lamps: Array = room.lighting.lit_switch_ids()
	var saved_persistent := saved_lamps.filter(func(id): return id not in timed)
	var current_persistent := current_lamps.filter(func(id): return id not in timed)
	saved_persistent.sort()
	current_persistent.sort()
	if not expect(saved_persistent == current_persistent, "Permanent lights must survive Continue"):
		return false
	var saved_clock: Dictionary = saved.get("escort_lights", {})
	var current_clock: Dictionary = room.night_encounter.clock.snapshot_remaining()
	for id in timed:
		var expected := float(saved_clock.get(id, 0.0))
		var actual := float(current_clock.get(id, 0.0))
		if not expect(absf(expected - actual) <= 0.25,
				"The %s timer must resume from its saved time, got %.2fs from %.2fs" % [id, actual, expected]):
			return false
	return true


func right_bridge_energized() -> bool:
	var cables = room.map.get_node("Art/EdgingAndCables")
	var service = room.map.get_node("Art/CoreService")
	return room.right_control_powered and cables._core_right_powered and service._left_seated and not service._right_seated
