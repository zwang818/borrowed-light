extends SceneTree

const ROOM := preload("spine_slider_playtest.tscn")
const FIXTURE := preload("res://scenes/gameplay/spine_slider/slider_fixture.gd")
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
	check(room.scene_file_path == JOURNEY.SPINE and not room.isolate_progress,
		"the real journey scene uses the slider")
	check(room.status_notice.visible and room.status_label.text == "观察清扫者的路线",
		"the real journey displays the demonstration prompt at the top")
	check_slider_glyphs()
	await check_movement_axes()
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
		await walk_to(fixture.to_local(room.interaction_points["SliderSocket"].global_position))
		await frames(2)
		check(room.interaction_panel.visible and room.interaction_label.text.ends_with("接入维护协议"),
			"walking to the socket displays the configured interaction key")
		interact()
		await frames(48)
		check(room.state.receipt_learned and player.has_protocol, "normal interaction grants active stealth")
		check(room.status_label.text.contains("隐身已接通"), "the real journey confirms stealth at the top")
		var saved := JOURNEY.read_save(temp_path)
		check(saved.get("spine_flow", {}).get("receipt_learned", false), "current unlock writes to the journey file")
		room.save_path = ""
		room._retry()
		await frames(5)
		check(room.state.receipt_learned and fixture.stage == FIXTURE.Stage.DOCKED, "retry retains unlocked protocol")
		room.state.receipt_learned = false
		room._retry()
		await frames(5)
		check(fixture.stage == FIXTURE.Stage.PATROL and not fixture.model.visible and fixture.block.collision_layer == 0, "unfinished retry resets the fixture")
		check(fixture.lit_rails.is_empty(), "unfinished retry clears the lit rails")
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
	check(fixture.stage == FIXTURE.Stage.DOCKED and not fixture.guide.visible, "legacy unlock skips the slider")
	check(fixture.lit_rails.size() == fixture.guide.waypoints.size(), "legacy unlock restores the demonstrated trail")

func check_slider_glyphs() -> void:
	var notices: Array = room.SLIDER_PROMPTS.values()
	notices.append_array([room.SLIDER_INSTRUCTIONS, room.SLIDER_WRONG_ROUTE,
		"解除导轨锁定", "接入维护协议", "正在接入维护协议…", "隐身已接通 · 检修区内可自由移动"])
	var fonts: Array[Font] = [room.status_label.get_theme_font("font"),
		room.interaction_label.get_theme_font("font"), room.patrol_guide.label.get_theme_font("font")]
	for font in fonts:
		for message: String in notices:
			for index in message.length():
				var codepoint := message.unicode_at(index)
				if codepoint > 32 and not font.has_char(codepoint):
					check(false, "bundled slider font is missing U+%04X" % codepoint)
	check(not failed, "the shared HUD fonts cover the slider prompts")

func check_movement_axes() -> void:
	var start: Vector2 = player.global_position
	for direction in [Vector2(1, 1), Vector2(-1, -1)]:
		set_move(direction)
		await frames(3)
		set_move(Vector2.ZERO)
		var movement: Vector2 = start.direction_to(player.global_position)
		var expected := Vector2(0, direction.y).rotated(fixture.global_rotation)
		check(movement.is_equal_approx(expected) or movement.dot(expected) > 0.9999,
			"movement %s follows the cross rail" % direction)
		player.global_position = start

func push_and_dock() -> void:
	await capture("01-rail")
	room._interact("SliderRelease")
	check(fixture.stage == FIXTURE.Stage.RAIL and player.controls_enabled, "rail push keeps normal movement")
	check(fixture.rail_points.size() == 9 and fixture.rails.size() == 12, "grid has nine junctions and twelve rails")
	await check_rail_reversal()
	if failed:
		return
	var demonstration: Array[int] = []
	for waypoint in fixture.guide.waypoints:
		var local := fixture.to_local(waypoint)
		for junction in fixture.rail_points.size():
			if local.distance_to(fixture.rail_points[junction]) < 0.1:
				demonstration.append(junction)
				break
	check(demonstration.size() == fixture.guide.waypoints.size() and demonstration.size() == 8,
		"each demonstrated waypoint sits on a grid junction")
	if failed:
		return
	demonstration.append(demonstration[0])
	var reversed := demonstration.duplicate()
	reversed.reverse()
	await follow_route(reversed)
	check(fixture.stage == FIXTURE.Stage.RAIL and fixture.lit_rails.is_empty()
		and not fixture.off_route, "reversing the complete route fails and resets at the start")
	if failed:
		return
	# Take the wrong branch and visit every rail before returning to the origin.
	await follow_route([0, 1, 2, 5, 8])
	await frames(2)
	check(fixture.off_route and room.status_label.text.contains("路线不符"), "wrong branch shows the retry prompt")
	if failed:
		return
	await follow_route([8, 7, 6, 3, 4, 1, 4, 5, 4, 7, 4, 3])
	check(fixture.lit_rails.size() == 11, "wrong route visits every rail except the final link to the start")
	if failed:
		return
	await follow_route([3, 0])
	check(fixture.stage == FIXTURE.Stage.RAIL and fixture.matched_steps == 0
		and fixture.lit_rails.is_empty(), "visiting all twelve rails does not unlock release")
	if failed:
		return
	await follow_route(demonstration)
	check(fixture.stage == FIXTURE.Stage.RELEASE and fixture.lit_rails.size() == 8,
		"only the demonstrated sequence unlocks release")
	interact()
	await frames(3)
	check(fixture.stage == FIXTURE.Stage.FLOOR, "interact releases the cube from the rail")
	if failed:
		return
	await walk_around_cube(Vector2.UP)
	for frame in 100:
		if fixture.block.position.y <= FIXTURE.RAIL_END + 0.8:
			break
		push_toward(Vector2.UP)
		await frames(1)
	set_move(Vector2.ZERO)
	check(fixture.block.position.y <= FIXTURE.RAIL_END + 0.8, "free push moves cube off the rail")
	await walk_around_cube(Vector2.RIGHT)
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

func follow_route(path: Array[int]) -> void:
	for index in range(1, path.size()):
		var from := path[index - 1]
		var to := path[index]
		var tangent := fixture.rail_points[from].direction_to(fixture.rail_points[to])
		var off_center := from == 5 and to == 4
		if off_center:
			player.global_position = fixture.to_global(fixture.rail_points[from] + Vector2(72, 52))
			set_move(Vector2(-1, 1))
			await frames(5)
			check(fixture.block.position.is_equal_approx(fixture.rail_points[from]), "approach does not push from a distance")
		else:
			await walk_around_cube(tangent)
		for frame in 200:
			if fixture.current_rail_point != from:
				break
			if not off_center:
				push_toward(tangent)
			await frames(1)
		set_move(Vector2.ZERO)
		var label := "off-center left-down input takes the middle branch" if off_center \
			else "contact push takes rail %s → %s" % [from, to]
		check(fixture.current_rail_point == to, label)
		if failed:
			return
		if off_center and not fixture.off_route:
			await capture("04-rail-turn")

func check_rail_reversal() -> void:
	await walk_around_cube(Vector2.RIGHT)
	for frame in 90:
		if fixture.block.position.x >= 18.0:
			break
		push_toward(Vector2.RIGHT)
		await frames(1)
	set_move(Vector2.ZERO)
	check(fixture.next_rail_point == 1 and fixture.block.position.x >= 18.0
		and fixture.lit_rails.is_empty(), "a partially crossed rail stays unlit")
	if failed:
		return
	await walk_around_cube(Vector2.LEFT)
	for frame in 90:
		if fixture.next_rail_point == -1:
			break
		push_toward(Vector2.LEFT)
		await frames(1)
	set_move(Vector2.ZERO)
	check(fixture.block.position.is_equal_approx(Vector2.ZERO) and fixture.lit_rails.is_empty(),
		"reversing before the junction leaves the rail unlit")

func push_toward(axis: Vector2) -> void:
	var side := axis.orthogonal()
	var error := (fixture.block.position - fixture.to_local(player.global_position)).dot(side)
	var desired := (axis + side * clampf(error * 0.13, -0.8, 0.8)).rotated(fixture.global_rotation)
	set_heading(desired)

func set_heading(desired: Vector2) -> void:
	var best := Vector2.ZERO
	var score := -INF
	for input in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN,
			Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var alignment: float = player.map_movement_direction(input.normalized()).dot(desired)
		if alignment > score:
			score = alignment
			best = input
	set_move(best)

func walk_around_cube(push_axis: Vector2) -> void:
	var center := fixture.block.position
	var from := center.direction_to(fixture.to_local(player.global_position))
	var turn := from.angle_to(-push_axis)
	var steps := ceili(absf(turn) / (PI / 4.0))
	for step in range(1, steps + 1):
		var side := from.rotated(turn * step / steps)
		await walk_to(center + side * 36.0)
	await walk_to(center - push_axis * 33.0)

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
		set_heading(offset)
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
