extends SceneTree
## Automated keyboard operator for the actual deck. Uses the same interact and
## lock events as F6. No game state, clock, actor, or reel phase is injected.
## --headless --fixed-fps 24 --script res://tests/manual/b_combat/power_calibrator/record_demo.gd
## Capture: omit --headless, use --disable-render-loop --write-movie <temp.avi>
## before --script, then append -- frames=<empty-directory> for RGB + AVI audio.

const ROOM := preload("res://tests/manual/b_combat/power_calibrator/deck.tscn")
const SHOTS := [0, 1, 1, 2]
const GOALS := [true, false, true, true]
const EARLIEST := [2.58, 3.38, 4.31, 6.38]
# Let the legacy slow patrol reach the switch before pulling, now that
# calibration runs in bullet time. Keep all relative reel timings intact.
const APPROACH := 5.9
const DURATION := 11.0 + APPROACH
const FRAME_SIZE := Vector2i(1920, 1080)

var room
var panel
var output := ""
var frame_count := 0
var elapsed := 0.0
var attempts := 0
var power_time := -1.0
var power_events := 0
var close_events := 0
var retreat_time := -1.0
var charge_time := -1.0
var roller_sparks := 0
var reached_pipe := false
var errors: Array[String] = []


func _initialize() -> void:
	for option in OS.get_cmdline_user_args():
		if option.begins_with("frames="):
			output = option.trim_prefix("frames=")
	if not output.is_empty():
		if DisplayServer.get_name() == "headless" or not DirAccess.dir_exists_absolute(output):
			printerr("A real display and an existing capture directory are required")
			quit(1)
			return
		if not DirAccess.get_files_at(output).is_empty():
			printerr("Pass an empty directory for frame capture")
			quit(1)
			return
		# Movie Maker here uses the project's 1152x648 size even with --resolution.
		# Read the lossless full-size framebuffer and pair it with that run's PCM.
		root.content_scale_size = FRAME_SIZE
		root.size = FRAME_SIZE
		RenderingServer.viewport_set_update_mode(root.get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_ALWAYS)
		process_frame.connect(_capture)
	_run.call_deferred()


func _capture() -> void:
	RenderingServer.force_draw(false)
	var image := root.get_texture().get_image()
	if image == null or image.get_size() != FRAME_SIZE:
		printerr("Expected native 3x framebuffer ", FRAME_SIZE)
		quit(1)
		return
	if image.save_png(output.path_join("%04d.png" % frame_count)) != OK:
		printerr("Cannot save framebuffer ", frame_count)
		quit(1)
		return
	frame_count += 1


func _run() -> void:
	room = ROOM.instantiate()
	room.progress_file = ""
	root.add_child(room)
	current_scene = room
	for _i in 600:
		if room.entry_ready:
			break
		await physics_frame
	if not room.entry_ready:
		printerr("DECK_NOT_READY")
		quit(1)
		return
	panel = room.panel
	if room.unlocked:
		errors.append("demo must start with an uncalibrated breaker")
	panel.attempted.connect(_result)
	panel.powered.connect(_power)
	panel.closed.connect(_closed)
	panel.cue.connect(_event)
	room.cleaner.encounter_state_changed.connect(_cleaner_state)
	room.cleaner.attack_contact.connect(_hit)
	print("DECK_READY capture=", frame_count, " frame=", Engine.get_process_frames(), " size=", root.get_visible_rect().size)
	var opened := false
	var ticks := Engine.physics_ticks_per_second
	for tick in ceili(ticks * DURATION):
		elapsed = float(tick) / ticks
		if not panel.is_open() and (not is_equal_approx(Engine.time_scale, 1.0) or paused):
			errors.append("scene clock leaked outside calibration")
			break
		if not opened and elapsed >= APPROACH + 0.5:
			opened = true
			_tap(KEY_E)
			print("OPEN t=", elapsed)
		if attempts < SHOTS.size() and elapsed >= APPROACH + EARLIEST[attempts]:
			var reel: int = SHOTS[attempts]
			if panel.current_reel() == reel and panel.is_lockable(reel) == GOALS[attempts]:
				# Aim for the actual notch centre. The mistake also requires a
				# visibly off-centre reel instead of a one-frame near miss.
				var phase: int = panel.get_roll_frame(reel)
				if phase == 0 or (not GOALS[attempts] and phase in range(5, 20)):
					var previous := attempts
					print("KEY_SPACE t=", elapsed, " reel=", reel, " frame=", phase, " capture=", frame_count)
					_tap(KEY_SPACE)
					if attempts == previous:
						errors.append("lock key not acknowledged")
						break
		await physics_frame
	if attempts != 4 or roller_sparks != 1 or power_events != 1 or close_events != 1:
		errors.append("expected three locks, one miss, one power event and one successful close")
	if not room.unlocked or not room.powered or panel.is_open():
		errors.append("deck must be lit, calibration remembered and cover closed")
	var exposure := retreat_time - power_time
	if charge_time < 0.0 or not reached_pipe or exposure < 0.96 or exposure > 1.40:
		errors.append("check windup, light exposure and retreat to pipe")
	print("CALIBRATOR_DEMO_", "PASS" if errors.is_empty() else "FAIL",
		" attempts=", attempts, " power=", power_time, " retreat=", retreat_time, " exposure=", exposure,
		" pipe=", reached_pipe, " messages=", errors)
	await process_frame
	if process_frame.is_connected(_capture):
		process_frame.disconnect(_capture)
		print("CAPTURED frames=", frame_count)
	# Release live audio voices after the final rendered frame. In accelerated
	# headless tests the mixer may still be processing the last relay clicks.
	room.queue_free()
	await process_frame
	if DisplayServer.get_name() == "headless":
		OS.delay_msec(90)
		await process_frame
	quit(0 if errors.is_empty() else 1)


func _tap(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = down
		root.push_input(event, true)


func _result(reel: int, accepted: bool) -> void:
	print("ATTEMPT t=", elapsed, " reel=", reel, " success=", accepted)
	if attempts >= SHOTS.size() or SHOTS[attempts] != reel or GOALS[attempts] != accepted:
		errors.append("unexpected reel or lock result")
	attempts += 1


func _event(event: StringName, reel: int) -> void:
	if event == &"sparks" and reel == 1:
		roller_sparks += 1
	print("CUE t=", elapsed, " name=", event, " reel=", reel, " capture=", frame_count)


func _power() -> void:
	power_events += 1
	power_time = elapsed
	print("POWERED t=", elapsed, " frame=", panel.phase_frame(), " capture=", frame_count)
	if panel.phase != &"power_on" or panel.phase_frame() != 17:
		errors.append("power must be emitted at POWER_ON F17")
	if not room.unlocked or not room.lighting.is_switch_on(room.breaker.object_id):
		errors.append("F17 must unlock the actual live circuit")


func _closed(success: bool) -> void:
	if success:
		close_events += 1
	print("CLOSED t=", elapsed, " success=", success)


func _cleaner_state(state: StringName) -> void:
	print("CLEANER t=", elapsed, " state=", state, " at=", room.cleaner.global_position)
	if state == &"windup":
		charge_time = elapsed
	elif state == &"retreat":
		retreat_time = elapsed
	elif state == &"entering_pipe" and retreat_time > power_time:
		reached_pipe = true


func _hit(_at: Vector2) -> void:
	errors.append("cleaner landed a blow during the demonstration")
