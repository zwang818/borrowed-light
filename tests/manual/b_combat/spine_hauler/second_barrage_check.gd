extends "second_suction_check.gd"

const SPLIT_SHOT := preload("res://scenes/weapons/scatter_split/shot.gd")
const SAFE_LANES := [-139.0, -111.0, -82.0, -54.0, -25.0, 0.0, 25.0, 56.0, 84.0, 113.0, 141.0]
const CHASE_VALVES := [&"Valve3", &"Valve4", &"Valve2", &"Valve1"]
const ORIGINAL_VALVE3_OFFSET := Vector2(426.0, 0.0)
const CHASE_STATION_OFFSET := Vector2(-76.0, 0.0)
const CHASE_BODY_MAX := 30
const CHASE_VALVE_MAX := 2
const CHASE_CORE_HEALTH := 2
const CHASE_CORE_SECONDS := 2.0
const SALVAGE_POOL_SECONDS := 0.90
const SALVAGE_FIREBALL_SCALE := 1.25
const SALVAGE_ARC_SECONDS := 0.60

var barrage
var siege_deployments := 0
var defeats := 0
var attacks: Dictionary[StringName, int] = {}
var shell_contacts: Array[Vector2] = []
var sweep_muzzles := PackedInt32Array()
var mounted_axis := PackedVector2Array()
var mounted_banks := PackedVector2Array()
var chase_active := false
var chase_valve_centers := PackedVector2Array()
var chase_expected_stops := PackedVector2Array()
var skip_chase_damage := false
var chase_phase_trace: Array[StringName] = []
var chase_fireball_impacts := PackedVector2Array()
var chase_demolitions: Array[Dictionary] = []
var chase_valve_hits: Array[Dictionary] = []
var chase_valve_vents: Array[int] = []
var chase_gunshots: Array[Dictionary] = []
var chase_primary_completions := 0
var chase_last_state: StringName = &""
var chase_firing_pattern: StringName = &""
var chase_locked_lanes: Array[Dictionary] = []
var chase_shell_contacts_at_fire := 0
var chase_shell_interceptions_at_fire := 0
var chase_shell_launches_at_fire := 0
var chase_core_was_open := false
var chase_core_open_tick := -1
var chase_core_close_tick := -1
var chase_intakes: Array[Dictionary] = []
var chase_charges: Array[Dictionary] = []
var chase_overcharged_fireballs: Array[Dictionary] = []
var chase_laser_locks: Array[Dictionary] = []
var chase_interceptions: Array[Dictionary] = []


func run() -> void:
	chase_active = OS.get_cmdline_user_args().has("--chase")
	var edge_fixtures := chase_active and OS.get_cmdline_user_args().has("--chase-edge-fixtures-only")
	var timeout := 150.0 if edge_fixtures else (540.0 if chase_active else 165.0)
	create_timer(timeout, true, false, true).timeout.connect(func(): quit(1))
	skip_chase_damage = (OS.get_cmdline_user_args().has("--chase-no-early-damage")
		or OS.get_cmdline_user_args().has("--chase-no-early-cores"))
	assert(await open_barrage_room())
	if chase_active:
		if edge_fixtures:
			key(KEY_F9)
			assert(await until(func(): return room.stage == room.Stage.COMBAT, 60))
			assert(await check_chase_edge_fixtures())
			await finish_room()
			quit()
			return
		if OS.get_cmdline_user_args().has("--chase-fixtures-only"):
			key(KEY_F9)
			assert(await until(func(): return room.stage == room.Stage.COMBAT, 60))
			assert(room.entry_frame == room.ENTRY.BATTLE_READY and room._trial_logging)
			assert(await check_chase_combat_fixtures())
			await finish_room()
			quit()
			return
		assert(await check_four_valve_chase())
		if OS.get_cmdline_user_args().has("--chase-checkpoint"):
			assert(await check_chase_combat_fixtures())
		await finish_room()
		quit()
		return
	await run_static_barrage()


func open_barrage_room() -> bool:
	room = SECOND.instantiate()
	assert(room.stationary_barrage and room.barrage_chase_enabled, "The normal F6 scene must select four-valve advance.")
	room.barrage_chase_enabled = chase_active
	if chase_active:
		var deck := room.get_node("Second") as Node2D
		for valve_name: StringName in CHASE_VALVES:
			var valve := room.get_node("Map/Covers/%s/Body/Collision" % valve_name) as CollisionPolygon2D
			var expected := deck.to_local(room._valve_center(valve))
			if valve_name == &"Valve3":
				expected += ORIGINAL_VALVE3_OFFSET
			chase_valve_centers.append(expected)
		var start := deck.get_node("BarragePosition") as Marker2D
		var final_arena := deck.get_node("BarrageChase/FinalArena") as Marker2D
		var references := chase_valve_centers.duplicate()
		references.append(deck.to_local(final_arena.global_position))
		chase_expected_stops.append(deck.to_local(start.global_position))
		for i in range(1, references.size()):
			var step := references[i] - references[i - 1]
			assert(step.x < 0.0, "Chase targets must lead toward the entrance.")
			chase_expected_stops.append(chase_expected_stops[-1] + Vector2(step.x, 0.0))
	root.add_child(room)
	current_scene = room
	assert(await until(func(): return room.ready_for_input))
	hero = room.hero
	hero.died.connect(func(): death_count += 1)
	assert(room.stage == room.Stage.SENTRIES and room.live_ids.size() == 5)
	barrage = room.barrage
	barrage.phase_changed.connect(_observe_phase)
	barrage.attack_fired.connect(_observe_attack)
	barrage.shell_impacted.connect(_observe_shell)
	barrage.defeated.connect(func(): defeats += 1)
	barrage.sweep_bank_fired.connect(func(bank: int): sweep_muzzles.append(bank))
	barrage._head_fire.fireball_impact.connect(_observe_fireball_impact)
	if chase_active:
		room.chase_valve_broken.connect(_observe_chase_demolition)
		room.chase_valve_hit.connect(_observe_chase_valve_hit)
		barrage.bank_projectile_fired.connect(_observe_chase_weapon)
		barrage.salvage_charge_changed.connect(_observe_salvage_charge)
		barrage.salvage_intake_finished.connect(_observe_salvage_intake)
		barrage.shell_intercepted.connect(_observe_chase_interception)
		hero.health_changed.connect(_observe_chase_hero_health)
	return true


func run_static_barrage() -> void:
	await frames(3)
	assert(room.scatter_stations.size() == 2)
	assert(check_deck_and_weapon_keys())
	assert(await start_suction())
	if record_only:
		print("VALVE2_REEL_BEGIN ", Engine.get_process_frames())
	await approach(room.second.to_global(COVER))
	assert(await until(func(): return room.stage == room.Stage.CLIMB, 350))
	assert(await until(func(): return room.entry_frame == room.ENTRY.BOTH_GRIPS, 180))
	await capture("00-grip")
	assert(await until(func(): return room.stage == room.Stage.COMBAT, 530))
	assert(room.entry_frame == room.ENTRY.BATTLE_READY and room.entry.visible)
	assert(barrage.state == &"crawl_to_mount" and not room.stride.opening_active)
	assert(not room.barrage_health_bar.visible, "Keep the health bar hidden until docking finishes.")
	await capture("01-landing")
	assert(await check_rear_crawl())
	assert(await check_transform(&"assembly", 8))
	assert(not room.entry.visible)
	assert(room.barrage_art.visible and not room.stride.opening_active)
	assert(not room.exit_door.is_open and barrage.health == 8)
	assert(room.barrage_health_bar.is_visible_in_tree() and is_zero_approx(room.barrage_health_bar.global_rotation))
	mounted_axis = room.barrage_art.current_axis().duplicate()
	var gate: Vector2 = room.second.to_local(room.exit_door.global_position)
	var exit_route_start: Vector2 = room.second.to_global(Vector2(350.0, 0.0))
	var exit_route_end: Vector2 = room.second.to_global(Vector2(gate.x + room.exit_door.size.x, 0.0))
	var gate_body: StaticBody2D = room.exit_door.get_node("Body")
	assert(room.map.is_walkable_point(exit_route_end))
	assert(room.combat.cast_wall(exit_route_start, exit_route_end).get("collider") == gate_body)
	mounted_banks = barrage.bank_points.duplicate()
	print("BARRAGE_ENTRY_PASS")
	if record_only and OS.get_cmdline_user_args().has("--crawl-reel"):
		assert(await until(func(): return barrage.state == &"firing", 180))
		await frames(46)
		await capture("05-first-sweep")
		print("BARRAGE_CRAWL_REEL_PASS frame=", Engine.get_process_frames())
		quit()
		return

	if not record_only:
		hero.invulnerability_remaining = 45.0
	assert(await check_sweeps())
	assert(await check_transform(&"breach_deploy", 4))
	assert(await check_breach())
	assert(await check_transform(&"siege_deploy", 2) and siege_deployments == 1)
	assert(room.barrage_health_bar.visible, "Keep the last two pips visible through the final transformation.")
	assert(await check_overload())
	assert(barrage.state == &"done" and barrage.health == 0 and not barrage.has_live_core())
	assert(barrage.bank_points == mounted_banks and room.barrage_art.current_axis() == mounted_axis)
	assert(room.stage == room.Stage.COMPLETE and room.exit_door.is_open)
	assert(not room.barrage_health_bar.visible)
	assert(siege_deployments == 1 and defeats == 1)
	await frames(3)
	assert(room._barrage_barrier.disabled)
	assert(room.combat.cast_wall(exit_route_start, exit_route_end).is_empty())
	assert(barrage.hit_bank(0, true, 2, 0, barrage.bank_points[0], Vector2.UP) == 0)
	assert(defeats == 1 and room.exit_door.is_open)
	print("BARRAGE_INTERRUPT_EXIT_PASS")
	if record_only:
		await capture("10-exit-open")
		await frames(32)
		assert(await place_feet(exit_route_end), "The cleared exit must be walkable")
		await frames(45)
		print("VALVE2_REEL_END ", Engine.get_process_frames())
		print("BARRAGE_TRANSFORM_RECORD_PASS frame=", Engine.get_process_frames())
		await finish_room()
		quit()
		return

	key(KEY_P)
	await frames(2)
	assert(barrage.state == &"crawl_to_mount" and not barrage.has_live_core())
	hero.die_from_environment()
	assert(hero.is_dead and paused and barrage.state == &"idle" and room.death_menu.page == room.MENUS.Page.DEATH)
	key(KEY_P)
	await frames(24)
	assert(not hero.is_dead and not paused and barrage.state == &"crawl_to_mount" and barrage.elapsed > 0.25)
	key(KEY_P)
	await frames(2)
	assert(barrage.state == &"crawl_to_mount" and barrage.elapsed < 0.1)
	assert(barrage.health == 8 and not room.exit_door.is_open and not room._barrage_barrier.disabled)
	assert_reset_banks()
	assert(not room.barrage_health_bar.visible)
	assert(room.combat.cast_wall(exit_route_start, exit_route_end).get("collider") == gate_body)
	for i in room.scatter_stations.size():
		stand_at(room.scatter_stations[i].global_position)
		hero.pressure = 0
		assert(await until(func(): return hero.pressure == room.starting_pressure, 110))
		assert(hero.health == hero.max_health)
	print("BARRAGE_COVER_REFILL_RETRY_PASS")

	key(KEY_P)
	assert(await until(func(): return barrage.state == &"rest", 525))
	assert(room.barrage_health_bar.visible and barrage.health == 8)
	stand_at(room.second.to_global(Vector2(302.0, 50.0)))
	assert(await until(func(): return barrage.state == &"warning", 190))
	var death_lane: Dictionary = barrage.shot_lanes[0]
	stand_at(Vector2(death_lane.from).move_toward(death_lane.to, 72.0))
	hero.health = 1
	hero.invulnerability_remaining = 0.0
	assert(await until(func(): return hero.is_dead, 210))
	assert(barrage.state == &"idle" and barrage.shot_lanes.is_empty())
	assert(room.death_menu.page == room.MENUS.Page.CLOSED)
	var fell_at := Time.get_ticks_usec()
	assert(await until(func(): return room.death_menu.page == room.MENUS.Page.DEATH, 2400))
	assert(Time.get_ticks_usec() - fell_at >= 370000)
	assert(paused)
	key(KEY_P)
	await process_frame
	assert(not hero.is_dead and not paused and barrage.health == 8 and barrage.state == &"crawl_to_mount")
	assert(await until(func(): return barrage.state == &"assembly", 370))
	key(KEY_P)
	assert(barrage.state == &"crawl_to_mount" and barrage.rounds_started == 0)
	print("BARRAGE_PROJECTILE_DEATH_RETRY_PASS")
	assert(await check_cover_pressure())
	key(KEY_P)
	assert(await interrupted_siege())
	await finish_room()
	quit()


func check_four_valve_chase() -> bool:
	await frames(3)
	assert(check_deck_and_weapon_keys())
	assert(room.chase_valves.size() == CHASE_VALVES.size())
	assert(room.barrage_stops.size() == chase_expected_stops.size())
	for i in room.barrage_stops.size():
		assert(room.barrage_stops[i].distance_to(chase_expected_stops[i]) < 0.1)
	assert(check_departure_valves(0) and check_chase_stations(true))
	if OS.get_cmdline_user_args().has("--chase-checkpoint"):
		key(KEY_F9)
		assert(await until(func(): return room.stage == room.Stage.COMBAT, 60))
		assert(room.entry_frame == room.ENTRY.BATTLE_READY and room._trial_logging)
		print("BARRAGE_CHASE_F9_PASS")
	else:
		assert(await start_chase_suction())
		assert(await take_chase_shelter())
		assert(await until(func(): return room.stage == room.Stage.CLIMB, 350))
		assert(await until(func(): return room.stage == room.Stage.COMBAT, 570))
		assert(room.entry_frame == room.ENTRY.BATTLE_READY)
	assert(await until(func(): return barrage.state == &"rest", 620))
	assert(barrage.maximum_health == CHASE_BODY_MAX and barrage.health == CHASE_BODY_MAX)
	assert(barrage.chase_core_health == CHASE_CORE_HEALTH and not barrage.has_live_core()
		and not room.exit_door.is_open and room.barrage_health_bar.visible)
	assert(check_chase_stop(0))
	await capture("chase-old-layout")
	print("BARRAGE_CHASE_BEGIN ", Engine.get_process_frames())
	for i in CHASE_VALVES.size():
		assert(await check_chase_leg(i))
	assert(chase_valve_hits.size() == CHASE_VALVES.size() * CHASE_VALVE_MAX)
	assert(chase_intakes.size() == CHASE_VALVES.size())
	assert(chase_overcharged_fireballs.size() >= 2)
	print("BARRAGE_CHASE_OVERCHARGED_FIREBALL_PASS count=", chase_overcharged_fireballs.size())
	assert(await check_chase_body())
	assert(check_volley_discharge(&"breach") and check_volley_discharge(&"laser"))
	assert(barrage.health == 0 and barrage.state == &"done")
	assert(_attack_count(&"breath") >= 2, "The head must keep using breath in the final arena.")
	assert(room.stage == room.Stage.COMPLETE and room.exit_door.is_open and defeats == 1)
	assert(not room.barrage_health_bar.visible)
	await frames(6)
	assert(room._barrage_barrier.disabled and not barrage.has_live_core())
	assert(check_departure_valves(4) and check_chase_stations(false))
	var gate: Vector2 = room.second.to_local(room.exit_door.global_position)
	var exit_end: Vector2 = room.second.to_global(Vector2(gate.x + room.exit_door.size.x, 0.0))
	assert(room.map.is_walkable_point(exit_end))
	assert(room.combat.cast_wall(room.second.to_global(Vector2(350, 0)), exit_end).is_empty())
	await capture("chase-04-exit")
	print("BARRAGE_CHASE_END ", Engine.get_process_frames())
	assert(await check_chase_refill())
	assert(room.stage == room.Stage.COMPLETE and room.exit_door.is_open and defeats == 1)
	key(KEY_P)
	await frames(3)
	assert(check_chase_reset())
	assert(await check_chase_sweep_death())
	key(KEY_P)
	await frames(3)
	assert(check_chase_reset())
	assert(await check_chase_refill())
	print("BARRAGE_FOUR_VALVE_CHASE_PASS")
	return true


func start_chase_suction() -> bool:
	var sentries: Array = room.sentries.get_children()
	for i in 4:
		sentries[i].apply_damage(99)
	assert(room.live_ids.size() == 1 and room.wrecks.size() == 4)
	var last = sentries[4]
	last.apply_damage(last.health - 1)
	for i in 16:
		var target: Vector2 = last.global_position
		var foot := target + Vector2.from_angle(i * TAU / 16.0) * 72.0
		if not room.combat.body_fits(foot, room.combat.player_radius + 1.0):
			continue
		if not room.combat.cast_wall(foot, target).is_empty():
			continue
		stand_at(foot)
		await frames(2)
		assert(await pulse(last.global_position, 0.0) == 1)
		assert(room.stage == room.Stage.SUCTION and room.live_ids.is_empty() and room.wrecks.size() == 5)
		return true
	return false


func take_chase_shelter() -> bool:
	var foot: Vector2 = room.runner.feet.global_position
	var best := Vector2.INF
	var length := INF
	for valve in room.chase_valves:
		var center: Vector2 = room._valve_center(valve)
		var escape_axis: Vector2 = room.intake.direction_to(center)
		for back: float in [56.0, 72.0, 92.0]:
			var at := center + escape_axis * back
			if foot.distance_to(at) < length and room._cover_blocks(room.intake, at) and clean_walk(foot, at):
				best = at
				length = foot.distance_to(at)
	assert(best.is_finite(), "The deck valves must offer a reachable shelter during the original suction.")
	return await place_feet(best)


func check_chase_leg(index: int) -> bool:
	var cover: CollisionPolygon2D = room.chase_valves[index]
	var bank_health: int = barrage.health
	var intake_count := chase_intakes.size()
	chase_phase_trace.clear()
	assert(room.cover_is_live(cover))
	assert(not room.exit_door.is_open)
	var retreat_x: float = chase_expected_stops[index + 1].x - 145.0
	var reacts_to_warning := index == 1
	var flank_y := 112.0 if reacts_to_warning else 0.0
	var retreat := chase_footing(retreat_x, flank_y)
	var wait_at: Vector2 = room.scatter_stations[index].global_position
	assert(wait_at.is_finite() and retreat.is_finite() and await place_feet(wait_at, 9.0))
	assert(await chase_until(func(): return barrage.state == &"advance_warning", 2350))
	assert(not hero.is_dead and not room.cover_is_live(cover) and barrage.health == bank_health)
	assert(chase_intakes.size() == intake_count, "Shattering the valve alone must not award salvage charge.")
	var hp_before_retreat: int = hero.health
	if reacts_to_warning:
		assert(check_chase_stop(index))
		var warned: Vector2 = room.runner.feet.global_position
		assert(room.second.to_local(warned).x > chase_expected_stops[index + 1].x - barrage.ADVANCE_FRONT + 8.0,
			"The reaction fixture must be in the swept interval when the warning appears (%s)." % room.second.to_local(warned))
		assert(await place_feet(retreat, 9.0))
		var traveled: float = room.runner.feet.global_position.distance_to(warned)
		assert(traveled >= 40.0)
		print("BARRAGE_CHASE_REACTED_PASS valve=", CHASE_VALVES[index], " moved=", traveled)
	else:
		var current: Vector2 = room.second.to_local(room.runner.feet.global_position)
		assert(current.x <= chase_expected_stops[index + 1].x - barrage.ADVANCE_FRONT - 22.0 or await place_feet(retreat, 9.0))
	var hits := chase_valve_hits.filter(func(hit: Dictionary) -> bool: return hit.index == index)
	assert(hits.size() == CHASE_VALVE_MAX and room.chase_valve_health(index) == 0)
	for strike in CHASE_VALVE_MAX:
		assert(hits[strike].remaining == CHASE_VALVE_MAX - strike - 1)
		assert(chase_contact_gap(cover, hits[strike].at) < 3.0,
			"Each accepted hit must come from the real valve contour.")
		assert(hits[strike].clip == [&"hit_2_vent_start", &"hit_3_shatter"][strike])
		assert(chase_fireball_impacts.has(hits[strike].at) or shell_contacts.has(hits[strike].at))
	assert(chase_valve_vents.has(index), "The first hit must settle into the leaking steam loop.")
	assert(chase_demolitions.size() == index + 1 and chase_demolitions[-1].index == index)
	assert(chase_demolitions[-1].at.distance_to(hits[-1].at) < 0.01)
	await frames(2)
	assert(check_departure_valves(index + 1))
	await capture("chase-%02d-valve" % (index + 1))
	assert(await check_chase_travel(index))
	assert(hero.health == hp_before_retreat and not hero.is_dead, "Retreating ahead of the warning must evade the ground sweep.")
	assert(barrage.chase_segment == index + 1 and not barrage.advance_requested)
	assert(chase_phase_trace.has(&"advance_warning") and chase_phase_trace.has(&"advance")
		and chase_phase_trace.has(&"advance_lock"))
	assert(check_chase_stop(index + 1))
	assert(await until(func(): return barrage.state != &"advance_lock", 120))
	assert(chase_intakes.size() == intake_count + 1 and chase_intakes[-1].index == index)
	assert(barrage.salvage_charge == 1 and chase_intakes[-1].tick > chase_demolitions[-1].tick)
	var charge_events := chase_charges.size()
	barrage.complete_salvage_intake(index)
	assert(chase_intakes.size() == intake_count + 1 and chase_charges.size() == charge_events)
	print("BARRAGE_CHASE_SALVAGE_INTAKE_PASS valve=", CHASE_VALVES[index], " tick=", chase_intakes[-1].tick)
	assert(room.chase_valve_clip(index) == &"wreck")
	assert(not barrage.has_live_core(), "Landing cannot open a copper core or pipe by itself.")
	if not skip_chase_damage and index == 0:
		var target := await move_to_chase_body()
		assert(target.is_finite() and await chase_until(func(): return barrage.state == &"rest", 750))
		assert(await pulse(target, 0.0) == 1)
		assert(barrage.health == bank_health - 1 and not barrage.has_live_core())
		print("BARRAGE_CHASE_BODY_AFTER_LOCK_PASS")
	await capture("chase-%02d-stop" % (index + 1))
	print("BARRAGE_CHASE_LEG_PASS valve=", CHASE_VALVES[index], " hits=", hits.size(),
		" impact=", room.second.to_local(hits[-1].at), " stopped_x=", room.barrage_position.position.x, " hp=", barrage.health)
	return true


func check_chase_body() -> bool:
	assert(barrage.health == (CHASE_BODY_MAX if skip_chase_damage else CHASE_BODY_MAX - 1))
	assert(barrage.chase_segment == 4 and check_departure_valves(4))
	assert(check_chase_stop(4) and not room.exit_door.is_open)
	assert(await place_feet(chase_footing(chase_expected_stops[-1].x - 114.0, 18.0)))
	assert(await chase_until(func(): return _attack_count(&"breath") > 0, 380),
		"The head must use breath after the final advance has locked.")
	var patterns: Array[StringName] = [&"sweep", &"lock", &"charge"]
	var attacks_by_phase: Array[StringName] = [&"sweep", &"breach", &"laser"]
	for i in patterns.size():
		var pattern := patterns[i]
		var weapon := attacks_by_phase[i]
		var fired := _attack_count(weapon)
		var floor_hp := CHASE_BODY_MAX - (i + 1) * 10
		assert(barrage.pattern == pattern and not barrage.has_live_core())
		assert(await chase_until(func(): return _attack_count(weapon) > fired and barrage.state == &"rest", 1300))
		assert(await wear_chase_body(pattern, floor_hp))
		assert(barrage.health == floor_hp and barrage.chase_core_health == CHASE_CORE_HEALTH
			and barrage.pattern == pattern and not barrage.has_live_core() and not room.exit_door.is_open)
		var completed := chase_primary_completions
		assert(await await_chase_copper(pattern, floor_hp, completed))
		if i == 0:
			var bank: int = barrage.active_core
			var other: int = (bank + 1) % barrage.bank_points.size()
			await frames(2)
			for index in barrage.bank_points.size():
				var target: Area2D = barrage._targets[index * 2 + 1]
				assert((target.collision_layer == barrage.TARGET_LAYER) == (index == bank))
			assert(barrage.hit_bank(bank, false, 2, 0, barrage.bank_points[bank], Vector2.UP) == 0)
			assert(barrage.hit_bank(other, true, 2, 0, barrage.bank_points[other], Vector2.UP) == 0)
			assert(barrage.chase_core_health == CHASE_CORE_HEALTH, "Only the exposed copper can take damage.")
			await capture("chase-two-pip-copper")
			var opened := chase_core_open_tick
			assert(await until(func(): return not barrage.has_live_core(), 180))
			var open_ticks := chase_core_close_tick - opened
			assert(open_ticks == roundi(CHASE_CORE_SECONDS * Engine.physics_ticks_per_second))
			print("BARRAGE_CHASE_COPPER_DURATION_PASS ticks=", open_ticks)
			completed = chase_primary_completions
			assert(await await_chase_copper(pattern, floor_hp, completed))
			assert(await aim_at_core(65.0))
			assert(await pulse(chase_copper_at(), 0.0) == 1)
			assert(barrage.health == floor_hp and barrage.chase_core_health == 1 and not room.exit_door.is_open)
			assert(await until(func(): return not barrage.has_live_core(), 180))
			completed = chase_primary_completions
			assert(await await_chase_copper(pattern, floor_hp, completed))
			assert(barrage.chase_core_health == 1)
			print("BARRAGE_CHASE_COPPER_PERSIST_PASS hp=", barrage.chase_core_health)
		assert(await aim_at_core(65.0))
		var core_damage: int = barrage.chase_core_health
		assert(await pulse(chase_copper_at(), 0.0 if core_damage == 1 else 0.70) == core_damage)
		assert(barrage.health == floor_hp)
		if i < 2:
			var next := patterns[i + 1]
			assert(await chase_until(func(): return barrage.pattern == next and barrage.state not in [&"breach_deploy", &"siege_deploy"], 450))
			assert(barrage.chase_core_health == CHASE_CORE_HEALTH and not room.exit_door.is_open and check_chase_stop(4))
			await capture("chase-body-form-%s" % next)
		else:
			assert(barrage.chase_core_health == 0 and await finish_chase_barrage())
		print("BARRAGE_CHASE_PHASE_PASS pattern=", pattern, " body=", floor_hp, " player_hp=", hero.health)
	return true


func finish_chase_barrage() -> bool:
	var finisher = room.barrage_finisher
	assert(barrage.state == &"finisher_ready" and finisher.waiting and not room.exit_door.is_open)
	assert(hero.controls_enabled and not barrage.has_live_core())
	var lock: Vector2 = room.barrage_art.finisher_lock_world()
	var foot: Vector2 = room.runner.feet.global_position
	for offset: Vector2 in [Vector2(-49, 16), Vector2(-50, 28), Vector2(-49, -15),
			Vector2(-58, 5), Vector2(-43, 41), Vector2(-54, -28), Vector2(-62, 20)]:
		if room.can_start_barrage_finisher():
			break
		var candidate := lock + offset
		var body := hero.global_transform
		body.origin += candidate - foot
		if (not room.combat.body_fits(candidate, room.barrage_foot_radius() + 1.0)
				or hero.test_move(body, Vector2.ZERO, null, hero.safe_margin, true)):
			continue
		await place_feet(candidate, 3.0)
		foot = room.runner.feet.global_position
	assert(room.can_start_barrage_finisher() and await until(func(): return finisher.prompt_visible, 30))
	key(KEY_E)
	assert(barrage.state == &"finisher" and finisher.playing and not hero.controls_enabled and not room.exit_door.is_open)
	assert(await until(func(): return barrage.state == &"done" and room.exit_door.is_open, 550))
	assert(hero.controls_enabled and hero.visible and not finisher.playing)
	print("BARRAGE_CHASE_FINISHER_PASS")
	return true


func wear_chase_body(pattern: StringName, goal: int) -> bool:
	var shots := 0
	while barrage.health > goal:
		assert(await chase_until(chase_body_recovery, 900))
		var point := await move_to_chase_body()
		assert(point.is_finite() and not hero.is_dead and not barrage.has_live_core())
		if not chase_body_recovery():
			continue
		var body_before: int = barrage.health
		assert(barrage.pattern == pattern)
		if pattern == &"sweep" and shots == 0:
			assert(await scatter_chase_body(point))
		else:
			var held := 0.0 if body_before % 2 == 0 else 0.70
			var recovery_left: float = barrage.duration - barrage.elapsed
			var damage := await pulse(point, held)
			assert(damage == mini(body_before - goal, 1 if is_zero_approx(held) else 2)
				and barrage.health == body_before - damage,
				"Body pulse damage=%d hold=%.2fs recovery=%.2fs returned in %s / %s."
				% [damage, held, recovery_left, barrage.state, pattern])
			if body_before == goal + 1 and held > 0.0:
				print("BARRAGE_CHASE_HEALTH_CLAMP_PASS before=", body_before, " after=", barrage.health)
		shots += 1
		assert(not barrage.has_live_core() and not room.exit_door.is_open)
	return true


func chase_body_recovery() -> bool:
	# Start with the weapon ready so cooldown does not use the charged-shot window.
	var gun = hero.pulse_gun
	return (barrage.state == &"rest" and not barrage._head_fire.has_active_ground_fire()
		and barrage.duration - barrage.elapsed >= 0.90
		and hero.scatter_remaining <= 0.0 and gun.state == gun.State.IDLE and gun.shot_cooldown_left() <= 0.0)


func move_to_chase_body() -> Vector2:
	var foot: Vector2 = room.runner.feet.global_position
	var forward: Vector2 = room.second.global_transform.x
	var selected := Vector2.INF
	var ready_at := Vector2.INF
	var shortest := INF
	for point: Vector2 in barrage.bank_points:
		var stand := point - forward * 65.0
		if (stand.distance_to(foot) < shortest and chase_walk_clear_of_fire(foot, stand)
				and room.combat.cast_wall(stand, point).is_empty()):
			selected = point
			ready_at = stand
			shortest = stand.distance_to(foot)
	if not selected.is_finite() or not await place_feet(ready_at):
		return Vector2.INF
	return selected


func scatter_chase_body(at: Vector2) -> bool:
	var before: int = barrage.health
	var result := await fire_chase_scatter(at)
	var body_contacts := scatter_bank_contacts(result, false)
	assert(not body_contacts.is_empty())
	var expected := mini(body_contacts.size(), mini(3, before - barrage.chase_body_floor()))
	assert(barrage.health == before - expected, "The shared body must lose one pip per fragment, with a limit of three.")
	print("BARRAGE_CHASE_SCATTER_LIMIT_PASS contacts=", body_contacts.size(), " damage=", expected)
	return true


func fire_chase_scatter(at: Vector2) -> Dictionary:
	assert(await until(func(): return hero.scatter_remaining <= 0.0, 55))
	assert(hero.set_attack_mode(hero.AttackMode.SCATTER))
	point_aim(at)
	await frames(2)
	var pressure: int = hero.pressure
	var muzzle: Dictionary = hero.get_shot_origin(hero.AttackMode.SCATTER)
	var earlier := get_nodes_in_group(&"b_scatter_flashes")
	assert(not muzzle.blocked and hero.fire_scatter(Vector2(muzzle.position).direction_to(at)))
	var shot: SPLIT_SHOT
	for node in get_nodes_in_group(&"b_scatter_flashes"):
		if node is SPLIT_SHOT and node.player == hero and not node in earlier:
			shot = node
			break
	assert(shot != null and hero.pressure == pressure - 1, "Firing the live scatter gun must spend exactly one pressure.")
	var result := {"shell": &"", "shell_at": Vector2.INF, "fragments": [],
		"origin": shot.global_position, "axis": shot.global_transform.x.normalized()}
	shot.shell_resolved.connect(func(kind: StringName, point: Vector2):
		result.shell = kind
		result.shell_at = point)
	shot.fragment_resolved.connect(func(kind: StringName, point: Vector2, actor: Node2D):
		result.fragments.append({"kind": kind, "at": point, "actor": actor}))
	assert(await until(func(): return result.shell == &"wall" or result.fragments.size() == 5, 65),
		"The heavy shell must resolve five fragments or stop on its first wall.")
	return result


func scatter_bank_contacts(result: Dictionary, copper: bool) -> Array:
	return result.fragments.filter(func(contact: Dictionary):
		return contact.actor is Area2D and contact.actor in barrage._targets and contact.actor.weakpoint == copper)


func await_chase_copper(pattern: StringName, floor_hp: int, completed: int) -> bool:
	assert(await chase_until(func(): return barrage.has_live_core(), 1200))
	assert(barrage.pattern == pattern and barrage.health == floor_hp and barrage.chase_core_health > 0)
	assert(chase_primary_completions > completed, "A completed primary volley must precede every copper opening.")
	assert(is_equal_approx(barrage.duration, CHASE_CORE_SECONDS) and not room.exit_door.is_open)
	return true


func chase_copper_at() -> Vector2:
	return room.barrage_art.core_global_position(barrage.active_core)


func chase_until(predicate: Callable, ticks: int) -> bool:
	for i in ticks:
		var index: int = barrage.chase_segment
		if index < CHASE_VALVES.size() and room.chase_valve_clip(index) == &"vent_loop" and not chase_valve_vents.has(index):
			chase_valve_vents.append(index)
		if predicate.call():
			return true
		if hero.is_dead:
			break
		if not await dodge_chase_warning():
			return false
		await physics_frame
	print("BARRAGE_CHASE_WAIT_TIMEOUT state=", barrage.state, " pattern=", barrage.pattern,
		" player_hp=", hero.health, " body=", barrage.health, " segment=", barrage.chase_segment,
		" foot=", room.second.to_local(room.runner.feet.global_position))
	return false


func dodge_chase_warning() -> bool:
	var foot: Vector2 = room.runner.feet.global_position
	var escape := Vector2.INF
	if barrage.state == &"head_warning":
		var footprint: Array[PackedVector2Array] = barrage._head_fire.warning_polygons()
		if clear_from_chase_warning(foot, footprint) and clear_from_chase_fire(foot):
			return true
		escape = chase_head_escape(foot, footprint)
	elif barrage.state == &"warning" or (barrage.state == &"charge" and barrage.aim_locked):
		var lanes: Array = barrage.shot_lanes
		if clear_from_chase_lanes(foot, lanes) and clear_from_chase_fire(foot):
			return true
		var here: Vector2 = room.second.to_local(foot)
		var shortest := INF
		var rows: Array = SAFE_LANES + [-173.0, -157.0, 158.0, 173.0]
		for offset: float in [-46.0, -32.0, -21.0, 21.0, 32.0, 46.0]:
			rows.append(here.y + offset)
		for along: float in [0.0, -24.0, 24.0, -48.0, 48.0, -72.0, 72.0, -102.0, 102.0]:
			for y: float in rows:
				var at: Vector2 = room.second.to_global(Vector2(here.x + along, y))
				var travel := at.distance_to(foot)
				var gap := chase_escape_score(at, travel)
				if travel <= 153.0 and gap < shortest and clear_from_chase_lanes(at, lanes) and chase_walk_clear_of_fire(foot, at):
					shortest = gap
					escape = at
	elif barrage.state in [&"advance_warning", &"advance"]:
		var local_foot: Vector2 = room.second.to_local(foot)
		var safe_x: float = chase_expected_stops[barrage.chase_segment].x - barrage.ADVANCE_FRONT - 42.0
		if local_foot.x <= safe_x:
			return true
		escape = chase_footing(safe_x, local_foot.y)
	elif not clear_from_chase_fire(foot):
		escape = chase_head_escape(foot, [])
	elif barrage.chase_segment == CHASE_VALVES.size() and barrage.state in [&"rest", &"head_aim", &"vent"]:
		var here: Vector2 = room.second.to_local(foot)
		if absf(here.y) <= 135.0:
			return true
		for along: float in [0.0, -28.0, 28.0, -56.0]:
			var candidate: Vector2 = room.second.to_global(Vector2(here.x + along, signf(here.y) * 105.0))
			if chase_walk_clear_of_fire(foot, candidate):
				escape = candidate
				break
		if not escape.is_finite():
			return true
	else:
		return true
	if not escape.is_finite():
		print("BARRAGE_CHASE_NO_SAFE_ROUTE state=", barrage.state, " foot=", room.second.to_local(foot))
		return false
	return await place_feet(escape, 4.0)


func chase_head_escape(foot: Vector2, footprint: Array[PackedVector2Array]) -> Vector2:
	var best := Vector2.INF
	var lowest := INF
	for distance: float in [25.0, 40.0, 56.0, 73.0, 92.0, 120.0, 150.0, 177.0]:
		for i in range(16):
			var at := foot + Vector2.from_angle(i * TAU / 16.0) * distance
			var score := chase_escape_score(at, distance)
			if score < lowest and clear_from_chase_warning(at, footprint) and chase_walk_clear_of_fire(foot, at):
				best = at
				lowest = score
	return best


func chase_escape_score(at: Vector2, travel: float) -> float:
	if barrage.chase_segment < CHASE_VALVES.size():
		return travel
	var y: float = room.second.to_local(at).y
	return travel + maxf(absf(y) - 104.0, 0.0) * 2.2


func clear_from_chase_warning(foot: Vector2, footprint: Array[PackedVector2Array]) -> bool:
	if inside_footprint(foot, footprint):
		return false
	for offset: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		if inside_footprint(foot + offset * (room.combat.player_radius + 9.0), footprint):
			return false
	return true


func clear_from_chase_fire(foot: Vector2) -> bool:
	var fire = barrage._head_fire
	for patch in fire._ground_fire:
		if inside_footprint(foot, patch.floor) and room.combat.cast_wall(patch.line_origin, foot).is_empty():
			return false
	return (fire._breath_floor.is_empty() or not inside_footprint(foot, fire._breath_floor)
		or not room.combat.cast_wall(fire._breath_origin, foot).is_empty())


func chase_walk_clear_of_fire(from: Vector2, to: Vector2) -> bool:
	if not clean_walk(from, to) or not clear_from_chase_fire(to):
		return false
	var exited := clear_from_chase_fire(from)
	var steps := maxi(1, ceili(from.distance_to(to) / 10.0))
	for step in range(1, steps):
		var clear := clear_from_chase_fire(from.lerp(to, float(step) / float(steps)))
		if exited and not clear:
			return false
		exited = exited or clear
	return true


func clear_from_chase_lanes(at: Vector2, lanes: Array) -> bool:
	for lane: Dictionary in lanes:
		var nearest := Geometry2D.get_closest_point_to_segment(at, lane.from, lane.to)
		if at.distance_to(nearest) <= lane.radius + room.combat.player_radius + 7.0:
			return false
		if barrage.pattern == &"lock" and at.distance_to(lane.to) < barrage.BREACH_BLAST_RADIUS + room.combat.player_radius + 4.0:
			if room.combat.cast_wall(lane.to + Vector2(lane.wall.get("normal", Vector2.ZERO)), at).is_empty():
				return false
	return true


func check_chase_travel(index: int) -> bool:
	var start := chase_expected_stops[index]
	var stop := chase_expected_stops[index + 1]
	var capture_x := lerpf(start.x, stop.x, 0.76)
	var previous: float = room.barrage_position.position.x
	var moving_frames := 0
	while barrage.state in [&"advance_warning", &"advance"]:
		var position: Vector2 = room.barrage_position.position
		assert(position.x <= previous + 0.1 and position.x >= stop.x - 0.1)
		assert(absf(position.y - stop.y) < 0.1)
		assert(not barrage.has_live_core() and barrage.shot_lanes.is_empty())
		if barrage.state == &"advance_warning":
			assert(position.distance_to(start) < 0.1)
		elif position.x < previous - 0.05:
			moving_frames += 1
			if index == 1 and previous > capture_x and position.x <= capture_x:
				capture.call_deferred("chase-02-mid-advance")
		previous = position.x
		await physics_frame
	assert(barrage.state == &"advance_lock" and moving_frames >= 10)
	assert(check_chase_stop(index + 1))
	print("BARRAGE_CHASE_TRAVEL_PASS valve=", CHASE_VALVES[index],
		" travel=", start.x - room.barrage_position.position.x)
	return true


func chase_footing(x: float, preferred_y: float) -> Vector2:
	for y: float in [preferred_y, -110.0, 110.0, -152.0, 152.0]:
		var at: Vector2 = room.second.to_global(Vector2(x, y))
		if room.combat.body_fits(at, room.combat.player_radius + 1.0):
			return at
	return Vector2.INF


func chase_contact_gap(valve: CollisionPolygon2D, at: Vector2) -> float:
	var path := valve.global_transform * valve.polygon
	var closest := INF
	for i in path.size():
		var edge := Geometry2D.get_closest_point_to_segment(at, path[i], path[(i + 1) % path.size()])
		closest = minf(closest, at.distance_to(edge))
	return closest


func check_departure_valves(destroyed: int) -> bool:
	for i in room.chase_valves.size():
		var valve: CollisionPolygon2D = room.chase_valves[i]
		assert(valve.get_parent().get_parent().name == CHASE_VALVES[i])
		var intact: bool = i >= destroyed
		assert(room.cover_is_live(valve) == intact)
		var hp: int = room.chase_valve_health(i)
		assert((hp > 0) == intact)
		assert(room.valve_art(CHASE_VALVES[i]).visible == (hp == CHASE_VALVE_MAX))
		var swallowed: bool = room.barrage_salvage._collected.has(i) or room.barrage_salvage._active_id == i
		if room.stage == room.Stage.COMPLETE:
			swallowed = chase_intakes.any(func(intake: Dictionary): return intake.index == i)
		assert(room._chase_fixtures[i].art.is_visible_in_tree() == (hp < CHASE_VALVE_MAX and not swallowed))
		var center: Vector2 = room._valve_center(valve)
		assert(room.second.to_local(center).distance_to(chase_valve_centers[i]) < 0.1,
			"The chase must preserve the original F6 position of %s." % CHASE_VALVES[i])
		var across: Vector2 = room.second.global_transform.x * 60.0
		assert((room._blocking_valve(center + across, center - across) == valve) == intact)
		var wall: Dictionary = room.combat.cast_wall(center + across, center - across)
		assert((wall.get("collider") == valve.get_parent()) == intact)
	return true


func check_chase_stations(intact: bool) -> bool:
	assert(room.scatter_stations.size() == CHASE_VALVES.size())
	for i in CHASE_VALVES.size():
		var station = room.scatter_stations[i]
		var valve: CollisionPolygon2D = room.chase_valves[i]
		var expected := chase_valve_centers[i] + CHASE_STATION_OFFSET
		assert(station.name == StringName("%sScatterStation" % CHASE_VALVES[i]))
		assert(station.is_visible_in_tree() and room.second.to_local(station.global_position).distance_to(expected) < 0.1)
		var zone: Rect2 = station.USE_RECT
		var from: Vector2 = room.second.to_global(chase_valve_centers[i] + Vector2(100.0, 0.0))
		for x: float in [zone.position.x, 0.0, zone.end.x]:
			for y: float in [zone.position.y, 0.0, zone.end.y]:
				var target: Vector2 = station.to_global(Vector2(x, y))
				assert(room.combat.body_fits(target, room.combat.player_radius), "%s refill must fit on deck." % station.name)
				assert((room._blocking_valve(from, target) == valve) == intact)
				assert((room.combat.cast_wall(from, target).get("collider") == valve.get_parent()) == intact)
	print("BARRAGE_CHASE_STATIONS_PASS count=", room.scatter_stations.size(), " valve_cover=", intact)
	return true


func check_chase_stop(index: int) -> bool:
	var expected := chase_expected_stops[index]
	assert(room.barrage_position.position.distance_to(expected) < 0.1)
	assert(room._barrage_barrier.get_parent().position.distance_to(expected) < 0.1)
	assert(barrage.bank_points.size() == room.BARRAGE_BANK_ROWS.size())
	for i in barrage.bank_points.size():
		var local: Vector2 = room.second.to_local(barrage.bank_points[i])
		assert(local.distance_to(expected + Vector2(-30.0, room.BARRAGE_BANK_ROWS[i])) < 0.5)
	return true


func check_chase_reset() -> bool:
	assert(not hero.is_dead and not paused and room.stage == room.Stage.COMBAT)
	assert(barrage.state in [&"rest", &"aim"] and not barrage.aim_locked
		and barrage.chase_segment == 0 and barrage.health == CHASE_BODY_MAX)
	assert(room.barrage_health_bar.visible and room.barrage_art.visible and all_banks_in_form(&"sweep"))
	assert(barrage.pattern == &"sweep" and barrage.chase_core_health == CHASE_CORE_HEALTH and not barrage.advance_requested)
	assert(barrage.salvage_charge == 0 and barrage.laser_arcs.is_empty() and not barrage._head_fire.fireball_overcharged)
	assert(not room.barrage_salvage.collecting() and room.barrage_salvage._pending.is_empty()
		and room.barrage_salvage._collected.is_empty() and not room.barrage_salvage._charged)
	assert(not barrage.has_live_core())
	assert(barrage.lock_mask == 0 and barrage.attack_turns == PackedInt32Array([0, 0, 0, 0]))
	assert(barrage._shells.is_empty() and not barrage._head_fire.has_active_ground_fire())
	assert(barrage._breach_homing_queue.is_empty() and barrage._salvo_charge.is_empty())
	assert(get_nodes_in_group(&"scatter_fragment_interceptors").is_empty())
	assert(not room.exit_door.is_open and not room._barrage_barrier.disabled)
	assert(hero.pressure == room.starting_pressure)
	assert(room._refilling_station == null and is_zero_approx(room._refill_elapsed))
	assert(check_departure_valves(0) and check_chase_stations(true) and check_chase_stop(0))
	for i in CHASE_VALVES.size():
		assert(room.chase_valve_health(i) == CHASE_VALVE_MAX and room.chase_valve_clip(i) == &"intact")
	return true


func check_chase_sweep_death() -> bool:
	assert(await until(func(): return barrage.state == &"rest", 620))
	var danger := chase_footing(350.0, 120.0)
	assert(danger.is_finite() and await place_feet(room.scatter_stations[0].global_position, 8.0))
	assert(await chase_until(func(): return barrage.state == &"advance_warning", 2300))
	assert(hero.health == hero.max_health and room.death_menu.page == room.MENUS.Page.CLOSED)
	stand_at(danger)
	var signal_count := death_count
	hero.invulnerability_remaining = 0.0
	assert(await until(func(): return barrage.state == &"advance", 90))
	assert(await until(func(): return hero.is_dead, 160), "Standing in the swept strip must take the hit.")
	assert(death_count == signal_count + 1 and barrage.state == &"idle" and barrage.shot_lanes.is_empty())
	assert(room.death_menu.page == room.MENUS.Page.CLOSED)
	var fell_at := Time.get_ticks_usec()
	assert(await until(func(): return room.death_menu.page == room.MENUS.Page.DEATH, 2400))
	assert(Time.get_ticks_usec() - fell_at >= 370000)
	assert(paused and not room.exit_door.is_open)
	await capture("chase-sweep-death")
	print("BARRAGE_CHASE_SWEEP_DEATH_PASS")
	return true


func check_chase_edge_fixtures() -> bool:
	assert(await reset_chase_edge())
	var row: Vector2 = chase_expected_stops[0]
	for y: float in [-200.0, 0.0, 208.0]:
		var from: Vector2 = room.second.to_global(Vector2(row.x - 124.0, y))
		assert(room.combat.body_fits(from, room.combat.player_radius))
		stand_at(from)
		var contact: KinematicCollision2D = hero.move_and_collide(room.second.global_transform.x * 185.0)
		assert(contact != null and contact.get_collider().name == &"BarrageHull",
			"The mounted hull must block the player at the head, middle and tail.")
		var stopped_x: float = room.second.to_local(room.runner.feet.global_position).x
		if y < -150.0:
			assert(stopped_x < row.x - 90.0, "The player must stop in front of the head art.")
		else:
			assert(stopped_x > row.x - 75.0 and stopped_x < row.x - 43.0,
				"The middle and tail must retain the normal attack approach.")
	print("BARRAGE_CHASE_EDGE_HULL_PASS")
	assert(check_chase_floor_contact())
	for dodge: bool in [false, true]:
		for foot: Vector2 in [Vector2(370.0, -220.0), Vector2(420.0, 210.0)]:
			assert(await reset_chase_edge())
			assert(await check_chase_edge_head_attack(foot, &"fireball", dodge))
		for y: float in [-220.0, 210.0]:
			assert(await check_chase_edge_advance(y, dodge))
	assert(await reach_chase_edge_terminal())
	for dodge: bool in [false, true]:
		for side: float in [-1.0, 1.0]:
			var foot := find_chase_terminal_edge(side)
			assert(foot.is_finite(), "The final arena needs a walkable blind spot on both edges.")
			assert(await check_chase_edge_head_attack(foot, &"breath", dodge))
	assert(await reset_chase_edge())
	print("BARRAGE_CHASE_EDGE_FIXTURES_PASS")
	return true


func reset_chase_edge() -> bool:
	key(KEY_P)
	await frames(3)
	return check_chase_reset()


func check_chase_edge_head_attack(local_foot: Vector2, kind: StringName, dodge: bool) -> bool:
	var initial_segment: int = barrage.chase_segment
	var foot: Vector2 = room.second.to_global(local_foot)
	assert(room.combat.body_fits(foot, room.combat.player_radius))
	assert(barrage._has_close_blind_spot(foot), "The fixture must be outside all legal primary firing angles.")
	stand_at(foot)
	hero.health = hero.max_health
	hero.invulnerability_remaining = 10.0
	await frames(2)
	assert(room.runner.feet.global_position.distance_to(foot) < 1.0, "The edge footing must be outside the physical hull.")
	var completed := chase_primary_completions
	var warned := func() -> bool:
		return (barrage.state == &"head_warning" and barrage.head_attack_kind == kind
			and not barrage.demolishing)
	assert(await until(warned, 720), "The held edge %s must draw a warned %s from normal AI." % [local_foot, kind])
	assert(barrage.chase_segment == initial_segment and room.runner.feet.global_position.distance_to(foot) < 1.0)
	if kind == &"fireball":
		assert(chase_primary_completions > completed)
	var fire = barrage._head_fire
	var footprint: Array[PackedVector2Array] = fire.warning_polygons()
	assert(inside_footprint(foot, footprint), "The warning must cover the player's actual footing.")
	var was_fired := _attack_count(kind)
	var impacts := chase_fireball_impacts.size()
	var health: int = hero.health
	hero.invulnerability_remaining = 0.0
	if dodge:
		await frames(6)
		var escape := find_chase_edge_dodge(foot, footprint)
		assert(escape.is_finite() and await place_feet(escape, 4.0), "The %s warning needs a reachable dodge at %s." % [kind, local_foot])
	assert(await until(func(): return _attack_count(kind) > was_fired, 145))
	if kind == &"fireball":
		assert(await until(func(): return chase_fireball_impacts.size() > impacts, 155))
	else:
		assert(fire._breath_floor == footprint, "The breath must reuse the warning polygon for physical damage.")
		if dodge:
			assert(await until(func(): return fire._breath_floor.is_empty(), 235))
		else:
			assert(await until(func(): return hero.health < health, 145))
	if dodge:
		assert(hero.health == health and not hero.is_dead, "A real sidestep must avoid the head attack.")
	else:
		var damage: int = room.combat.blast_damage if kind == &"fireball" else room.combat.burn_damage
		assert(hero.health == health - damage, "Holding the position must take the warned head hit.")
	completed = chase_primary_completions
	var sweep_before := _attack_count(&"sweep")
	hero.invulnerability_remaining = 12.0
	assert(await until(func(): return _attack_count(&"sweep") > sweep_before and chase_primary_completions > completed, 750),
		"Corner pressure must return to a real turret discharge and completed salvo.")
	print("BARRAGE_CHASE_EDGE_HEAD_ATTACK_PASS kind=", kind, " segment=", initial_segment,
		" foot=", local_foot, " dodged=", dodge)
	return true


func find_chase_edge_dodge(foot: Vector2, footprint: Array[PackedVector2Array]) -> Vector2:
	for distance: float in [26.0, 40.0, 56.0, 76.0, 96.0, 116.0, 142.0, 168.0]:
		for i in 24:
			var offset := Vector2.from_angle(i * TAU / 24.0) * distance
			var at := foot + offset
			if (clear_from_chase_warning(at, footprint) and chase_walk_clear_of_fire(foot, at)
					and hero.move_and_collide(offset, true) == null):
				return at
	return Vector2.INF


func reach_chase_edge_terminal() -> bool:
	assert(await reset_chase_edge())
	var last: int = room.chase_valves.size() - 1
	# Arrange the earlier three defeats, then use the full real fourth advance into FinalArena.
	for index in last:
		barrage.chase_segment = index
		assert(await break_chase_edge_valve(index))
	room.barrage_salvage.reset()
	barrage.chase_segment = last
	var dock := chase_expected_stops[last]
	var travel := chase_expected_stops[last - 1].x - dock.x
	room.present_barrage_advance(dock, room.barrage_art.advance_end_time(travel), travel)
	room.barrage_art.end_advance()
	var safe := chase_footing(chase_expected_stops[-1].x - 168.0, 0.0)
	assert(safe.is_finite())
	stand_at(safe)
	assert(await break_chase_edge_valve(last))
	barrage._begin_chase_advance()
	assert(await until(func(): return barrage.state == &"rest" and barrage.chase_segment == last + 1, 550))
	assert(check_chase_stop(last + 1) and not hero.is_dead)
	for index in room.chase_valves.size():
		assert(room.chase_valve_health(index) == 0 and not room.cover_is_live(room.chase_valves[index]))
	return true


func find_chase_terminal_edge(side: float) -> Vector2:
	var row: float = room.barrage_position.position.x
	for clearance: float in [116.0, 112.0, 110.0, 108.0, 106.0, 130.0, 143.0, 154.0, 95.0, 82.0, 72.0, 65.0, 58.0]:
		var x := row - clearance
		var span: Vector2 = room.barrage_deck_edges(x)
		for inset: float in [24.0, 16.0, 13.0, 11.0, 19.0, 32.0, 40.0, 48.0, 56.0]:
			var local := Vector2(x, span.x + inset if side < 0.0 else span.y - inset)
			var foot: Vector2 = room.second.to_global(local)
			var body := hero.global_transform
			body.origin += foot - room.runner.feet.global_position
			if (room.combat.body_fits(foot, room.combat.player_radius + 1.0)
					and not hero.test_move(body, Vector2.ZERO, null, hero.safe_margin, true)
					and barrage._has_close_blind_spot(foot)):
				return local
	return Vector2.INF


func check_chase_edge_advance(y: float, retreat: bool) -> bool:
	assert(await reset_chase_edge())
	var local := Vector2(370.0, y)
	var foot: Vector2 = room.second.to_global(local)
	assert(room.combat.body_fits(foot, room.combat.player_radius))
	stand_at(foot)
	assert(await break_chase_edge_valve(0))
	barrage._begin_chase_advance()
	assert(barrage.state == &"advance_warning")
	var health: int = hero.health
	var signals := death_count
	var row: float = chase_expected_stops[0].x
	assert(await until(func(): return barrage.elapsed >= 0.20, 35))
	assert(barrage.state == &"advance_warning" and is_equal_approx(room.barrage_position.position.x, row))
	assert(hero.health == health and death_count == signals and chase_edge_hull_ahead(),
		"The warning must be safe with the physical hull still blocking this edge.")
	var safe_x: float = chase_expected_stops[1].x - barrage.ADVANCE_FRONT - 38.0
	if retreat:
		var safe := chase_footing(safe_x, y)
		if not safe.is_finite() or absf(room.second.to_local(safe).y) < 155.0:
			safe = chase_footing(safe_x, signf(y) * 175.0)
		assert(await place_feet(safe, 6.0), "The edge must offer a real retreat route past the red line.")
	assert(await until(func(): return barrage.state == &"advance", 90))
	assert(hero.health == health and death_count == signals and not room._barrage_barrier.disabled,
		"Entering the active state at zero displacement must preserve health.")
	if retreat:
		assert(await until(func(): return room.barrage_position.position.x < row - 0.2, 35))
		assert(barrage.state == &"advance" and chase_edge_hull_ahead(),
			"The moving hull must still oppose crossing across a walkable edge.")
		assert(await until(func(): return barrage.state == &"rest", 360))
		assert(hero.health == health and not hero.is_dead and check_chase_stop(1))
	else:
		assert(await until(func(): return hero.is_dead, 150), "The active push must sweep both edges of the deck.")
		assert(death_count == signals + 1 and barrage.state == &"idle")
		assert(room.barrage_position.position.x < row, "The lethal contact must follow actual row movement.")
		assert(await until(func(): return room.death_menu.page == room.MENUS.Page.DEATH, 1200))
	print("BARRAGE_CHASE_EDGE_ADVANCE_PASS y=", y, " retreated=", retreat)
	return true


func break_chase_edge_valve(index: int) -> bool:
	var center: Vector2 = room.chase_valve_center(index)
	var wall: Dictionary = room.combat.cast_wall(center + room.second.global_transform.x * 80.0, center)
	assert(wall.get("collider") == room.chase_valves[index].get_parent())
	wall.projectile_kind = &"breach"
	for hit in CHASE_VALVE_MAX:
		assert(room.damage_chase_valve(index, wall, wall.position, 9100 + index * CHASE_VALVE_MAX + hit)
			== (hit == CHASE_VALVE_MAX - 1))
	return await until(func(): return room.chase_valve_is_shattered(index), 30)


func chase_edge_hull_ahead() -> bool:
	var foot: Vector2 = room.second.to_local(room.runner.feet.global_position)
	var distance: float = room.barrage_position.position.x - foot.x + 60.0
	var motion: Vector2 = room.second.global_transform.x * distance
	var contact: KinematicCollision2D = hero.move_and_collide(motion, true)
	return contact != null and contact.get_collider() == room._barrage_barrier.get_parent()


func check_chase_floor_contact() -> bool:
	for dock: Vector2 in [chase_expected_stops[0], chase_expected_stops[-1]]:
		var x: float = dock.x - barrage.ADVANCE_FRONT
		var span: Vector2 = room.barrage_deck_edges(x)
		for side: float in [-1.0, 1.0]:
			var edge := Vector2(x, span.x if side < 0.0 else span.y)
			var outside := edge + Vector2.DOWN * side * 26.0
			var inside := edge - Vector2.DOWN * side * 26.0
			assert(room.barrage_floor_contact(outside, outside, 0.0, 1.0) == INF)
			assert(room.barrage_floor_contact(outside, inside, 0.0, 0.4) == INF)
			assert(is_equal_approx(room.barrage_floor_contact(outside, inside, 0.0, 1.0), 0.5))
			assert(is_equal_approx(room.barrage_floor_contact(outside, inside, 0.7, 1.0), 0.7))
	print("BARRAGE_CHASE_EDGE_DECK_CLIP_PASS")
	return true


func check_chase_refill() -> bool:
	var stations: Array = room.scatter_stations.duplicate()
	if room.stage == room.Stage.COMPLETE:
		stations.reverse()
	for station in stations:
		var point: Vector2 = station.global_position
		hero.pressure = 0
		assert(await place_feet(point))
		assert(await until(func(): return room._refill_elapsed >= room.SCATTER_REFILL_SECONDS - 0.05, 130))
		assert(room._refilling_station == station and hero.pressure == 0)
		assert(await until(func(): return hero.pressure == room.starting_pressure, 10))
		assert(room._refilling_station == null and is_zero_approx(room._refill_elapsed))
		assert(not hero.is_dead)
	print("BARRAGE_CHASE_REFILL_PASS count=", stations.size(), " defeated=", room.stage == room.Stage.COMPLETE)
	return true


func check_chase_reset_during(state: StringName) -> bool:
	key(KEY_P)
	await frames(3)
	assert(check_chase_reset())
	var at := chase_footing(chase_expected_stops[1].x - 145.0, 112.0)
	assert(at.is_finite() and await place_feet(at, 9.0))
	assert(await chase_until(func(): return barrage.state == state, 2400))
	assert(barrage.chase_segment == 1 and not room.cover_is_live(room.chase_valves[0]))
	key(KEY_P)
	await frames(3)
	assert(check_chase_reset())
	print("BARRAGE_CHASE_PHASE_RESET_PASS ", state)
	return true


func check_chase_combat_fixtures() -> bool:
	assert(await check_chase_valve_dedup())
	assert(await wait_chase_near_mount())
	assert(await chase_until(func(): return room.chase_valve_health(0) == 1, 1000))
	var fireball_hit: Dictionary = chase_valve_hits[-1]
	assert(fireball_hit.index == 0 and chase_fireball_impacts.has(fireball_hit.at))
	assert(await chase_until(func(): return room.chase_valve_clip(0) == &"vent_loop", 105))
	assert(check_departure_valves(0))
	assert(await chase_until(func(): return barrage.state == &"firing" and barrage.pattern == &"sweep", 850))
	var completed := chase_primary_completions
	var banks := [0, 2]
	var armor_at: Vector2 = barrage.bank_points[banks[0]]
	var neighbor_at: Vector2 = barrage.bank_points[banks[1]]
	assert(not barrage.has_live_core())
	assert(barrage.hit_bank(banks[0], true, 2, 0, armor_at, Vector2.UP) == 0)
	assert(barrage.hit_bank(banks[0], false, 2, 9001, armor_at, Vector2.UP) == 1)
	assert(barrage.hit_bank(banks[1], false, 2, 9001, neighbor_at, Vector2.UP) == 0)
	assert(barrage.health == CHASE_BODY_MAX - 1)
	assert(damage_chase_fixture_to(21))
	assert(barrage.hit_bank(banks[0], false, 2, 0, armor_at, Vector2.UP) == 1)
	assert(barrage.hit_bank(banks[1], false, 1, 0, neighbor_at, Vector2.UP) == 0)
	assert(barrage.health == 20 and barrage.pattern == &"sweep" and barrage.state == &"firing")
	assert(not room.exit_door.is_open and not barrage.has_live_core())
	assert(await await_chase_copper(&"sweep", 20, completed))
	assert(await aim_at_core(65.0))
	assert(await pulse(chase_copper_at(), 0.70) == 2)
	assert(await chase_until(func(): return barrage.pattern == &"lock" and barrage.state != &"breach_deploy", 625))
	assert(chase_primary_completions == completed + 1)
	assert(barrage.hit_bank(banks[0], false, 2, 9001, armor_at, Vector2.UP) == 0 and barrage.health == 20)
	assert(barrage.chase_core_health == CHASE_CORE_HEALTH)
	print("BARRAGE_CHASE_ARMOR_CLAMP_AND_COPPER_DEPLOY_PASS")
	assert(await check_chase_live_interception())
	assert(await check_chase_interrupted_salvo(10))
	completed = chase_primary_completions
	assert(await place_feet(room.scatter_stations[0].global_position, 8.0))
	assert(await chase_until(func(): return room.chase_valve_health(0) == 0, 1200))
	var shell_hit := false
	for hit: Dictionary in chase_valve_hits:
		if hit.index == 0 and hit.remaining == 0 and shell_contacts.has(hit.at):
			shell_hit = true
	assert(shell_hit, "Fireball and breach shell damage must accumulate on the same valve.")
	print("BARRAGE_CHASE_MIXED_VALVE_DAMAGE_PASS")
	assert(await await_chase_copper(&"lock", 10, completed))
	assert(barrage.advance_requested and room.chase_valve_health(0) == 0 and barrage.chase_segment == 0)
	assert(barrage.salvage_charge == 0)
	assert(await until(func(): return barrage.state == &"advance_warning", 150))
	assert(barrage.chase_segment == 1 and barrage.pattern == &"lock")
	assert(chase_core_close_tick - chase_core_open_tick >= roundi(CHASE_CORE_SECONDS * Engine.physics_ticks_per_second) - 1)
	assert(barrage._targets[0].collision_layer == barrage.TARGET_LAYER, "Body targets stay live as the row moves.")
	assert(await chase_until(func(): return barrage.state == &"rest", 650))
	assert(check_chase_stop(1) and barrage.health == 10 and barrage.salvage_charge == 1 and not barrage.has_live_core())
	assert(await place_feet(room.scatter_stations[1].global_position, 8.0))
	assert(await check_chase_homing_rack())
	assert(await chase_until(func(): return room.chase_valve_health(1) == 0 and barrage.has_live_core(), 4800))
	assert(barrage.advance_requested and barrage.chase_segment == 1 and barrage.pattern == &"lock")
	assert(await aim_at_core(65.0))
	assert(await pulse(chase_copper_at(), 0.70) == 2)
	assert(barrage.pattern == &"lock" and not barrage.has_live_core() and barrage.chase_core_health == 0)
	assert(await chase_until(func(): return barrage.state == &"advance_warning" and barrage.chase_segment == 2, 150))
	assert(await chase_until(func(): return barrage.pattern == &"charge" and barrage.state != &"siege_deploy", 850))
	assert(check_chase_stop(2) and barrage.health == 10 and barrage.salvage_charge == 1 and not barrage.has_live_core())
	assert(barrage.chase_core_health == CHASE_CORE_HEALTH)
	print("BARRAGE_CHASE_QUEUED_ADVANCE_AND_COPPER_DEPLOY_PASS")
	assert(await check_chase_laser_piercing_and_retry())
	assert(await check_chase_reset_during(&"advance"))
	assert(await wait_chase_near_mount())
	assert(await chase_until(func(): return barrage.state == &"firing", 850))
	completed = chase_primary_completions
	assert(damage_chase_fixture_to(20))
	assert(await await_chase_copper(&"sweep", 20, completed))
	assert(await aim_at_core(65.0))
	assert(await pulse(chase_copper_at(), 0.0) == 1 and barrage.chase_core_health == 1)
	key(KEY_P)
	await frames(3)
	assert(check_chase_reset())
	print("BARRAGE_CHASE_OPEN_COPPER_RESET_PASS")
	for death_first: bool in [false, true]:
		assert(await check_armed_chase_retry(&"lock", death_first))
		assert(await check_armed_chase_retry(&"charge", death_first))
	assert(await check_chase_salvage_cap())
	print("BARRAGE_CHASE_F9_FIXTURES_PASS")
	return true


func wait_chase_near_mount() -> bool:
	assert(await until(func(): return barrage.state == &"rest", 650))
	return await place_feet(chase_footing(room.barrage_position.position.x - 113.0, 16.0))


func damage_chase_fixture_to(goal: int) -> bool:
	var bank := 0
	while barrage.health > goal:
		var amount := mini(2, barrage.health - goal)
		assert(barrage.hit_bank(bank, false, amount, 0, barrage.bank_points[bank], Vector2.UP) == amount)
		bank = (bank + 1) % barrage.bank_points.size()
	return barrage.health == goal


func check_chase_interrupted_salvo(floor_hp: int) -> bool:
	assert(await chase_until(func(): return barrage.state == &"aim" and barrage.lock_mask == 3, 450))
	assert(damage_chase_fixture_to(floor_hp) and not barrage.has_live_core())
	var fired := _attack_count(&"breach")
	var completed := chase_primary_completions
	var health: int = barrage.health
	var bank: int = barrage.lock_bank
	var left: Vector2 = room.barrage_art.latch_global_position(bank, 0)
	var right: Vector2 = room.barrage_art.latch_global_position(bank, 1)
	stand_at(left.lerp(right, 0.5) - Vector2(room.second.global_transform.x) * 65.0)
	await frames(2)
	assert(await pulse(left, 0.0) == 0 and barrage.lock_mask == 2)
	assert(await pulse(right, 0.0) == 0 and barrage.lock_mask == 0)
	assert(_attack_count(&"breach") == fired and chase_primary_completions == completed)
	assert(barrage.health == health and not barrage.has_live_core())
	print("BARRAGE_CHASE_INTERRUPTED_SALVO_PASS")
	return true


func check_chase_live_interception() -> bool:
	assert(await chase_until(func(): return barrage.state == &"warning" and barrage.pattern == &"lock" and not barrage.demolishing, 750))
	var chosen: Dictionary = {}
	var feet := Vector2.INF
	for lane: Dictionary in barrage.shot_lanes:
		var from: Vector2 = lane.from
		var direction: Vector2 = lane.direction
		for distance: float in [346.0, 318.0, 284.0]:
			var candidate := from + direction * distance
			if distance < from.distance_to(lane.to) - 16.0 and room.combat.body_fits(candidate, room.combat.player_radius):
				chosen = lane
				feet = candidate
				break
		if not chosen.is_empty():
			break
	assert(feet.is_finite(), "A live regular shell must enter a clear lane within scatter range.")
	stand_at(feet)
	assert(hero.set_attack_mode(hero.AttackMode.SCATTER))
	var aim: Vector2 = chosen.from + Vector2(chosen.direction) * 116.0
	point_aim(aim)
	await frames(2)
	assert(await until(func(): return barrage.state == &"firing", 85))
	assert(barrage.salvage_charge == 0 and barrage._shells.size() == 4)
	var start_pressure: int = hero.pressure
	var shell_hit_count := shell_contacts.size()
	var salvo_health: int = hero.health
	var valve_health: int = room.chase_valve_health(barrage.chase_segment)
	var muzzle: Dictionary = hero.get_shot_origin(hero.AttackMode.SCATTER)
	assert(not muzzle.blocked and hero.fire_scatter(Vector2(muzzle.position).direction_to(aim)))
	var burst_id := 0
	for shot: Node2D in get_nodes_in_group("b_scatter_flashes"):
		if shot is SPLIT_SHOT and shot.player == hero and shot.heavy_remaining == SPLIT_SHOT.SPLIT_DISTANCE:
			burst_id = shot.get_instance_id()
	assert(burst_id != 0)
	assert(await until(func():
		return chase_interceptions.any(func(hit: Dictionary): return hit.burst == burst_id), 65))
	await frames(4)
	var seen: Dictionary = {}
	for hit in chase_interceptions:
		if hit.burst != burst_id:
			continue
		assert(hit.id != 0 and not seen.has(hit.id) and not hit.homing)
		seen[hit.id] = true
		for shell: Dictionary in barrage._shells:
			assert(shell.projectile_id != hit.id)
		for index in range(shell_hit_count, shell_contacts.size()):
			assert(shell_contacts[index].distance_to(hit.at) > 2.0, "Intercepted shell must not also resolve a damaging impact.")
	assert(hero.pressure == start_pressure - 1 and hero.health == salvo_health)
	assert(room.chase_valve_health(barrage.chase_segment) == valve_health)
	await capture("chase-f9-scatter-interception")
	print("BARRAGE_CHASE_REAL_SCATTER_INTERCEPTION_PASS shells=", seen.size(), " burst=", burst_id)
	return true


func check_chase_homing_rack() -> bool:
	var first_shot := chase_gunshots.size()
	var first_charge_event := chase_charges.size()
	assert(await chase_until(func(): return barrage.state == &"warning" and barrage.pattern == &"lock", 750))
	var bank: int = barrage.breach_empowered_bank
	assert(barrage.salvage_charge == 1 and bank >= 0)
	if not barrage.demolishing:
		assert(bank == 2)
	else:
		assert(bank != barrage.main_bank)
	assert(await chase_until(func():
		return chase_gunshots.slice(first_shot).filter(func(shot: Dictionary): return shot.kind == &"breach_homing").size() >= 3, 400))
	var volley := chase_gunshots.slice(first_shot)
	var smalls := volley.filter(func(shot: Dictionary): return shot.kind == &"breach_homing")
	var regular := volley.filter(func(shot: Dictionary): return shot.kind == &"breach")
	assert(smalls.size() == 3 and regular.size() == 3)
	var first_tick: int = smalls[0].frame
	for i in smalls.size():
		assert(smalls[i].bank == bank)
		assert(absf((smalls[i].elapsed - smalls[0].elapsed) * 60.0 - i * 8.0) <= 1.0,
			"The three projectiles must keep their 4-frame rhythm at 30 FPS, including during hitstop.")
		assert(is_equal_approx(smalls[i].speed, barrage.CHASE_BREACH_SPEED * 1.7) and smalls[i].homing)
		if i > 0:
			assert(smalls[i].projectile_id != smalls[i - 1].projectile_id)
	for shot in regular:
		assert(shot.frame == first_tick and shot.bank != bank and not shot.homing)
	assert(barrage.salvage_charge == 0 and chase_charges.size() == first_charge_event + 1)
	assert(chase_charges[-1].charge == 0 and chase_charges[-1].tick == first_tick)
	await capture("chase-f9-one-muzzle-three-homing-shots")
	print("BARRAGE_CHASE_HOMING_RACK_PASS bank=", bank,
		" game_ticks=", [0, roundi(60.0 * smalls[1].elapsed), roundi(60.0 * smalls[2].elapsed)])
	return true


func check_chase_valve_dedup() -> bool:
	key(KEY_P)
	await frames(3)
	assert(check_chase_reset())
	chase_demolitions.clear()
	chase_valve_hits.clear()
	var cover: CollisionPolygon2D = room.chase_valves[0]
	var center: Vector2 = room.chase_valve_center(0)
	var forward: Vector2 = room.second.global_transform.x
	var wall: Dictionary = room.combat.cast_wall(center + forward * 80, center)
	assert(wall.collider == cover.get_parent())
	wall.projectile_kind = &"laser"
	assert(not room.damage_chase_valve(0, wall, wall.position, -4099))
	assert(room.chase_valve_health(0) == 2 and chase_valve_hits.is_empty())
	wall.projectile_kind = &"fireball"
	assert(not room.damage_chase_valve(0, wall, wall.position, -4100))
	assert(room.chase_valve_health(0) == 1 and chase_valve_hits.size() == 1)
	assert(not room.damage_chase_valve(0, {"rid": wall.rid, "projectile_kind": &"fireball"}, wall.position, -4100))
	assert(room.chase_valve_health(0) == 1 and chase_demolitions.is_empty() and chase_valve_hits.size() == 1)
	assert(not room.damage_chase_valve(1, wall, wall.position, -4101) and room.chase_valve_health(1) == CHASE_VALVE_MAX)
	assert(check_departure_valves(0))
	wall.projectile_kind = &"breach"
	assert(room.damage_chase_valve(0, wall, wall.position, -4101))
	assert(not room.chase_valve_is_shattered(0) and room.cover_is_live(cover))
	key(KEY_P)
	await frames(8)
	assert(check_chase_reset() and chase_demolitions.is_empty())
	chase_valve_hits.clear()
	print("BARRAGE_CHASE_VALVE_ID_DEDUP_AND_RETRY_PASS")
	return true


func check_chase_laser_piercing_and_retry() -> bool:
	var index: int = barrage.chase_segment
	assert(index < CHASE_VALVES.size() and room.chase_valve_health(index) > 0)
	var shield: CollisionPolygon2D = room.chase_valves[index]
	var radial: Vector2 = room.second.global_transform.x
	var complete_before := chase_primary_completions
	var lasers_before := _attack_count(&"laser")
	var charges_before := chase_charges.size()
	assert(damage_chase_fixture_to(0) and barrage.salvage_charge == 1 and not room.exit_door.is_open)
	# This fixture enters two independent damage regions on purpose.
	hero.health = hero.max_health
	stand_at(room.chase_valve_center(index) - radial * 91.0)
	assert(await chase_until(func(): return barrage.state == &"charge" and barrage.aim_locked and barrage._laser_beat == 0, 1100))
	var first: Dictionary = chase_laser_locks[-1]
	assert(first.beat == 0 and first.lanes.size() == 4 and barrage.laser_arcs.is_empty())
	var crossed := Vector2.INF
	var path: Dictionary
	for lane: Dictionary in barrage.shot_lanes:
		var wall: Dictionary = room.combat.cast_wall(lane.from, lane.to)
		if wall.get("collider") != shield.get_parent():
			continue
		var from: Vector2 = lane.from
		var tip: Vector2 = lane.to
		var heading := from.direction_to(tip)
		for beyond: float in [58.0, 75.0, 96.0, 120.0]:
			var at := Vector2(wall.position) + heading * beyond
			if at.distance_to(from) < tip.distance_to(from) and room.combat._inside(at) and room.combat.body_fits(at, room.combat.player_radius):
				assert(barrage._cast_laser_wall(from, at).is_empty())
				crossed = at
				path = lane
				break
		if crossed.is_finite():
			break
	assert(crossed.is_finite(), "The actual four-beam warning must include a ray through intact valve cover.")
	var protected: int = room.chase_valve_health(index)
	stand_at(crossed)
	hero.invulnerability_remaining = 0.0
	var prior: int = hero.health
	assert(prior >= 2 and await until(func(): return hero.health < prior, 105))
	assert(barrage.state == &"firing" and hero.health == prior - 1 and room.chase_valve_health(index) == protected)
	var matched_beam := false
	for effect: Node2D in barrage._effects.get_children():
		if "beam_length" in effect:
			var end := effect.to_global(Vector2(effect.beam_length, 0.0))
			matched_beam = matched_beam or (effect.global_position.distance_to(path.from) < 0.3 and end.distance_to(path.to) < 0.3)
	assert(matched_beam and check_volley_discharge(&"laser"))
	await capture("chase-f9-laser-through-valve")
	assert(barrage.salvage_charge == 1 and chase_charges.size() == charges_before)
	assert(not barrage.has_live_core() and chase_primary_completions == complete_before)
	assert(await chase_until(func(): return barrage.state == &"charge" and barrage.aim_locked and barrage._laser_beat == 1, 450))
	var second: Dictionary = chase_laser_locks[-1]
	assert(second.beat == 1 and second.tick > first.tick and second.lanes.size() == 4)
	for aim in [first, second]:
		var axis: Vector2 = aim.lanes[0].direction
		for lane: Dictionary in aim.lanes:
			assert(axis.is_equal_approx(lane.direction))
	assert(absf(Vector2(first.lanes[0].direction).angle_to(second.lanes[0].direction)) >= 0.149)
	assert(barrage.salvage_charge == 1 and not barrage.has_live_core())
	var gap := Vector2.INF
	var active := Vector2.INF
	assert(barrage.laser_arcs.size() == 4)
	for index_in_arcs in barrage.laser_arcs.size():
		var arc: Dictionary = barrage.laser_arcs[index_in_arcs]
		var lane: Dictionary = second.lanes[arc.bank]
		assert(arc.bank in [1, 2] and arc.bank == lane.bank)
		var start: Vector2 = lane.from
		var finish: Vector2 = lane.to
		var span := Vector2(0.14, 0.46) if index_in_arcs % 2 == 0 else Vector2(0.56, 0.94)
		assert(Vector2(arc.from).is_equal_approx(start.lerp(finish, span.x)))
		assert(Vector2(arc.to).is_equal_approx(start.lerp(finish, span.y)))
		var candidate := start.lerp(finish, 0.51)
		if not gap.is_finite() and room.combat.body_fits(candidate, room.combat.player_radius) and clear_from_chase_arcs(candidate):
			gap = candidate
		candidate = Vector2(arc.from).lerp(arc.to, 0.60)
		if not active.is_finite() and room.combat.body_fits(candidate, room.combat.player_radius):
			active = candidate
	assert(gap.is_finite() and active.is_finite(), "The break between arc sections must be walkable and safe.")
	var drawn_arcs: Array = barrage.laser_arcs.duplicate(true)
	await capture("chase-f9-laser-second-warning")
	assert(await chase_until(func(): return barrage.state == &"laser_residue", 320))
	var residue_tick := Engine.get_physics_frames()
	assert(is_equal_approx(barrage.duration, SALVAGE_ARC_SECONDS) and barrage.laser_arcs == drawn_arcs)
	assert(barrage.salvage_charge == 0 and chase_charges.size() == charges_before + 1)
	assert(_attack_count(&"laser") == lasers_before + 2 and not barrage.has_live_core())
	assert(check_volley_discharge(&"laser"))
	stand_at(gap)
	prior = hero.health
	assert(prior >= 2)
	hero.invulnerability_remaining = 0.0
	await frames(3)
	assert(hero.health == prior)
	stand_at(active)
	assert(await until(func(): return hero.health == prior - 1, 10))
	await capture("chase-f9-laser-residual-arcs")
	for _sample in 5:
		hero.invulnerability_remaining = 0.0
		await physics_frame
		assert(hero.health == prior - 1 and not barrage.has_live_core())
	var last_active_time := 0.0
	for _sample in 180:
		if barrage.state != &"laser_residue":
			break
		last_active_time = barrage.elapsed
		await physics_frame
	assert(barrage.state != &"laser_residue" and SALVAGE_ARC_SECONDS - last_active_time <= 1.001 / Engine.physics_ticks_per_second)
	assert(barrage.laser_arcs.is_empty() and chase_primary_completions == complete_before + 1)
	var residue_frames := Engine.get_physics_frames() - residue_tick
	assert(await await_chase_copper(&"charge", 0, complete_before))
	print("BARRAGE_CHASE_DOUBLE_LASER_AND_RESIDUE_PASS beats=2 arcs=4 seconds=0.60 elapsed_ticks_with_hitstop=", residue_frames)
	key(KEY_P)
	await frames(3)
	assert(check_chase_reset())
	print("BARRAGE_CHASE_LASER_THROUGH_VALVE_AND_SALVO_RETRY_PASS")
	return true


func clear_from_chase_arcs(at: Vector2) -> bool:
	var radius: float = room.combat.player_radius + barrage.LASER_RESIDUE_RADIUS
	for arc: Dictionary in barrage.laser_arcs:
		var nearest := Geometry2D.get_closest_point_to_segment(at, arc.from, arc.to)
		if nearest.distance_to(at) <= radius + 1.0:
			return false
	return true


func check_armed_chase_retry(pattern: StringName, death_first: bool) -> bool:
	# Initialize an attack in isolation so each reset is exercised during its own live projectile or floor hit.
	assert(check_chase_reset())
	prime_chase_salvage_probe(pattern)
	var at := Vector2.INF
	if pattern == &"lock":
		assert(await chase_until(func(): return barrage.state == &"firing" and barrage._breach_homing_queue.size() == 2, 550))
		assert(not barrage._shells.is_empty())
		if death_first:
			for shell: Dictionary in barrage._shells:
				if not shell.homing:
					continue
				for distance: float in [38.0, 50.0, 64.0]:
					var candidate: Vector2 = shell.point + Vector2(shell.direction) * distance
					if (room.combat.body_fits(candidate, room.combat.player_radius)
							and room.combat.cast_wall(shell.point, candidate).is_empty()):
						at = candidate
						break
	else:
		assert(await chase_until(func(): return barrage.state == &"laser_residue" and not barrage.laser_arcs.is_empty(), 850))
		if death_first:
			for arc: Dictionary in barrage.laser_arcs:
				for fraction: float in [0.55, 0.72, 0.33]:
					var candidate: Vector2 = Vector2(arc.from).lerp(arc.to, fraction)
					if room.combat.body_fits(candidate, room.combat.player_radius) and room.map.is_walkable_point(candidate):
						at = candidate
						break
				if at.is_finite():
					break
	var shots_before := chase_gunshots.size()
	if death_first:
		assert(at.is_finite())
		var deaths_before := death_count
		hero.health = 1
		hero.invulnerability_remaining = 0.0
		stand_at(at)
		assert(await until(func(): return hero.is_dead, 18))
		assert(death_count == deaths_before + 1 and barrage.state == &"idle")
		assert(barrage._shells.is_empty() and barrage._breach_homing_queue.is_empty() and barrage.laser_arcs.is_empty())
		assert(await until(func(): return room.death_menu.page == room.MENUS.Page.DEATH, 2400))
	key(KEY_P)
	await frames(3)
	assert(check_chase_reset())
	assert(chase_gunshots.size() == shots_before, "No callbacks from the old barrage may fire after death or retry.")
	print("BARRAGE_CHASE_ACTIVE_ATTACK_RETRY_PASS pattern=", pattern, " after_death=", death_first)
	return true


func check_chase_salvage_cap() -> bool:
	assert(check_chase_reset())
	var charge_events := chase_charges.size()
	var intakes := chase_intakes.size()
	prime_chase_salvage_probe(&"charge")
	# Outside gun range the active third form still uses ordinary fireballs to clear the next valve.
	var far := chase_footing(chase_expected_stops[3].x - 105.0, 95.0)
	assert(far.is_finite() and far.distance_to(barrage.bank_points[1]) > barrage.MAX_ENGAGE_DISTANCE)
	stand_at(far)
	assert(await chase_until(func(): return barrage.chase_segment == 1 and barrage.state == &"rest", 2500))
	assert(chase_intakes.size() == intakes + 1 and barrage.salvage_charge == 1)
	assert(chase_charges.size() == charge_events + 1 and chase_charges[-1].charge == 1)
	key(KEY_P)
	await frames(3)
	assert(check_chase_reset())
	print("BARRAGE_CHASE_SALVAGE_CAP_PASS")
	return true


func prime_chase_salvage_probe(pattern: StringName) -> void:
	barrage._clear_attacks()
	barrage._set_pattern(pattern)
	barrage._rest(0.30)
	barrage._set_salvage_charge(1)


func key(code: Key) -> void:
	var viewport: Viewport = room.get_viewport()
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = pressed
		viewport.push_input(event, true)


func check_deck_and_weapon_keys() -> bool:
	var from: Vector2 = room.second.to_global(Vector2(205.0, 34.0))
	var to: Vector2 = room.second.to_global(Vector2(255.0, 34.0))
	assert(clean_walk(from, to), "The player should be able to cross the former plate position.")
	var sentries: Array = room.sentries.get_children()
	assert(sentries.size() == 5 and room.live_ids.size() == sentries.size())
	var age: float = room.stage_age
	key(KEY_2)
	assert(hero.selected_mode == hero.AttackMode.SCATTER)
	key(KEY_1)
	assert(hero.selected_mode == hero.AttackMode.LASER)
	key(KEY_R)
	assert(hero.selected_mode == hero.AttackMode.SCATTER)
	key(KEY_R)
	assert(hero.selected_mode == hero.AttackMode.LASER)
	assert(room.stage == room.Stage.SENTRIES and room.stage_age == age and room.sentries.get_children() == sentries)
	print("BARRAGE_KEY_INPUT_OPEN_DECK_PASS")
	return true


func finish_room() -> void:
	release_movement()
	Input.action_release(&"b_sprint")
	room.queue_free()
	await process_frame
	await physics_frame
	await process_frame


func check_sweeps() -> bool:
	if not record_only:
		stand_at(room.second.to_global(Vector2(-144.0, 0.0)))
	assert(await until(func(): return barrage.state == &"aim" and barrage.rounds_started == 1, 175))
	var following: Array = barrage.shot_lanes.duplicate(true)
	assert(not following.is_empty() and not barrage.aim_locked)
	assert(await sidestep(40.0))
	assert(barrage.state == &"aim" and barrage.shot_lanes != following, "The sweep preview must follow moving feet.")
	assert(await until(func(): return barrage.state == &"warning" and barrage.aim_locked, 100))
	assert(barrage.pattern == &"sweep")
	var locked: Array = barrage.shot_lanes.duplicate(true)
	assert(sweep_order(locked) == PackedInt32Array([0, 1, 2, 3]))
	var first_muzzle := sweep_muzzles.size()
	assert(await sidestep(25.0))
	assert(barrage.shot_lanes == locked, "Moving after the sweep lock must preserve the announced lines.")
	var muzzle_row_x: float = room.second.to_local(barrage.shot_lanes[0].from).x
	var longest := 0.0
	for lane: Dictionary in barrage.shot_lanes:
		var sweep_origin: Vector2 = room.barrage_art.muzzle_global_position(lane.bank, false)
		assert(sweep_origin.is_equal_approx(lane.from))
		assert(absf(room.second.to_local(sweep_origin).x - muzzle_row_x) < 0.01)
		longest = maxf(longest, sweep_origin.distance_to(lane.to))
	assert(longest > 515.0, "At least one clear sweep lane must reach past the old limit")
	if not record_only:
		var closed_index := 0 if barrage.active_core != 0 else 1
		var closed_core: Vector2 = barrage.bank_points[closed_index]
		stand_at(closed_core - room.second.global_transform.x * 72.0)
		await frames(2)
		assert(await pulse(closed_core, 0.0) == 0 and barrage.health == 8)
	assert(await place_feet(safe_lane_point(268.0, barrage.shot_lanes)))
	await capture("01-sweep")
	assert(await until(func(): return barrage.state == &"open", 300))
	assert(sweep_muzzles.slice(first_muzzle) == sweep_order(locked))
	assert(barrage.core_spent == 0 and barrage.maximum_health == 8)
	assert(is_equal_approx(barrage.duration, barrage.COUNTER_SECONDS))
	assert(await aim_at_core(72.0 if record_only else 180.0))
	await capture("02-open-core")
	var core: Vector2 = barrage.bank_points[barrage.active_core]
	if record_only:
		assert(await pulse(core, 0.0) == 1 and barrage.health == 7)
	else:
		assert(hero.set_attack_mode(hero.AttackMode.SCATTER))
		var muzzle: Vector2 = hero.get_shot_origin(hero.AttackMode.SCATTER).position
		assert(hero.fire_scatter(muzzle.direction_to(core)))
		assert(await until(func(): return barrage.health < 8, 35))
		assert(barrage.health == 7, "One scatter burst must spend exactly one shared pip")
		assert(await until(func(): return hero.scatter_remaining <= 0.0, 95))
		assert(await aim_at_core())
	assert(barrage.core_spent == 1)
	assert(await pulse(core, 0.75) == 1 and barrage.health == 6)
	assert(not barrage.has_live_core() and all_banks_in_form(&"sweep"))
	print("BARRAGE_SHARED_HP_WINDOW_CAP_PASS spent=2 health=", barrage.health)
	assert(await check_full_resweep())
	assert(await until(func(): return barrage.state == &"aim" and barrage.pattern == &"sweep", 210))
	assert(barrage.has_live_core(), "An approaching player should see the early counter opportunity.")
	assert(await aim_at_core(72.0))
	var fired_before := _attack_count(&"sweep")
	assert(await pulse(barrage.bank_points[barrage.active_core], 0.0) == 1 and barrage.health == 5)
	assert(barrage.state == &"interrupted" and _attack_count(&"sweep") == fired_before)
	await capture("02b-early-pulse-interrupt")
	assert(await until(func(): return barrage.state == &"aim" and barrage.has_live_core(), 145))
	assert(await aim_at_core(72.0))
	assert(await pulse(barrage.bank_points[barrage.active_core], 0.0) == 1 and barrage.health == 4)
	assert(barrage.state == &"breach_deploy" and _attack_count(&"sweep") == fired_before)
	assert(barrage.attack_turns == PackedInt32Array([0, 0, 0, 0]))
	print("BARRAGE_TAP_EARLY_INTERRUPT_PASS")
	print("BARRAGE_SWEEP_REFLECT_SCATTER_PASS range=", longest)
	return true


func sweep_order(lanes: Array) -> PackedInt32Array:
	var order := PackedInt32Array()
	for i in lanes.size():
		assert(is_equal_approx(lanes[i].delay, i * barrage.SWEEP_INTERVAL))
		order.append(lanes[i].bank)
	return order


func check_full_resweep() -> bool:
	assert(await until(func(): return barrage.state == &"warning" and barrage.pattern == &"sweep", 150))
	var lanes: Array = barrage.shot_lanes.duplicate(true)
	var order := sweep_order(lanes)
	assert(order == PackedInt32Array([3, 2, 1, 0]))
	var first_muzzle := sweep_muzzles.size()
	var here: Vector2 = room.second.to_local(room.runner.feet.global_position)
	var safe := safe_lane_point(here.x, lanes)
	if not safe.is_finite():
		safe = safe_lane_point(268.0, lanes)
	assert(await place_feet(safe))
	assert(await until(func(): return barrage.state == &"open", 300))
	assert(sweep_muzzles.slice(first_muzzle) == order and barrage.health == 6 and barrage.core_spent == 0)
	assert(await aim_at_core())
	print("BARRAGE_FOUR_MUZZLES_AFTER_DAMAGE_PASS ", order)
	return true


func check_breach() -> bool:
	var open_deck: Vector2 = room.second.to_global(Vector2(230.0, 34.0))
	assert(await observe_head(&"fireball", open_deck))
	assert(await place_feet(open_deck))
	assert(await until(func(): return barrage.state == &"aim" and not barrage.aim_locked, 110))
	var following: Array = barrage.shot_lanes.duplicate(true)
	assert(await step_across_aim(following[0].from, 45.0))
	assert(barrage.state == &"aim" and barrage.shot_lanes != following)
	assert(await until(func(): return barrage.state == &"warning" and barrage.pattern == &"lock", 220))
	var locked_paths: Array = barrage.shot_lanes.duplicate(true)
	assert(barrage.aim_locked and locked_paths.size() == 1)
	var lane: Dictionary = locked_paths[0]
	var muzzle: Vector2 = lane.from
	var endpoint: Vector2 = lane.to
	var wall: Dictionary = room.combat.cast_wall(muzzle, muzzle + Vector2(lane.direction) * barrage.BREACH_RANGE)
	assert(endpoint.is_equal_approx(wall.get("position", muzzle + Vector2(lane.direction) * barrage.BREACH_RANGE)))
	assert(barrage.lock_bank == lane.bank and barrage.lock_mask == 3)
	var fired_bank: int = barrage.main_bank
	assert(fired_bank == lane.bank and barrage.attack_turns[fired_bank] == barrage.rounds_started)
	var deck_x: float = room.second.to_local(room.runner.feet.global_position).x
	assert(await place_feet(safe_lane_point(deck_x, locked_paths)))
	assert(barrage.shot_lanes == locked_paths, "Moving after the lock must keep the shell route.")
	if not record_only and barrage.state == &"warning":
		var before: float = barrage.elapsed
		paused = true
		await frames(10)
		assert(is_equal_approx(barrage.elapsed, before) and shell_contacts.is_empty())
		paused = false
	await capture("03-breach-lock")
	assert(await until(func(): return shell_contacts.size() >= 1, 190))
	assert(shell_contacts[0].distance_to(endpoint) < 2.0)
	await frames(8)
	await capture("04-shell-burst")
	assert(await until(func(): return barrage.state == &"locks" and barrage.lock_mask == 3, 140))
	assert(await tap_latches())
	if not record_only:
		assert(await check_breach_rotation(fired_bank))
	assert(await aim_at_core(72.0))
	assert(await pulse(barrage.bank_points[barrage.active_core], 0.75) == 2 and barrage.health == 2)
	assert(barrage.attack_turns == PackedInt32Array([0, 0, 0, 0]))
	print("BARRAGE_BREACH_PASS range=", muzzle.distance_to(shell_contacts[0]))
	return true


func check_breach_rotation(fired_bank: int) -> bool:
	var fixture := rotation_point()
	var fired := _attack_count(&"breach")
	stand_at(fixture)
	assert(await until(func(): return barrage.state == &"aim" and barrage.pattern == &"lock", 470))
	var interrupted: int = barrage.main_bank
	assert(interrupted != fired_bank and barrage.attack_turns[interrupted] == barrage.rounds_started)
	assert(await tap_latches())
	assert(_attack_count(&"breach") == fired and barrage.health == 4 and barrage.core_spent == 0)
	stand_at(fixture)
	assert(await until(func(): return barrage.state == &"aim" and barrage.pattern == &"lock", 470))
	var next: int = barrage.main_bank
	assert(next != fired_bank and next != interrupted and barrage.attack_turns[next] == barrage.rounds_started)
	assert(await tap_latches())
	print("BARRAGE_BREACH_ROTATION_PASS fired=", fired_bank, " interrupted=", interrupted, " next=", next)
	return true


func check_overload() -> bool:
	assert(await observe_head(&"breath"))
	assert(await until(func(): return barrage.state == &"charge" and barrage.lock_mask == 3, 195))
	var following: Array = barrage.shot_lanes.duplicate(true)
	assert(not barrage.aim_locked and await step_across_aim(following[0].from, 45.0))
	assert(barrage.state == &"charge" and barrage.shot_lanes != following)
	assert(await until(func(): return barrage.state == &"charge" and barrage.aim_locked, 140))
	assert(barrage.shot_lanes.size() == 3)
	var fired_bank: int = barrage.main_bank
	assert(barrage.lock_bank == fired_bank and barrage.attack_turns[fired_bank] == barrage.rounds_started)
	var lanes: Array = barrage.shot_lanes.duplicate(true)
	var lengths := PackedFloat32Array()
	for lane: Dictionary in lanes:
		assert(lane.bank == fired_bank)
		var siege_origin: Vector2 = room.barrage_art.muzzle_global_position(lane.bank, true)
		assert(siege_origin.is_equal_approx(lane.from))
		var origin: Vector2 = lane.from
		var end: Vector2 = lane.to
		assert(room.combat.cast_wall(origin, end - origin.direction_to(end) * 2.0).is_empty())
		lengths.append(origin.distance_to(end))
	print("BARRAGE_LASER_LENGTHS ", lengths)
	var foot: Vector2 = room.runner.feet.global_position
	assert(await place_feet(safe_lane_point(room.second.to_local(foot).x, lanes)))
	assert(barrage.state == &"charge" and barrage.shot_lanes == lanes)
	var laser_before := _attack_count(&"laser")
	assert(await until(func(): return _attack_count(&"laser") > laser_before, 165))
	assert(not barrage.has_live_core() and barrage.health == 2)
	var beams: Array[Node2D] = []
	for effect: Node2D in barrage._effects.get_children():
		if "beam_length" in effect:
			beams.append(effect)
	assert(beams.size() == lanes.size())
	for i in beams.size():
		var beam := beams[i]
		var tip := beam.to_global(Vector2(beam.beam_length, 0.0))
		assert(beam.global_position.distance_to(lanes[i].from) < 0.3)
		assert(tip.distance_to(lanes[i].to) < 0.3)
	await frames(10)
	await capture("08-particle-laser")
	var fixture := Vector2.INF
	if not record_only:
		fixture = rotation_point()
		stand_at(fixture)
	assert(await until(func(): return barrage.state == &"charge" and barrage.lock_mask == 3, 250))
	var interrupted: int = barrage.main_bank
	assert(barrage.lock_bank == interrupted and barrage.attack_turns[interrupted] == barrage.rounds_started)
	assert(await break_latches())
	assert(_attack_count(&"laser") == laser_before + 1)
	await capture("09-broken-latches")
	if not record_only:
		assert(interrupted != fired_bank)
		stand_at(fixture)
		assert(await until(func(): return barrage.state == &"charge" and barrage.lock_mask == 3, 470))
		var next: int = barrage.main_bank
		assert(next != fired_bank and next != interrupted and barrage.attack_turns[next] == barrage.rounds_started)
		assert(await break_latches())
		assert(_attack_count(&"laser") == laser_before + 1)
		print("BARRAGE_OVERLOAD_ROTATION_PASS fired=", fired_bank, " interrupted=", interrupted, " next=", next)
	assert(await aim_at_core(96.0))
	assert(await pulse(barrage.bank_points[barrage.active_core], 0.75) == 2)
	return true


func rotation_point() -> Vector2:
	for x: float in [270.0, 250.0, 230.0, 205.0, 295.0]:
		for y: float in [0.0, 25.0, -25.0, 52.0, -52.0]:
			var foot: Vector2 = room.second.to_global(Vector2(x, y))
			if not room.combat.body_fits(foot, room.combat.player_radius):
				continue
			var visible_banks := 0
			for bank in barrage.bank_points.size():
				var muzzle: Vector2 = barrage._muzzle_position(bank)
				var axis: Vector2 = barrage._limited_direction(bank, foot)
				if foot.distance_to(Geometry2D.get_closest_point_to_segment(foot, muzzle, muzzle + axis * 500.0)) <= room.combat.player_radius \
						and room.combat.cast_wall(muzzle, foot).is_empty():
					visible_banks += 1
			if visible_banks == barrage.bank_points.size():
				return foot
	assert(false, "Rotation needs a fixed point that all four banks can legally aim at.")
	return Vector2.INF


func sidestep(distance: float, preferred_sign := 1.0) -> bool:
	var foot: Vector2 = room.runner.feet.global_position
	var side: Vector2 = room.second.global_transform.y.normalized() * distance * preferred_sign
	for signum: float in [1.0, -1.0]:
		var target := foot + side * signum
		if clean_walk(foot, target):
			return await place_feet(target, 3.5)
	return false


func step_across_aim(muzzle: Vector2, minimum: float) -> bool:
	var foot: Vector2 = room.second.to_local(room.runner.feet.global_position)
	var barrel: Vector2 = room.second.to_local(muzzle)
	var inside_yaw := absf(barrel.x - foot.x) * 0.59
	var distance := maxf(minimum, absf(foot.y - barrel.y) - inside_yaw)
	return await sidestep(distance, 1.0 if foot.y < barrel.y else -1.0)


func tap_latches() -> bool:
	var slot: int = barrage.lock_bank
	var left: Vector2 = room.barrage_art.latch_global_position(slot, 0)
	var right: Vector2 = room.barrage_art.latch_global_position(slot, 1)
	var front := left.lerp(right, 0.5) - Vector2(room.second.global_transform.x) * 65.0
	assert(await place_feet(front) and barrage.lock_mask == 3)
	var before: int = barrage.health
	assert(await pulse(left, 0.0) == 0 and barrage.health == before and barrage.lock_mask == 2)
	assert(await pulse(right, 0.0) == 0 and barrage.health == before and barrage.lock_mask == 0)
	assert(await until(func(): return barrage.has_live_core() and barrage.active_core == slot, 60))
	print("BARRAGE_TAP_LATCHES_PASS")
	return true


func _observe_phase(state: StringName, pattern: StringName, _opened: int) -> void:
	if chase_active:
		chase_phase_trace.append(state)
		if state == &"head_warning" and barrage.head_attack_kind == &"fireball" and barrage._head_fire.fireball_overcharged:
			var lock_time := 0.82 if barrage.demolishing else 0.26
			assert(is_equal_approx(barrage.duration, lock_time) and barrage.salvage_charge == 1)
		if state == &"warning" or (state == &"charge" and barrage.aim_locked):
			chase_locked_lanes = barrage.shot_lanes.duplicate(true)
			if pattern == &"charge":
				chase_laser_locks.append({"lanes": chase_locked_lanes.duplicate(true),
					"beat": barrage._laser_beat, "tick": Engine.get_physics_frames()})
		if state == &"firing":
			assert(not chase_locked_lanes.is_empty() and barrage.shot_lanes == chase_locked_lanes,
				"The physical volley must use the lines already announced at lock.")
			chase_firing_pattern = pattern
			if pattern == &"lock":
				chase_shell_contacts_at_fire = shell_contacts.size()
				chase_shell_interceptions_at_fire = chase_interceptions.size()
				chase_shell_launches_at_fire = chase_gunshots.size()
		if chase_last_state in [&"firing", &"laser_residue"] and state in [&"rest", &"vent", &"advance_warning"]:
			chase_primary_completions += 1
			if chase_firing_pattern == &"lock":
				var impacts := shell_contacts.size() - chase_shell_contacts_at_fire
				var interceptions := chase_interceptions.size() - chase_shell_interceptions_at_fire
				var launched := chase_gunshots.size() - chase_shell_launches_at_fire
				assert(barrage._shells.is_empty() and launched in [4, 6] and impacts + interceptions == launched,
					"A breach salvo ends only after its ordinary shells and homing rounds have all resolved.")
		var copper_open: bool = barrage.has_live_core()
		if copper_open != chase_core_was_open:
			chase_core_was_open = copper_open
			if copper_open:
				chase_core_open_tick = Engine.get_physics_frames()
			else:
				chase_core_close_tick = Engine.get_physics_frames()
		chase_last_state = state
	if state == &"siege_deploy":
		siege_deployments += 1
	if not mounted_banks.is_empty() and state not in [&"idle", &"crawl_to_mount", &"assembly"]:
		assert(barrage.bank_points == mounted_banks and room.barrage_art.current_axis() == mounted_axis)
	if record_only:
		print("BARRAGE_REEL ", state, " ", Engine.get_process_frames())


func _observe_attack(kind: StringName) -> void:
	if chase_active and kind in [&"fireball", &"breath"]:
		var final_arena: bool = barrage.chase_segment == room.chase_valves.size()
		assert(kind == (&"breath" if final_arena else &"fireball"))
		if final_arena:
			assert(check_chase_stop(CHASE_VALVES.size()) and not room.barrage_salvage.collecting())
			if _attack_count(&"breath") == 0:
				print("BARRAGE_CHASE_BREATH_AFTER_FINAL_LOCK_PASS")
	if chase_active and kind == &"sweep":
		for index in barrage.shot_lanes.size():
			var lane: Dictionary = barrage.shot_lanes[index]
			assert(is_equal_approx(lane.speed, barrage.CHASE_SWEEP_SPEED))
			assert(is_equal_approx(lane.pellet_interval, barrage.CHASE_PELLET_INTERVAL))
			assert(is_equal_approx(lane.delay, index * barrage.CHASE_SWEEP_INTERVAL))
	attacks[kind] = _attack_count(kind) + 1
	print("VALVE2_ATTACK ", kind, " ", Engine.get_process_frames())


func _observe_fireball_impact(at: Vector2) -> void:
	chase_fireball_impacts.append(at)
	if not chase_active or not barrage._head_fire.fireball_overcharged:
		return
	for patch in barrage._head_fire._ground_fire:
		if not patch.origin.is_equal_approx(at):
			continue
		assert(is_equal_approx(patch.scale, SALVAGE_FIREBALL_SCALE) and is_equal_approx(patch.seconds, SALVAGE_POOL_SECONDS))
		assert(not chase_charges.is_empty() and chase_charges[-1].charge == 0 and chase_charges[-1].pattern == &"sweep")
		chase_overcharged_fireballs.append({"at": at, "tick": Engine.get_physics_frames()})
		return


func _observe_chase_demolition(index: int, at: Vector2) -> void:
	var fixture: Dictionary = room._chase_fixtures[index]
	assert(room.chase_valve_health(index) == 0 and room.chase_valve_is_shattered(index))
	assert(not room.cover_is_live(room.chase_valves[index]) and room.chase_valves[index].disabled)
	assert(not fixture.occluder.visible and fixture.body.collision_layer == 0)
	var impact_frame: int = fixture.art.FRAME_TABLE.data.events.break_impact.frame
	var shatter_start: int = fixture.art.FRAME_TABLE.data.clips.hit_3_shatter.first
	assert(fixture.art.atlas_frame == shatter_start + impact_frame)
	chase_demolitions.append({"index": index, "at": at, "tick": Engine.get_physics_frames()})


func _observe_salvage_intake(index: int) -> void:
	assert(not chase_demolitions.is_empty() and chase_demolitions[-1].index == index)
	assert(barrage.state in [&"advance", &"advance_lock"])
	assert(room.barrage_salvage._collected.has(index) and barrage.salvage_charge == 1)
	chase_intakes.append({"index": index, "tick": Engine.get_physics_frames()})


func _observe_salvage_charge(remaining: int) -> void:
	assert(remaining == 0 or remaining == 1)
	chase_charges.append({"charge": remaining, "pattern": barrage.pattern, "tick": Engine.get_physics_frames()})


func _observe_chase_valve_hit(index: int, remaining: int, at: Vector2) -> void:
	var clip: StringName = room.chase_valve_clip(index)
	var fixture: Dictionary = room._chase_fixtures[index]
	assert(remaining in [0, 1])
	assert(not room.chase_valve_is_shattered(index) and room.cover_is_live(room.chase_valves[index]))
	assert(not room.chase_valves[index].disabled and fixture.occluder.visible == fixture.shadow)
	chase_valve_hits.append({"index": index, "remaining": remaining, "at": at, "clip": clip})
	if index == 0 and remaining > 0:
		capture_chase_valve_clip.call_deferred(remaining)
	print("BARRAGE_CHASE_VALVE_HIT valve=", CHASE_VALVES[index], " remaining=", remaining, " clip=", clip)


func _observe_chase_hero_health(current: int, maximum: int) -> void:
	if current < maximum and is_instance_valid(barrage):
		print("BARRAGE_CHASE_PLAYER_HEALTH hp=", current, " state=", barrage.state,
			" pattern=", barrage.pattern, " foot=", room.second.to_local(room.runner.feet.global_position))


func capture_chase_valve_clip(remaining: int) -> void:
	if capture_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await frames(25)
	await capture("chase-valve-stage-%d" % (CHASE_VALVE_MAX - remaining))


func _observe_chase_weapon(kind: StringName, bank: int, at: Vector2) -> void:
	var muzzle: Vector2 = room.barrage_art.muzzle_global_position(bank, kind == &"laser")
	assert(muzzle.is_equal_approx(at))
	var shot := {"kind": kind, "bank": bank, "at": at, "frame": Engine.get_physics_frames(), "elapsed": barrage.elapsed}
	if kind in [&"breach", &"breach_homing"]:
		var shell: Dictionary = barrage._shells[-1]
		shot.merge({"speed": shell.speed, "homing": shell.homing, "projectile_id": shell.projectile_id})
	chase_gunshots.append(shot)


func _observe_chase_interception(id: int, burst: int, homing: bool, at: Vector2) -> void:
	assert(not chase_interceptions.any(func(hit: Dictionary): return hit.id == id))
	chase_interceptions.append({"id": id, "burst": burst, "homing": homing, "at": at})


func check_volley_discharge(kind: StringName) -> bool:
	var by_tick := {}
	for shot: Dictionary in chase_gunshots:
		if shot.kind != kind:
			continue
		if not by_tick.has(shot.frame):
			by_tick[shot.frame] = []
		var banks: Array = by_tick[shot.frame]
		assert(not banks.has(shot.bank), "One bank should only fire once per salvo.")
		banks.append(shot.bank)
	assert(not by_tick.is_empty() and by_tick.size() == _attack_count(kind))
	for tick: int in by_tick:
		var banks: Array = by_tick[tick]
		if kind == &"breach" and banks.size() == 3:
			var smalls := chase_gunshots.filter(func(shot: Dictionary): return shot.kind == &"breach_homing" and shot.frame == tick)
			assert(smalls.size() == 1 and not banks.has(smalls[0].bank))
			banks.append(smalls[0].bank)
		banks.sort()
		assert(banks == [0, 1, 2, 3], "All four banks must actually fire on the same physics step.")
	print("BARRAGE_CHASE_FOUR_MUZZLES_PASS kind=", kind, " volleys=", by_tick.size())
	return true


func _observe_shell(at: Vector2) -> void:
	shell_contacts.append(at)
	print("VALVE2_IMPACT shell ", Engine.get_process_frames(), " at ", at)


func _attack_count(kind: StringName) -> int:
	return attacks.get(kind, 0)


func check_rear_crawl() -> bool:
	var art = room.barrage_art
	var initial: PackedVector2Array = art.current_axis().duplicate()
	var previous := initial.duplicate()
	var head: Vector2 = room.second.to_local(room._reference_to_world(room.ENTRY_HEAD_FOOT))
	var tail: Vector2 = room.second.to_local(room._reference_to_world(room.ENTRY_TAIL_FOOT))
	assert(initial.size() == 6 and initial[0].distance_to(head) < 3.0 and initial[-1].distance_to(tail) < 3.0)
	var mount_x: float = room.barrage_position.position.x
	var gate_x: float = room.second.to_local(room.exit_door.global_position).x
	var crossings := PackedInt32Array()
	crossings.resize(initial.size())
	crossings.fill(-1)
	var ticks := 0
	var previous_side := ""
	var planted_tips := PackedVector2Array()
	var footfalls := 0
	var extension_ticks := 0
	var last_extension := -1.0
	var expected_extension_ticks := roundi(barrage.LANDING_EXTENSION_SECONDS * Engine.physics_ticks_per_second)
	while barrage.state == &"crawl_to_mount":
		if room.entry.visible:
			assert(is_equal_approx(room.entry.modulate.a, 1.0) and is_zero_approx(art.modulate.a))
		else:
			assert(art.visible and is_equal_approx(art.modulate.a, 1.0))
		assert(barrage.rounds_started == 0 and barrage.health == 8 and not barrage.has_live_core())
		assert(barrage.shot_lanes.is_empty() and barrage.warning_banks().is_empty() and barrage.firing_banks().is_empty())
		for target in barrage.get_children():
			if target is Area2D:
				assert(target.collision_layer == 0)
		if ticks == 5:
			assert(barrage.hit_bank(0, true, 2, 0, barrage.bank_points[0], Vector2.UP) == 0)
		if art.landing_extension_progress < 1.0:
			assert(art.landing_extension_progress > last_extension and is_zero_approx(art.crawl_progress))
			assert(art.current_axis() == initial, "The walking route moved during the landing extension")
			last_extension = art.landing_extension_progress
			extension_ticks += 1
			if extension_ticks == roundi(expected_extension_ticks * 0.5):
				await capture("landing-extension")
			await physics_frame
			ticks += 1
			continue
		var side: String = art._stride.support_side
		var tips: PackedVector2Array = art.visible_crawl_toes(side)
		assert(tips.size() == 3)
		if side != previous_side:
			assert(side in ["left", "right"])
			previous_side = side
			planted_tips = tips
			footfalls += 1
		else:
			for i in tips.size():
				assert(tips[i].distance_to(planted_tips[i]) < 0.1,
					"Visible tooth %d of the planted %s claw slid at tick %d" % [i, side, ticks])
		var axis: PackedVector2Array = art.current_axis()
		for i in axis.size():
			assert(axis[i].distance_to(previous[i]) < 8.0, "Crawl joint teleported at tick %d" % ticks)
			var at: Vector2 = room.second.to_global(axis[i])
			assert(axis[i].x < gate_x and room.combat.body_fits(at, 10.0),
				"Crawl joint %d outside deck or across gate at %s on tick %d" % [i, axis[i], ticks])
			if DisplayServer.get_name() != "headless" and ticks > 18:
				var screen: Vector2 = room.second.get_global_transform_with_canvas() * axis[i]
				assert(root.get_visible_rect().grow(-14.0).has_point(screen), "Camera lost joint %d at tick %d" % [i, ticks])
			if axis[i].x >= mount_x + 45.0 and crossings[i] < 0:
				crossings[i] = ticks
		previous = axis.duplicate()
		var walk_tick := ticks - extension_ticks
		if walk_tick in [45, 145, 245]:
			await capture("crawl-%03d" % walk_tick)
		await physics_frame
		ticks += 1
		assert(ticks < 390)
	assert(absi(extension_ticks - expected_extension_ticks) <= 2)
	assert(barrage.state == &"assembly" and ticks - extension_ticks >= 280 and footfalls >= 4)
	var docked: PackedVector2Array = art.current_axis()
	for i in docked.size():
		assert(docked[i].distance_to(previous[i]) < 3.0, "Assembly must begin from the final crawl pose")
		assert(absf(docked[i].x - (mount_x + 60.0)) < 4.0 and crossings[i] >= 0)
		if i > 0:
			assert(docked[i].y > docked[i - 1].y and crossings[i] > crossings[i - 1])
	await capture("03-rear-docked")
	print("BARRAGE_WHOLE_CHAIN_REAR_PASS extension_ticks=", extension_ticks, " total_ticks=", ticks,
		" crossing_ticks=", crossings, " grips=", footfalls)
	return true


func check_transform(phase: StringName, hp: int) -> bool:
	assert(barrage.state == phase and barrage.health == hp)
	var frames_held := 0
	var form: StringName = &"sweep" if phase == &"assembly" else (&"breach" if phase == &"breach_deploy" else &"overload")
	while barrage.state == phase:
		assert(not barrage.has_live_core() and barrage.shot_lanes.is_empty())
		assert(barrage.warning_banks().is_empty() and barrage.firing_banks().is_empty())
		for target in barrage.get_children():
			if target is Area2D:
				assert(target.collision_layer == 0)
		if phase != &"assembly":
			assert(room.barrage_art.current_axis() == mounted_axis)
			assert(all_banks_in_form(form))
		if frames_held == 0:
			assert(barrage.hit_bank(0, true, 2, 0, barrage.bank_points[0], Vector2.UP) == 0)
		if frames_held == 18 or frames_held == 50 or (phase == &"assembly" and frames_held == 95):
			await capture("%s-%02d" % [phase, frames_held])
		await physics_frame
		frames_held += 1
		assert(frames_held <= 180)
	assert(barrage.state == &"rest" and barrage.health == hp and frames_held > 12)
	if phase == &"assembly":
		assert(is_equal_approx(room.barrage_art.assembly_progress, 1.0) and is_zero_approx(room.barrage_art.siege_progress))
		for point: Vector2 in room.barrage_art.current_axis():
			assert(absf(point.x - room.barrage_position.position.x) < 0.5)
		await capture("04-mounted")
	elif phase == &"siege_deploy":
		assert(is_equal_approx(room.barrage_art.siege_progress, 1.0))
	assert(all_banks_in_form(form))
	print("BARRAGE_TRANSFORM_PASS ", phase, " observed_ticks=", frames_held)
	return true


func all_banks_in_form(expected: StringName) -> bool:
	for bank in barrage.bank_points.size():
		if room.barrage_art.bank_weapon_form(bank) != expected:
			return false
	return true


func check_cover_pressure() -> bool:
	assert(await until(func(): return barrage.state == &"rest", 525))
	var shelter: CollisionPolygon2D
	for station in room.scatter_stations:
		var point: Vector2 = station.global_position
		stand_at(point)
		var bank: int = barrage._nearest_bank(barrage._banks())
		shelter = room._blocking_valve(barrage._muzzle_position(bank), point)
		if shelter != null and room.combat.body_fits(point, room.combat.player_radius):
			break
	assert(is_instance_valid(shelter), "A real valve must stand between the player and the nearest cannon bank.")
	var fireball_before := _attack_count(&"fireball")
	assert(await until(func(): return barrage.state == &"head_aim" and barrage.pressuring_cover, 500))
	assert(barrage.health == 8 and room.cover_is_live(shelter), "Cover pressure must also work in the first form.")
	assert(await until(func(): return barrage.state == &"head_warning" and barrage.pressuring_cover, 110))
	var footprint: Array[PackedVector2Array] = barrage._head_fire.warning_polygons()
	assert(not footprint.is_empty())
	var foot: Vector2 = room.runner.feet.global_position
	var escape := head_escape_point(foot, footprint)
	assert(escape.is_finite() and await place_feet(escape), "A pressure shot must leave a walkable escape.")
	assert(await until(func(): return _attack_count(&"fireball") > fireball_before, 135))
	assert(room.cover_is_live(shelter), "Cover pressure must respect the surviving valve collision.")
	print("BARRAGE_COVER_PRESSURE_PASS")
	return true


func interrupted_siege() -> bool:
	for die in [false, true]:
		assert(await until(func(): return barrage.state == &"rest", 525))
		hero.invulnerability_remaining = 100.0
		stand_at(room.second.to_global(Vector2(355, 0)))
		for i in 2:
			assert(await until(func(): return barrage.state == &"open", 340))
			var bank: int = barrage.active_core
			assert(barrage.hit_bank(bank, true, 2, 0, barrage.bank_points[bank], Vector2.UP) == 2)
		assert(barrage.health == 4)
		assert(await until(func(): return barrage.state == &"locks" and barrage.lock_mask == 3, 620))
		assert(await break_latches())
		var bank: int = barrage.active_core
		assert(barrage.hit_bank(bank, true, 2, 0, barrage.bank_points[bank], Vector2.UP) == 2)
		assert(barrage.state == &"siege_deploy")
		await frames(8)
		if die:
			hero.die_from_environment()
			assert(hero.is_dead and barrage.state == &"idle")
		key(KEY_P)
		await frames(3)
		assert(barrage.state == &"crawl_to_mount" and barrage.health == 8 and not paused)
		assert_reset_banks()
		assert(room.entry.texture != null)
		assert(is_zero_approx(room.barrage_art.siege_progress))
	print("BARRAGE_INTERRUPTED_TRANSFORMS_PASS")
	return true


func assert_reset_banks() -> void:
	assert(barrage.maximum_health == 8 and barrage.health == 8 and barrage.bank_points == mounted_banks)
	assert(barrage.attack_turns == PackedInt32Array([0, 0, 0, 0]))
	assert(barrage.core_spent == 0 and barrage.main_bank == -1 and barrage.active_core == -1)
	assert(barrage.lock_bank == -1 and barrage.lock_mask == 0 and barrage.shot_lanes.is_empty())


func stand_at(point: Vector2) -> void:
	hero.global_position += point - room.runner.feet.global_position
	room.camera.reset_smoothing()


func aim_at_core(distance := 72.0) -> bool:
	assert(barrage.has_live_core())
	var target: Vector2 = chase_copper_at() if chase_active else barrage.bank_points[barrage.active_core]
	if not await place_feet(target - room.second.global_transform.x * distance):
		return false
	point_aim(target)
	return barrage.has_live_core()


func break_latches() -> bool:
	assert(barrage.lock_bank >= 0 and barrage.lock_mask == 3 and not barrage.has_live_core())
	var left: Vector2 = room.barrage_art.latch_global_position(barrage.lock_bank, 0)
	var right: Vector2 = room.barrage_art.latch_global_position(barrage.lock_bank, 1)
	var center := left.lerp(right, 0.5)
	var foot: Vector2 = room.runner.feet.global_position
	if not record_only and foot.distance_to(center) > 269.0:
		stand_at(center - room.second.global_transform.x * 160.0)
	if not await until(func(): return hero.scatter_remaining <= 0.0 and hero.pulse_gun.state == hero.pulse_gun.State.IDLE, 50):
		return false
	assert(hero.set_attack_mode(hero.AttackMode.SCATTER))
	var forward := left.direction_to(right).orthogonal()
	if forward.dot(room.second.global_transform.x) < 0.0:
		forward = -forward
	var separation := left.distance_to(right)
	var split_to_latches := separation * 0.5 / tan(deg_to_rad(SPLIT_SHOT.ANGLES[3]))
	var desired_origin := center - forward * (SPLIT_SHOT.SPLIT_DISTANCE + split_to_latches)
	for attempt in range(2):
		point_aim(center)
		var origin: Vector2 = hero.get_shot_origin(hero.AttackMode.SCATTER).position
		var correction := desired_origin - origin
		if correction.length() <= 2.0:
			break
		if not await place_feet(room.runner.feet.global_position + correction, 3.5):
			return false
	point_aim(center)
	var muzzle: Dictionary = hero.get_shot_origin(hero.AttackMode.SCATTER)
	var aim: Vector2 = Vector2(muzzle.position).direction_to(center)
	var health_before: int = barrage.health
	var pressure_before: int = hero.pressure
	assert(barrage.lock_mask == 3 and not muzzle.blocked)
	assert(hero.fire_scatter(aim))
	assert(await until(func(): return barrage.has_live_core() and barrage.lock_mask == 0, 75),
		"The two latch contacts must come from one real scatter burst")
	assert(pressure_before == hero.pressure + 1 and health_before == barrage.health)
	print("BARRAGE_DUAL_LATCH_PASS ", Engine.get_process_frames())
	return true


func observe_head(kind: StringName, dodge_target := Vector2.INF) -> bool:
	var fire = barrage._head_fire
	var attack_before := _attack_count(kind)
	assert(await until(func(): return barrage.state == &"head_aim" and barrage.head_attack_kind == kind, 330))
	await frames(2)
	var tracking: Vector2 = fire.aim_axis
	assert(await sidestep(42.0))
	assert(barrage.state == &"head_aim" and absf(tracking.angle_to(fire.aim_axis)) > 0.015,
		"The muzzle must follow a player before the head attack locks.")
	assert(await until(func(): return barrage.state == &"head_warning" and fire.kind == kind, 275))
	var footprint: Array[PackedVector2Array] = fire.warning_polygons()
	assert(not footprint.is_empty())
	var muzzle: Vector2 = room.barrage_art.head_muzzle_global_position()
	var heading: Vector2 = fire.aim_axis
	if record_only and kind == &"breath":
		var origin: Vector2 = room.runner.feet.global_position
		if inside_footprint(origin, footprint):
			var escape := head_escape_point(origin, footprint)
			assert(escape.is_finite() and await place_feet(escape), "Head warning has no reachable clear lane")
	else:
		assert(await sidestep(24.0))
	assert(barrage.state == &"head_warning" and fire.warning_polygons() == footprint
		and heading.is_equal_approx(fire.aim_axis), "The full head warning must freeze before firing.")
	var foot: Vector2 = room.runner.feet.global_position
	if dodge_target.is_finite() and not inside_footprint(dodge_target, footprint):
		assert(await place_feet(dodge_target))
	elif inside_footprint(foot, footprint):
		var escape := head_escape_point(foot, footprint)
		assert(escape.is_finite() and await place_feet(escape), "Head warning has no reachable clear lane")
	assert(await until(func(): return _attack_count(kind) > attack_before, 165))
	if kind == &"fireball":
		assert(await until(func(): return fire.last_impact.is_finite() and fire.has_active_ground_fire(), 100))
		await frames(10)
		await capture("06-head-fireball-impact")
		print("BARRAGE_FIREBALL_GROUND_PASS distance=", muzzle.distance_to(fire.last_impact), " at=", fire.last_impact)
	else:
		assert(await until(func(): return fire.flame_front > 120.0 and fire.has_active_ground_fire(), 100))
		await frames(14)
		await capture("07-head-breath")
		assert(await until(func(): return barrage.state != &"head_attack", 100))
		assert(fire.has_active_ground_fire())
		var last_warned := 0.0
		for polygon in footprint:
			for point in polygon:
				last_warned = maxf(last_warned, (point - muzzle).dot(heading))
		print("BARRAGE_BREATH_GROUND_PASS reach=", fire.flame_front, " warned=", last_warned)
	return true


func inside_footprint(point: Vector2, footprint: Array[PackedVector2Array]) -> bool:
	for polygon in footprint:
		if Geometry2D.is_point_in_polygon(point, polygon):
			return true
	return false


func head_escape_point(foot: Vector2, footprint: Array[PackedVector2Array]) -> Vector2:
	for distance: float in [24.0, 42.0, 65.0, 85.0, 108.0, 132.0, 164.0, 196.0]:
		for i in range(12):
			var edge := foot + Vector2.from_angle(i * TAU / 12.0) * distance
			if not clean_walk(foot, edge) or inside_footprint(edge, footprint):
				continue
			var clear := true
			for axis: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
				clear = clear and not inside_footprint(edge + axis * 12.0, footprint)
			if clear:
				return edge
	return Vector2.INF


func safe_lane_point(deck_x: float, lanes: Array) -> Vector2:
	var foot: Vector2 = room.runner.feet.global_position
	var shortest := INF
	var closest := Vector2.INF
	for y: float in SAFE_LANES:
		var candidate: Vector2 = room.second.to_global(Vector2(deck_x, y))
		if not room.combat.body_fits(candidate, room.combat.player_radius + 1.0):
			continue
		var safe := true
		for lane: Dictionary in lanes:
			var closest_on_lane := Geometry2D.get_closest_point_to_segment(candidate, lane.from, lane.to)
			safe = safe and candidate.distance_to(closest_on_lane) > lane.radius + room.combat.player_radius + 5.0
		if safe and candidate.distance_to(foot) < shortest:
			closest = candidate
			shortest = candidate.distance_to(foot)
	return closest


func clean_walk(from: Vector2, to: Vector2) -> bool:
	var barrier: CollisionPolygon2D = room._barrage_barrier
	if is_instance_valid(barrier) and not barrier.disabled:
		var query := PhysicsShapeQueryParameters2D.new()
		query.shape = room.runner.feet.shape
		query.collision_mask = barrier.get_parent().collision_layer
		query.transform = Transform2D(0.0, from)
		query.motion = to - from
		var world := barrier.get_world_2d().direct_space_state
		if world.cast_motion(query)[0] < 1.0:
			return false
		query.transform.origin = to
		query.motion = Vector2.ZERO
		if not world.intersect_shape(query, 1).is_empty():
			return false
	if not room.combat.cast_wall(from, to).is_empty():
		return false
	var steps := maxi(1, ceili(from.distance_to(to) / 12.0))
	for step in range(1, steps + 1):
		var at := from.lerp(to, float(step) / float(steps))
		if not room.combat.body_fits(at, room.combat.player_radius + 1.0):
			return false
	return true


func place_feet(target: Vector2, tolerance := 5.0) -> bool:
	if not target.is_finite():
		return false
	if not record_only and not chase_active:
		stand_at(target)
		await frames(2)
		return true
	var from: Vector2 = room.runner.feet.global_position
	if from.distance_to(target) < tolerance:
		return true
	if clean_walk(from, target):
		return await walk_feet(target, tolerance)
	var origin: Vector2 = room.second.to_local(from)
	var end: Vector2 = room.second.to_local(target)
	var shortest := INF
	var route := PackedVector2Array()
	for y: float in SAFE_LANES:
		for x_offset: float in [0.0, -28.0, 28.0, -52.0, 52.0]:
			var first: Vector2 = room.second.to_global(Vector2(origin.x + x_offset, y))
			var last: Vector2 = room.second.to_global(Vector2(end.x, y))
			if not clean_walk(from, first) or not clean_walk(first, last) or not clean_walk(last, target):
				continue
			var distance := from.distance_to(first) + first.distance_to(last) + last.distance_to(target)
			if distance < shortest:
				shortest = distance
				route = PackedVector2Array([first, last, target])
	if route.is_empty():
		print("VALVE2_WALK_BLOCKED ", origin, " to ", end)
		return false
	for point: Vector2 in route:
		if not await walk_feet(point, tolerance):
			return false
	return true


func walk_feet(point: Vector2, tolerance: float) -> bool:
	Input.action_press(&"b_sprint")
	for i in range(250):
		var foot: Vector2 = room.runner.feet.global_position
		if foot.distance_to(point) < tolerance or not hero.controls_enabled:
			break
		release_movement()
		var direction := foot.direction_to(point)
		Input.action_press(MOVE[0 if direction.x > 0.0 else 1], absf(direction.x))
		Input.action_press(MOVE[2 if direction.y > 0.0 else 3], absf(direction.y))
		await physics_frame
	release_movement()
	Input.action_release(&"b_sprint")
	var actual: Vector2 = room.runner.feet.global_position
	if actual.distance_to(point) >= tolerance:
		print("VALVE2_WALK short at ", room.second.to_local(actual), " expected ", room.second.to_local(point))
		return false
	return true


func point_aim(at: Vector2) -> void:
	if record_only:
		var cursor := InputEventMouseMotion.new()
		cursor.position = hero.get_canvas_transform() * at
		hero.get_viewport().push_input(cursor, true)
	hero.aim_at(at)


func pulse(at: Vector2, held: float) -> int:
	var gun = hero.pulse_gun
	var ready_to_shoot := func() -> bool:
		return (hero.scatter_remaining <= 0.0 and gun.state == gun.State.IDLE
				and gun.shot_cooldown_left() <= 0.0)
	assert(await until(ready_to_shoot, 95))
	assert(hero.set_attack_mode(hero.AttackMode.LASER))
	point_aim(at)
	gun.pending_direction = hero.global_position.direction_to(at)
	var resolved: Array[Dictionary] = []
	gun.wave_resolved.connect(func(kind, _at, actor, damage):
		resolved.append({"kind": kind, "actor": actor, "damage": damage}), CONNECT_ONE_SHOT)
	if record_only or chase_active or held == 0.0:
		assert(gun.request_fire(hero.global_position.direction_to(at)))
		for frame in range(roundi(held * Engine.physics_ticks_per_second)):
			if gun.state != gun.State.CHARGING:
				break
			point_aim(at)
			await physics_frame
		if gun.state == gun.State.CHARGING:
			gun.release_charge(at)
	else:
		gun.launch_wave(at, 220.0 if held > 0.0 else 100.0, held)
	assert(await until(func(): return not resolved.is_empty(), 35), "Pulse did not resolve")
	assert(resolved[0].kind == &"hit" and is_instance_valid(resolved[0].actor))
	if held == 0.0:
		assert(is_equal_approx(gun.last_shot_reach, gun.TAP_RANGE), "Use the ordinary uncharged 100-unit shot.")
	assert(await until(func(): return gun.state == gun.State.IDLE, 95))
	print("VALVE2_PULSE damage=", resolved[0].damage, " frame=", Engine.get_process_frames())
	return resolved[0].damage
