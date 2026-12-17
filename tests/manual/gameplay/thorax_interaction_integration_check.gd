extends SceneTree
## Real input at authored stations, on a scene with no journey save. Test the
## narrow interval between the contact frame and the end of a closing animation.
const INPUTS := preload("res://tests/manual/b_combat/thorax_interactions/panel_inputs.gd")
const TRIAL := "res://tests/manual/b_combat/thorax_interactions/interaction_playtest.tscn"
var room
var rescue
var errors: Array[String] = []
var events: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok and not errors.has(label):
		errors.append(label)
		printerr("INTERACTION_FAIL ", label, " tick=", Engine.get_physics_frames())


func _commit(panel, expected: String, frame: int) -> void:
	var saved: String = rescue.snapshot().phase
	check(panel.phase_frame() == frame and paused and panel.visible, "relay at F%d" % frame)
	check(saved == expected and not rescue.is_dialogue_open() and not rescue.core_extinguished, "save before close " + expected)
	events.append(saved)
	print("MECHANICAL_COMMIT ", saved, " F", panel.phase_frame(), " paused=",paused)


func _key(code: Key) -> void:
	INPUTS.key(self, code)
	await physics_frame


func _run() -> void:
	room = load(TRIAL).instantiate()
	root.add_child(room)
	current_scene = room
	if not await INPUTS.wait_until(self, func(): return room.entry_ready and room.instruments != null, 2600):
		quit(1)
		return
	rescue = room.left_rescue
	var pipe = rescue.puzzle
	var sync = rescue.sync_puzzle
	var enemy = room.night_encounter.cleaner
	pipe.committed.connect(_commit.bind(pipe, "CLIMB", 21))
	sync.committed.connect(_commit.bind(sync, "DECISION", 25))
	await _key(KEY_F2)
	check(room.instruments.debug and room.save_path.is_empty(), "isolated F6 debug")
	await _key(KEY_1)
	check(paused and room.calibrator.is_open(), "breaker frozen")
	await _key(KEY_2)
	check(paused and pipe.visible and not room.calibrator.is_open() and Engine.time_scale == 1, "change frozen owner")
	await _key(KEY_ESCAPE)
	check(not paused and not pipe.visible and rescue.snapshot().phase == "CALIBRATE", "no premature station save")
	await _key(KEY_R)
	check(paused and pipe.visible, "retry selected station")
	await _key(KEY_P)
	check(not paused and room.selected == 0 and room.commits == [0,0,0], "clear interaction bench")
	await _key(KEY_1)
	check(await INPUTS.close_breaker(self, room.calibrator), "first breaker")
	check(room.commits == [1,0,0] and not paused and is_equal_approx(Engine.time_scale, 1.0), "power commits once")
	await _key(KEY_2)
	await _key(KEY_ESCAPE)
	# Re-enter at the station through the normal story input.
	await _key(KEY_E)
	check(paused and pipe.visible, "normal station E")
	var before: Vector2 = enemy.global_position
	var clock: Dictionary = room.night_encounter.clock.snapshot_remaining()
	var hp: int = room.player.health
	var done := await INPUTS.solve_station(self, pipe)
	check(done and not paused and rescue.phase == rescue.Phase.WAKING, "pipe close starts supply")
	check(room.player.health == hp and before.distance_to(enemy.global_position) < 1.5, "freeze chase and damage")
	check(clock == room.night_encounter.clock.snapshot_remaining(), "freeze existing light clock")
	var last := 0
	var edges := 0
	for tick in 120:
		if rescue.phase == rescue.Phase.CLIMB:
			break
		await physics_frame
		check(rescue.lit_connectors >= last, "monotone cable flow")
		if rescue.lit_connectors > last:
			edges += 1
		last = rescue.lit_connectors
	check(edges >= 4 and last == rescue._contacts.size() and rescue.phase == rescue.Phase.CLIMB, "sequential connection at well")
	check(not room.lighting.is_switch_on("p3_left_near_switch") and not room.lighting.is_switch_on("p3_left_far_switch"), "supply separate from breakers")
	var station_save: Dictionary = rescue.snapshot()
	rescue.restore_snapshot(station_save)
	check(rescue.phase == rescue.Phase.CLIMB and rescue.lit_connectors == last and not pipe.visible, "reload powered station")
	print("MECHANICAL_CABLE connectors=", last, " steps=", edges)
	await _key(KEY_3)
	await _key(KEY_ESCAPE)
	check(not paused and rescue.snapshot().phase == "SYNC" and not rescue.is_dialogue_open(), "sync abort")
	await _key(KEY_E)
	check(paused and sync.visible, "normal core E")
	check(await INPUTS.solve_cores(self, sync), "three real contacts")
	check(not paused and rescue.is_dialogue_open() and not rescue.core_extinguished and not rescue.has_left_bridge, "decision after covers")
	var save: Dictionary = rescue.snapshot()
	rescue.restore_snapshot(save)
	await physics_frame
	await physics_frame
	check(rescue.phase == rescue.Phase.DECISION and rescue.is_dialogue_open() and not sync.visible, "reload decision")
	check(events == ["CLIMB", "DECISION"] and room.commits == [1,1,1], "no duplicate puzzle event")
	await _key(KEY_P)
	await _key(KEY_2)
	room.player.apply_damage(room.player.health)
	check(room.player.is_dead and not pipe.visible and not has_meta(&"thorax_interaction_clock"), "death transfers pause ownership to menu")
	room._retry()
	check(not paused and room.player.controls_enabled and not room.player.is_dead, "clean retry")
	await _key(KEY_3)
	check(paused, "open before leaving")
	room.queue_free()
	await process_frame
	await process_frame
	check(not paused and Engine.time_scale == 1.0 and not has_meta(&"thorax_interaction_clock"), "tree exit")
	# Fast-forwarding frames does not fast-forward the audio mixer thread.
	for i in 12:
		OS.delay_msec(10)
		await process_frame
	print("THORAX_INTERACTIONS_", "PASS" if errors.is_empty() else "FAIL", " ", errors)
	quit(0 if errors.is_empty() else 1)
