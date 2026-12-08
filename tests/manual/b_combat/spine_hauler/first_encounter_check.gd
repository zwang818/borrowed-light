extends SceneTree

const ROOM := preload("spine_hauler_playtest.tscn")
const BOSS := preload("hauler.gd")
const CUT := preload("first_encounter.gd")
const FIGHT := preload("first_combat.gd")
const MOVE := [&"move_right", &"move_left", &"move_down", &"move_up"]
const BODY_HEALTH := 10

var room
var hero: CharacterBody2D
var cut: CUT
var fight: FIGHT
var hits := 0
var shocks := 0
var scrapes := 0
var finished := 0
var hit_synchronized := false
var capture_dir := OS.get_environment("HAULER_CAPTURE_DIR")
var record_only := OS.get_cmdline_user_args().has("--record")


func _initialize() -> void:
	root.size = Vector2i(1152, 648)
	run.call_deferred()


func frames(count: int) -> void:
	for i in count:
		await physics_frame


func until(predicate: Callable, count: int = 450) -> bool:
	for i in count:
		if predicate.call():
			return true
		await physics_frame
	return false


func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	room._unhandled_input(event)


func release_movement() -> void:
	for action in MOVE:
		Input.action_release(action)


func approach(point: Vector2, sprint := false) -> void:
	if sprint:
		Input.action_press(&"b_sprint")
	for i in range(230):
		if not hero.controls_enabled or hero.global_position.distance_to(point) < 5.0:
			break
		release_movement()
		var dir := hero.global_position.direction_to(point)
		Input.action_press(MOVE[0 if dir.x > 0.0 else 1], absf(dir.x))
		Input.action_press(MOVE[2 if dir.y > 0.0 else 3], absf(dir.y))
		await physics_frame
	release_movement()
	Input.action_release(&"b_sprint")


func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless" or capture_dir.is_empty():
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	frame.save_png(capture_dir.path_join(name + ".png"))


func start_walk() -> void:
	await approach(room.first.get_node("Bait").global_position)
	assert(cut.stage == CUT.Stage.ENTRY and not hero.controls_enabled)


func wait_for_armored_handoff() -> bool:
	return await until(func(): return cut.stage == CUT.Stage.QUIET and room.boss.phase == BOSS.Phase.WATCH)


func verify_valve_break() -> void:
	var boss = room.boss
	var charge = boss.first_charge
	assert(hero.controls_enabled and boss.phase == BOSS.Phase.WATCH)
	assert(fight.health_bar.visible and charge.armor_remaining() == 3 and not fight.vulnerable)
	var bait: Vector2 = room.first.to_global(Vector2(60, 0))
	for count in range(1, 4):
		assert(await until(func(): return boss.parts[0].global_position.distance_to(bait) > 56.0, 120))
		stand(60.0, 0.0)
		assert(await until(func(): return charge.locked and boss.phase == BOSS.Phase.WINDUP, 160))
		var start: Vector2 = hero.global_position
		var heading: Vector2 = charge.axis
		var end: Vector2 = boss.dash_end
		var contact := fight.cast_wall(boss.dash_start, charge.finish_point + heading)
		assert(contact.get("collider") == boss.valve_body and charge.armor_hits == count - 1,
			"Impact %d must see a locked line through the original valve" % count)
		assert(charge.face_flash_left > 0.0 and not charge.face_flash_points.is_empty())
		assert(start.distance_to(Geometry2D.get_closest_point_to_segment(start, boss.dash_start, charge.finish_point)) < 1.0)
		var hp: int = hero.health
		if count == 1:
			await capture("first_warning")
		await approach(room.first.to_global(Vector2(60, 98)), true)
		assert(hero.global_position.distance_to(start) > 64.0)
		assert(await until(func(): return charge.armor_hits == count, 120))
		assert(boss.dash_end == end and charge.axis == heading and hero.health == hp)
		assert(charge.last_terminal == &"valve_front" and charge.heavy_impact and charge.impact_left > 0.0)
		assert(not boss.latches[0].exposed and not fight.vulnerable and fight.health_bar.visible)
		assert(not boss.armored_art.get_children().any(func(node): return node is Area2D))
		await capture("valve_impact_%d" % count)
		if count < 3:
			assert(fight.state == FIGHT.Step.ARMORED and fight.health == 0 and boss.phase == BOSS.Phase.RECOVER)
		if count == 1:
			var armored: Node2D = boss.parts[4]
			hero.global_position = armored.global_position + room.first.global_transform.y * 77.0
			await frames(2)
			launch(armored.global_position)
			assert(await until(func(): return boss.parts.any(func(shell): return shell.flash > 0.0), 26))
			assert(charge.armor_hits == 1 and fight.health == 0 and not fight.broken)
	assert(await verify_broken_armor())
	print("HAULER_ARMOR_VALVE_PASS Valve0 x3, body health ", fight.health)


func verify_broken_armor() -> bool:
	var boss = room.boss
	assert(boss.first_charge.armor_hits == 3)
	assert(boss.first_charge.armor_remaining() == 0)
	assert(fight.state == FIGHT.Step.BREAK, "The third collision starts breaking armor without a shot")
	assert(await until(func(): return fight.broken))
	assert(not fight.vulnerable and fight.health_bar.visible)
	await capture("armor_cracked")
	assert(await until(func(): return fight.vulnerable and fight.health_bar.visible))
	assert(fight.health == BODY_HEALTH and fight.combat_health == BODY_HEALTH)
	assert(fight.broken and fight.deck_locked and cut.stage == CUT.Stage.QUIET)
	assert(not room.combat_text.text.contains("清运机") and is_zero_approx(fight.health_bar.global_rotation))
	assert(fight.health_bar.global_position.is_equal_approx(boss.parts[0].global_position + FIGHT.HEALTH_OFFSET))
	await capture("armor_broken")
	return true


func verify_wall_armor_routes() -> bool:
	for route in [
		[&"wall_front", &"wall_front", &"wall_front"],
		[&"wall_front", &"valve_front", &"wall_front"],
	]:
		await start_walk()
		assert(await wait_for_armored_handoff())
		if route[1] == &"valve_front":
			assert(await verify_armor_contact(&"wall_front", 0))
			hero.apply_damage(hero.max_health)
			assert(hero.is_dead)
			key(KEY_R)
			assert_reset()
			await start_walk()
			assert(await wait_for_armored_handoff())
			print("HAULER_ARMOR_RETRY_PASS full armor after death")
		for i in route.size():
			assert(await verify_armor_contact(route[i], i))
		assert(await verify_broken_armor())
		print("HAULER_ARMOR_ROUTE_PASS ", route, " body health ", fight.health)
		key(KEY_R)
		assert_reset()
	return true


func verify_armor_contact(terminal: StringName, prior: int) -> bool:
	var boss = room.boss
	var charge = boss.first_charge
	assert(charge.armor_hits == prior and not fight.vulnerable and fight.health == 0)
	var valve_hit := terminal == &"valve_front"
	var bait := Vector2(60.0, 0.0) if valve_hit else Vector2(146.0, -78.0)
	var escape := Vector2(60.0, 98.0) if valve_hit else Vector2(231.0, -51.0)
	stand(bait.x, bait.y)
	assert(await until(func(): return charge.locked and boss.phase == BOSS.Phase.WINDUP, 160))
	assert(charge.forecast_face.get("kind") == terminal,
		"Expected %s from %s, got %s" % [terminal, room.first.to_local(boss.dash_start), charge.forecast_face])
	var hp: int = hero.health
	var locked_axis: Vector2 = charge.axis
	await approach(room.first.to_global(escape), true)
	assert(await until(func(): return charge.armor_hits > prior, 140))
	assert(charge.armor_hits == prior + 1 and charge.last_terminal == terminal)
	assert(charge.armor_remaining() == 2 - prior)
	assert(charge.axis == locked_axis and charge.heavy_impact and hero.health == hp)
	if valve_hit:
		assert(absf(room.first.to_local(charge.impact_point).x - 32.0) < 1.2)
	else:
		assert(absf(room.first.to_local(charge.impact_point).y + 96.0) < 1.2)
	return true


func assert_reset() -> void:
	assert(hero.controls_enabled and room.camera.offset.is_zero_approx() and room.encounter_blend == 0.0)
	assert(room.boss.phase == BOSS.Phase.WAIT and cut.stage == CUT.Stage.QUIET)
	assert(room.boss.hp == 1 and not room.boss.latches[0].exposed)
	assert(not cut.landing_overlay.visible and not room.boss.visual.armor_overlay.visible)
	assert(room.boss.first_charge.armor_remaining() == 3 and room.boss.first_charge.impact_left == 0.0)
	assert(not fight.health_bar.visible)
	assert(not fight.deck_locked and fight.health == 0 and not fight.grabbed and not fight.broken
		and not is_instance_valid(fight.fire.shot) and fight.fire.patches.is_empty())
	assert(fight.tail_fire.burns.is_empty())
	assert(hero.facing.visible)
	assert(not cut.fx.dent.is_finite() and cut.fx.wave < 0.0 and not cut.fx.subtitle.visible)
	for voice in cut.fx.voices:
		assert(not voice.playing)
	for i in room.boss.parts.size():
		assert(not room.boss.parts[i].solid and not room.boss.parts[i].bridge_active
			and room.boss.visual.sprites[i].position.is_zero_approx())


func verify_pulse_interval() -> void:
	var gun: Node2D = hero.pulse_gun
	var pressed := InputEventMouseButton.new()
	pressed.button_index = MOUSE_BUTTON_LEFT
	pressed.pressed = true
	var released := InputEventMouseButton.new()
	released.button_index = MOUSE_BUTTON_LEFT
	released.position = hero.get_global_transform_with_canvas().origin + Vector2(85, 0)
	var shots: Array[int] = []
	var ranges: Array[float] = []
	var record_shot := func(_at: Vector2):
		shots.append(Engine.get_physics_frames())
		ranges.append(gun.last_shot_reach)
	gun.shot_fired.connect(record_shot)
	assert(is_equal_approx(gun.minimum_shot_interval, 0.40))
	for i in 80:
		hero._unhandled_input(pressed)
		hero._input(released)
		await physics_frame
	assert(shots.size() >= 4)
	var minimum_gap := shots[1] - shots[0]
	for i in range(1, shots.size()):
		minimum_gap = mini(minimum_gap, shots[i] - shots[i - 1])
	assert(minimum_gap == 24 and ranges.all(func(reach): return is_equal_approx(reach, 100.0)))

	assert(await until(func(): return gun.state == gun.State.IDLE, 42))
	var charge_start := Engine.get_physics_frames()
	var tap_count := shots.size()
	assert(charge_start - shots[-1] < minimum_gap)
	hero._unhandled_input(pressed)
	assert(gun.state == gun.State.CHARGING)
	assert(await until(func(): return shots.size() == tap_count + 1, 53))
	var charge_ticks := shots[-1] - charge_start + 1
	assert(absi(charge_ticks - 48) <= 1 and is_equal_approx(ranges[-1], 220.0))
	hero._input(released)

	assert(await until(func(): return gun.state == gun.State.IDLE, 10))
	hero._unhandled_input(pressed)
	hero._input(released)
	assert(gun.release_requested)
	key(KEY_R)
	assert(gun.state == gun.State.IDLE and not gun.release_requested)
	var count_before_retry := shots.size()
	hero._unhandled_input(pressed)
	hero._input(released)
	assert(await until(func(): return shots.size() == count_before_retry + 1, 3))
	gun.shot_fired.disconnect(record_shot)
	key(KEY_R)
	assert_reset()
	print("HAULER_PULSE_INTERVAL_PASS taps %.2f s apart; full charge %.2f s; R clears queued tap and cooldown" %
		[minimum_gap / float(Engine.physics_ticks_per_second), charge_ticks / float(Engine.physics_ticks_per_second)])


func launch(target: Vector2) -> void:
	hero.aim_at(target)
	hero.pulse_gun.pending_direction = hero.global_position.direction_to(target)
	hero.pulse_gun.launch_wave(target, 220.0, 0.80)


func stand(x: float, y: float) -> void:
	hero.global_position = room.first.to_global(Vector2(x, y))
	hero.velocity = Vector2.ZERO


func wait_step(next: FIGHT.Step, ticks := 360) -> bool:
	return await until(func(): return fight.state == next, ticks)


func check_straight(y: float) -> void:
	var boss = room.boss
	for i in boss.parts.size():
		var part = boss.parts[i]
		var local: Vector2 = fight.to_local(part.global_position)
		assert(part.solid and absf(local.y - y) < 0.20 and fight.body_fits(part.global_position, part.radius - 0.5))
		if i > 0:
			assert(absf(part.global_position.distance_to(boss.parts[i - 1].global_position) - boss.section_spacing) < 0.20)


func verify_seals() -> void:
	for i in range(2):
		var edge: Marker2D = fight.near_line if i == 0 else fight.far_line
		var outward := fight.global_transform.x * (-1.0 if i == 0 else 1.0)
		var start := edge.global_position - outward * 37.0
		hero.global_position = start
		await frames(2)
		var touched := hero.move_and_collide(outward * 95.0)
		var beyond := edge.global_position + outward * 30.0
		assert(touched != null and touched.get_collider() == fight.barriers[i])
		assert((hero.global_position - edge.global_position).dot(outward) < -3.0)
		assert(not fight.body_fits(beyond, 5.0))
		assert(fight.cast_wall(start, beyond).get("collider") == fight.barriers[i])


func verify_large_targets() -> void:
	var boss = room.boss
	var recorded := [null]
	var store_hit := func(kind: StringName, _at: Vector2, actor: Node2D, _damage: int):
		if kind == &"hit":
			recorded[0] = actor
	hero.pulse_gun.wave_resolved.connect(store_hit)
	var across := fight.global_transform.y.normalized()
	for i in boss.parts.size():
		var part: Node2D = boss.parts[i]
		var from: Vector2 = part.global_position - across * (part.radius + 22.0)
		var before := fight.health
		recorded[0] = null
		hero.pulse_gun.spawn_wave(from, across, 105.0, false)
		assert(await until(func(): return recorded[0] != null, 12), "Body section %d resolves a real pulse" % i)
		assert(recorded[0] == part, "Body section %d owns its collision response" % i)
		assert(fight.health == before - 1, "A real pulse drains one health through each section")
	hero.pulse_gun.wave_resolved.disconnect(store_hit)
	var prior := hero.global_position
	for i in [3, 4, 6]:
		var previous = boss.parts[i - 1]
		var following = boss.parts[i]
		var seam: Vector2 = previous.global_position.lerp(following.global_position, 0.48)
		var from := seam - across * 42.0
		var ray := PhysicsRayQueryParameters2D.create(from, seam + across * 42.0, 4)
		var metal = fight.get_world_2d().direct_space_state.intersect_ray(ray).get("collider")
		assert(metal in [previous, following], "Cargo and tail seams stop narrow projectiles")
		hero.global_position = from
		await frames(1)
		var hit := hero.move_and_collide(across * 84.0)
		assert(hit != null and hit.get_collider() in boss.parts, "The player cannot cross a closed coupling")
		if i == 3:
			assert(hero.health == hero.max_health, "Standing clear of the shell is safe")
			assert(await until(func(): return hero.health == hero.max_health - 1, 3),
				"Walking into the parked body costs one health")
			assert(hero.invulnerability_remaining > 0.0)
	hero.global_position = prior
	assert(hero.health == hero.max_health - 1, "Adjacent sections share player invulnerability")
	hero.health = hero.max_health
	hero.invulnerability_remaining = 0.0
	print("HAULER_LARGE_TARGETS_PASS 7 section contacts, both cargo seams, tail bridge")
	print("HAULER_CONTACT_DAMAGE_PASS parked body costs 1 HP; player invulnerability prevents stacking")


func watch_cycle(test_damage: bool, stop_after_tail := false) -> void:
	var first := fight.first_start.position.y
	var lower := fight.turn_end.position.y
	# Bait from the upper edge of the crater walkway, before the old dash start.
	stand(438.0, 30.0)
	assert(await wait_step(FIGHT.Step.WARN_A))
	var warning_tick := Engine.get_physics_frames()
	var upper_length := fight.warn_from.distance_to(fight.warn_to)
	assert(upper_length >= 980.0 and fight.warn_from.distance_to(fight.first_start.global_position) < 1.0)
	assert(fight._dash_floor.any(func(zone: PackedVector2Array):
		return Geometry2D.is_point_in_polygon(hero.global_position, zone)))
	await capture("upper_warning")
	if not test_damage:
		await approach(fight.to_global(Vector2(438.0, first - 83.0)), true)
		assert(fight.state == FIGHT.Step.WARN_A and not fight._dash_floor.any(func(zone: PackedVector2Array):
			return Geometry2D.is_point_in_polygon(hero.global_position, zone)))
	assert(await wait_step(FIGHT.Step.DASH_A))
	var dash_tick := Engine.get_physics_frames()
	var upper_windup := (dash_tick - warning_tick) / 60.0
	assert(absf(upper_windup - fight.dash_warning_a) <= 1.0 / 60.0)
	await frames(22)
	check_straight(first)
	assert(fight.health_bar.global_position.is_equal_approx(room.boss.parts[0].global_position + FIGHT.HEALTH_OFFSET))
	await capture("upper_charge")
	assert(await wait_step(FIGHT.Step.PARK))
	var park_tick := Engine.get_physics_frames()
	var upper_run := (park_tick - dash_tick) / 60.0
	assert(absf(upper_run - upper_length / (FIGHT.DASH_BASE_SPEED_A * fight.dash_speed_multiplier)) < 2.0 / 60.0)
	assert(hero.health == hero.max_health - (2 if test_damage else 0))
	var stalled: Vector2 = room.boss.parts[0].global_position
	var tail: Vector2 = room.boss.parts[-1].global_position
	if test_damage:
		stand(1293, 2)
		hero.health = hero.max_health
		hero.invulnerability_remaining = 0.0
		await verify_large_targets()
	await frames(maxi(0, 24 - (Engine.get_physics_frames() - park_tick)))
	assert(stalled.is_equal_approx(room.boss.parts[0].global_position)
		and tail.is_equal_approx(room.boss.parts[-1].global_position))
	await capture("full_stop")
	var inside_rim := fight.far_line.position.x - fight.player_radius - 4.0
	if test_damage:
		stand(inside_rim, 132.0)
	assert(await wait_step(FIGHT.Step.TURN))
	var turn_tick := Engine.get_physics_frames()
	if test_damage:
		stand(inside_rim, 72.0)
		var exit := fight.to_global(Vector2(inside_rim, 166.0))
		await approach(exit)
		assert(hero.global_position.distance_to(exit) < 7.0)
	assert(await wait_step(FIGHT.Step.ALIGN_B))
	var align_tick := Engine.get_physics_frames()
	var turn_run := (align_tick - turn_tick) / 60.0
	assert(absf(turn_run - fight.dash_turn_seconds) < 1.0 / 60.0)
	assert(hero.health == hero.max_health and fight.to_local(room.boss.parts[0].global_position).y > lower - 3.0
		and fight.to_local(room.boss.parts[-1].global_position).y < first + 10.0)
	await capture("turn_split")
	var lower_start := fight.to_local(room.boss.route.sample_baked(fight.lower_station))
	stand(lower_start.x - fight.bite_range - 14.0, lower)
	assert(await wait_step(FIGHT.Step.WARN_B))
	warning_tick = Engine.get_physics_frames()
	var align_run := (warning_tick - align_tick) / 60.0
	assert(absf(align_run - fight.dash_align_seconds) < 1.0 / 60.0)
	print("HAULER_TURN_PACING_PASS turn %.3f, alignment %.3f" % [turn_run, align_run])
	check_straight(lower)
	var lower_length := fight.warn_from.distance_to(fight.warn_to)
	assert(lower_length >= 700.0)
	assert(fight._dash_floor.size() == 1 and not Geometry2D.triangulate_polygon(fight._dash_floor[0]).is_empty())
	var middle := fight.warn_from.lerp(fight.warn_to, 0.5)
	var normal := fight.warn_from.direction_to(fight.warn_to).orthogonal()
	var reach: float = room.boss.parts[0].radius + fight.player_radius
	assert(Geometry2D.is_point_in_polygon(middle + normal * (reach - 1.0), fight._dash_floor[0]))
	assert(not Geometry2D.is_point_in_polygon(middle + normal * (reach + 1.0), fight._dash_floor[0]))
	await capture("lower_warning")
	if test_damage:
		stand(295.0, lower)
		assert(fight._dash_floor.any(func(zone: PackedVector2Array):
			return Geometry2D.is_point_in_polygon(hero.global_position, zone)))
	else:
		stand(916, lower - 83.0)
	assert(await wait_step(FIGHT.Step.DASH_B))
	dash_tick = Engine.get_physics_frames()
	var lower_windup := (dash_tick - warning_tick) / 60.0
	assert(absf(lower_windup - fight.dash_warning_b) <= 1.0 / 60.0)
	await frames(14)
	check_straight(lower)
	await capture("lower_charge")
	assert(await wait_step(FIGHT.Step.AFTER_DASH))
	var lower_run := (Engine.get_physics_frames() - dash_tick) / 60.0
	assert(absf(lower_run - lower_length / (FIGHT.DASH_BASE_SPEED_B * fight.dash_speed_multiplier)) < 2.0 / 60.0)
	assert(lower_run < 1.0, "The ordinary return straight completes in under a second")
	print("HAULER_DASH_PACING_PASS windups %.3f / %.3f, rushes %.3f / %.3f, lengths %.0f / %.0f" %
		[upper_windup, lower_windup, upper_run, lower_run, upper_length, lower_length])
	assert(hero.health == hero.max_health - (2 if test_damage else 0))
	hero.health = hero.max_health
	hero.invulnerability_remaining = 0.0
	var sweep_bait := tail_bait()
	assert(sweep_bait.is_finite(), "The legal tail band has a reachable bait point")
	hero.global_position = sweep_bait
	assert(await wait_step(FIGHT.Step.TAIL_WARN))
	var heavy = room.boss.heavy
	assert(absf(rad_to_deg(heavy.turn)) >= 140.0 and heavy.extension > room.boss.sweep_extension)
	if test_damage:
		await verify_tail_exits()
	else:
		stand(905, -56)
	await capture("tail_warning")
	assert(await wait_step(FIGHT.Step.TAIL_SWEEP))
	await frames(13)
	await capture("tail_sweep")
	assert(await wait_step(FIGHT.Step.TAIL_HOLD))
	assert(hero.health == hero.max_health - (2 if test_damage else 0))
	assert(fight.tail_fire.burns.size() == 1)
	var burn = fight.tail_fire.burns[0]
	assert(burn.floor == heavy.outline and is_instance_valid(burn.flames))
	if test_damage:
		hero.global_position = sweep_bait
		hero.health = hero.max_health
		hero.invulnerability_remaining = 0.0
		assert(await until(func(): return hero.health == hero.max_health - 1, 5))
		hero.invulnerability_remaining = 0.0
		await frames(5)
		assert(hero.health == hero.max_health - 1, "Tail fire uses its own damage cadence")
	await capture("tail_fire")
	if stop_after_tail:
		return
	stand(fight.first_start.position.x + 88.0, first - 54.0)
	hero.health = hero.max_health
	hero.invulnerability_remaining = 0.0
	assert(await wait_step(FIGHT.Step.APPROACH))
	var return_from: float = room.boss.progress
	await frames(2)
	var return_speed := (float(room.boss.progress) - return_from) * 30.0
	assert(absf(return_speed - fight.dash_return_turn_speed) < 0.1)
	print("HAULER_RETURN_TURN_PASS near turnaround speed %.0f" % return_speed)
	assert(not fight.bite_enabled and await wait_step(FIGHT.Step.WARN_A, 650))
	var head: Vector2 = room.boss.parts[0].global_position
	assert(fight._near_mouth(head, hero.global_position) and not fight.grabbed)
	print("HAULER_FIRST_NO_BITE_PASS: close bait leads into a dash warning")
	var upper_y := fight.to_local(fight.warn_from).y
	stand(900.0, 72.0 if upper_y < 0.0 else -56.0)
	assert(await wait_step(FIGHT.Step.FIRE, 850))
	assert(not is_instance_valid(burn.flames) and fight.tail_fire.burns.is_empty())
	var firing_line := fight.to_local(room.boss.parts[0].global_position)
	hero.health = hero.max_health
	hero.invulnerability_remaining = 0.0
	var clear_lane := Vector2(firing_line.x + (385.0 if firing_line.x < 920.0 else -385.0), firing_line.y)
	stand(clear_lane.x, clear_lane.y)
	await capture("fire_windup")
	assert(await until(func(): return fight.fire_released))
	var muzzle: Vector2 = room.boss.visual.head_point("mouth")
	var fireball := fight.fire.shot
	assert(is_equal_approx(fight.age, 0.80) and room.boss.visual.head_action == 18)
	assert(fireball.global_position.distance_to(muzzle) < 0.5)
	var trail := fireball.get_node("Fireball")
	var stock := trail.get_node("Pixels/Fireball")
	for group in ["Smoke", "Tail", "Sparks", "BigEmbers"]:
		var emitter := trail.get_node("Wake/" + group) as GPUParticles2D
		assert(emitter != null and not emitter.local_coords)
	print("HAULER_FIRE_RELEASE_PASS %.2f s pose 18, muzzle offset %.2f" % [fight.age, fireball.global_position.distance_to(muzzle)])
	await capture("fire_release")
	await approach(fight.to_global(clear_lane - Vector2(0.0, 87.0)), true)
	await capture("fire_flight")
	assert(await until(func(): return fight.fire.tracking_locked and is_instance_valid(fight.fire.shot), 60))
	var locked_at: Vector2 = fireball.global_position
	var range_end: Vector2 = locked_at + fight.fire.direction * fight.fire.remaining
	var wall: Dictionary = fight.cast_wall(locked_at, range_end)
	var expected_end: Vector2 = wall.get("position", range_end)
	var flight_frames := ceili(60.0 * fight.fireball_range / fight.fireball_speed) + 3
	assert(await until(func(): return fight.fire.last_impact.is_finite(), flight_frames))
	assert(fight.fire.last_terminal == (&"range" if wall.is_empty() else (
		&"boundary" if wall.collider in fight.barriers else &"wall")))
	assert(fight.fire.patches.size() == 1 and expected_end.distance_to(fight.fire.last_impact) < 1.0)
	assert(fight.fire.patches[0].at == fight.fire.last_impact and fireball.global_position.distance_to(fight.fire.last_impact) < 0.05)
	assert(fight.fire.shot == null and trail.top_level and not stock.get_node("Head").visible)
	await capture("range_impact")
	if test_damage:
		var patch: Dictionary = fight.fire.patches[0]
		assert(hero.health == hero.max_health, "The shot dodge clears both the blast and the shell")
		hero.global_position = patch.origin
		assert(fight.in_area(patch.origin, patch.burn_radius))
		var ready := maxi(1, floori((fight.burn_interval - patch.age) * 60.0) - 4)
		await frames(ready)
		assert(hero.health == hero.max_health, "Ground fire has no immediate damage on entry (player %s, head %s, phase %s)" %
			[fight.to_local(hero.global_position), fight.to_local(room.boss.parts[0].global_position), fight.state])
		assert(await until(func(): return hero.health == hero.max_health - 1, 12))
		hero.invulnerability_remaining = 0.0
		await frames(8)
		assert(hero.health == hero.max_health - 1, "The same patch does not deal damage every physics step")
		stand(700, -56)
		hero.health = hero.max_health
		hero.invulnerability_remaining = 0.0
		var axis := fight.global_transform.x.normalized()
		var target := hero.global_position
		fight.fire.launch(target - axis * 90.0, axis)
		assert(await until(func(): return fight.fire.last_terminal == &"player", 30))
		assert(hero.health == hero.max_health - 2 and fight.fire.patches.size() == 2)
		assert(absf(fight.fire.last_impact.distance_to(target) - (fight.fireball_contact_radius + fight.player_radius)) < 0.05)
	print("HAULER_ATTACKS_PASS faster full-body dash, 0.5s brake, 2+2 dash, 2 tail, fire dodge and 2 HP contact")


func tail_bait() -> Vector2:
	if not fight._plan_tail():
		return Vector2.INF
	var heavy = room.boss.heavy
	var head: Vector2 = room.boss.parts[0].global_position
	for i in range(32, 61):
		var point: Vector2 = heavy.contact(heavy.poses[i])
		if point.distance_to(head) > fight.bite_range and fight.body_fits(point, fight.player_radius) \
				and heavy.outline.any(func(region): return heavy.contains(region, point)):
			return point
	return Vector2.INF


func verify_tail_exits() -> void:
	var heavy = room.boss.heavy
	var danger := Vector2.INF
	var exits := PackedVector2Array()
	for i in range(30, 60):
		var contact: Vector2 = heavy.contact(heavy.poses[i])
		if not heavy.outline.any(func(region): return heavy.contains(region, contact)):
			continue
		var radial: Vector2 = heavy.pivot.direction_to(contact) * 44.0
		exits = PackedVector2Array([contact - radial, contact + radial])
		var both_open := true
		for point in exits:
			var covered: bool = heavy.outline.any(func(region): return heavy.contains(region, point, fight.player_radius))
			both_open = both_open and not covered and fight.body_fits(point, fight.player_radius) \
				and fight.cast_wall(contact, point).is_empty()
		if both_open:
			danger = contact
			break
	assert(danger.is_finite(), "Both sides of the first tail band leave a reachable exit")
	for target in exits:
		hero.global_position = danger
		await frames(1)
		assert(hero.move_and_collide(target - danger) == null)
		assert(hero.global_position.distance_to(target) < 1.0)
	hero.global_position = danger


func pulse_down() -> void:
	# Drain the full combat health using the shipped gun's continuous collision.
	var boss = room.boss
	var before_finish := fight.health
	hero.invulnerability_remaining = 100.0
	for i in range(fight.combat_health * 2):
		if fight.health <= 0:
			break
		var part: Node2D = boss.parts[3]
		var at: Vector2 = part.global_position
		var where := fight.to_local(at)
		stand(where.x, where.y + (-88.0 if where.y > 60.0 else 86.0))
		await frames(2)
		var before := fight.health
		launch(part.global_position)
		await until(func(): return fight.health < before, 24)
		await frames(8)
	assert(fight.health == 0 and await until(func(): return cut.stage == CUT.Stage.RETREAT),
		"Real projectiles drain all combat HP before retreat (boss %d, player %d)" % [fight.health, hero.health])
	assert(fight.deck_locked and not fight.health_bar.visible)
	await capture("zero_health")
	print("HAULER_PULSE_FINISH_PASS body health ", before_finish, " to 0, retreat began")


func verify_bite_and_fire() -> void:
	var boss = room.boss
	var dead_count := [0]
	hero.died.connect(func(): dead_count[0] += 1, CONNECT_ONE_SHOT)
	# At the existing valve while the head is still stopped, find a stance in
	# range, on legal deck, and with the original valve on the bite ray.
	var before := fight.health
	boss.parts[1].receive_scatter_hit(1, 317)
	boss.parts[2].receive_scatter_hit(1, 317)
	assert(fight.health == before - 1, "A burst reaching overlapping plates only drains one hit")
	assert(fight.health_bar.visible)
	await capture("armor_hit")
	var shell_at: Vector2 = boss.parts[0].global_position
	var shielded := Vector2.INF
	for x in range(-50, 65, 5):
		for y in range(-47, 119, 5):
			var at: Vector2 = room.first.to_global(Vector2(x, y))
			if at.distance_to(shell_at) > fight.bite_range or not fight.body_fits(at, 9.0):
				continue
			if fight.cast_wall(shell_at, at).get("collider") == boss.valve_body:
				shielded = at
				break
		if shielded.is_finite():
			break
	assert(shielded.is_finite(), "a real stance behind the original valve exists")
	hero.global_position = shielded
	# Run the stored attack directly, outside the first encounter's attack selection.
	fight._start_bite()
	assert(await until(func(): return fight.bite_locked))
	var tick := 1.0 / Engine.physics_ticks_per_second
	assert(absf(fight.age - FIGHT.BITE_LOCK_TIME) < tick)
	var bite_axis := fight.bite_axis
	var bite_floor := fight.bite_floor
	assert(await until(func(): return fight.bite_checked))
	assert(absf(fight.age - FIGHT.BITE_CONTACT_TIME) < tick)
	assert(bite_axis == fight.bite_axis and bite_floor == fight.bite_floor)
	var contact_tick := Engine.get_physics_frames()
	assert(await wait_step(FIGHT.Step.REST))
	assert(absf((Engine.get_physics_frames() - contact_tick) * tick - FIGHT.BITE_MISS_TIME) < tick)
	assert(not fight.grabbed and hero.health == hero.max_health)
	var start := fight.to_global(Vector2(fight.far_line.position.x - 75.0, 100.0))
	fight.fire.launch(start, fight.global_transform.x.normalized())
	assert(await until(func(): return fight.fire.last_terminal == &"boundary", 56))
	assert(fight.fire.patches[0].at == fight.fire.last_impact)
	var valve_start := room.first.to_global(Vector2(123, 0)) as Vector2
	var valve_axis := -fight.global_transform.x.normalized()
	var valve_contact := fight.cast_wall(valve_start, valve_start + valve_axis * 160.0)
	assert(valve_contact.get("collider") == boss.valve_body)
	stand(-42.0, 0.0)
	assert(hero.global_position.distance_to(valve_contact.position) + 1.0 < fight.blast_radius)
	fight.fire.launch(valve_start, valve_axis)
	var valve_shot := fight.fire.shot
	assert(await until(func(): return fight.fire.last_terminal == &"wall", 40))
	assert(fight.fire.last_impact.distance_to(valve_contact.position) < 0.05)
	assert(valve_shot.global_position.distance_to(fight.fire.last_impact) < 0.05 and fight.fire.patches.size() == 2)
	assert(hero.health == hero.max_health, "Valve occludes both direct contact and the blast")
	# Hit the real north wall, then reset with a live ground patch still looping.
	fight.fire.launch(fight.to_global(Vector2(780, 30)), -fight.global_transform.y.normalized())
	assert(await until(func(): return fight.fire.last_terminal == &"wall", 60))
	assert(fight.fire.patches[-1].at == fight.fire.last_impact and fight.fire.patches.size() == 3)
	fight.fire.launch(start, fight.global_transform.x.normalized())
	var live_shot := fight.fire.shot
	key(KEY_R)
	assert_reset()
	await frames(2)
	assert(not is_instance_valid(valve_shot) and not is_instance_valid(live_shot))
	await start_walk()
	assert(await wait_for_armored_handoff())
	await verify_valve_break()
	var at := fight.to_local(boss.parts[0].global_position)
	stand(at.x + 140.0, at.y + 32.0)
	assert(hero.global_position.distance_to(boss.parts[0].global_position) > 122.0)
	fight._start_bite()
	assert(await until(func(): return fight.grabbed, 90))
	assert(not hero.controls_enabled and not hero.facing.visible)
	await capture("grab")
	key(KEY_R)
	assert_reset()
	await start_walk()
	assert(await wait_for_armored_handoff())
	await verify_valve_break()
	at = fight.to_local(boss.parts[0].global_position)
	stand(at.x + 95.0, at.y + 18.0)
	fight._start_bite()
	assert(await until(func(): return fight.bite_locked))
	var flank := Vector2.INF
	for offset in [52.0, -52.0]:
		var point := fight.bite_origin + fight.bite_axis.rotated(deg_to_rad(offset)) * 66.0
		if fight.body_fits(point, fight.player_radius) and fight.cast_wall(fight.bite_origin, point).is_empty() \
				and fight.cast_wall(boss.parts[0].global_position, point).is_empty() \
				and Geometry2D.is_point_in_polygon(point, fight.bite_floor):
			flank = point
			break
	assert(flank.is_finite(), "The widened bite has a clear target past the old 46-degree edge")
	hero.global_position = flank
	assert(await until(func(): return hero.is_dead, 120))
	await frames(20)
	assert(dead_count[0] == 1 and not fight.grabbed and hero.health == 0)
	await capture("swallowed")
	print("HAULER_BITE_COVERAGE_PASS grabs past 122 units and at 52 degrees; real Valve0 cover remains effective")
	key(KEY_R)
	assert_reset()
	print("HAULER_TERMINALS_PASS original valve occludes bite, one swallow death, boundary and wall fire, R clears grab/fire")


func verify_valve_positioning() -> void:
	var boss = room.boss
	for stays_hidden in [true, false]:
		key(KEY_R)
		await start_walk()
		assert(await wait_for_armored_handoff())
		var start: Vector2 = boss.parts[0].global_position
		stand(-78.0 if stays_hidden else 48.0, 0.0 if stays_hidden else 65.0)
		var charge = boss.first_charge
		if stays_hidden:
			assert(fight.cast_wall(start, hero.global_position).get("collider") == boss.valve_body)
			assert(await until(func(): return charge.shift_goal >= 0.0, 35))
			assert(boss.phase == BOSS.Phase.WATCH and not charge.locked and charge.armor_hits == 0)
			assert(await until(func(): return charge.locked, 260))
			assert(start.distance_to(boss.dash_start) > 55.0)
			assert(fight.cast_wall(boss.dash_start, hero.global_position).is_empty())
			await capture("valve_flank")
			print("VALVE_FLANK_PASS waits for clear view after moving around the side")
		else:
			assert(await until(func(): return charge.locked, 140))
			assert(charge.forecast_face.is_empty() and charge.face_flash_left == 0.0)
			assert(fight.cast_wall(boss.dash_start, charge.finish_point).get("collider") != boss.valve_body)
			var endpoint: Vector2 = boss.dash_end
			await approach(room.first.to_global(Vector2(55, 148)), true)
			assert(await until(func(): return charge.last_terminal == &"glance", 100))
			assert(not boss.latches[0].exposed and not boss.first_valve_hit and charge.armor_hits == 0)
			assert(charge.impact_left > 0.0 and not charge.heavy_impact)
			assert(boss.parts[0].global_position.distance_to(endpoint) < 2.0)
			await capture("valve_glance")
			assert(await until(func(): return charge.locked, 140), "A glance retries from the current position")
			assert(boss.parts[0].global_position.distance_to(endpoint) < 90.0 and not boss.latches[0].exposed)
			print("VALVE_GLANCE_PASS locked end, closed latch, nearby quick retry")
	key(KEY_R)
	assert_reset()


func verify_oblique_and_wall() -> void:
	for hits_valve in [true, false]:
		await start_walk()
		assert(await wait_for_armored_handoff())
		var boss = room.boss
		var charge = boss.first_charge
		var bait := Vector2(58, 34) if hits_valve else Vector2(166, -78)
		stand(bait.x, bait.y)
		assert(await until(func(): return charge.locked, 140))
		assert(charge.armor_hits == 0 and charge.face_flash_left > 0.0)
		assert(fight.cast_wall(boss.dash_start, charge.finish_point + charge.axis).get("collider") != boss.valve_body)
		var escape := Vector2(58, 138) if hits_valve else Vector2(240, 9)
		var expected := &"valve_front" if hits_valve else &"wall_front"
		await approach(room.first.to_global(escape), true)
		assert(await until(func(): return charge.last_terminal == expected, 110))
		assert(charge.armor_hits == 1 and charge.heavy_impact)
		var impact: Vector2 = room.first.to_local(charge.impact_point)
		if hits_valve:
			assert(absf(impact.x - 32.0) < 1.2, "Side probe recognizes the real front face")
		else:
			assert(absf(impact.y + 96.0) < 1.2, "First obstacle is the original north wall")
		print("HAULER_ARMOR_LIVE_CONTACT_PASS %s at %s, count=%d" % [expected, impact, charge.armor_hits])
		key(KEY_R)
		assert_reset()


func verify_wall_glance() -> bool:
	var boss = room.boss
	await start_walk()
	assert(await wait_for_armored_handoff())
	var charge = boss.first_charge
	stand(196.0, -43.0)
	assert(await until(func(): return charge.locked, 140))
	assert(charge.forecast_obstacle and charge.forecast_face.is_empty() and charge.face_flash_left == 0.0)
	await approach(room.first.to_global(Vector2(240.0, 31.0)), true)
	assert(await until(func(): return charge.last_terminal == &"glance", 120))
	assert(charge.armor_hits == 0 and charge.impact_left > 0.0 and not charge.heavy_impact)
	assert(absf(room.first.to_local(charge.impact_point).y + 96.0) < 1.2)
	assert(fight.state == FIGHT.Step.ARMORED and fight.health == 0)
	print("HAULER_ARMOR_WALL_GLANCE_PASS north rail")
	key(KEY_R)
	assert_reset()
	return true


func verify_armored_charge_damage() -> bool:
	for dodge: bool in [false, true]:
		await start_walk()
		assert(await wait_for_armored_handoff())
		var charge = room.boss.first_charge
		stand(160.0, 53.0)
		var health_before: int = hero.health
		var hits_taken: Array[int] = []
		var record_hit := func(current: int, _maximum: int): hits_taken.append(current)
		hero.health_changed.connect(record_hit)
		assert(await until(func(): return charge.locked, 140))
		assert(not charge.forecast_obstacle and charge.forecast_face.is_empty())
		if dodge:
			await approach(room.first.to_global(Vector2(89.0, 101.0)), true)
		assert(await until(func(): return charge.last_terminal == &"miss", 120))
		hero.health_changed.disconnect(record_hit)
		assert(charge.armor_hits == 0 and charge.impact_left == 0.0 and not charge.heavy_impact)
		assert(fight.state == FIGHT.Step.ARMORED and fight.health == 0)
		var expected_health := health_before - (0 if dodge else 2)
		assert(health_before == hero.max_health and hits_taken == ([] if dodge else [expected_health]))
		assert(hero.health == expected_health)
		print("HAULER_ARMOR_%s_PASS armor stays at three" % ("MISS" if dodge else "PLAYER_HIT"))
		key(KEY_R)
		assert_reset()
	return true


func verify_valve_detour() -> void:
	for fixture in [Vector2(-150, 40), Vector2(20, 112)]:
		await start_walk()
		assert(await wait_for_armored_handoff())
		var boss = room.boss
		var route := Curve2D.new()
		route.bake_interval = 2.0
		var flank := fight.to_global(Vector2(285, 119))
		var entry: PackedVector2Array = boss.first_charge.route_around(flank, fight.to_global(fixture), true)
		assert(not entry.is_empty())
		route.add_point(fight.to_global(Vector2(810, 119)))
		route.add_point(flank)
		for point in entry:
			route.add_point(point)
		boss.route = route
		boss.progress = route.get_baked_length()
		boss._place_sections(true)
		stand(850, 30)
		fight.vulnerable = true
		fight.broken = true
		fight.health = fight.combat_health
		boss.first_charge.armor_hits = boss.first_charge.REQUIRED_ARMOR_HITS
		fight.health_bar.queue_redraw()
		fight.first_lineup = fixture.x > 0
		if fight.first_lineup:
			fight._plan_outbound()
			assert(fight.state == FIGHT.Step.APPROACH)
		else:
			# Reproduce an already committed return path cutting the near corner of Valve0.
			route.add_point(fight.to_global(Vector2(253, 169)))
			fight.station_to = route.get_baked_length()
			fight._enter(FIGHT.Step.APPROACH)
			assert(await wait_step(FIGHT.Step.REST, 95))
			await capture("valve_route_blocked")
		var previous: Vector2 = boss.parts[0].global_position
		for i in 230:
			await physics_frame
			var head: Vector2 = boss.parts[0].global_position
			assert(head.distance_to(previous) < 10.0, "The detour moves without snapping the nose")
			assert(fight._chassis_fits(boss.route, boss.progress), "Every section clears the valve")
			previous = head
			if head.distance_to(fight.first_start.global_position) < 1.0:
				break
		assert(previous.distance_to(fight.first_start.global_position) < 1.0)
		await capture("valve_route_clear")
		key(KEY_R)
		assert_reset()
	print("VALVE_DETOUR_PASS blocked return and south lineup rejoin the upper lane without clipping")


func verify_outer_dash() -> void:
	await start_walk()
	assert(await wait_for_armored_handoff())
	await verify_valve_break()
	stand(1100.0, -78.0)
	assert(await wait_step(FIGHT.Step.WARN_A, 260))
	assert(fight._outer_lane and fight.warn_from.distance_to(fight.outer_start.global_position) < 1.0)
	stand(1410.0, -78.0)
	for x in [965.0, 1325.0, 1410.0]:
		for y in [-86.0, -78.0, 10.0]:
			var spot := fight.to_global(Vector2(x, y))
			assert(fight._dash_floor.any(func(zone): return Geometry2D.is_point_in_polygon(spot, zone)))
	await capture("outer_stripe_warning")
	assert(await wait_step(FIGHT.Step.PARK, 150) and hero.health == hero.max_health - fight.dash_damage)
	assert(room.boss.parts[0].global_position.distance_to(fight.outer_stop.global_position) < 1.0)
	await capture("outer_stripe_hit")

	hero.invulnerability_remaining = 25.0
	stand(1190, -78)
	assert(await wait_step(FIGHT.Step.TURN, 180))
	assert(await wait_step(FIGHT.Step.ALIGN_B, 120))
	assert(await wait_step(FIGHT.Step.WARN_B, 120))
	assert(fight._dash_floor.size() == 1)
	stand(950, fight.turn_end.position.y)
	hero.health = hero.max_health
	hero.invulnerability_remaining = 0.0
	await approach(fight.to_global(Vector2(950, 84)), true)
	assert(await wait_step(FIGHT.Step.AFTER_DASH, 290))
	assert(hero.health == hero.max_health, "A visible warning still gives time to leave the faster return lane")
	hero.invulnerability_remaining = 25.0
	stand(450, -78)
	assert(await wait_step(FIGHT.Step.WARN_A, 450) and fight._outer_lane)
	stand(1325, -78)
	hero.health = hero.max_health
	hero.invulnerability_remaining = 0.0
	await approach(fight.to_global(Vector2(1325, 35)), true)
	assert(await wait_step(FIGHT.Step.PARK, 160) and hero.health == hero.max_health)
	key(KEY_R)
	assert_reset()
	print("OUTER_DASH_PASS upper strip warning and hit, turn returns to the lower lane, sidestep escapes")


func verify_pursuit() -> void:
	await start_walk()
	assert(await wait_for_armored_handoff())
	await verify_valve_break()
	stand(1480, -75)
	assert(await wait_step(FIGHT.Step.WARN_PURSUIT, 450))
	assert(fight._dash_floor.any(func(zone): return Geometry2D.is_point_in_polygon(hero.global_position, zone)))
	await capture("pursuit_warning")
	assert(await wait_step(FIGHT.Step.DASH_PURSUIT))
	assert(await wait_step(FIGHT.Step.REST))
	assert(hero.health == hero.max_health - fight.dash_damage)
	hero.invulnerability_remaining = 60.0
	# Move between opposite rails and the formerly empty middle near the end seal.
	await capture("pursuit_1480")
	for target in [Vector2(1340, 177), Vector2(1576, 77), Vector2(1290, 37)]:
		stand(target.x, target.y)
		var boss: BOSS = room.boss
		var entered := false
		for tick in 600:
			var before: Vector2 = boss.parts[0].global_position
			await frames(1)
			var head: Vector2 = boss.parts[0].global_position
			assert(head.distance_to(before) < 18.0, "Pursuit follows its occupied path without snapping")
			if fight.state in [FIGHT.Step.PURSUE, FIGHT.Step.WARN_PURSUIT, FIGHT.Step.DASH_PURSUIT]:
				for part in boss.parts:
					assert(fight.body_fits(part.global_position, part.radius - 0.5))
				if head.distance_to(fight.to_global(target)) < 90.0:
					entered = true
					break
		assert(entered, "The head reaches a legal attack position near " + str(target))
		await capture("pursuit_%d" % int(target.x))
	key(KEY_R)
	assert_reset()
	print("HAULER_PURSUIT_PASS: warned real hit at the upper rail, then pursues the lower rail, the far and near center")


func run() -> void:
	create_timer(240.0, true, false, true).timeout.connect(func(): printerr("ENCOUNTER CHECK TIMEOUT"); quit(1))
	room = ROOM.instantiate()
	root.add_child(room)
	current_scene = room
	assert(await until(func(): return room.ready_for_input))
	hero = room.hero
	cut = room.first_encounter
	fight = room.boss.first_fight
	var boss: BOSS = room.boss
	var landing_reported := [false]
	fight.audio.cue_played.connect(func(cue: StringName, at: Vector2):
		if cue == &"entry/landing":
			landing_reported[0] = at.is_equal_approx(cut.landing.global_position))
	cut.ground_contact.connect(func(_at: Vector2):
		hits += 1
		hit_synchronized = cut.fx.subtitle.visible and cut.fx.wave >= 0.0 and landing_reported[0] \
			and not cut.fx.voices[0].playing and room.impact_shake > 0.0)
	cut.shock_arrived.connect(func(_at: Vector2): shocks += 1)
	cut.rim_scraped.connect(func(_at: Vector2): scrapes += 1)
	boss.encounter_finished.connect(func(): finished += 1)
	key(KEY_F7)
	if not record_only:
		await verify_pulse_interval()
	await frames(20)
	await start_walk()
	assert(await until(func(): return cut.gripped))
	var head: Sprite2D = boss.visual.sprites[0]
	var claw: Vector2 = boss.visual.head_point("grip")
	assert(claw.distance_to(cut.grip.global_position) < 1.0, "The visible claw is at the real grip point")
	assert(not boss.parts[0].solid)
	await capture("grip")
	assert(await until(func(): return cut.distance > cut.entry_lip_station + 16.0))
	assert(cut.air_lift[0] > 20.0 and not boss.parts[0].solid)
	assert(boss.visual.sprites[0].z_index == boss.visual.DECK_Z)
	assert(fight.health_bar.visible and boss.first_charge.armor_hits == 0 and not fight.vulnerable)
	assert(fight.health_bar.global_position.is_equal_approx(head.global_position + FIGHT.HEALTH_OFFSET))
	await capture("entry_air")
	assert(await until(func(): return hits == 1))
	assert(hit_synchronized and boss.parts[0].solid and not boss.parts[-1].solid)
	assert(cut.landing.global_position.distance_to(boss.parts[0].global_position) < 4.0)
	assert(boss.section_spacing == 52.0 and boss.visual.head_action == boss.visual.LARGE.ENTRY_CONTACT)
	await capture("ground_impact")
	var before := hero.global_position
	assert(await until(func(): return cut.settle_age > 0.0))
	assert(boss.visual.head_action == boss.visual.LARGE.ENTRY_SETTLED)
	assert(boss.parts.all(func(part): return part.visible and part.solid))
	var settled_head: Image = head.texture.atlas.get_image().get_region(Rect2i(head.texture.region))
	var settled_column: int = boss.visual.columns[0]
	var settled_socket: Vector2 = boss.visual.connection(0, false)
	var settled_transform := head.global_transform
	await capture("entry_settled")
	assert(await wait_for_armored_handoff())
	assert(shocks == 1 and before.distance_to(hero.global_position) > 15.0 and hero.health == hero.max_health)
	assert(boss.visual.columns[0] == settled_column and head.global_transform.is_equal_approx(settled_transform))
	assert(boss.visual.connection(0, false).distance_to(settled_socket) < 0.03)
	var first_head: Image = head.texture.atlas.get_image().get_region(Rect2i(head.texture.region))
	assert(first_head.get_data() == settled_head.get_data(), "Settled and combat head use pixel-identical cells")
	for i in boss.parts.size():
		var sprite: Sprite2D = boss.visual.sprites[i]
		assert(sprite.texture.atlas == boss.visual.active_atlas() and sprite.offset == -boss.visual.active_pivot()
			and sprite.position.is_zero_approx(), "The seven sections share the large pivot at handoff")
	assert(boss.visual.pose_rows[3] == boss.visual.Pose.CARGO_CLOSED)
	await capture("handoff")
	await verify_valve_break()
	if not record_only:
		await verify_seals()
	await watch_cycle(not record_only)
	hero.health = hero.max_health
	hero.invulnerability_remaining = 0.0
	await pulse_down()
	assert(await until(func(): return (cut.distance >= cut.lip_station and not boss.parts[0].solid
		and boss.visual.sprites[0].z_index == boss.visual.DECK_Z), 700))
	assert(boss.visual.sprites[0].z_index == boss.visual.DECK_Z and not boss.parts[0].solid,
		"Head stays above the rim until its rear edge clears, without deck collision in the air")
	await capture("exit_lip")
	assert(await until(func(): return cut.distance >= cut.pipe_station))
	assert(not boss.parts[0].solid and boss.visual.sprites[0].z_index < boss.terrain.z_index)
	await capture("exit_pipe")
	assert(await until(func(): return boss.phase == BOSS.Phase.DONE))
	assert(scrapes == 1 and finished == 1 and hero.controls_enabled and cut.fx.dent.is_finite() and not fight.deck_locked)
	await frames(34)
	if not record_only:
		key(KEY_R)
		await start_walk()
		assert(await until(func(): return cut.gripped))
		key(KEY_R)
		assert_reset()
		await start_walk()
		assert(await until(func(): return cut.shook and not cut.player_reached))
		key(KEY_R)
		assert_reset()
		await start_walk()
		var edge: Vector2 = room.first.to_global(Vector2(-80, 211))
		hero.global_position = edge
		assert(await until(func(): return boss.phase == BOSS.Phase.WINDUP))
		assert(hero.global_position.distance_to(edge) < cut.shove_distance - 4.0 and hero.controls_enabled,
			"The foot collision clips the shove at the actual deck edge")
		key(KEY_R)
		assert_reset()
		await start_walk()
		assert(await wait_for_armored_handoff())
		await verify_valve_break()
		await verify_bite_and_fire()
		await verify_oblique_and_wall()
		await verify_valve_positioning()
		assert(await verify_wall_glance())
		assert(await verify_armored_charge_damage())
		assert(await verify_wall_armor_routes())
		await verify_valve_detour()
		await verify_outer_dash()
		await verify_pursuit()
		key(KEY_F8)
		assert(room.at_gate and boss.phase == BOSS.Phase.ENTER)
		assert(is_equal_approx(hero.pulse_gun.minimum_shot_interval, 0.40))
	print("HAULER_ENCOUNTER_PASS: ground event, control handoff, dodge, latch, rail depth and return; resets and F8 in full test")
	quit()
