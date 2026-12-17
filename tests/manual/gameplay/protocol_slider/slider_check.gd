extends SceneTree

const ROOM := preload("spine_slider_playtest.tscn")
const FIXTURE := preload("res://scenes/gameplay/spine_slider/slider_fixture.gd")
const JOURNEY := preload("res://scenes/gameplay/journey_save.gd")

var room
var player
var fixture: FIXTURE
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var temp_path := OS.get_temp_dir().path_join("borrowed-light-slider-%s.json" % OS.get_process_id())
	set_meta("journey_session", {"path": temp_path, "defer_save": true, "data": {
		"first_level_cleared": true, "pulse_learned": true, "blueprint_known": true,
		"spine_flow": {"first_fall": true, "hatch_open": true, "hauler_first_cleared": true},
	}})
	room = load(JOURNEY.SPINE).instantiate()
	root.add_child(room)
	while not room.is_entry_ready():
		await process_frame
	room.patrol_intro_seen = true
	room._place_at_slider()
	await frames(12)
	player = room.hero()
	fixture = room.slider_fixture
	var panel = fixture.panel
	var terminal = room.interaction_points[room.CIRCUIT]
	check(not terminal.can_interact_from(fixture.to_global(Vector2(-39, 1)), room.INTERACTION_RANGE),
		"the old position across the rail no longer operates the terminal")
	var path := [Vector2(-154, 0), Vector2(-154, -96), FIXTURE.APPROACH, FIXTURE.USE]
	for i in range(1, path.size()):
		var start := fixture.to_global(path[i - 1])
		var end := fixture.to_global(path[i])
		check(room._can_stand_at(end, 1) and not player.test_move(
			Transform2D(player.global_rotation, start), end - start), "clear left approach %d" % i)
	check(not room._can_stand_at(fixture.get_node("BenchBase").global_position, 1),
		"cabinet base blocks the player")
	check(room.interaction_panel.visible and room.interaction_label.text.ends_with("操作检修台"), "terminal within reach")
	interact()
	await frames(3)
	check(paused and panel.visible, "open terminal")
	key(KEY_DOWN)
	check(panel.step == 0 and panel.mistakes == 1, "wrong turn preserves prefix")
	await create_timer(0.75).timeout
	key(KEY_RIGHT)
	key(KEY_RIGHT)
	key(KEY_BACKSPACE)
	check(panel.step == 1, "undo")
	var patrol_time: float = fixture.guide.loop_time
	key(KEY_ESCAPE)
	check(not paused and player.controls_enabled and not room.state.receipt_learned, "cancel without unlock")
	await frames(4)
	check(fixture.guide.loop_time != patrol_time, "deck patrol resumes while the terminal is closed")
	interact()
	await frames(3)
	check(panel.step == 1 and panel.visible, "resume")
	for code in [KEY_RIGHT,KEY_DOWN,KEY_LEFT,KEY_DOWN]: key(code)
	check(panel.step == 4 and panel.charge == 0, "center requires calibration")
	key(KEY_SPACE,true)
	await create_timer(0.8).timeout
	key(KEY_SPACE,false)
	for code in [KEY_DOWN,KEY_LEFT,KEY_UP,KEY_UP]: key(code)
	check(panel.success > 0, "close circuit")
	await create_timer(1.9).timeout
	if not failed:
		check(room.state.receipt_learned and player.has_protocol, "normal interaction grants active stealth")
		check(room.status_label.text.contains("隐身已接通"), "the real journey confirms stealth at the top")
		var saved := JOURNEY.read_save(temp_path)
		check(saved.get("spine_flow", {}).get("receipt_learned", false), "current unlock writes to the journey file")
		room.save_path = ""
		room._retry()
		await frames(5)
		check(room.state.receipt_learned and fixture.completed, "retry retains unlocked protocol")
		room.state.receipt_learned = false
		room._retry()
		await frames(5)
		check(not fixture.completed and fixture.panel.step == 0 and fixture.guide.visible, "unfinished retry resets circuit")
	if not failed:
		await check_legacy()
	JOURNEY.erase(temp_path)
	print("SLIDER PLAYTEST ", "FAIL" if failed else "PASS")
	quit(int(failed))

func check_legacy() -> void:
	room.queue_free()
	await frames(4)
	room = ROOM.instantiate()
	room.transfer_payload = {"isolated": true, "state": {"receipt_learned": true}}
	root.add_child(room)
	await frames(12)
	player = room.hero()
	fixture = room.slider_fixture
	await frames(3)
	check(room.state.receipt_learned and player.has_protocol, "legacy protocol unlock remains usable")
	check(fixture.completed and not fixture.guide.visible, "legacy unlock skips the slider")

func key(code: int, down := true) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	root.push_input(event, true)

func interact() -> void:
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	Input.parse_input_event(event)

func frames(count: int) -> void:
	for index in count:
		await physics_frame
		await process_frame

func check(condition: bool, label: String) -> void:
	if not condition:
		failed = true
		push_error(label)
	else:
		print("PASS ", label)
