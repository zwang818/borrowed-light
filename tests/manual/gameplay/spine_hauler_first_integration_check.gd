extends SceneTree
## Runs the shipped Spine room with a disposable journey at the open service hatch.
const LEVEL := preload("res://scenes/gameplay/spine_level.tscn")
const FLOW := preload("res://scenes/gameplay/spine_flow_state.gd")
const SAVE := preload("res://scenes/gameplay/journey_save.gd")
const BOSS := preload("res://tests/manual/b_combat/spine_hauler/hauler.gd")
const CUT := preload("res://tests/manual/b_combat/spine_hauler/first_encounter.gd")
const MOVE_ACTIONS := [&"move_right", &"move_left", &"move_down", &"move_up"]

var save_path := "user://test_spine_hauler_first_%d.json" % OS.get_process_id()
var room
var hero
var resolved_armor := false
var combat_damage := 0
var finishes := 0
var sentry
var incoming_round: WeakRef
var entry_shots := 0
var combat_shots := 0


func _initialize() -> void:
	run.call_deferred()


func until(condition: Callable, frames := 450) -> bool:
	for tick in frames:
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func expect(value: bool, message: String) -> bool:
	if not value:
		printerr("SPINE_HAULER_FIRST_FAIL ", message)
		SAVE.erase(save_path)
		quit(1)
	return value


func load_room(data: Dictionary) -> bool:
	set_meta("journey_session", {"path": save_path, "data": data})
	room = LEVEL.instantiate()
	root.add_child(room)
	current_scene = room
	if not expect(await until(func(): return room.story_ready), "Spine entry did not finish"):
		return false
	hero = room.hero()
	return true


func stand(at: Vector2) -> void:
	hero.global_position = at
	hero.velocity = Vector2.ZERO


func face_sentry() -> bool:
	# Put the player on walkable floor with sight to the authored FirstSentry.
	for angle in 12:
		var at: Vector2 = sentry.global_position + Vector2.from_angle(angle * TAU / 12.0) * 94.0
		if room.map.is_walkable_point(at) and room._line_clear(at, sentry.global_position):
			stand(at)
			return true
	return expect(false, "No legal sightline to the first sentry")


func on_sentry_shot() -> void:
	var encounter = room.hauler_first
	if encounter.active and sentry.can_detect():
		if encounter.encounter.stage == CUT.Stage.ENTRY and not hero.controls_enabled:
			entry_shots += 1
		elif encounter.encounter.stage == CUT.Stage.QUIET and hero.controls_enabled:
			combat_shots += 1
	if incoming_round == null:
		var bullet: Node2D = sentry.projectile_parent.get_child(-1)
		# Keep this real shot in flight until the player reaches the trigger.
		bullet.set_physics_process(false)
		incoming_round = weakref(bullet)


func prepare_incoming_round() -> bool:
	sentry = room.get_node("SpawnPoints/SentrySpawn/Sentry")
	if not expect(sentry.global_position.is_equal_approx(room.anchor("FirstSentry")),
			"The test needs the real first sentry at its authored marker"):
		return false
	sentry.shot_fired.connect(on_sentry_shot)
	if not face_sentry():
		return false
	if not expect(await until(func(): return incoming_round != null, 120), "Sentry failed to fire before the fight"):
		return false
	var bullet = incoming_round.get_ref()
	return expect(is_instance_valid(bullet) and not bullet.spent, "Expected a live sentry round before entry")


func check_sentry_fire() -> bool:
	if not face_sentry():
		return false
	if not expect(await until(func(): return entry_shots > 0, 300),
			"The first sentry did not fire during the entrance before player control returned"):
		return false
	return expect(await until(func(): return combat_shots > 0, 500),
		"The first sentry did not fire during combat after control returned")


func enter_fight() -> bool:
	var adapter = room.hauler_first
	var target: Vector2 = adapter.arena.get_node("Bait").global_position
	for step in 220:
		if adapter.active:
			break
		var axis: Vector2 = hero.global_position.direction_to(target)
		for action in MOVE_ACTIONS:
			Input.action_release(action)
		Input.action_press(MOVE_ACTIONS[0 if axis.x > 0.0 else 1], absf(axis.x))
		Input.action_press(MOVE_ACTIONS[2 if axis.y > 0.0 else 3], absf(axis.y))
		await physics_frame
	for action in MOVE_ACTIONS:
		Input.action_release(action)
	if not expect(adapter.active, "Walking from the service checkpoint did not trigger the encounter"):
		return false
	var boss = adapter.boss
	return expect(boss.encounter.stage == CUT.Stage.ENTRY and not hero.controls_enabled
		and boss.first_fight.deck_locked, "Entry should lock the story player and close the deck seals")


func launch(at: Vector2) -> void:
	hero.aim_at(at)
	hero.pulse_gun.pending_direction = hero.global_position.direction_to(at)
	hero.pulse_gun.launch_wave(at, 220.0, 0.80)


func pulse_resolved(kind: StringName, _at: Vector2, actor: Node2D, damage: int) -> void:
	var boss = room.hauler_first.boss
	if kind == &"hit" and actor in boss.parts:
		if damage > 0:
			combat_damage += damage
		elif not boss.first_fight.broken:
			resolved_armor = true


func defeat_hauler() -> bool:
	var boss = room.hauler_first.boss
	var fight = boss.first_fight
	var arena: Node2D = room.hauler_first.arena
	var charge = boss.first_charge
	var bait := arena.to_global(Vector2(60, 0))
	if not expect(await until(func(): return boss.phase == BOSS.Phase.WATCH and hero.controls_enabled),
			"Landing did not hand control back to the story player"):
		return false
	# Isolate the encounter from the room's other enemies while exercising its real collision queries.
	hero.invulnerability_remaining = 180.0
	hero.pulse_gun.wave_resolved.connect(pulse_resolved)
	for count in range(1, 4):
		if not expect(await until(func(): return boss.parts[0].global_position.distance_to(bait) > 56.0, 120),
				"The head did not clear the bait position"):
			return false
		stand(bait)
		if not expect(await until(func(): return charge.locked and boss.phase == BOSS.Phase.WINDUP, 180),
				"Failed to lure armored charge %d" % count):
			return false
		var wall: Dictionary = fight.cast_wall(boss.dash_start, charge.finish_point + charge.axis)
		if not expect(wall.get("collider") == room.map.get_node("Covers/Valve0/Body"),
				"Armored charge must aim at Valve0 in the real map"):
			return false
		stand(arena.to_global(Vector2(60, 98)))
		if not expect(await until(func(): return charge.valve_hits == count, 150),
				"Valve0 failed to register frontal collision %d" % count):
			return false
		if count == 1:
			var armored: Node2D = boss.parts[4]
			stand(armored.global_position + arena.global_transform.y * 77.0)
			await physics_frame
			await physics_frame
			launch(armored.global_position)
			if not expect(await until(func(): return resolved_armor, 28) and not fight.broken,
					"Real player projectile did not strike the intact armor for zero damage"):
				return false
	if not expect(await until(func(): return fight.vulnerable) and fight.health == fight.combat_health,
			"Three valve impacts did not expose the combat health pool"):
		return false
	var initial_health: int = fight.health
	for shot in range(initial_health * 2):
		if fight.health <= 0:
			break
		var part: Node2D = boss.parts[3]
		var local := arena.to_local(part.global_position)
		local.y += -88.0 if local.y > 60.0 else 86.0
		stand(arena.to_global(local))
		await physics_frame
		await physics_frame
		launch(part.global_position)
		# Allow flight and the gun's normal refire interval before the next shot.
		if await until(func(): return fight.health <= 0, ceili(hero.pulse_gun.minimum_shot_interval * Engine.physics_ticks_per_second) + 2):
			break
	if not expect(fight.health == 0 and combat_damage == initial_health,
			"Resolved player pulses dealt %d/%d damage; %d HP left" % [combat_damage, initial_health, fight.health]):
		return false
	if not expect(await until(func(): return boss.encounter.stage == CUT.Stage.RETREAT)
			and fight.deck_locked and not room.state.hauler_first_cleared,
			"The deck should stay locked and the story flag unset during retreat"):
		return false
	return expect(await until(func(): return room.state.hauler_first_cleared, 1000)
		and finishes == 1 and hero.controls_enabled and not fight.deck_locked,
		"Pipe retreat did not unlock the deck exactly once")


func run() -> void:
	var state := FLOW.fresh()
	state.first_fall = true
	state.hatch_open = true
	if not await load_room({"first_level_cleared": true, "spine_flow": state}):
		return
	var beacon: Node2D = room.checkpoint_beacons[FLOW.SERVICE_CHECKPOINT]
	stand(beacon.global_position)
	if not expect(await until(func(): return beacon.activated, 10) and not room.hauler_first.active
			and SAVE.read_save(save_path).get("spine_flow", {}).get("checkpoint") == FLOW.SERVICE_CHECKPOINT,
			"Service checkpoint must save before the boss triggers"):
		return
	hero.invulnerability_remaining = 45.0
	if not await prepare_incoming_round():
		return
	stand(beacon.global_position)
	if not await enter_fight():
		return
	var bullet = incoming_round.get_ref()
	if not expect(is_instance_valid(bullet) and not bullet.spent and not bullet.is_queued_for_deletion(),
			"Starting the boss encounter removed a live sentry round"):
		return
	bullet.set_physics_process(true)
	var first_boss = room.hauler_first.boss
	if not expect(first_boss.player == hero and first_boss.terrain == room.map and hero.pulse_gun.muzzle_owner == hero,
			"The encounter must bind the formal map, player and player's gun"):
		return
	if not expect(room._save_progress(false), "Saving during the intro failed"):
		return
	var interrupted := SAVE.read_save(save_path)
	if not expect(interrupted.snapshot.room.story_runtime.get("hauler_first_active") == true,
			"An interrupted attempt must be identified in the saved snapshot"):
		return
	if not await check_sentry_fire():
		return
	hero.invulnerability_remaining = 0.0
	hero.apply_damage(hero.max_health)
	if not expect(hero.is_dead and paused and room.menus.death_at_checkpoint, "Story death menu missed the checkpoint"):
		return
	room.menus.retry_requested.emit()
	if not expect(not paused and hero.controls_enabled and not hero.is_dead and not room.hauler_first.active
			and not room.state.hauler_first_cleared and hero.global_position.distance_to(beacon.global_position) < 1.0,
			"Mid-fight retry did not restore the checkpoint and reset the encounter"):
		return
	if not await enter_fight():
		return
	var boss = room.hauler_first.boss
	boss.encounter_finished.connect(func(): finishes += 1)
	if not expect(boss.first_charge.valve_hits == 0, "Armored phase must start fresh after retry"):
		return
	if not await defeat_hauler():
		return
	var saved := SAVE.read_save(save_path)
	if not expect(saved.get("spine_flow", {}).get("hauler_first_cleared") == true,
			"Combat completion did not persist in the journey"):
		return
	var trigger: Vector2 = room.hauler_first.arena.get_node("Bait").global_position
	room.queue_free()
	await process_frame
	await process_frame
	if not await load_room(saved):
		return
	room.menus.retry_requested.emit()
	stand(trigger)
	if not expect(not await until(func(): return room.hauler_first.active, 24)
			and room.state.hauler_first_cleared and hero.controls_enabled,
			"Continuing the completed journey and retrying must keep the route clear"):
		return
	room.queue_free()
	await process_frame
	await process_frame
	if not await load_room(interrupted):
		return
	if not expect(not room.hauler_first.active and not room.state.hauler_first_cleared and hero.controls_enabled
			and hero.global_position.distance_to(room.hauler_first.retry_position()) < 1.0
			and not room.hauler_first.combat.deck_locked,
			"Continuing an interrupted attempt must restore a safe approach outside the barricades"):
		return
	room.queue_free()
	await process_frame
	SAVE.erase(save_path)
	print("SPINE_HAULER_FIRST_PASS checkpoint, walking trigger, death/retry, three Valve0 collisions, ", combat_damage,
		" real pulse damage, live round retained, ", entry_shots, " entrance and ", combat_shots,
		" combat sentry shots, pipe retreat, completed and interrupted save/reload")
	quit()
