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
	var marker = room.map.get_node("Markers/RightNearSwitch")
	var foot: Vector2 = marker.global_position + Vector2.DOWN * 44
	player.global_position = foot
	await physics_frame
	key(KEY_E)
	assert(panel.is_open() and not player.controls_enabled)
	assert(player.has_meta(&"calibrating"))
	await physics_frame
	key(KEY_ESCAPE)
	assert(player.controls_enabled and not player.has_meta(&"calibrating"))
	for tick in 60:
		await physics_frame
	assert(not panel.is_open() and player.controls_enabled and room._calibrated.is_empty())
	key(KEY_E)
	assert(panel.is_open())
	player.apply_damage(player.health)
	assert(player.is_dead and not panel.is_open() and room._calibrated.is_empty())
	room._retry()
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
		assert(player.controls_enabled and not player.has_meta(&"calibrating")))
	for tick in 600:
		await physics_frame
		if not panel.is_open():
			break
		var reel: int = panel.current_reel()
		if reel >= 0 and panel.is_lockable(reel):
			key(KEY_SPACE)
	assert(contacts == [17] and room.lighting.is_switch_on(marker.object_id))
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
	print("THORAX_HUNT_BREAKER_PASS partial=1 resume=3 cancel=move/esc/right F17 immediate pipe=3/2/1 story=protected")
	print("THORAX_BREAKER_PASS cancel death F17 save retry direct")
	room.queue_free()
	await process_frame
	quit()
