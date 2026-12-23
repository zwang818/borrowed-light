extends SceneTree
## Start a fresh third level without moving, interacting with the twin or loading a save.


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var room = load("res://scenes/gameplay/thorax_level.tscn").instantiate()
	root.add_child(room)
	current_scene = room
	for tick in 1800:
		if room.is_entry_ready():
			break
		await physics_frame
	var passed: bool = room.is_entry_ready() and await check_patrol(room)
	room.queue_free()
	await process_frame
	print("THORAX_ENTRY_PATROL_", "PASS" if passed else "FAIL")
	quit(0 if passed else 1)


func check_patrol(room: Node2D) -> bool:
	var encounter = room.night_encounter
	var actors: Dictionary = encounter._actors_by_circuit
	if actors.size() != 4:
		push_error("Expected four cleaners at entry, found %d" % actors.size())
		return false
	var distances := {}
	var starts := {}
	for actor in actors.values():
		distances[actor] = 0.0
	for tick in 3 * Engine.physics_ticks_per_second:
		await physics_frame
		for actor in actors.values():
			if actor.get_node("BodySprite").is_visible_in_tree():
				var start: Vector2 = starts.get_or_add(actor, actor.global_position)
				distances[actor] = maxf(distances[actor], start.distance_to(actor.global_position))
	for actor in actors.values():
		print("ENTRY_PATROL ", actor.name, " displacement=", distances[actor])
		if distances[actor] < 12.0:
			return false
	if room.left_rescue.phase != room.left_rescue.Phase.GATE:
		return false
	# The upper patrol follows the player down to the middle breaker.
	var upper = encounter.blocker
	var middle = room.map.get_node("Markers/LeftNearSwitch")
	upper.global_position = middle.global_position + Vector2(-48, 40)
	if not encounter.clock.pull(middle.object_id):
		return false
	for tick in roundi(1.3 * Engine.physics_ticks_per_second):
		await physics_frame
	if upper.get_encounter_state() != upper.RETREAT:
		push_error("Middle lamps did not repel the upper cleaner")
		return false
	for tick in 4 * Engine.physics_ticks_per_second:
		await physics_frame
	if upper.get_encounter_state() != upper.WAITING:
		push_error("Upper cleaner did not stay sheltered under middle lamps")
		return false
	print("MIDDLE_BREAKER_UPPER_RETREAT_PASS")
	room.lighting.reset_timed_switches()
	for tick in 3 * Engine.physics_ticks_per_second:
		await physics_frame
	for circuit in actors:
		if not encounter.clock.pull(circuit):
			push_error("Could not switch on %s" % circuit)
			return false
	for tick in roundi(1.3 * Engine.physics_ticks_per_second):
		await physics_frame
		if tick < roundi(0.3 * Engine.physics_ticks_per_second):
			for actor in actors.values():
				if actor.get_encounter_state() in [actor.RETREAT, actor.ENTERING_PIPE, actor.WAITING]:
					push_error("%s retreated on first exposure" % actor.name)
					return false
	for actor in actors.values():
		print("ENTRY_LIGHT ", actor.name, " state=", actor.get_encounter_state())
		if actor.get_encounter_state() not in [actor.RETREAT, actor.ENTERING_PIPE, actor.WAITING]:
			return false
	return true
