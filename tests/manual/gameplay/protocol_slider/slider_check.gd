extends SceneTree

const ROOM := preload("spine_slider_playtest.tscn")
const FIXTURE := preload("slider_fixture.gd")
const JOURNEY := preload("res://scenes/gameplay/journey_save.gd")

var room
var player
var fixture: FIXTURE
var failed := false
var screenshots := false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	screenshots = DisplayServer.get_name() != "headless"
	root.size = Vector2i(1280, 720)
	room = ROOM.instantiate()
	root.add_child(room)
	await frames(12)
	player = room.hero()
	fixture = room.slider_fixture
	check(fixture.stage == FIXTURE.Stage.PATROL, "guide starts on patrol")
	await shoot()
	check(fixture.stage == FIXTURE.Stage.PATROL and fixture.target.durability == 2, "early shot cannot kill")
	await frames(ceilf(room.demo_cleaner.loop_duration * 60.0))
	check(fixture.stage == FIXTURE.Stage.EXPOSED, "guide parks after one loop")
	room._interact("SliderSocket")
	check(not room.state.receipt_learned, "empty socket cannot unlock")
	await shoot()
	await shoot()
	await frames(20)
	check(fixture.stage == FIXTURE.Stage.RAIL, "real directional pulses drop the slider")
	if not failed:
		await push_and_dock()
	if not failed:
		var temp_path := OS.get_temp_dir().path_join("borrowed-light-slider-%s.json" % OS.get_process_id())
		room.save_path = temp_path
		var interact := InputEventAction.new()
		interact.action = &"interact"
		interact.pressed = true
		Input.parse_input_event(interact)
		await frames(48)
		check(room.state.receipt_learned and player.has_protocol, "normal interaction grants active stealth")
		var saved := JOURNEY.read_save(temp_path)
		check(saved.get("spine_flow", {}).get("receipt_learned", false), "current unlock writes to the journey file")
		room.save_path = ""
		DirAccess.remove_absolute(temp_path)
		room._retry()
		await frames(5)
		check(room.state.receipt_learned and fixture.stage == FIXTURE.Stage.DOCKED, "retry retains unlocked protocol")
		room.state.receipt_learned = false
		room._retry()
		await frames(5)
		check(fixture.stage == FIXTURE.Stage.PATROL and not fixture.model.visible and fixture.block.collision_layer == 0, "unfinished retry resets the fixture")
	if not failed:
		await check_legacy()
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
	check(fixture.stage == FIXTURE.Stage.DOCKED and not fixture.guide.visible, "legacy unlock skips the slider")

func push_and_dock() -> void:
	await capture("01-rail")
	room._interact("SliderRelease")
	check(fixture.stage == FIXTURE.Stage.RAIL and player.controls_enabled, "rail push keeps normal movement")
	for index in range(1, fixture.route.size()):
		var start := fixture.route[index - 1]
		var tangent := start.direction_to(fixture.route[index])
		await walk_to(start - tangent * 34 + tangent.orthogonal() * 36)
		await walk_to(start - tangent * 34)
		for frame in 200:
			if fixture.route_index != index:
				break
			push_toward(tangent)
			await frames(1)
		set_move(Vector2.ZERO)
		check(fixture.lit_segments == index, "contact push lights rail segment %s" % index)
		if index == 2:
			await capture("04-rail-turn")
		if failed:
			return
	check(fixture.stage == FIXTURE.Stage.RELEASE, "one full lap unlocks release")
	interact()
	await frames(3)
	check(fixture.stage == FIXTURE.Stage.FLOOR, "interact releases the cube from the rail")
	if failed:
		return
	await walk_to(Vector2(-35, 32))
	await walk_to(Vector2(-10, 32))
	for frame in 100:
		if fixture.block.position.y <= FIXTURE.RAIL_END + 0.8:
			break
		push_toward(Vector2.UP)
		await frames(1)
	set_move(Vector2.ZERO)
	check(fixture.block.position.y <= FIXTURE.RAIL_END + 0.8, "free push moves cube off the rail")
	await walk_to(Vector2(-40, -24))
	await walk_to(Vector2(-40, FIXTURE.RAIL_END))
	await walk_to(Vector2(-30, FIXTURE.RAIL_END))
	for frame in 400:
		if fixture.stage == FIXTURE.Stage.SEATING:
			break
		push_toward(Vector2.RIGHT)
		await frames(1)
		if frame == 44:
			await capture("02-floor")
	set_move(Vector2.ZERO)
	check(fixture.stage == FIXTURE.Stage.SEATING, "contact push enters the socket")
	await frames(35)
	await capture("05-sinking")
	await frames(75)
	check(fixture.stage == FIXTURE.Stage.DOCKED and fixture.socket.charge >= 0.99, "native socket and seated cube light up")
	await capture("03-docked")

func push_toward(axis: Vector2) -> void:
	var side := axis.orthogonal()
	var error := (fixture.block.position - fixture.to_local(player.global_position)).dot(side)
	var desired := (axis + side * clampf(error * 0.13, -0.8, 0.8)).rotated(fixture.global_rotation)
	var best := Vector2.ZERO
	var score := -INF
	for input in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN,
			Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var alignment: float = player.map_movement_direction(input.normalized()).dot(desired)
		if alignment > score:
			score = alignment
			best = input
	set_move(best)

func interact() -> void:
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	Input.parse_input_event(event)

func walk_to(local_target: Vector2) -> void:
	var target := fixture.to_global(local_target)
	for index in 80:
		var offset: Vector2 = target - player.global_position
		if offset.length() <= 3.8:
			break
		var x := signf(offset.x) if absf(offset.x) > 2.5 else 0.0
		var y := signf(offset.y) if absf(offset.y) > 2.5 else 0.0
		if x * y < 0:
			if absf(offset.x) > absf(offset.y):
				y = 0
			else:
				x = 0
		set_move(Vector2(x, y))
		await frames(1)
	set_move(Vector2.ZERO)

func shoot() -> void:
	var aim := fixture.global_position
	player.pulse_gun.request_fire(player.global_position.direction_to(aim))
	player.pulse_gun.release_charge(aim)
	await frames(60)

func set_move(direction: Vector2) -> void:
	for action in [&"move_left", &"move_right", &"move_up", &"move_down"]:
		Input.action_release(action)
	if direction.x < 0: Input.action_press(&"move_left")
	if direction.x > 0: Input.action_press(&"move_right")
	if direction.y < 0: Input.action_press(&"move_up")
	if direction.y > 0: Input.action_press(&"move_down")

func frames(count: int) -> void:
	for index in count:
		await physics_frame
		await process_frame

func check(condition: bool, label: String) -> void:
	if not condition:
		failed = true
		push_error("%s · stage %s · player %s · slider %s" % [
			label, fixture.stage, fixture.to_local(player.global_position), fixture.block.position])
	else:
		print("PASS ", label)

func capture(stem: String) -> void:
	if not screenshots:
		return
	await RenderingServer.frame_post_draw
	var output := "res://tests/manual/gameplay/protocol_slider/screenshots"
	DirAccess.make_dir_recursive_absolute(output)
	root.get_texture().get_image().save_png(output.path_join(stem + ".png"))
