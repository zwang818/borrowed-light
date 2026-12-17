extends SceneTree
## --headless --fixed-fps <30|60|120> --script res://tests/manual/gameplay/interaction_time_check.gd
## Exercise a pausable physics consumer next to the live UI. No seeks or mock clocks.
const CLOCK := preload("res://scenes/gameplay/interaction_time_controller.gd")
const PANEL := preload("res://power_calibrator/calibrator.tscn")
const PERIODS := [2.1, 1.8, 1.5]

class World extends Node:
	var elapsed := 0.0
	var biggest := 0.0
	func _physics_process(delta: float) -> void:
		elapsed += delta
		biggest = maxf(biggest, delta)

var errors: Array[String] = []
var world := World.new()
var panel
var commits := 0
var tick := 1.0 / Engine.physics_ticks_per_second
var rate := Engine.physics_ticks_per_second


func _initialize() -> void:
	_run.call_deferred()


func _expect(value: bool, label: String) -> void:
	if not value and not errors.has(label):
		errors.append(label)
		printerr("INTERACTION_TIME_FAIL ", label, " tick=", Engine.get_physics_frames())


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.pressed = down
		event.physical_keycode = code
		root.push_input(event, true)


func _contact() -> void:
	commits += 1
	_expect(panel.phase_frame() == 17 and not paused, "F17 releases freeze")
	_expect(is_equal_approx(Engine.time_scale, 0.15), "F17 starts recovery at 15 percent")


func _run() -> void:
	root.add_child(world)
	current_scene = world
	panel = PANEL.instantiate()
	world.add_child(panel)
	panel.enable_interaction_time()
	panel.allow_emergency_release = true
	panel.powered.connect(_contact)
	await physics_frame
	_expect(panel.open_panel(), "first operation accepted")
	_expect(not panel.open_panel(), "duplicate refused")
	var modal := CLOCK.new()
	world.add_child(modal)
	_expect(not modal.begin_pause(world), "one exclusive time owner")
	var origin := world.elapsed
	await _ticks(roundi(rate * 0.5) - 1)
	_expect(paused and panel.phase_frame() > 1 and world.elapsed == origin, "half second opening freeze")
	await physics_frame
	_expect(not paused and is_equal_approx(Engine.time_scale, 0.15), "enter slow motion")
	await _ticks(roundi(rate * (16.0 / 24.0 - 0.50)))
	_expect(panel.phase == &"roll", "opening takes sixteen real frames")
	var start := world.elapsed
	var seeds: Array[int] = []
	for index in 3:
		seeds.append(panel.get_roll_frame(index))
	for i in range(1, roundi(rate * 2.1) + 1):
		await physics_frame
		for index in 3:
			if i == roundi(rate * PERIODS[index]):
				_expect(seeds[index] == panel.get_roll_frame(index), "real reel period " + str(index))
	_expect(absf(world.elapsed - start - 2.1 * 0.15) < tick, "world timer at 15 percent")
	_key(KEY_SPACE)
	_expect(not paused and panel.get_reel_state(0) == &"lock_fail", "failed contact never freezes")
	var locks := 0
	var lever_hold := 0
	var latch_begin := 0
	for i in rate * 12:
		if commits > 0:
			break
		if panel.phase == &"power_on":
			lever_hold += 1
			_expect(paused and panel.phase_frame() <= 16, "lever hold until physical stop")
		if latch_begin > 0 and not paused:
			var held := (i - latch_begin) * tick
			_expect(absf(held - 0.12) <= tick, "latch duration")
			latch_begin = 0
		var reel: int = panel.current_reel()
		if reel >= 0 and panel.is_lockable(reel):
			_key(KEY_SPACE)
			_expect(paused, "success freezes")
			latch_begin = i
			locks += 1
		await physics_frame
	_expect(locks == 3 and commits == 1 and absf(lever_hold * tick - 16.0 / 24.0) < tick + 0.0001, "three locks and one power event")
	var previous := Engine.time_scale
	for i in roundi(rate * 0.30):
		await physics_frame
		_expect(not paused and Engine.time_scale > previous, "monotone speed recovery")
		previous = Engine.time_scale
	_expect(is_equal_approx(Engine.time_scale, 1.0) and not has_meta(CLOCK.OWNER), "recover in 0.30 seconds")
	await _ticks(rate)
	_expect(world.biggest <= tick + 0.0001 and not panel.is_open(), "no catch-up step")
	Engine.time_scale = 0.5
	for delay in [4, 56, 72]:
		_expect(panel.open_panel(), "interruptible reopen")
		await _ticks(delay)
		_key(KEY_D)
		_expect(not paused and is_equal_approx(Engine.time_scale, 0.5), "immediate move release")
		await _ticks(rate)
	paused = true
	_expect(not panel.open_panel(), "menu pause blocks open")
	_expect(modal.begin_pause(world), "full-pause interaction")
	modal.release()
	_expect(paused, "leave preexisting pause untouched")
	paused = false
	_expect(panel.open_panel(), "start prior to scene exit")
	await _ticks(rate)
	_expect(is_equal_approx(Engine.time_scale, 0.075), "debug speed respected")
	panel.queue_free()
	await process_frame
	await process_frame
	_expect(not paused and is_equal_approx(Engine.time_scale, 0.5) and not has_meta(CLOCK.OWNER), "exit restores prior speed")
	Engine.time_scale = 1.0
	world.queue_free()
	await process_frame
	print("INTERACTION_TIME_", "PASS" if errors.is_empty() else "FAIL", " periods=", PERIODS,
		" slow_world_s=", 2.1 * 0.15, " contacts=", commits, " locks=", locks, " hold_ticks=", lever_hold,
		" physics_hz=", rate, " errors=", errors)
	quit(0 if errors.is_empty() else 1)
