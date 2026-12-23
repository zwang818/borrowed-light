extends "res://tests/manual/gameplay/thorax_left_rescue_integration_check.gd"
## Exercises the local F6 escort battle through the same player input and scene wiring.

const PREVIEW := "res://tests/manual/b_combat/thorax_twin/thorax_twin_escort_preview.tscn"
const FIRST_POINT := Vector2(590, 1336)
const PURSUER_LANE := Vector2(535, 1221)

var encounter
var pursuer
var blocker
var pursuer_contacts: Array[Vector2] = []
var blocker_contacts: Array[Vector2] = []
var strikes: Array[Dictionary] = []
var locked_actors: Array[Node2D] = []
var overlapping_strikes := false
var cover_trace: Array[int] = []
var cover_clips: Array[StringName] = []
var cover_checkpoint := -1
var cover_progress_frozen := true
var blocker_lock_frame := -1
var last_release_frame := -1
var attack_gap_respected := true
var shortest_attack_gap := INF


func run() -> void:
	read_capture_arguments(OS.get_cmdline_user_args())
	if not expect(capture_dir.is_empty() or (DirAccess.dir_exists_absolute(capture_dir) and DisplayServer.get_name() != "headless"),
			"Frame capture needs an existing directory and a visible renderer"):
		quit(1)
		return
	var scene := load(PREVIEW) as PackedScene
	if not expect(scene != null, "The dual-cleaner F6 scene must load"):
		quit(1)
		return
	room = scene.instantiate()
	root.add_child(room)
	current_scene = room
	var passed := await setup_escort_battle()
	if passed:
		passed = await check_pursuer_and_near_breaker()
	if passed:
		passed = await check_blocker_and_cover(true)
	if passed:
		passed = await check_preview_reset()
	if passed:
		reset_observations()
		passed = await begin_escort()
	if passed:
		passed = await check_pursuer_and_near_breaker()
	if passed:
		passed = await check_blocker_and_cover(false)
	if passed:
		passed = await check_chamber_after_lure()
	if passed:
		passed = await check_preview_reset()
	if passed:
		passed = await check_dark_overlap_and_busy_reset()
	stop_moving()
	if physics_frame.is_connected(record_cover):
		physics_frame.disconnect(record_cover)
	room.queue_free()
	await process_frame
	for i in 12:
		OS.delay_msec(10)
		await process_frame
	print("THORAX_TWIN_ESCORT_F6_", "PASS" if passed else "FAIL")
	quit(0 if passed else 1)


func setup_escort_battle() -> bool:
	if not expect(await until(func(): return room.is_entry_ready(), 1800) and use_current_thorax(),
			"The F6 scene must expose the same ready player and quest controllers"):
		return false
	encounter = room.night_encounter
	pursuer = encounter.cleaner
	blocker = encounter.blocker
	if not expect(is_instance_valid(pursuer) and is_instance_valid(blocker) and pursuer != blocker,
			"The F6 encounter must own two distinct night cleaners"):
		return false
	pursuer.attack_contact.connect(func(at: Vector2): pursuer_contacts.append(at))
	blocker.attack_contact.connect(func(at: Vector2): blocker_contacts.append(at))
	pursuer.encounter_state_changed.connect(record_strike.bind(pursuer, blocker))
	blocker.encounter_state_changed.connect(record_strike.bind(blocker, pursuer))
	blocker.escort_attack_locked.connect(func(_area): blocker_lock_frame = Engine.get_physics_frames())
	encounter.escort_attack_locked.connect(record_attack_lock)
	encounter.escort_attack_released.connect(func(_actor: Node2D): last_release_frame = Engine.get_physics_frames())
	physics_frame.connect(record_cover)
	return await begin_escort()


func reset_observations() -> void:
	pursuer_contacts.clear()
	blocker_contacts.clear()
	strikes.clear()
	locked_actors.clear()
	overlapping_strikes = false
	cover_trace.clear()
	cover_clips.clear()
	cover_checkpoint = -1
	cover_progress_frozen = true
	blocker_lock_frame = -1
	last_release_frame = -1
	attack_gap_respected = true
	shortest_attack_gap = INF


func begin_escort() -> bool:
	if not expect(rescue.phase == phase.UNCOVER and await until(func(): return blocker.get_encounter_state() == &"stalk", 90),
			"The corner cleaner must patrol before rescue"):
		return false
	return await check_wake_and_dialogue()


func record_strike(state: StringName, actor: Node2D, other: Node2D) -> void:
	if state == &"strike":
		strikes.append({"actor": actor, "frame": Engine.get_physics_frames()})
		overlapping_strikes = overlapping_strikes or other.get_encounter_state() == &"strike"


func record_attack_lock(actor: Node2D) -> void:
	locked_actors.append(actor)
	if last_release_frame >= 0:
		var elapsed := float(Engine.get_physics_frames() - last_release_frame) / Engine.physics_ticks_per_second
		shortest_attack_gap = minf(shortest_attack_gap, elapsed)
		attack_gap_respected = attack_gap_respected and elapsed + 0.0001 >= 0.55


func record_cover() -> void:
	if not is_instance_valid(rescue) or rescue.phase != phase.ESCORT:
		return
	var state: int = rescue.escort_cover_state
	if cover_trace.is_empty() or cover_trace[-1] != state:
		cover_trace.append(state)
		if state == rescue.CoverState.HOLD:
			print("THORAX_ESCORT_COVER_HOLD foot=", rescue.twin.global_position,
				" frame=", Engine.get_physics_frames())
	if state == rescue.CoverState.NONE:
		cover_checkpoint = -1
		return
	var checkpoint: int = rescue.snapshot().escort_checkpoint
	if cover_checkpoint == -1:
		cover_checkpoint = checkpoint
	cover_progress_frozen = cover_progress_frozen and cover_checkpoint == checkpoint
	var sprite: AnimatedSprite2D = rescue.twin.get_node("AnimatedSprite2D")
	if not cover_clips.has(sprite.animation):
		cover_clips.append(sprite.animation)


func check_pursuer_and_near_breaker() -> bool:
	var health: int = player.health
	# A moving patrol may intercept the approach. Sample paralysis on the
	# actual contact tick, even if the first hit precedes the second waypoint.
	pursuer_contacts.clear()
	blocker_contacts.clear()
	for waypoint: Vector2 in [FIRST_POINT, PURSUER_LANE]:
		var goal: Vector2 = room.map.to_global(waypoint)
		for tick in 165:
			if player.global_position.distance_to(goal) <= 13.0 or not pursuer_contacts.is_empty():
				break
			set_move(player.global_position.direction_to(goal))
			await physics_frame
		stop_moving()
		if not pursuer_contacts.is_empty():
			break
	if not expect(await until(func(): return not pursuer_contacts.is_empty(), 390),
			"Standing in the dark pursuer's locked sweep must produce a real contact"):
		return false
	if not expect(pursuer_contacts.size() == 1 and blocker_contacts.is_empty() and player.is_paralyzed()
			and player.health == health - 1 and player.has_node("ParalysisSparks"),
			"The normal pursuer sweep takes one heart and starts paralysis"):
		return false
	var position := player.global_position
	set_move(Vector2.LEFT)
	await ticks(16)
	if not expect(position.is_equal_approx(player.global_position), "The 0.30s paralysis must briefly suppress held movement"):
		stop_moving()
		return false
	await ticks(5)
	stop_moving()
	if not expect(player.global_position.distance_to(position) > 0.5 and not player.is_paralyzed(),
			"Held movement must resume after the existing paralysis interval"):
		return false
	if not await pull_near_escort_breaker():
		return false
	return expect(await until(func(): return pursuer.get_encounter_state() == &"waiting", 200),
		"The near breaker must drive the existing pursuer into its own pipe")


func check_blocker_and_cover(use_far_light: bool) -> bool:
	if not await lead_to_corner_cover():
		return false
	if not expect(await until(corner_cover_reached, 320),
			"The active blocker must cause the twin to crouch at the authored corner cover, not in its strike"):
		print("THORAX_CORNER_DIAGNOSTIC player=", player.global_position, " twin=", rescue.twin.global_position,
			" objective=", rescue.get_objective_position(), " cover=", rescue.escort_cover_state,
			" cover_target=", rescue._cover_target, " route=", rescue.snapshot().escort_checkpoint, " lead=", rescue._lead_index,
			" blocker=", blocker.global_position, " state=", blocker.get_encounter_state(), " trace=", cover_trace,
			" near_lit=", room.lighting.is_switch_on(room.map.get_node("Markers/LeftNearSwitch").object_id))
		return false
	if not expect(cover_trace.has(rescue.CoverState.APPROACH), "The twin must walk to the corner cover before crouching"):
		return false
	if use_far_light and not await capture("escort_cover"):
		return false
	if not await check_corner_sweep(use_far_light):
		return false
	if use_far_light:
		if not await walk_to_far_breaker():
			return false
		if not expect(await until(func(): return blocker.get_encounter_state() == &"waiting", 255),
				"The far breaker must drive the corner cleaner into its distinct pipe"):
			return false
	else:
		if not expect(await until(func(): return not blocker.is_holding_escort_corner(), 145),
				"Luring an empty swipe must make the corner cleaner yield without the far breaker"):
			return false
	if not expect(await walk_local(ESCORT_JOIN), "Return from the side route to collect the twin from cover"):
		return false
	if not expect(await until(func(): return rescue.escort_cover_state == rescue.CoverState.NONE, 260)
			and cover_progress_frozen and cover_trace.has(rescue.CoverState.EXIT)
			and cover_trace.has(rescue.CoverState.RETURN)
			and cover_clips.has(&"cover_enter") and cover_clips.has(&"cover_hold") and cover_clips.has(&"cover_exit"),
			"Cover must play enter, hold and exit, then reconnect without promoting the safe route checkpoint"):
		return false
	for leg in 24:
		if rescue.phase == phase.MEET_AT_CHAMBER:
			break
		if not expect(await walk_near(rescue.get_objective_position(), 17.0), "Lead the twin along the recovered route"):
			return false
		await ticks(35)
	print("THORAX_ESCORT_COVER_TRACE far_light=", use_far_light, " states=", cover_trace,
		" clips=", cover_clips, " strike_count=", strikes.size())
	return expect(rescue.phase == phase.MEET_AT_CHAMBER,
		"After the safer crossing, the twin must reach the original chamber without skipping the escort")


func check_corner_sweep(stand_in_strike: bool) -> bool:
	var aimed_at_player := func():
		return blocker_lock_frame >= 0 and blocker.get_escort_frame() == 3 and within_cleaner_telegraph(blocker)
	if not expect(await until(aimed_at_player, 290),
			"The corner defender must lock a real telegraph under the player's feet while the near breaker is lit"):
		return false
	if not expect(pursuer.get_encounter_state() == &"waiting", "Only the corner cleaner remains active under the near light"):
		return false
	var before := blocker_contacts.size()
	var health: int = player.health
	if stand_in_strike:
		if not expect(await until(func(): return blocker_contacts.size() > before, 85)
				and player.is_paralyzed() and player.health == health - 1,
				"Standing in the corner sweep takes one heart and starts paralysis"):
			return false
	else:
		if not expect(await walk_local(ESCORT_CORNER_EVADE, 8.0) and not within_cleaner_telegraph(blocker),
				"Sidestep from inside to outside the corner telegraph using ordinary movement"):
			return false
	if not expect(await until(func(): return blocker.escort_arc_remaining() > 0.0, 80) and blocker.get_escort_frame() == 5,
			"The residual floor arc must start on the authored sweep frame"):
		return false
	var arc: float = blocker.escort_arc_remaining()
	if not expect(arc >= 0.76 and arc <= 0.801, "The authored floor arc starts with 0.80 seconds of coverage"):
		return false
	var first_arc_tick := Engine.get_physics_frames()
	if not stand_in_strike and not await capture("blocker_arc"):
		return false
	if not expect(await until(func(): return blocker.escort_arc_remaining() <= 0.0, 58), "The residual floor arc must expire"):
		return false
	var arc_ticks := Engine.get_physics_frames() - first_arc_tick
	print("THORAX_ESCORT_BLOCKER_ARC ticks=", arc_ticks, " start_remaining=", arc, " dodge=", not stand_in_strike)
	return expect(arc_ticks >= 45 and arc_ticks <= 49 and blocker_contacts.size() == before + int(stand_in_strike)
		and not overlapping_strikes and attack_gap_respected,
		"The sweep and floor arc share one contact budget, and both cleaners preserve attack spacing")


func check_chamber_after_lure() -> bool:
	var far = room.map.get_node("Markers/LeftFarSwitch")
	var chamber = room.map.get_node("Art/LeftIsolationChamber")
	if not expect(not room.lighting.is_switch_on(far.object_id), "The alternate route must leave the far breaker unused"):
		return false
	if not await advance_to(phase.FAREWELL, "open the original farewell after the unlit crossing"):
		return false
	for page in 8:
		if not rescue.is_dialogue_open():
			break
		await press(&"dialogue_next")
	if not expect(await until(func(): return rescue.phase == phase.SEAL, 310), "The twin must take the original route into the chamber"):
		return false
	return expect(await advance_to(phase.TAKE_BRIDGE, "seal the chamber by hand after the alternate escort")
		and chamber.is_door_closed() and rescue.core_extinguished, "The unlit alternate escort must reach the same sealed outcome")


func check_dark_overlap_and_busy_reset() -> bool:
	# This separate fixture resumes the safe corner checkpoint to exercise contention in darkness.
	reset_observations()
	rescue.restore_snapshot({"phase": "ESCORT", "escort_checkpoint": 4})
	player.global_position = room.map.to_global(Vector2(538, 1123))
	player.velocity = Vector2.ZERO
	if not expect(await until(func(): return pursuer.get_encounter_state() == &"stalk", 150),
			"Wake the pursuer from a legal dark-lane approach"):
		return false
	if not expect(await walk_local(Vector2(531, 953), 12.0), "Enter the real overlap between the two dark cleaner ranges"):
		return false
	var both_locked := func(): return locked_actors.has(pursuer) and locked_actors.has(blocker)
	if not expect(await until(both_locked, 660) and is_finite(shortest_attack_gap)
			and not overlapping_strikes and attack_gap_respected,
		"Both dark cleaners must acquire the shared strike turn with at least 0.55 seconds between attacks"):
		return false
	var busy := func(): return blocker.escort_arc_remaining() > 0.0 and rescue.escort_cover_state == rescue.CoverState.HOLD
	if not expect(await until(busy, 600), "Observe an active floor arc and a waiting cover pose before resetting"):
		return false
	if not expect(await check_preview_reset() and encounter.attack_owner == null
			and pursuer.escort_threat_areas().is_empty() and blocker.escort_threat_areas().is_empty(),
			"Reset while cover and the floor arc are active must drop both threats and the strike owner"):
		return false
	print("THORAX_ESCORT_DARK_OVERLAP_RESET_PASS owners=", locked_actors.map(func(actor): return actor.name),
		" shortest_gap=", shortest_attack_gap)
	return true


func check_preview_reset() -> bool:
	await choice(KEY_P)
	return expect(rescue.phase == phase.UNCOVER and rescue.escort_cover_state == rescue.CoverState.NONE
		and pursuer.get_encounter_state() == &"stalk" and pursuer.hunt.mode == &"patrol"
		and blocker.get_encounter_state() == &"stalk" and blocker.hunt.mode == &"patrol"
		and player.health == player.max_health and not player.is_dead and not player.is_paralyzed() and room.lighting.lit_switch_ids().is_empty(),
		"F6 P reset must clear both attacks, cover, paralysis and light clocks without touching a journey save")
