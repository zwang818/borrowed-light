extends SceneTree

const ROOM := preload("res://tests/manual/b_combat/combat_test.tscn")
const SHOT := preload("res://scenes/weapons/scatter_split/shot.gd")

var room
var player: Node2D
var shell_events: Array[Dictionary] = []
var hits: Array[Dictionary] = []
var record_movie := OS.get_environment("SCATTER_SPLIT_MOVIE") == "1"


func _initialize() -> void:
	root.size = Vector2i(1152, 648)
	call_deferred("run")


func wait_ticks(count: int) -> void:
	for i in range(count):
		await physics_frame


func wait_for_fragment_flight() -> void:
	var travel_seconds := SHOT.FRAGMENT_RANGE / SHOT.FRAGMENT_SPEED
	await wait_ticks(ceili(travel_seconds * Engine.physics_ticks_per_second) + 2)


func key_input(receiver: Node, key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	receiver._unhandled_input(event)


func setup(key: Key, label: String) -> void:
	key_input(room, KEY_R)
	key_input(player, KEY_2)
	key_input(room, key)
	await wait_ticks(3)
	assert(player.selected_mode == player.AttackMode.SCATTER)
	assert(not player.is_dead and player.scatter_unlocked and player.scatter_burst_script == SHOT)
	if record_movie:
		print("SCATTER_RECORD: %s frame %d" % [label, Engine.get_process_frames()])


func fire(direction := Vector2.RIGHT, use_cursor := true) -> SHOT:
	shell_events.clear()
	hits.clear()
	var cursor_aligned := false
	if record_movie and use_cursor:
		var aim := player.global_position + direction * 200.0
		var screen := root.get_canvas_transform() * aim
		root.warp_mouse(screen)
		var motion := InputEventMouseMotion.new()
		motion.position = screen
		root.push_input(motion, true)
		await process_frame
		await process_frame
		cursor_aligned = player.get_global_mouse_position().distance_to(aim) < 3.0
	var muzzle: Vector2 = player.get_shot_origin(player.AttackMode.SCATTER).position
	if cursor_aligned:
		var click := InputEventMouseButton.new()
		click.pressed = true
		click.button_index = MOUSE_BUTTON_LEFT
		player._unhandled_input(click)
	else:
		assert(player.fire_scatter(direction))
	var shots := get_nodes_in_group("b_scatter_flashes")
	assert(shots.size() == 1 and is_equal_approx(player.scatter_remaining, 0.75))
	var shot: SHOT = shots[0]
	assert(shot.global_position.is_equal_approx(muzzle), "Report the real right-arm muzzle before recoil")
	shot.shell_resolved.connect(func(kind: StringName, at: Vector2): shell_events.append({"kind": kind, "at": at}))
	shot.fragment_resolved.connect(func(kind: StringName, at: Vector2, actor: Node2D):
		hits.append({"kind": kind, "at": at, "actor": actor})
	)
	assert(not player.fire_scatter(direction))
	return shot


func wait_for_shell() -> void:
	for i in range(22):
		if not shell_events.is_empty():
			return
		await physics_frame
	assert(false, "The shell never resolved")


func check_flight() -> void:
	await setup(KEY_7, "empty")
	var shot := await fire()
	var origin := shot.global_position
	var axis := shot.global_transform.x.normalized()
	var art: Sprite2D = player.get_node("Facing/XiaoyiCombatVisual").arm_nodes[1].get_node("Art")
	assert(player.pulse_gun.effects.barrel == art and art.offset.x < player.pulse_gun.effects.resting_offset.x)
	await wait_for_shell()
	assert(player.pulse_gun.effects.barrel == null and art.offset == player.pulse_gun.effects.resting_offset)
	assert(shell_events.size() == 1 and shell_events[0].kind == &"split")
	assert(absf(Vector2(shell_events[0].at).distance_to(origin) - SHOT.SPLIT_DISTANCE) < 0.02)
	assert(shot.pellets.size() == 5)
	for index in range(5):
		assert(absf(rad_to_deg(axis.angle_to(shot.pellets[index].direction)) - SHOT.ANGLES[index]) < 0.01)
	await wait_for_fragment_flight()
	var blasts := shot.get_children().filter(func(sprite: AnimatedSprite2D) -> bool:
		return sprite.sprite_frames == SHOT.clips[SHOT.Clip.BLAST].frames
	)
	assert(hits.size() == 5 and blasts.size() == 5, "Each endpoint owns its own blast")
	for hit in hits:
		assert(hit.kind == &"end")
		assert(absf(Vector2(shell_events[0].at).distance_to(hit.at) - SHOT.FRAGMENT_RANGE) < 0.03)
		assert(blasts.any(func(sprite: AnimatedSprite2D) -> bool: return sprite.global_position.is_equal_approx(hit.at)))
	await wait_ticks(48)
	assert(not is_instance_valid(shot))
	print("SCATTER_EMPTY_PASS: right recoil, 130-unit shell flight, five directions, five independent endpoint blasts")


func check_first_enemy() -> void:
	await setup(KEY_4, "cleaner")
	var cleaner: Node2D = room.cleaner
	var muzzle: Vector2 = player.get_shot_origin(player.AttackMode.SCATTER).position
	var axis := muzzle.direction_to(cleaner.global_position + Vector2(0, -10))
	var shot := await fire(axis, false)
	await wait_for_shell()
	assert(shell_events.size() == 1 and shell_events[0].kind == &"enemy")
	assert(muzzle.distance_to(shell_events[0].at) < SHOT.SPLIT_DISTANCE)
	assert(cleaner.health == 3 and shot.pellets.size() == 5)
	await wait_for_fragment_flight()
	assert(hits.size() == 5 and cleaner.health == 2)
	var on_cleaner := hits.filter(func(hit: Dictionary) -> bool: return hit.actor == cleaner)
	assert(on_cleaner.size() == 1 and on_cleaner[0].kind == &"enemy")
	await wait_ticks(40)
	print("SCATTER_EARLY_PASS: real cleaner splits the shell before range; a pellet deals damage and the fan continues")


func check_heavy_wall() -> void:
	await setup(KEY_6, "wall")
	var shot := await fire()
	await wait_for_shell()
	assert(shell_events.size() == 1 and shell_events[0].kind == &"wall")
	assert(absf(shell_events[0].at.x - 400.0) < 0.03)
	assert(shot.pellets.is_empty() and hits.is_empty() and shot.get_child_count() == 1)
	assert(shot.get_child(0).material.shader == SHOT.PARTICLES.WALL_CLIP)
	await wait_ticks(38)
	print("SCATTER_HEAVY_WALL_PASS: first wall stops the heavy shell on the visible side")


func check_fragments_against_wall() -> void:
	await setup(KEY_7, "fragment wall")
	var muzzle: Vector2 = player.get_shot_origin(player.AttackMode.SCATTER).position
	var wall := StaticBody2D.new()
	wall.collision_layer = 1
	var collider := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(4, 125)
	collider.shape = shape
	wall.add_child(collider)
	room.add_child(wall)
	wall.global_position = muzzle + Vector2(182, 0)
	await wait_ticks(3)
	await fire(Vector2.RIGHT, false)
	await wait_ticks(36)
	assert(shell_events.size() == 1 and shell_events[0].kind == &"split")
	assert(hits.size() == 5)
	for hit in hits:
		assert(hit.kind == &"wall" and absf(hit.at.x - (wall.global_position.x - 2.0)) < 0.03)
	wall.queue_free()
	await wait_ticks(31)
	print("SCATTER_FRAGMENTS_WALL_PASS: all five fragments stop and explode on their own wall contact")


func check_muzzle_obstruction() -> void:
	await setup(KEY_7, "muzzle obstruction")
	var muzzle: Vector2 = player.get_shot_origin(player.AttackMode.SCATTER).position
	var axis := player.global_position.direction_to(muzzle)
	var wall := StaticBody2D.new()
	wall.collision_layer = 1
	var collider := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(2, 30)
	collider.shape = shape
	wall.add_child(collider)
	room.add_child(wall)
	wall.global_position = player.global_position.lerp(muzzle, 0.65)
	wall.global_rotation = axis.angle()
	await wait_ticks(3)
	assert(player.get_shot_origin(player.AttackMode.SCATTER).blocked)
	var shot := await fire(axis, false)
	assert(shot.heavy == null and shot.pellets.is_empty() and player.pulse_gun.effects.barrel == null)
	assert(shot.get_child_count() == 2 and shot.get_child(1).material.shader == SHOT.PARTICLES.WALL_CLIP)
	wall.queue_free()
	print("SCATTER_MUZZLE_PASS: cover between body and muzzle plays one clipped blast without spawning a live shell")


func check_reset_and_restrictions() -> void:
	await setup(KEY_7, "reset")
	var shot := await fire()
	await wait_ticks(3)
	assert(is_instance_valid(shot.heavy))
	key_input(room, KEY_R)
	assert(not shot.visible and shot.process_mode == Node.PROCESS_MODE_DISABLED and not player.scatter_audio.playing)
	assert(player.pulse_gun.effects.barrel == null and player.selected_mode == player.AttackMode.LASER)
	await wait_ticks(2)
	assert(get_nodes_in_group("b_scatter_flashes").is_empty())
	await setup(KEY_7, "reset follow-up")
	player.set_protocol_active(true)
	assert(not player.fire_scatter(Vector2.RIGHT))
	player.set_protocol_active(false)
	player.is_dead = true
	assert(not player.fire_scatter(Vector2.RIGHT))
	player.is_dead = false
	assert(get_nodes_in_group("b_scatter_flashes").is_empty())
	var new_shot := await fire()
	await wait_for_shell()
	await wait_for_fragment_flight()
	assert(hits.size() == 5 and is_instance_valid(new_shot))
	# The player clock is held for the assay. Advance its cooldown before switching.
	player.scatter_remaining = 0.0
	key_input(player, KEY_1)
	assert(player.selected_mode == player.AttackMode.LASER)
	assert(player.pulse_gun.directional_enabled and player.pulse_gun.request_fire(Vector2.RIGHT))
	player.pulse_gun.release_charge()
	player.pulse_gun.advance_directional_time(1.0 / 60.0, Vector2.RIGHT)
	assert(is_equal_approx(player.pulse_gun.last_shot_reach, 100.0))
	key_input(room, KEY_R)
	assert(player.pulse_gun.effects.remnants.get_child_count() == 0)
	await wait_ticks(2)
	assert(not is_instance_valid(new_shot))
	await wait_ticks(12)
	print("SCATTER_RESET_PASS: active shell and blast reset, both weapons available again, protocol and death guards")


func run() -> void:
	create_timer(30.0).timeout.connect(func(): quit(1))
	room = ROOM.instantiate()
	root.add_child(room)
	current_scene = room
	player = room.get_node("SpawnPoints/PlayerSpawn/Player")
	while not room.trial_gun.map_bounds.has_area():
		await process_frame
	player.set_physics_process(record_movie)
	assert(player.selected_mode == player.AttackMode.LASER and player.pulse_gun.directional_enabled)
	await check_flight()
	await check_first_enemy()
	await check_heavy_wall()
	if not record_movie:
		await check_fragments_against_wall()
		await check_muzzle_obstruction()
	await check_reset_and_restrictions()
	var main_player = load("res://scenes/player/xiaoyi_journey_player.gd").new()
	assert(main_player.scatter_burst_script.resource_path.ends_with("/scatter_burst_a.gd"))
	main_player.free()
	room.queue_free()
	await process_frame
	print("SCATTER_SPLIT_PASS")
	quit()
