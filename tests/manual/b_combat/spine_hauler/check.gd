extends SceneTree
const ROOM := preload("res://tests/manual/b_combat/spine_hauler/spine_hauler_playtest.tscn")
const BOSS_ROOM := preload("res://tests/manual/b_combat/spine_hauler/spine_hauler_boss_room.tscn")
const HAULER := preload("res://tests/manual/b_combat/spine_hauler/hauler.gd")
var room
var boss
var hero


func _initialize() -> void:
	run.call_deferred()


func require(ok: bool, message: String) -> bool:
	if not ok:
		printerr("HAULER_FAIL ", message)
		quit(1)
	return ok


func frames(count: int) -> void:
	for i in count:
		await physics_frame


func until(predicate: Callable, ticks: int = 420) -> bool:
	for i in ticks:
		if predicate.call():
			return true
		await physics_frame
	return false


func aim_pulse(at: Vector2, held := 0.0) -> void:
	var gun = hero.pulse_gun
	gun.pending_direction = hero.global_position.direction_to(at)
	hero.aim_at(at)
	gun.launch_wave(at, 220.0, held)


func capture(key: String) -> void:
	var folder := OS.get_environment("HAULER_CAPTURE_DIR")
	if folder.is_empty() or DisplayServer.get_name() == "headless":
		return
	for i in range(3):
		await process_frame
	var result := root.get_texture().get_image()
	if result != null and not result.is_empty():
		result.save_png(folder.path_join(key + ".png"))


func pose_row(index: int) -> int:
	return boss.visual.pose_rows[index]


func depth_matches_collision() -> bool:
	for i in boss.parts.size():
		var part = boss.parts[i]
		var sprite: Sprite2D = boss.visual.sprites[i]
		if sprite.is_visible_in_tree() != part.visible:
			return false
		if part.visible and (sprite.z_index == boss.visual.DECK_Z) != part.solid:
			return false
		if not sprite.global_position.is_equal_approx(part.global_position):
			return false
		if sprite.texture.atlas != boss.visual.ATLAS or sprite.offset != -boss.visual.PIVOT:
			return false
	for i in range(1, boss.parts.size()):
		var link: Line2D = boss.visual.couplings[i - 1]
		if link.visible and (not link.global_position.is_equal_approx(boss.visual.connection(i - 1, false))
				or not link.to_global(link.points[1]).is_equal_approx(boss.visual.connection(i, true))):
			return false
	return true


func key(which: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = which
	event.pressed = true
	room._unhandled_input(event)


func gap_is_open(x: float, from_lower: bool) -> bool:
	var side := 1.0 if from_lower else -1.0
	var start: Vector2 = room.gate.to_global(Vector2(x, side * 80))
	var end: Vector2 = room.gate.to_global(Vector2(x, -side * 80))
	var motion := PhysicsTestMotionParameters2D.new()
	motion.from = Transform2D(0.0, start)
	motion.motion = end - start
	return not PhysicsServer2D.body_test_motion(hero.get_rid(), motion)


func verify_lane_laps() -> bool:
	var gate = room.gate
	var previous: Vector2 = boss.parts[0].global_position
	var initial_health: int = hero.health
	var ends: Array[int] = []
	var valid_cross := false
	var tail_at_cut := false
	var spark_seen := false
	var scrap_crossings: Array[int] = []
	var mixed_sections := false
	var saw_ghost := false
	var turn_signs: Array[int] = []
	var hold_pose := Vector2.INF
	for tick in range(1750):
		await physics_frame
		var head: Vector2 = boss.parts[0].global_position
		var head_local: Vector2 = gate.to_local(head)
		var tail_local: Vector2 = gate.to_local(boss.parts[-1].global_position)
		if not require(head.distance_to(previous) <= boss.dash_speed / Engine.physics_ticks_per_second + 0.6,
				"head stays continuous at all route splices"):
			return false
		previous = head
		if not require(depth_matches_collision(), "body rendering and collision correspond"):
			return false
		for segment in boss.parts:
			if not require(segment.solid == (segment.visible and room.map.section_on_deck(segment.global_position, segment.radius)),
					"only fully landed sections are solid"):
				return false
			if not require(segment.collision_layer == (36 if segment.solid else 0),
					"off-deck pieces are removed from both player and weapon collision layers"):
				return false
		if boss.phase in [HAULER.Phase.DASH, HAULER.Phase.RECOVER, HAULER.Phase.TAIL]:
			if not require(boss.parts.all(func(segment): return segment.solid), "the entire train fits the middle turn"):
				return false
		if boss.phase == HAULER.Phase.DASH and absf(head_local.y) < 12.0:
			valid_cross = boss.parts[0].solid and absf(head_local.x) < 65.0
			tail_at_cut = tail_at_cut or tail_local.y < -78.0
		if boss.phase == HAULER.Phase.TAIL:
			spark_seen = spark_seen or boss.visual.brush_sparks.emitting
			if not require(pose_row(6) == boss.visual.Pose.TAIL_SWEEP, "extended brush matches sweep window"):
				return false
		if boss.phase == HAULER.Phase.WINDUP and boss.attack_is_tail:
			var turn_sign := int(signf(boss.heavy.turn))
			if not turn_signs.has(turn_sign):
				turn_signs.append(turn_sign)
				var reach: float = boss.heavy.pivot.distance_to(boss.heavy.blade(boss.heavy.poses[-1])[0])
				if not require(absf(absf(rad_to_deg(boss.heavy.turn)) - 128.0) < 0.5 and reach >= 175.0 and reach <= 180.0,
						"both sweeps lock a 128 degree arc and the actual brush edge reaches about 177 units"):
					return false
				await capture("heavy_warn_left" if turn_sign < 0 else "heavy_warn_right")
				previous = boss.parts[0].global_position
		if boss.phase == HAULER.Phase.TAIL_HOLD:
			var tip: Vector2 = boss.brush_contact()
			if hold_pose.is_finite() and not require(tip.distance_to(hold_pose) < 0.01,
					"the brush holds its final contact point"):
				return false
			hold_pose = tip
		else:
			hold_pose = Vector2.INF
		if boss._scrap_left > 0.0 and not boss._scrap_shape.disabled and not scrap_crossings.has(boss.blocked_crossing):
			scrap_crossings.append(boss.blocked_crossing)
			if not require(boss.blocked_crossing in [0, 2] and gap_is_open(0, true),
					"debris blocks only the swept flank and the center still fits Xiaoyi"):
				return false
			var x: float = room.map.CROSSINGS[boss.blocked_crossing].x
			if not require(not gap_is_open(x, true) and gap_is_open(-x, false), "the other flank also remains passable"):
				return false
			await capture("side_scrap_left" if x < 0 else "side_scrap_right")
			previous = boss.parts[0].global_position
		if boss.phase == HAULER.Phase.RAIL_TRANSIT and absf(head_local.x) > 715.0:
			var end := int(signf(head_local.x))
			if not ends.has(end):
				ends.append(end)
				await capture("left_outer_rail" if end < 0 else "right_outer_rail")
				previous = boss.parts[0].global_position
			saw_ghost = saw_ghost or (not boss.parts[0].solid and boss.parts[0].collision_layer == 0)
		if boss.phase == HAULER.Phase.ENTER and boss.rail_passes > 0 and boss.parts[0].solid and not boss.parts[-1].solid:
			mixed_sections = true
		if boss.phase == HAULER.Phase.OPEN and boss.rail_passes == 1 and not boss.requested_side:
			var count: int = boss.latches.filter(func(latch): return latch.exposed).size()
			if not require(count == 1, "the default berth lights one live latch"):
				return false
			hero.global_position = gate.get_node("ValveUse").global_position
			if not require(room.interact() and boss.requested_side, "E at the diverter routes the next pass to side unloading"):
				return false
			hero.global_position = gate.to_global(Vector2(-409, 177))
		if boss.phase == HAULER.Phase.OPEN and boss.rail_passes == 2:
			return require(ends == [-1, 1] and valid_cross and tail_at_cut and spark_seen and scrap_crossings == [0, 2]
				and turn_signs == [-1, 1]
				and mixed_sections and saw_ghost and hero.health == initial_health and boss.home_side,
				"both rail ends, real diagonal, articulated tail, deck transition, and no offboard damage")
	return require(false, "complete route timed out")


func run_lane() -> void:
	if not require(room.at_gate and boss.visual.fixed_facing == -1 and hero.scatter_unlocked,
			"F6 starts the full fight using only the eight-direction atlas"):
		return
	var first = room.first
	var gate = room.gate
	key(KEY_F7)
	hero.global_position = first.get_node("Bait").global_position
	if not require(await until(func(): return boss.phase == HAULER.Phase.WINDUP), "F7 front charge"):
		return
	if not require(boss.visual.fixed_facing == 0 and boss.first_valve_hit
			and boss.visual.columns[0] == 3 and boss.visual.columns[3] == 3
			and depth_matches_collision() and pose_row(0) == boss.visual.Pose.HEAD_BRACE, "front frame compresses toward the solid valve"):
		return
	await capture("v03_front_charge")
	if not require(await until(func(): return boss.phase == HAULER.Phase.OPEN), "F7 front opens at valve contact"):
		return
	await capture("v03_front_open")
	hero.global_position = first.to_global(Vector2(55, 115))
	await frames(3)
	aim_pulse(boss.latches[0].global_position)
	if not require(await until(func(): return boss.phase == HAULER.Phase.DONE), "real pulse finishes the drill"):
		return
	key(KEY_F9)
	hero.global_position = first.get_node("Bait").global_position
	if not require(await until(func(): return boss.phase == HAULER.Phase.OPEN) and boss.visual.fixed_facing == 1
			and boss.visual.columns[0] == 7 and boss.visual.columns[3] == 7
			and depth_matches_collision() and pose_row(0) == boss.visual.Pose.HEAD_OPEN, "mirrored rear drill matches the back art and same valve"):
		return
	await capture("v03_back_open")
	key(KEY_L)
	if not require(room.at_gate and boss.phase == HAULER.Phase.ENTER and boss.show_arrival_lamp(), "L enters with the rail lamp"):
		return
	hero.global_position = gate.to_global(Vector2(-409, 177))
	if not await verify_lane_laps():
		return
	print("HAULER_LANES_PASS center crossing, tail gap blockage, both outer rail ends, depth and collision")
	if not require(boss.latches[0].exposed and boss.latches[1].exposed, "both side latch colliders are enabled"):
		return
	hero.global_position = room.scatter_spot()
	hero.holster_remaining = 2.0
	hero.set_attack_mode(hero.AttackMode.SCATTER)
	var target: Vector2 = boss.latches[0].global_position.lerp(boss.latches[1].global_position, 0.5)
	await frames(3)
	hero.aim_at(target)
	var rig = hero.get_node("Facing/XiaoyiCombatVisual")
	rig.facing_row = posmod(roundi((hero.aim_direction.angle() - PI / 2) / (PI / 4)), 8)
	await capture("side_dock")
	var muzzle: Vector2 = hero.get_shot_origin(hero.AttackMode.SCATTER).position
	var ammo: int = hero.pressure
	if not require(hero.fire_scatter(muzzle.direction_to(target))
			and await until(func(): return boss.hp == 0, 45), "one real heavy shell breaks both contacts"):
		return
	if not require(boss.last_bursts[0] == boss.last_bursts[1] and boss.last_bursts[0] != 0
			and hero.pressure == ammo - 1, "same fragment volley spends exactly one pressure"):
		return
	await frames(9)
	if not require(pose_row(6) == boss.visual.Pose.TAIL_STOP and pose_row(0) != boss.visual.Pose.HEAD_STOP,
			"shutdown reaches the tail before the head"):
		return
	await capture("side_dock_shutdown")
	if not require(await until(func(): return boss.phase == HAULER.Phase.DONE, 420), "stopped boss exits continuously"):
		return
	hero.global_position = room.exit_anchor
	if not require(room.interact() and room.exit_door.is_open, "terminal after the dual hit"):
		return
	key(KEY_R)
	key(KEY_0)
	hero.global_position = gate.to_global(Vector2(-412, 183))
	for index in range(2):
		if not require(await until(func(): return boss.phase == HAULER.Phase.OPEN, 920), "zero-pressure default pass " + str(index + 1)):
			return
		var contact: Vector2 = boss.latches[index].global_position
		var local: Vector2 = gate.to_local(contact)
		# Approach from below the cargo, on the same side of the center pipes.
		hero.global_position = gate.to_global(Vector2(local.x, -57.0))
		await frames(3)
		aim_pulse(contact)
		hero.global_position = gate.to_global(Vector2(-410, 182))
		if not require(await until(func(): return boss.hp == 1 - index, 35), "real pulse hits open latch " + str(index + 1)):
			return
	if not require(hero.pressure == 0 and await until(func(): return boss.phase == HAULER.Phase.DONE, 450),
			"left arm wins in two passes at zero pressure"):
		return
	key(KEY_R)
	await frames(3)
	if not require(boss.hp == 2 and not room.exit_door.is_open and boss.rail_passes == 0 and boss._scrap_shape.disabled,
			"R clears prior encounter state"):
		return
	print("HAULER_PASS both F7 V03 headings, L full fight, one scatter / two zero-pressure pulses, terminal, R")
	quit()


func run() -> void:
	var watchdog := Timer.new()
	watchdog.one_shot = true
	root.add_child(watchdog)
	watchdog.timeout.connect(func(): quit(2))
	watchdog.start(90.0)
	var isolated := OS.get_cmdline_user_args().has("--boss-room")
	room = BOSS_ROOM.instantiate() if isolated else ROOM.instantiate()
	root.add_child(room)
	if not require(await until(func(): return room.ready_for_input), "scene ready"):
		return
	boss = room.boss
	hero = room.hero
	if isolated:
		await run_lane()
		return
	var first = room.first
	var gate = room.gate
	if not require(not hero.scatter_unlocked and hero.pulse_gun_equipped, "first can only use left arm"):
		return
	for point in [first.get_node("Spawn").global_position, first.get_node("Bait").global_position, gate.get_node("Spawn").global_position, gate.get_node("ValveUse").global_position, gate.get_node("ScatterSpot").global_position, room.exit_anchor]:
		if not require(room.map.is_walkable_point(point), "anchor on deck %s" % point):
			return
	hero.global_position = first.get_node("Bait").global_position
	if not require(await until(func(): return boss.phase == HAULER.Phase.WATCH), "first armored handoff"):
		return
	var fight = boss.first_fight
	var bait: Vector2 = first.to_global(Vector2(60, 0))
	for count in range(1, 4):
		if not require(await until(func(): return boss.parts[0].global_position.distance_to(bait) > 56.0, 120),
				"the head clears the original bait position before the next charge"):
			return
		hero.global_position = bait
		if not require(await until(func(): return boss.first_charge.locked), "valve bait locks its direction"):
			return
		await capture("first_warning_%d" % count)
		hero.global_position = first.to_global(Vector2(60, 110))
		if not require(await until(func(): return boss.first_charge.valve_hits == count),
				"frontal valve impact %d after the sidestep" % count):
			return
		if not require(not boss.latches[0].exposed and (fight.state == fight.Step.BREAK) == (count == 3),
				"only the third contact breaks armor"):
			return
	if not require(await until(func(): return fight.vulnerable) and fight.health == 10 and fight.deck_locked,
			"third frontal impact starts 10 HP without a core shot"):
		return
	# Exercise shots on the exposed center shell before this route moves on to the gate.
	hero.invulnerability_remaining = 100.0
	for i in range(fight.combat_health * 2):
		if fight.health <= 0:
			break
		var part: Node2D = boss.parts[3]
		var target := part.global_position
		var local: Vector2 = first.to_local(target)
		hero.global_position = first.to_global(local + Vector2(0, -88 if local.y > 60 else 86))
		hero.velocity = Vector2.ZERO
		await frames(2)
		var hp: int = fight.health
		aim_pulse(part.global_position, 0.80)
		await until(func(): return fight.health < hp, 25)
		await frames(8)
	hero.invulnerability_remaining = 0.0
	if not require(fight.health == 0 and await until(func(): return boss.phase == HAULER.Phase.DONE, 750)
			and not fight.deck_locked, "real pulse defeats the first fight before opening the route"):
		return
	hero.global_position = first.get_node("Continue").global_position
	if not require(room.interact() and room.at_gate and hero.scatter_unlocked, "F6 progression to gate"):
		return
	key(KEY_F7)
	key(KEY_F8)
	if not require(room.at_gate and boss.phase == HAULER.Phase.ENTER and hero.scatter_unlocked
			and boss.section_spacing == 37.0 and boss.visual.large == null, "F8 starts the original map fight with the regular rig"):
		return
	if not require(not room.interact() and not room.exit_door.is_open, "door closed before the kill"):
		return
	var valve_point: Vector2 = gate.get_node("ValveUse").global_position
	hero.global_position = valve_point
	await frames(3)
	if not require(room.interact() and boss.requested_side, "operate real redirect interaction"):
		return
	hero.global_position = gate.get_node("ScatterSpot").global_position
	if not require(await until(func(): return boss.phase == HAULER.Phase.WINDUP and boss.attack_is_tail),
			"tail windup"):
		return
	if not require(not boss.heavy.outline.is_empty() and absf(rad_to_deg(boss.heavy.turn)) >= 100.0,
			"the original map runs the shared heavy sweep against its own geometry"):
		return
	if not require(pose_row(boss.parts.size() - 1) == boss.visual.Pose.TAIL_BRACE, "brush folds in for the warning"):
		return
	await capture("tail_windup")
	if not require(await until(func(): return boss.visual.brush_sparks.emitting, 90), "sweeping brush throws sparks at contact"):
		return
	if not require(pose_row(boss.parts.size() - 1) == boss.visual.Pose.TAIL_SWEEP and not boss.attack_spent,
			"the deployed brush sweeps while the player waits outside its arc"):
		return
	await frames(5)
	await capture("tail_sweep")
	if not require(await until(func(): return boss.phase == HAULER.Phase.TAIL_HOLD, 65) and is_equal_approx(boss.sweep_hold, 0.75),
			"the original map uses the heavy hold before redocking"):
		return
	await capture("tail_hold")
	if not require(await until(func(): return boss.phase == HAULER.Phase.OPEN and boss.home_side, 610), "redirect to both exposed latches"):
		return
	var p0: Vector2 = boss.latches[0].global_position
	var p1: Vector2 = boss.latches[1].global_position
	if not require(pose_row(1) == boss.visual.Pose.TANK_OPEN and pose_row(3) == boss.visual.Pose.CARGO_OPEN,
			"both unlocked covers open during the damage window"):
		return
	var mid := p0.lerp(p1, .5)
	var mode: int = hero.AttackMode.SCATTER
	hero.set_attack_mode(mode)
	hero.holster_remaining = 2.0
	hero.update_combat_mode()
	root.warp_mouse(hero.get_global_transform_with_canvas().origin + (mid - hero.global_position) * room.camera_zoom)
	await frames(4)
	var muzzle: Dictionary = hero.get_shot_origin(mode)
	var from: Vector2 = muzzle.position
	var direction := from.direction_to(mid)
	print("GATE_DATA player=", gate.to_local(hero.global_position), " muzzle=", gate.to_local(from),
		" latches=", gate.to_local(p0), " ", gate.to_local(p1), " split=", gate.to_local(from+direction*130.0))
	await capture("gate_dock")
	var ammo: int = hero.pressure
	if not require(hero.fire_scatter(direction), "fire real scatter"):
		return
	if not require(await until(func(): return boss.hp == 0, 32),
			"the volley reaches both heavy-shell latches, hp=%d" % boss.hp):
		return
	await capture("gate_scatter")
	if not require(boss.hp == 0 and boss.last_bursts[0] != 0 and boss.last_bursts[0] == boss.last_bursts[1],
				"same five-fragment shot breaks both, hp=%d ids=%s" % [boss.hp, boss.last_bursts]):
		return
	if not require(hero.pressure == ammo - 1, "one pressure per volley"):
		return
	if not require(boss.phase == HAULER.Phase.STOPPING and not boss.latches[0].exposed and not boss.latches[1].exposed,
			"the shutdown pose starts after the actual latches break"):
		return
	await frames(13)
	await capture("gate_shutdown")
	if not require(pose_row(boss.parts.size() - 1) == boss.visual.Pose.TAIL_STOP,
			"the rear brush settles during the shutdown hold"):
		return
	if not require(await until(func(): return boss.phase == HAULER.Phase.DONE), "gate boss withdraw"):
		return
	hero.global_position = room.exit_anchor
	if not require(room.interact() and room.exit_door.is_open, "original door interaction after kill"):
		return
	await capture("gate_open")
	room.restart(true)
	hero.pressure = 0
	hero.global_position = gate.to_global(Vector2(-99, 26))
	if not require(await until(func(): return boss.phase == HAULER.Phase.OPEN, 640), "zero pressure default dock"):
		return
	var a: Vector2 = boss.latches[0].global_position
	hero.global_position = a + Vector2(0, 105).rotated(gate.global_rotation)
	await frames(4)
	aim_pulse(a)
	if not require(await until(func(): return boss.hp == 1), "zero pressure left pulse first latch"):
		return
	if not require(await until(func(): return boss.phase == HAULER.Phase.OPEN, 690), "zero pressure second window"):
		return
	var b: Vector2 = boss.latches[1].global_position
	hero.global_position = b + Vector2(-110, 25).rotated(gate.global_rotation)
	await frames(4)
	aim_pulse(b)
	if not require(await until(func(): return boss.phase == HAULER.Phase.DONE), "only left pulses can finish"):
		return
	room.restart(true)
	await frames(5)
	if not require(boss.hp == 2 and not room.exit_door.is_open and room.hero.health == room.hero.max_health,
			"restart restores door, latches and player"):
		return
	print("HAULER_PASS original map",
		", first valve collision, split single-volley, zero-pressure pulse, terminal and reset")
	room.queue_free()
	watchdog.queue_free()
	hero = null
	boss = null
	room = null
	# The mixer clears playback references on real time even when physics is stepped.
	var release_at := Time.get_ticks_msec() + 140
	while Time.get_ticks_msec() < release_at:
		await process_frame
	quit()
