extends SceneTree

const ROOM := preload("res://tests/manual/b_combat/combat_test.tscn")
const BOSS_ROOM := preload("res://tests/manual/b_combat/parallel_cleaner/abdomen_boss_playtest.tscn")
const GUN := preload("res://scenes/weapons/directional_pulse/gun.gd")
const WAVE := GUN.WAVE
const BURST := GUN.PRESENTATION.BURST
const STEP := 1.0 / 60.0
const TAP := preload("tap_probe.gd")

class Target extends StaticBody2D:
	var health := 3
	var damage_enabled := true
	func apply_damage(amount: int) -> void:
		if damage_enabled:
			health -= amount

var room
var player: CharacterBody2D
var gun: GUN
var results: Array[Dictionary] = []
var origins: Array[Vector2] = []
var capture_dir := OS.get_environment("DIRECTIONAL_PULSE_CAPTURE")
var record_only := OS.get_environment("BRACKET_PULSE_MOVIE") == "1"


func _initialize() -> void:
	root.size = Vector2i(1152, 648)
	call_deferred("run")


func frames(count: int) -> void:
	for i in range(count):
		await physics_frame


func await_until(condition: Callable, limit := 100) -> bool:
	for i in range(limit):
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func capture(file: String) -> void:
	if capture_dir.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(capture_dir.path_join(file)) == OK)


func capture_impact(name: String, frame_count: int) -> void:
	if capture_dir.is_empty():
		return
	for i in range(frame_count):
		await capture("%s-%02d.png" % [name, i])


func aim_cursor(at: Vector2) -> void:
	var screen := root.get_canvas_transform() * at
	root.warp_mouse(screen)
	var motion := InputEventMouseMotion.new()
	motion.position = screen
	root.push_input(motion, true)
	await process_frame
	await process_frame


func press(node: Node, key: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.physical_keycode = key
	if node.has_method("_input") and key == KEY_B:
		node._input(event)
	else:
		node._unhandled_input(event)


func listen() -> void:
	gun.shot_fired.connect(func(at: Vector2): origins.append(at))
	gun.wave_resolved.connect(func(kind: StringName, at: Vector2, actor: Node2D, damage: int):
		results.append({"kind": kind, "at": at, "actor": actor, "damage": damage})
	)


func bursts_of(kind: BURST.Kind) -> Array:
	return gun.effects.remnants.get_children().filter(func(effect: Node) -> bool:
		return effect is BURST and effect.kind == kind
	)


func fire(direction: Vector2, image := "") -> Dictionary:
	assert(await await_until(func(): return gun.shot_cooldown_left() <= 0.0, 26))
	results.clear()
	if not capture_dir.is_empty() and room.has_method("select_station"):
		await aim_cursor(player.global_position + direction * 170.0)
	player.aim_at(player.global_position + direction * 100.0)
	assert(gun.request_fire(direction))
	for i in range(47):
		gun.advance_directional_time(STEP, direction)
	assert(gun.state == gun.State.CHARGING and results.is_empty())
	gun.advance_directional_time(STEP, direction)
	assert(gun.state == gun.State.FIRING)
	for i in range(22):
		if not results.is_empty():
			break
		await physics_frame
		gun.advance_directional_time(STEP, direction)
		if i == 4 and not image.is_empty():
			await capture(image)
	assert(results.size() == 1, "A pulse must resolve exactly once")
	for i in range(6):
		gun.advance_directional_time(STEP, direction)
	return results[0]


func verify_cleaner(spot: int, damage: int, shot_count: int) -> bool:
	room.select_station(spot)
	await frames(2)
	var cleaner: Node2D = room.cleaner
	assert(cleaner.health == 3)
	var direction := Vector2.RIGHT
	for shot in range(shot_count):
		var expected_dealt := mini(int(cleaner.health), damage)
		var impact := await fire(direction, "far-wave.png" if shot == 0 and spot == KEY_5 else "")
		if impact.actor != cleaner or impact.damage != expected_dealt or cleaner.health != maxi(0, 3 - damage * (shot + 1)):
			printerr("Station %d expected %d, got %s; cleaner HP %d" % [spot, damage, impact, cleaner.health])
			return false
		if shot == 0:
			var heavy := spot == KEY_4
			var cues := bursts_of(BURST.Kind.ACTOR)
			assert(cues.size() == 1 and Vector2(cues[0].global_position).is_equal_approx(impact.at))
			assert(cues[0].heavy == heavy)
			if heavy:
				assert(absf(BURST.HIT_STOP - 0.033) < 0.001 and gun.effects.rocks.size() == 1)
			await capture_impact("near-contact" if heavy else "far-contact", 39 if heavy else 16)
	return cleaner.health == 0


func add_target(at: Vector2, hit_size: Vector2, layer: int) -> Target:
	var dummy := Target.new()
	dummy.position = at
	dummy.collision_layer = layer
	dummy.collision_mask = 0
	var hitbox := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = hit_size
	hitbox.shape = rect
	dummy.add_child(hitbox)
	room.add_child(dummy)
	return dummy


func sweep(at: Vector2, delta: float, direction := Vector2.RIGHT) -> WAVE:
	results.clear()
	var wave := WAVE.new()
	wave.set_physics_process(false)
	wave.shooter = player
	wave.charge_seconds = gun.CHARGE_DURATION
	wave.resolved.connect(func(kind: StringName, point: Vector2, _normal: Vector2, actor: Node2D, damage: int):
		results.append({"kind": kind, "at": point, "actor": actor, "damage": damage})
	)
	room.add_child(wave)
	wave.launch(at, direction, gun.map_bounds)
	wave.advance_wave(delta)
	return wave


func check_sweeps() -> void:
	var from := Vector2(150, 545)
	var first := add_target(from + Vector2(59, 13), Vector2(2, 2), 4)
	var later := add_target(from + Vector2(83, 0), Vector2(2, 2), 4)
	var outside := add_target(from + Vector2(20, 18), Vector2(2, 2), 4)
	await frames(2)
	var wave := sweep(from, 0.20)
	assert(results.size() == 1 and results[0].actor == first and first.health == 1
		and later.health == 3 and outside.health == 3)
	assert(wave.distance > 55.0 and wave.distance < 65.0)
	for dummy in [first, later, outside]:
		dummy.queue_free()
	var edge := add_target(from + Vector2(100.5, 0), Vector2(1, 2), 4)
	await frames(2)
	assert(sweep(from, 0.5).distance < 100.03 and results.size() == 1 and edge.health == 1)
	edge.health = 3
	edge.global_position.x = from.x + 101.5
	await frames(2)
	assert(sweep(from, 0.5).distance > 100.5 and results.size() == 1 and edge.health == 2)
	edge.global_position.x = from.x + 220.5
	await frames(2)
	await process_frame
	assert(sweep(from, 0.5).distance <= 220.0 and results.size() == 1 and results[0].actor == edge and edge.health == 1)
	edge.global_position.x = from.x + 222.0
	await frames(2)
	assert(is_equal_approx(sweep(from, 0.5).distance, 220.0) and results.size() == 1 and results[0].kind == &"end" and edge.health == 1)
	edge.queue_free()
	var wall := add_target(from + Vector2(82, 0), Vector2(2, 36), 1)
	var behind := add_target(from + Vector2(100, 0), Vector2(2, 8), 4)
	await frames(2)
	wave = sweep(from, 0.2)
	assert(results.size() == 1 and results[0].kind == &"wall" and behind.health == 3)
	assert(absf(results[0].at.x - (wall.global_position.x - 1.0)) < 1.0)
	for node in [wall, behind, wave]:
		node.queue_free()
	print("DIRECTIONAL_PULSE_SWEEP_PASS: near-edge lane, narrow target at a large tick, wall priority, 100 damage boundary, contact at 220, miss beyond 220")


func check_walk_and_aim() -> void:
	room.select_station(KEY_7)
	await frames(2)
	var start := player.global_position
	assert(gun.request_fire(Vector2.RIGHT))
	Input.action_press(&"move_right")
	for i in range(47):
		player._physics_process(STEP)
	Input.action_release(&"move_right")
	assert(gun.state == gun.State.CHARGING and player.global_position.distance_to(start) > 105.0)
	player.aim_at(player.global_position + Vector2.UP * 180.0)
	gun.state = gun.State.FIRING
	gun.locked_direction = Vector2.UP
	var actual_muzzle: Vector2 = player.get_shot_origin(1).position
	gun.state = gun.State.CHARGING
	gun.advance_directional_time(STEP, Vector2.UP)
	var wave: WAVE = gun.ordnance.get_children().filter(func(node: Node) -> bool: return node is WAVE)[0]
	assert(wave.global_position.is_equal_approx(actual_muzzle) and wave.axis == Vector2.UP)
	player.global_position.x -= 70.0
	await frames(3)
	assert(wave.global_position.x == actual_muzzle.x and wave.global_position.y < actual_muzzle.y)
	assert(wave.visual.global_position.is_equal_approx(wave.global_position) and wave.visual._edges.size() == 2)
	press(room, KEY_R)
	assert(not wave.is_physics_processing() and gun.effects.remnants.get_child_count() == 0 and gun.effects.barrel == null)
	print("DIRECTIONAL_PULSE_MOVEMENT_PASS: movement and muzzle tracking during charge, locked aim in flight, R clears projectiles and recoil")


func check_blocked_damage_feedback() -> void:
	room.select_station(KEY_7)
	var target := add_target(player.global_position + Vector2(72, -19), Vector2(8, 22), 4)
	target.damage_enabled = false
	await frames(2)
	var impact := await fire(Vector2.RIGHT)
	assert(impact.actor == target and impact.damage == 0 and target.health == 3)
	var cues := bursts_of(BURST.Kind.ACTOR)
	assert(cues.size() == 1 and not cues[0].heavy and gun.effects.rocks.is_empty())
	assert(not gun.effects.impact_voice.playing)
	target.queue_free()
	print("DIRECTIONAL_PULSE_NO_DAMAGE_PASS: a near collision with zero HP change has no hold, shell reaction or impact voice")


func check_short_hit_flash() -> void:
	room.select_station(KEY_4)
	await frames(2)
	var cleaner: Node2D = room.cleaner
	var sentry: Node2D = room.sentry
	var impact := await fire(Vector2.RIGHT)
	assert(impact.actor == cleaner and cleaner.health == 1)
	assert(cleaner.get_node("Facing").modulate.r > 1.0)
	sentry.apply_damage(1)
	assert(sentry.get_node("Facing").modulate.r > 1.0)
	await frames(5)
	assert(not cleaner.is_physics_processing() and not sentry.is_physics_processing())
	assert(cleaner.get_node("CleanerVisual").modulate == Color.WHITE and sentry.model.modulate == Color.WHITE)
	print("DIRECTIONAL_PULSE_SHORT_FLASH_PASS: both stationary enemy models return to their normal color")


func check_mouse_click() -> void:
	room.select_station(KEY_4)
	await frames(2)
	var shell: Vector2 = room.cleaner.global_position + Vector2(0, -14)
	results.clear()
	origins.clear()
	TAP.click(player, shell)
	assert(gun.state == gun.State.FIRING and origins.size() == 1)
	assert(await await_until(func(): return results.size() == 1, 10))
	assert(results[0].actor == room.cleaner and room.cleaner.health == 2)
	assert(is_equal_approx(gun.last_shot_reach, 100.0))
	assert(is_instance_valid(gun.effects.barrel) and gun.effects.barrel.offset.x < gun.effects.resting_offset.x)
	print("DIRECTIONAL_PULSE_CLICK_PASS: quick mouse release fires at once and applies 1 damage")


func check_damage_threshold() -> void:
	for held: float in [0.59, 0.60]:
		room.select_station(KEY_4)
		await frames(2)
		results.clear()
		player.aim_at(player.global_position + Vector2.RIGHT * 100.0)
		assert(gun.request_fire(Vector2.RIGHT))
		gun.advance_directional_time(0.59, Vector2.RIGHT)
		assert(gun.effects.charge_flash_left == 0.0)
		if held == 0.60:
			gun.advance_directional_time(0.01, Vector2.RIGHT)
			assert(gun.effects.charge_flash_left > 0.0 and gun.effects.charge_voice.playing)
		gun.release_charge()
		gun.advance_directional_time(STEP, Vector2.RIGHT)
		var wave: WAVE = gun.ordnance.get_children().filter(func(node): return node is WAVE)[0]
		assert(is_equal_approx(wave.charge_seconds, held))
		assert(await await_until(func(): return results.size() == 1, 20))
		var expected := 2 if held == 0.60 else 1
		assert(results[0].actor == room.cleaner and results[0].damage == expected)
		print("DIRECTIONAL_PULSE_THRESHOLD %.2f s near damage=%d" % [held, expected])
	room.select_station(KEY_7)
	assert(gun.request_fire(Vector2.RIGHT))
	gun.advance_directional_time(0.60, Vector2.RIGHT)
	assert(gun.effects.charge_flash_left > 0.0)
	await frames(7)
	gun.advance_directional_time(0.01, Vector2.RIGHT)
	assert(gun.effects.charge_flash_left == 0.0 and gun.state == gun.State.CHARGING)


func check_queued_taps() -> void:
	room.select_station(KEY_4)
	await frames(2)
	var ticks: Array[int] = []
	var on_shot := func(_at: Vector2): ticks.append(Engine.get_physics_frames())
	gun.shot_fired.connect(on_shot)
	results.clear()
	var aim: Vector2 = room.cleaner.global_position + Vector2(0, -14)
	var direction := player.global_position.direction_to(aim)
	TAP.click(player, aim)
	assert(ticks == [Engine.get_physics_frames()])
	for i in 10:
		TAP.click(player, aim)
		await physics_frame
		gun.advance_directional_time(STEP, direction, aim)
	assert(ticks.size() == 1)
	for i in 43:
		await physics_frame
		gun.advance_directional_time(STEP, direction, aim)
	assert(ticks.size() == 2 and ticks[1] - ticks[0] == 24 and is_equal_approx(gun.last_shot_reach, 100.0))
	assert(results.size() == 2 and results[0].damage == 1 and results[1].damage == 1 and room.cleaner.health == 1)
	print("DIRECTIONAL_PULSE_QUEUED_TAP_PASS ten clicks -> one buffered shot; interval=0.40 damage=1,1")

	room.select_station(KEY_7)
	await frames(2)
	ticks.clear()
	aim = player.global_position + Vector2.RIGHT * 150.0
	var start := Engine.get_physics_frames()
	for i in 151:
		TAP.click(player, aim)
		gun.advance_directional_time(STEP, Vector2.RIGHT, aim)
		if i < 150:
			await physics_frame
	assert(ticks[0] == start and ticks.size() == 7 and ticks[-1] - start <= 150)
	for i in range(1, ticks.size()):
		assert(ticks[i] - ticks[i - 1] >= 24)
	gun.shot_fired.disconnect(on_shot)
	print("DIRECTIONAL_PULSE_BURST_PASS 2.50 s -> 7 shots, min interval=24 physics frames")


func check_charge_range(name: String, station: Key, hold_ticks: int, reach: float) -> void:
	room.select_station(station)
	await frames(2)
	if not capture_dir.is_empty() or record_only:
		await aim_cursor(player.global_position + Vector2.RIGHT * 200.0)
		print("BRACKET_PULSE_RECORD: %s frame %d" % [name, Engine.get_process_frames()])
	results.clear()
	origins.clear()
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = root.get_canvas_transform() * (player.global_position + Vector2.RIGHT * 200.0)
	var start := 6
	var release := start + (hold_ticks if hold_ticks < 48 else 68)
	for frame in range(101):
		if frame == start:
			mouse.pressed = true
			player._unhandled_input(mouse)
			assert(gun.state == gun.State.CHARGING)
		if frame == release:
			mouse.pressed = false
			room.player._input(mouse)
			assert(origins.size() == 1)
		gun.advance_directional_time(STEP, Vector2.RIGHT)
		if frame == start + hold_ticks - 2:
			assert(origins.is_empty())
		if capture_dir.is_empty() or (record_only and station != KEY_6):
			await physics_frame
		else:
			await capture("%s-%03d.png" % [name, frame])
	assert(origins.size() == 1 and results.size() == 1 and is_equal_approx(gun.last_shot_reach, reach))
	if station == KEY_7:
		assert(results[0].kind == &"end" and is_equal_approx(Vector2(results[0].at).distance_to(origins[0]), reach))
	else:
		assert(results[0].kind == &"wall" and absf(results[0].at.x - 400.0) < 0.04)
	assert(gun.effects.remnants.get_child_count() == 0, "Shot remnants should expire independently")
	print("BRACKET_PULSE_RANGE_PASS: %s reach %.0f, resolved once as %s" % [name, reach, results[0].kind])


func run() -> void:
	create_timer(45.0).timeout.connect(func(): quit(1))
	if not capture_dir.is_empty():
		assert(DirAccess.make_dir_recursive_absolute(capture_dir) == OK)
	room = ROOM.instantiate()
	root.add_child(room)
	current_scene = room
	assert(await await_until(func(): return room.trial_gun.map_bounds.has_area()))
	gun = room.trial_gun
	player = room.player
	player.set_physics_process(false)
	assert(gun.directional_enabled and room.trial_floor.visible)
	assert(player.selected_mode == player.AttackMode.LASER and player.scatter_unlocked)
	assert(is_instance_valid(gun.effects.remnants))
	listen()
	await check_charge_range("tap", KEY_7, 0, 100.0)
	await check_charge_range("half", KEY_7, 24, 160.0)
	await check_charge_range("full", KEY_7, 48, 220.0)
	await check_charge_range("wall", KEY_6, 48, 220.0)
	if record_only:
		print("BRACKET_PULSE_MOVIE_PASS")
		quit()
		return
	await check_damage_threshold()
	await check_queued_taps()
	if not await verify_cleaner(KEY_4, 2, 2) or not await verify_cleaner(KEY_5, 1, 3):
		quit(1)
		return
	print("DIRECTIONAL_PULSE_CLEANER_PASS: 3 HP cleaner dies in two near or three far shots")
	room.select_station(KEY_6)
	await frames(2)
	var wall := await fire(Vector2.RIGHT)
	assert(wall.kind == &"wall" and absf(wall.at.x - 400.0) < 0.04)
	var wall_effects := bursts_of(BURST.Kind.WALL)
	assert(wall_effects.size() == 1 and wall_effects[0].transform.x.is_equal_approx(Vector2.LEFT))
	assert(wall_effects[0].material.shader == BURST.WALL_CLIP)
	var muzzle_effects := bursts_of(BURST.Kind.MUZZLE)
	assert(muzzle_effects.size() == 1 and muzzle_effects[0].material.shader == BURST.WALL_CLIP)
	for sparks in muzzle_effects[0]._pistol:
		assert(sparks.material.get_shader_parameter("pfx_clip_plane").x < 0.0)
	await capture_impact("wall-contact", 23)
	room.select_station(KEY_6)
	player.global_position.x = 389.0
	await frames(2)
	var blocked := await fire(Vector2.RIGHT)
	assert(blocked.kind == &"wall" and absf(blocked.at.x - 400.0) < 0.04 and room.cleaner.health == 3)
	assert(bursts_of(BURST.Kind.WALL).size() == 1 and bursts_of(BURST.Kind.MUZZLE).is_empty())
	print("DIRECTIONAL_PULSE_FX_PASS: native contact, damage-only heavy hold, wall cut-off at x=400")
	room.select_station(KEY_7)
	await frames(2)
	var empty := await fire(Vector2.RIGHT, "directional-wave.png")
	assert(empty.kind == &"end")
	await check_sweeps()
	await check_blocked_damage_feedback()
	await check_short_hit_flash()
	await check_walk_and_aim()
	await check_mouse_click()
	room.reset_test_combat()
	room.select_station(KEY_4)
	await frames(2)
	var closing_hit := await fire(Vector2.RIGHT)
	assert(closing_hit.actor == room.cleaner and not gun.effects.rocks.is_empty())
	press(room, KEY_R)
	assert(gun.directional_enabled and player.selected_mode == player.AttackMode.LASER)
	assert(gun.effects.remnants.get_child_count() == 0 and gun.effects.rocks.is_empty()
		and gun.effects.charge_ratio < 0.0 and gun.effects.barrel == null and not gun.effects.impact_voice.playing)
	assert(is_zero_approx(room.cleaner.get_node("CleanerVisual").skew))
	print("BRACKET_PULSE_RESET_PASS: R clears the shot and restores the actor pose")
	room.queue_free()
	await process_frame

	room = BOSS_ROOM.instantiate()
	root.add_child(room)
	current_scene = room
	assert(await await_until(func(): return room.prototype_ready, 240))
	press(room, KEY_B)
	assert(await await_until(func(): return is_instance_valid(room.boss) and not room.boss.chassis.disabled, 240))
	var boss: Node2D = room.boss
	boss.set_physics_process(false)
	player = room.player
	player.set_physics_process(false)
	boss.global_position = Vector2(774, 476)
	player.global_position = Vector2(893, 479)
	gun = player.pulse_gun
	assert(gun.directional_enabled and is_equal_approx(gun.minimum_shot_interval, 0.40))
	listen()
	boss.health = 11
	await frames(2)
	var impact := await fire(player.global_position.direction_to(boss.armor.global_position))
	assert(impact.actor == boss and boss.health <= 10 and boss.clearance_pending)
	boss.set_physics_process(true)
	assert(await await_until(func(): return boss.clearance.active))
	print("DIRECTIONAL_PULSE_BOSS_PASS: a real pulse hit crosses half-health and starts Clearance Protocol")
	room.queue_free()
	await process_frame
	print("DIRECTIONAL_PULSE_PASS")
	quit()
