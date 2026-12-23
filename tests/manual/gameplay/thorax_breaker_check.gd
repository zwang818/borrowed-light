extends SceneTree


func _initialize() -> void:
	run.call_deferred()


func key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event)


func release_with_mouse() -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_RIGHT
		event.pressed = down
		root.push_input(event)


func run() -> void:
	var room = load("res://scenes/gameplay/thorax_level.tscn").instantiate()
	root.add_child(room)
	current_scene = room
	while not room.is_entry_ready():
		await physics_frame
	var panel = room.calibrator
	var player = room.player
	var music := room.get_node("ThoraxMusic") as AudioStreamPlayer
	var base_db := music.volume_db
	var mode := music.process_mode
	var fx = room.night_encounter.cleaner.hunt.fx
	var marker = room.map.get_node("Markers/RightNearSwitch")
	var foot: Vector2 = marker.global_position + Vector2.DOWN * 44
	player.global_position = foot
	await physics_frame
	key(KEY_E)
	assert(panel.is_open() and not player.controls_enabled)
	assert(not room.switch_prompt.visible and not room.breaker_points[marker]._rectangle_focused)
	assert(paused and panel.interaction_time.mode == panel.CLOCK.Mode.FREEZE)
	assert(player.has_meta(&"calibrating"))
	for tick in 14:
		await physics_frame
	assert(paused and is_equal_approx(panel.focus, 1.0))
	assert(is_equal_approx(music.volume_db, base_db - 7.5) and is_equal_approx(fx._tone, 0.86))
	key(KEY_ESCAPE)
	assert(player.controls_enabled and not player.has_meta(&"calibrating"))
	assert(not paused and is_equal_approx(Engine.time_scale, 1.0))
	for tick in 60:
		await physics_frame
	assert(not panel.is_open() and player.controls_enabled and room._calibrated.is_empty())
	assert(is_equal_approx(music.volume_db, base_db) and music.process_mode == mode)
	assert(is_equal_approx(fx._tone, 1.0) and is_zero_approx(fx._duck))
	key(KEY_E)
	assert(panel.is_open())
	player.apply_damage(player.health)
	assert(player.is_dead and not panel.is_open() and room._calibrated.is_empty())
	assert(is_equal_approx(Engine.time_scale, 1.0) and not has_meta(panel.CLOCK.OWNER))
	room._retry()
	assert(not paused and is_equal_approx(Engine.time_scale, 1.0))
	assert(is_equal_approx(music.volume_db, base_db) and music.process_mode == mode)
	player.global_position = foot
	await physics_frame
	key(KEY_E)
	assert(panel.is_open())
	for tick in 200:
		await physics_frame
		if panel.current_reel() == 0 and panel.is_lockable(0):
			key(KEY_SPACE)
			break
	key(KEY_D)
	assert(player.controls_enabled)
	assert(not paused and is_equal_approx(Engine.time_scale, 1.0))
	assert(not player.has_meta(&"calibrating"))
	var partial := room._facility_snapshot() as Dictionary
	assert(partial.breaker_locks[marker.object_id] == 1)
	for tick in 60:
		await physics_frame
	assert(not panel.is_open() and not room.lighting.is_switch_on(marker.object_id))
	key(KEY_E)
	assert(panel.get_reel_state(0) == &"reel_locked")
	var contacts := []
	panel.powered.connect(func():
		contacts.append(panel.phase_frame())
		assert(not paused and is_equal_approx(Engine.time_scale, 0.15))
		assert(player.controls_enabled and not player.has_meta(&"calibrating")))
	for tick in 600:
		await physics_frame
		if not panel.is_open():
			break
		var reel: int = panel.current_reel()
		if reel >= 0 and panel.is_lockable(reel):
			key(KEY_SPACE)
	assert(contacts == [17] and room.lighting.is_switch_on(marker.object_id))
	assert(is_equal_approx(music.volume_db, base_db) and music.process_mode == mode)
	assert(is_equal_approx(fx._tone, 1.0) and is_zero_approx(fx._duck))
	assert(not panel.is_open() and player.controls_enabled)
	var saved: Dictionary = room.save_data.snapshot.room
	room._calibrated.clear()
	room._restore_facilities(saved)
	room._retry()
	player.global_position = foot
	await physics_frame
	key(KEY_E)
	assert(not panel.is_open() and room.lighting.is_switch_on(marker.object_id))
	# Test the three pre-emergence clips against the circuit's own save/restore clock.
	var vent = room.night_encounter._pipes[StringName(marker.object_id)]
	room.lighting.timed_clock.restore_remaining({marker.object_id: 10.9})
	for tick in 2:
		await physics_frame
	assert(vent.clip == &"" and not vent._overlay.visible)
	room.lighting.timed_clock.restore_remaining({marker.object_id: 25.9})
	for tick in 840:
		await physics_frame
		if vent._resident.get_encounter_state() == &"waiting":
			break
	assert(vent._resident.get_encounter_state() == &"waiting")
	for step in 3:
		room.lighting.timed_clock.restore_remaining({marker.object_id: 10.85 - step})
		for tick in 3:
			await physics_frame
		assert(vent.clip == [&"pipe_red_eyes", &"pipe_warning", &"pipe_ready"][step])
		assert(vent._overlay.visible and vent.frame >= 1)
		assert(room.lighting.is_switch_on(marker.object_id))
	room._retry()
	assert(vent.clip == &"" and not vent.warning and not vent._overlay.visible)
	# A saved partial latch belongs to the specific circuit and survives loss of control.
	room._restore_facilities(partial)
	player.global_position = foot
	await physics_frame
	key(KEY_E)
	assert(panel.get_reel_state(0) == &"reel_locked")
	for tick in 380:
		await physics_frame
		var reel: int = panel.current_reel()
		if reel >= 0 and panel.is_lockable(reel):
			key(KEY_SPACE)
		if panel.phase == &"power_on" and panel.phase_frame() >= 14:
			break
	assert(panel.phase == &"power_on" and panel.phase_frame() < 17)
	release_with_mouse()
	assert(not paused and is_equal_approx(Engine.time_scale, 1.0))
	assert(player.controls_enabled and not room.lighting.is_switch_on(marker.object_id))
	for tick in 52:
		await physics_frame
	assert(not panel.is_open() and room._locked_reels[marker.object_id] == 3 and contacts == [17])
	room._retry()
	player.global_position = foot
	await physics_frame
	key(KEY_E)
	assert(panel.is_open() and panel.get_reel_state(2) == &"reel_locked")
	for tick in 140:
		await physics_frame
		if room.lighting.is_switch_on(marker.object_id):
			break
	assert(contacts == [17, 17] and player.controls_enabled)
	assert(panel.phase_frame() == 17 and panel.is_open())
	# A story lock can take over during the half-second cover animation.
	# The obsolete close callback must neither undo it nor expose the player.
	room.left_rescue.speak_at_gate()
	for tick in 75:
		await physics_frame
	assert(room.left_rescue.is_dialogue_open() and not player.controls_enabled and not player.has_meta(&"calibrating"))
	assert(not panel.is_open() and room.night_encounter.cleaner.hunt.protected)
	room._retry()
	await physics_frame
	assert(player.controls_enabled and not room.left_rescue.is_dialogue_open() and not player.has_meta(&"calibrating"))
	await four_switches(room)
	await separate_left_handles(room)
	print("THORAX_HUNT_BREAKER_PASS partial=1 resume=3 cancel=move/esc/right F17 immediate pipe=3/2/1 story=protected")
	print("THORAX_BREAKER_PASS cancel death F17 save retry direct")
	room.queue_free()
	await process_frame
	# The audio mixer uses wall time even in accelerated headless runs.
	if DisplayServer.get_name() == "headless":
		OS.delay_msec(90)
		await process_frame
	quit()


func four_switches(room) -> void:
	# Fixtures move to the handle. The four switches, their inputs, the
	# independent clocks and the incoming attacks all use production code.
	room._restore_facilities({"thorax_twin": {"phase": "UNCOVER"}})
	var clock = room.night_encounter.clock
	var first: String = ""
	var panel = room.calibrator
	for node in ["RightNearSwitch", "RightFarSwitch", "LeftNearSwitch", "LeftFarSwitch"]:
		var marker = room.map.get_node("Markers/" + node)
		var circuit := String(marker.object_id)
		room.player.global_position = marker.global_position + Vector2.DOWN * 44
		await physics_frame
		assert(not room.player.is_dead and not room.player.is_paralyzed())
		key(KEY_E)
		assert(panel.is_open() and paused)
		var before: float = clock.seconds_remaining(first)
		var pos: Vector2 = room.night_encounter.cleaner.global_position
		for t in 30:
			await physics_frame
		assert(not paused and is_equal_approx(Engine.time_scale, 0.15))
		assert(is_equal_approx(clock.seconds_remaining(first), before))
		assert(room.night_encounter.cleaner.global_position.is_equal_approx(pos))
		for t in 30:
			await physics_frame
		if not first.is_empty():
			assert(absf(before - clock.seconds_remaining(first) - 0.075) < 0.006)
		for t in 380:
			if not panel.is_open():
				break
			var i: int = panel.current_reel()
			if i >= 0 and panel.is_lockable(i):
				key(KEY_SPACE)
			await physics_frame
		assert(not panel.is_open() and not paused and is_equal_approx(Engine.time_scale, 1.0))
		assert(room.lighting.is_switch_on(circuit) and circuit in room._calibrated)
		assert(not has_meta(panel.CLOCK.OWNER) and not room.player.has_meta(&"calibrating"))
		if first.is_empty():
			first = circuit
		print("BREAKER_CHAIN ", circuit, " first_lamp_seconds=", clock.seconds_remaining(first),
			" HP=", room.player.health)
	assert(room._calibrated.size() == 4 and room.lighting.is_switch_on(first))


func separate_left_handles(room) -> void:
	var near = room.map.get_node("Markers/LeftNearSwitch")
	var backup = room.map.get_node("Markers/TwinReleaseLever")
	var snapshot: Dictionary = room._facility_snapshot()
	snapshot.lit_switches = []
	snapshot.escort_lights = {}
	room._restore_facilities(snapshot)
	assert(near.object_id in room._calibrated and backup.object_id not in room._calibrated)
	assert(room._breaker_prompt(backup.object_id) == "校准电闸  0/3")
	room.player.global_position = backup.global_position + Vector2.DOWN * 15
	await physics_frame
	key(KEY_E)
	assert(room.calibrator.is_open())
	for tick in 300:
		await physics_frame
		if room.calibrator.current_reel() == 0 and room.calibrator.is_lockable(0):
			key(KEY_SPACE)
			break
	key(KEY_ESCAPE)
	await physics_frame
	room._restore_facilities(room._facility_snapshot())
	assert(room._locked_reels.get(backup.object_id) == 1 and not room._locked_reels.has(near.object_id))
	assert(room._breaker_prompt(backup.object_id) == "校准电闸  1/3")
	assert(room._breaker_prompt(near.object_id) == "拉下左近电闸")
	var lighting = room.lighting
	var clock = lighting.timed_clock
	var lamp = room.map.get_node("Markers/LeftNearLight").get_child(0)
	var center: Vector2 = lamp.to_global(lamp.spill_offset)
	for pair in [[near, backup], [backup, near]]:
		lighting.reset_timed_switches()
		var first = pair[0]
		var second = pair[1]
		assert(lighting.pull_switch(first.global_position + Vector2.DOWN * 15))
		assert(lighting.can_pull_switch(second.object_id) and not lighting.is_switch_on(second.object_id))
		clock.advance(10.0)
		assert(lighting.pull_switch(second.global_position + Vector2.DOWN * 15))
		clock.advance(8.5)
		room._restore_facilities(room._facility_snapshot())
		assert(clock.phase(first.object_id) == clock.Phase.COOLDOWN and clock.phase(second.object_id) == clock.Phase.LIT)
		assert(lamp._powered and lighting.circuit_covers(near.object_id, center))
		clock.advance(8.0)
		assert(lighting.can_pull_switch(first.object_id) and not lighting.can_pull_switch(second.object_id))
		clock.advance(2.0)
		assert(not lamp._powered and lighting.pull_switch(first.global_position + Vector2.DOWN * 15))
		assert(clock.phase(second.object_id) == clock.Phase.COOLDOWN and lamp._powered)
	print("THORAX_SEPARATE_LEFT_HANDLES_PASS")
