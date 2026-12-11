extends SceneTree

const PREVIEW := preload("res://tests/manual/b_combat/night_cleaner/night_cleaner_preview.tscn")
const CLOCK := preload("res://tests/manual/b_combat/night_cleaner/timed_lighting.gd")

var failures: Array[String] = []


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	check_clock()
	var room := PREVIEW.instantiate()
	root.add_child(room)
	current_scene = room
	var actor: Node2D = room.cleaner
	var seen: Array[StringName] = []
	var contacts: Array[Vector2] = []
	actor.encounter_state_changed.connect(func(state: StringName): seen.append(state))
	actor.attack_contact.connect(func(at: Vector2): contacts.append(at))
	var pipe_position: Vector2 = room.pipe.global_position
	var start_position: Vector2 = room.player.global_position
	var camera_rest: Vector2 = room.camera.offset

	check(await wait_for_state(actor, &"windup", 200), "The dark actor pursues and winds up on the left route")
	check(seen.has(&"emerging") and seen.has(&"stalk"), "A pipe warning precedes regular pursuit")
	check(actor.global_position.distance_to(pipe_position) > 40.0, "The actor walks out from the pipe")
	await pull_at(room, Vector2(511, 978))
	var left: StringName = room.left_circuit
	check(room.clock.phase(left) == CLOCK.Phase.LIT, "The reachable E interaction powers the left-near circuit")
	check(room.lighting.is_switch_on(String(left)), "Clock state powers the actual map fixtures")
	check(await wait_for_state(actor, &"waiting", 230), "The newly lit circuit drives the actor back into its pipe")
	check(seen.has(&"retreat") and seen.has(&"entering_pipe") and not seen.has(&"strike"),
		"Driving it off cancels windup and plays the retreat sequence")
	check(actor.global_position.distance_to(pipe_position) <= 2.1, "The actor retreats to its fixed pipe mouth")
	check(contacts.is_empty() and room.get_node("ContactEffects").get_child_count() == 0
		and room.camera.offset == camera_rest, "Lighting cancellation produces no impact feedback")
	check(not room.player.is_paralyzed(), "Lighting cancellation cannot paralyze the player")

	var right_marker: Marker2D = room.map.get_node("Markers/RightNearSwitch")
	var right := StringName(right_marker.object_id)
	await pull_at(room, right_marker.global_position + Vector2(0, 45))
	check(room.clock.phase(right) == CLOCK.Phase.LIT and room.lighting.is_switch_on(String(right)),
		"The right-near circuit can be pulled through the same map interaction")
	check(await wait_for_phase(room.clock, left, CLOCK.Phase.WARNING, 18 * 60),
		"The left-near circuit warns during normal physics processing")
	check(room.clock.phase(right) == CLOCK.Phase.LIT,
		"Staggered circuits issue independent warnings")
	check(room.lighting.is_switch_on(String(left)), "Preview warning retains usable area light")

	room.player.global_position = pipe_position + Vector2(0, 12)
	check(await wait_for_phase(room.clock, left, CLOCK.Phase.COOLDOWN, 4 * 60),
		"The circuit cools down after its warning")
	check(not room.lighting.is_switch_on(String(left)) and room.lighting.is_switch_on(String(right)),
		"Only the expired circuit goes dark")
	for tick in range(80):
		await physics_frame
	check(actor.get_encounter_state() == &"waiting", "The actor delays reappearance while the player is next to the pipe")
	room.player.global_position = start_position
	check(await wait_for_state(actor, &"emerging", 12), "Stepping away allows a fresh pipe warning")
	check(actor.global_position.distance_to(pipe_position) <= 2.1 and room.pipe.warning,
		"Reappearance starts with the fixed pipe's visual indicator")
	check(await wait_for_state(actor, &"stalk", 100), "The actor resumes pursuit after the warning")

	check(await wait_for_phase(room.clock, left, CLOCK.Phase.READY, 9 * 60), "The cooled switch can be reused")
	await pull_at(room, Vector2(511, 978))
	check(room.clock.phase(left) == CLOCK.Phase.LIT, "E starts a full new light interval")
	await press_key(KEY_P)
	check(room.clock.lit_circuits().is_empty() and room.lighting.lit_switch_ids().is_empty(), "P resets clocks and map lighting")
	check(room.player.global_position.is_equal_approx(start_position), "P returns the player to the trial start")
	check(room.player.health == room.player.max_health and not room.player.is_dead, "P restores health and revives the player")
	contacts.clear()
	await check_contact_feedback(room, contacts)
	room.queue_free()
	await process_frame
	print("NIGHT CLEANER CHECK: ", "PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)


func check_contact_feedback(room: Node2D, contacts: Array[Vector2]) -> void:
	var actor: Node2D = room.cleaner
	var effects := room.get_node("ContactEffects")
	var audio := room.get_node("ContactAudio") as AudioStreamPlayer2D
	var camera_rest: Vector2 = room.camera.offset
	var health: int = room.player.health
	var time_scale := Engine.time_scale
	check(await wait_for_contact(contacts, 240), "Staying inside the locked strike produces real contact")
	check(room.player.health == health - 1, "A real dark strike takes exactly one heart")
	check(contacts.size() == 1 and effects.get_child_count() == 1 and room.camera.offset != camera_rest,
		"True contact spawns one spark and kicks the follow camera")
	check(room.player.is_paralyzed() and room.player.has_node("ParalysisSparks"),
		"True contact starts paralysis and the attached sparks")
	var stopped_at: Vector2 = room.player.global_position
	var still_during_paralysis := true
	Input.action_press(&"move_left")
	for tick in range(ceili(0.30 * Engine.physics_ticks_per_second)):
		still_during_paralysis = still_during_paralysis and room.player.is_paralyzed()
		await physics_frame
		still_during_paralysis = still_during_paralysis and room.player.global_position.is_equal_approx(stopped_at)
	check(still_during_paralysis, "Held movement does not displace the player during the full 0.30 seconds")
	check(not room.player.is_paralyzed() and not room.player.has_node("ParalysisSparks"),
		"Paralysis and sparks end together")
	await physics_frame
	Input.action_release(&"move_left")
	check(room.player.global_position.x < stopped_at.x, "Held movement resumes on the next physics step")
	for tick in range(3):
		await physics_frame
	check(contacts.size() == 1 and effects.get_child_count() == 0 and room.camera.offset == camera_rest,
		"One strike emits one contact and its presentation settles by itself")
	check(room.player.health == health - 1, "The rest of the same swing cannot take another heart")

	await press_key(KEY_P)
	contacts.clear()
	check(await wait_for_contact(contacts, 240), "The strike can land again after P")
	await press_key(KEY_P)
	await physics_frame
	check(effects.get_child_count() == 0 and room.camera.offset == camera_rest and not audio.playing,
		"P clears an active burst, sound and offset")
	check(not room.player.is_paralyzed() and not room.player.has_node("ParalysisSparks"),
		"P clears the active movement lock and sparks")

	contacts.clear()
	check(await wait_for_state(actor, &"windup", 200), "The final trial reaches the locked windup")
	var before: Vector2 = room.player.global_position
	Input.action_press(&"move_left")
	for tick in range(24):
		await physics_frame
	Input.action_release(&"move_left")
	check(room.player.global_position.distance_to(before) >= 45.0, "The player can sidestep the telegraph")
	check(await wait_for_state(actor, &"recovery", 120), "The sidestepped swing completes")
	check(contacts.is_empty() and effects.get_child_count() == 0 and room.camera.offset == camera_rest
		and not audio.playing, "Side-stepping produces no contact feedback")
	check(not room.player.is_paralyzed() and not room.player.has_node("ParalysisSparks"),
		"Side-stepping avoids paralysis")
	check(room.player.health == health and Engine.time_scale == time_scale,
		"A dodged strike leaves health and game speed unchanged")


func check_clock() -> void:
	var clock := CLOCK.new()
	for circuit_id in [&"left_near", &"left_far", &"right_near", &"right_far"]:
		clock.register(circuit_id)
		check(clock.phase(circuit_id) == CLOCK.Phase.READY, "All four circuits begin ready")
	check(clock.pull(&"left_near") and is_equal_approx(clock.seconds_remaining(&"left_near"), 18.0),
		"A pull starts exactly 18 seconds of light")
	clock.advance(15.0)
	check(clock.phase(&"left_near") == CLOCK.Phase.WARNING and is_equal_approx(clock.seconds_remaining(&"left_near"), 3.0),
		"The warning starts with 3 seconds of light left")
	check(not clock.pull(&"left_near"), "An active circuit cannot refresh its timer")
	check(clock.pull(&"left_far") and clock.pull(&"right_near") and clock.pull(&"right_far"),
		"Every other circuit can power on during an existing warning")
	clock.advance(3.0)
	check(clock.phase(&"left_near") == CLOCK.Phase.COOLDOWN and is_equal_approx(clock.seconds_remaining(&"left_near"), 8.0),
		"Darkness starts exactly 8 seconds of cooldown")
	check(clock.lit_circuits().size() == 3 and not clock.pull(&"left_near"), "Cooldown blocks only its own switch")
	clock.advance(8.0)
	check(clock.pull(&"left_near") and clock.lit_circuits().size() == 4, "A cooled switch can be pulled again independently")


func pull_at(room: Node, position: Vector2) -> void:
	room.player.global_position = position
	await physics_frame
	await press_key(KEY_E)


func press_key(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	root.push_input(event, true)
	await process_frame


func wait_for_contact(contacts: Array[Vector2], ticks: int) -> bool:
	for tick in range(ticks):
		if not contacts.is_empty():
			return true
		await physics_frame
	return false


func wait_for_phase(clock: RefCounted, circuit: StringName, requested: CLOCK.Phase, ticks: int) -> bool:
	for tick in range(ticks):
		if clock.phase(circuit) == requested:
			return true
		await physics_frame
	return false


func wait_for_state(actor: Node2D, requested: StringName, ticks: int) -> bool:
	for tick in range(ticks):
		if actor.get_encounter_state() == requested:
			return true
		await physics_frame
	return false


func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		printerr("FAIL: ", message)
