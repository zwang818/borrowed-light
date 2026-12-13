extends "res://tests/manual/b_combat/thorax_mainframe/four_phase/playthrough.gd"
## Drive the formal arena with B's ordinary input operator, through the real exit.
const JOURNEY := preload("res://scenes/gameplay/journey_save.gd")
const ARENA := preload("res://scenes/gameplay/thorax_finale.tscn")
const ENTRY := preload("res://scenes/gameplay/core_entry.tscn")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var path := args[0] if args.size() else "user://test_boss_%d.json" % OS.get_process_id()
	variant = "zero_pressure"
	room = ARENA.instantiate()
	room.transfer_payload = {"path": path, "data": {
		"blueprint_known": true, "pulse_learned": true, "workshop_seen": true,
		"first_level_cleared": true, "ducts": [], "explored": [],
		"spine_flow": {"assembled": true, "completed": true, "ammo": 0},
		"thorax_flow": {"phase": "ready"},
		"snapshot": {"player": {"health": 5, "global_position": [1165,741]}, "enemies": {},
			"room": {"thorax_twin": {"phase": "COMPLETE"}}}}}
	root.add_child(room)
	current_scene = room
	if not await await_room():
		quit(1)
		return
	boss = room.boss
	player = room.player
	navigator = NAV.new(player, room.arena_bounds)
	room.encounter_completed.connect(func(): signal_count += 1)
	boss.weapon_contact.connect(observe_contact)
	player.pulse_gun.wave_resolved.connect(observe_pulse_trace)
	room.on_entry_revealed()
	var ok := await play_match()
	stop_inputs()
	if not ok:
		fail("Formal fight failed")
		return
	if await wait_for_scene(ENTRY.resource_path):
		var saved := JOURNEY.read_save(path)
		ok = saved.get("scene") == JOURNEY.CORE and saved.thorax_flow.phase == "open"
		print("THORAX_CORE_ENTRY_", "PASS" if ok else "FAIL")
		if ok:
			var entry = current_scene
			entry.player.global_position = Vector2(10, 34)
			entry._home()
			ok = await wait_for_scene("res://scenes/main.tscn")
			if ok:
				current_scene.game_save_path = path
				current_scene._continue_journey()
				ok = await wait_for_scene(ENTRY.resource_path)
			if ok:
				ok = current_scene.player.global_position.distance_to(Vector2(10,34)) < 3
			print("THORAX_CORE_CONTINUE_", "PASS" if ok else "FAIL")
		JOURNEY.erase(path)
		current_scene.queue_free()
		await process_frame
		quit(0 if ok else 1)
		return
	printerr("Core transfer timed out")
	quit(1)


func wait_for_scene(path: String) -> bool:
	var deadline := Time.get_ticks_msec() + 90000
	while Time.get_ticks_msec() < deadline:
		if current_scene != null and current_scene.scene_file_path == path and not root.has_node("EntryLoading"):
			return true
		await process_frame
	return false
