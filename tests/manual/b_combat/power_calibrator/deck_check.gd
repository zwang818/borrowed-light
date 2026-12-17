extends SceneTree
## F6 host integration tests. Run with --headless --fixed-fps 60.
## Drive the same keys as a player. No fixture changes to reels, foes or HP.
const ROOM := preload("res://tests/manual/b_combat/power_calibrator/deck.tscn")
const CIRCUIT := "p3_left_near_switch"

var room
var failures: Array[String] = []
var hits := 0
var power_events := 0


func _initialize() -> void:
	_run.call_deferred()


func _key(code: Key, shift := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.pressed = down
		event.physical_keycode = code
		event.shift_pressed = shift
		root.push_input(event, true)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		printerr(message)
		failures.append(message)


func _off() -> bool:
	return not room.panel.is_open() and not room.powered and not room.lighting.is_switch_on(CIRCUIT)


func _run() -> void:
	room = ROOM.instantiate()
	room.progress_file = ""
	root.add_child(room)
	current_scene = room
	for i in 900:
		if room.entry_ready:
			break
		await physics_frame
	if not room.entry_ready:
		printerr("Calibration room never finished preparing")
		quit(1)
		return
	room.cleaner.attack_contact.connect(func(_point): hits += 1)
	room.panel.powered.connect(func(): power_events += 1)
	for delay in [32, 85]:
		_key(KEY_E)
		await _ticks(delay)
		_check(room.panel.is_open(), "Open the panel before canceling")
		_key(KEY_ESCAPE)
		await _ticks(66)
		_check(_off() and not room.unlocked, "Cancellation cannot power or unlock the breaker")

	_key(KEY_P)
	_key(KEY_E)
	var full_hp: int = room.player.max_health
	_check(paused, "Opening freezes the deck immediately")
	await _ticks(60)
	_check(not paused and is_equal_approx(Engine.time_scale, 0.15), "Hold becomes bullet time")
	# Leave it idle for the same world-time budget, allowing the real hunter to attack.
	for tick in ceili((600 + 120 * full_hp) / 0.15):
		if room.player.is_dead:
			break
		await physics_frame
	_check(room.player.is_dead and _off() and not room.unlocked and hits == full_hp, "Patrol still acts during calibration")
	_check(not paused and is_equal_approx(Engine.time_scale, 1.0), "Death releases the breaker clock")
	_key(KEY_P)
	_check(not room.player.is_dead and _off() and not room.unlocked and room.player.health == full_hp, "Retry after death")

	_key(KEY_E)
	for i in 410:
		var target: int = room.panel.current_reel()
		if target >= 0 and room.panel.is_lockable(target):
			_key(KEY_SPACE)
		if room.powered:
			break
		await physics_frame
	_check(room.unlocked and room.powered and room.lighting.is_switch_on(CIRCUIT)
		and power_events == 1 and room.panel.phase_frame() == 17, "Unlock only on physical pull at F17")
	await _ticks(15)
	_key(KEY_P)
	await _ticks(162)
	_check(room.unlocked and _off() and room.light_age == 0.0 and power_events == 1 and room.cleaner.get_encounter_state() == &"stalk",
		"Reset must clear the previous power and exposure states")
	_check(room.bus._fixtures.all(func(lamp): return not lamp._powered), "Reset all copper bus fixtures")
	_key(KEY_E)
	_check(room.unlocked and not room.panel.is_open() and room.powered and room.lighting.is_switch_on(CIRCUIT)
		and power_events == 1, "P during cover closure preserves direct operation")
	_key(KEY_P, true)
	_check(not room.unlocked and _off(), "Shift+P clears calibration even immediately after a direct pull")
	_key(KEY_E)
	_check(room.panel.is_open() and not room.powered, "The next E reopens the cleared panel")
	_key(KEY_P)
	print("CALIBRATOR_DECK_LIFECYCLE_", "PASS" if failures.is_empty() else "FAIL",
		" hits=", hits, " power=", power_events, " failures=", failures)
	room.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
