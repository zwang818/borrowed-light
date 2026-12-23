extends SceneTree
## Runs the shipped Spine room with a disposable journey at the open service hatch.
const LEVEL := preload("res://scenes/gameplay/spine_level.tscn")
const FLOW := preload("res://scenes/gameplay/spine_flow_state.gd")
const SAVE := preload("res://scenes/gameplay/journey_save.gd")
const BOSS := preload("res://tests/manual/b_combat/spine_hauler/hauler.gd")
const CUT := preload("res://tests/manual/b_combat/spine_hauler/first_encounter.gd")
const MOVE_ACTIONS := [&"move_right", &"move_left", &"move_down", &"move_up"]
const ARMOR_PLATES := 3
const EXPOSED_HP := 10
const VALVE_BAIT := Vector2(60, 0)
const VALVE_DODGE := Vector2(60, 98)
const WALL_BAIT := Vector2(166, -78)
const WALL_DODGE := Vector2(240, 9)

var save_path := "user://test_spine_hauler_first_%d.json" % OS.get_process_id()
var room
var hero
var resolved_armor := false
var combat_damage := 0
var finishes := 0
var armor_contacts: Array[StringName] = []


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


func verify_no_first_sentry() -> bool:
	var marker_at: Vector2 = room.anchor("FirstSentry")
	for unit in room.enemies:
		if String(unit.entity_id) == "p2_sentry_01" or unit.global_position.distance_to(marker_at) < 48.0:
			return expect(false, "FirstSentry should be removed from the Hauler first-encounter area: %s" % unit.entity_id)
	return expect(room.get_node("SpawnPoints/SentrySpawn/Sentry").entity_id == &"p2_protocol_gate_sentry",
		"The base sentry node should be repurposed for the protocol gate sentry")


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
		and boss.first_fight.deck_locked and not adapter.health_hud.visible,
		"Entry should close the deck seals and keep the Boss HUD hidden until the fight starts")


func armor_hud(remaining: int) -> bool:
	var adapter = room.hauler_first
	return adapter.health_hud.visible and adapter.health_hud.armor_remaining == remaining \
		and adapter.health_hud.tactical_prompt == (room.RADIO.LURE if remaining > 0 else room.RADIO.EXPOSED) \
		and room._current_goal() == ("引导回流清运机撞向墙壁" if remaining > 0 else "击退回流清运机") \
		and not adapter.combat.health_bar.visible


func body_hud(health: int) -> bool:
	var adapter = room.hauler_first
	return adapter.health_hud.visible and adapter.health_hud.armor_remaining == -1 \
		and room._current_goal() == "击退回流清运机" \
		and adapter.health_hud.health == health and adapter.health_hud.tactical_prompt == room.RADIO.EXPOSED \
		and not adapter.combat.health_bar.visible


func shoot_pulse(target: Node2D) -> bool:
	var gun = hero.pulse_gun
	if not expect(hero.controls_enabled and hero.can_fire_pulse() and gun.directional_enabled and await until(func():
		return gun.state == gun.State.IDLE and gun.shot_cooldown_left() <= 0.0, 60),
		"The story player's directional pulse did not become ready"):
		return false
	var at := target.global_position
	hero.aim_at(at)
	if not expect(gun.request_fire(hero.global_position.direction_to(at)), "The story gun rejected its fire press"):
		return false
	await physics_frame
	# A world aim point on release keeps the headless test independent of the mouse cursor.
	gun.release_charge(target.global_position)
	return true


func pulse_resolved(kind: StringName, _at: Vector2, actor: Node2D, damage: int) -> void:
	var boss = room.hauler_first.boss
	if kind == &"hit" and boss.parts.any(func(part): return part == actor):
		if damage > 0:
			combat_damage += damage
		elif not boss.first_fight.broken:
			resolved_armor = true


func armor_impact(bait_at: Vector2, dodge_at: Vector2, kind: StringName) -> bool:
	var adapter = room.hauler_first
	var boss = adapter.boss
	var hud = adapter.health_hud
	var fight = boss.first_fight
	var arena: Node2D = adapter.arena
	var charge = boss.first_charge
	var bait := arena.to_global(bait_at)
	var expected: int = charge.armor_hits + 1
	if not expect(await until(func():
		return not charge.locked and boss.parts[0].global_position.distance_to(bait) > 56.0, 180),
		"The head did not clear the %s bait position" % kind):
		return false
	stand(bait)
	if not expect(await until(func(): return charge.locked and boss.phase == BOSS.Phase.WINDUP, 180),
		"Failed to lure armored charge %d toward %s" % [expected, kind]):
		return false
	if not expect(hud.tactical_prompt == room.RADIO.LURE
			and hero.controls_enabled and boss.is_physics_processing() and not paused,
			"Locking a charge must not flash a dodge warning"):
		return false
	var face: Dictionary = charge.forecast_face.duplicate()
	var surface: CollisionObject2D = face.get("collider")
	var correct_surface: bool = false
	if is_instance_valid(surface):
		correct_surface = (surface == room.map.get_node("Covers/Valve0/Body") if kind == &"valve_front"
			else room.map.get_node("Boundaries").is_ancestor_of(surface))
	if not expect(face.get("kind", &"") == kind and correct_surface,
		"Charge from %s warning targeted %s instead of %s" % [arena.to_local(boss.dash_start), face, kind]):
		return false
	var impacts: Array[StringName] = []
	var on_impact := func(cue: StringName, at: Vector2):
		if cue in [&"armor/impact_wall", &"armor/impact_valve"]:
			impacts.append(cue)
			expect(charge.armor_hits == expected and charge.impact_point.is_equal_approx(at)
					and adapter._shake_left > 0.0, "Impact feedback must coincide with armor loss")
	fight.audio.cue_played.connect(on_impact)
	stand(arena.to_global(dodge_at))
	if not expect(await until(func(): return charge.armor_hits >= expected, 150),
		"%s failed to count impact %d" % [kind, expected]):
		return false
	if not expect(charge.armor_hits == expected and charge.armor_remaining() == ARMOR_PLATES - expected
		and charge.last_terminal == kind and charge.heavy_impact
		and charge.impact_point.distance_to(Vector2(face.position)) < boss.parts[0].radius,
		"%s must remove exactly one plate at the actual contact point" % kind):
		return false
	if not expect(await until(func(): return armor_hud(ARMOR_PLATES - expected), 12) and not fight.vulnerable,
			"The HUD must remove one armor plate and hold the armor track through the break animation"):
		return false
	fight.audio.cue_played.disconnect(on_impact)
	var expected_cue := &"armor/impact_valve" if kind == &"valve_front" else &"armor/impact_wall"
	if not expect(impacts == [expected_cue], "One matching heavy impact per lost plate"):
		return false
	armor_contacts.append(kind)
	print("SPINE_HAULER_ARMOR_IMPACT ", kind, " count=", expected, " remaining=", charge.armor_remaining(),
		" point=", charge.impact_point)
	return expect(expected == ARMOR_PLATES or (fight.state == fight.Step.ARMORED and not fight.vulnerable),
		"Armor exposed HP before all three valid contacts")


func verify_armored_pulse() -> bool:
	var boss = room.hauler_first.boss
	var arena: Node2D = room.hauler_first.arena
	var armored: Node2D = boss.parts[4]
	stand(armored.global_position + arena.global_transform.y * 77.0)
	await physics_frame
	await physics_frame
	if not await shoot_pulse(armored):
		return false
	return expect(await until(func(): return resolved_armor, 28) and not boss.first_fight.broken and armor_hud(2),
		"Real player projectile did not strike the intact armor for zero damage")


func defeat_hauler() -> bool:
	var boss = room.hauler_first.boss
	var fight = boss.first_fight
	var arena: Node2D = room.hauler_first.arena
	if not expect(await until(func(): return hero.controls_enabled and armor_hud(ARMOR_PLATES), 600),
			"Landing did not return player control with the Boss HUD ready"):
		return false
	# Isolate the encounter from the room's other enemies while exercising its real collision queries.
	hero.invulnerability_remaining = 180.0
	if not await armor_impact(WALL_BAIT, WALL_DODGE, &"wall_front"):
		return false
	for _hit in 2:
		if not await armor_impact(VALVE_BAIT, VALVE_DODGE, &"valve_front"):
			return false
	if not expect(await until(func(): return fight.vulnerable and body_hud(EXPOSED_HP))
			and fight.health == EXPOSED_HP and fight.combat_health == EXPOSED_HP,
			"Three mixed impacts did not expose exactly 10 HP"):
		return false
	for _shot in range(EXPOSED_HP * 2):
		if fight.health <= 0:
			break
		var part: Node2D = boss.parts[3]
		var local := arena.to_local(part.global_position)
		local.y += -88.0 if local.y > 60.0 else 86.0
		stand(arena.to_global(local))
		await physics_frame
		await physics_frame
		var before: int = fight.health
		if not await shoot_pulse(part):
			return false
		# Allow flight and the gun's normal refire interval before the next shot.
		if await until(func(): return fight.health <= 0, ceili(hero.pulse_gun.minimum_shot_interval * Engine.physics_ticks_per_second) + 2):
			break
		if fight.health < before and not expect(await until(func(): return body_hud(fight.health), 8),
				"The exposed HUD must reflect real pulse damage"):
			return false
	if not expect(fight.health == 0 and combat_damage == EXPOSED_HP,
			"Resolved player pulses dealt %d/%d damage; %d HP left" % [combat_damage, EXPOSED_HP, fight.health]):
		return false
	if not expect(await until(func(): return boss.encounter.stage == CUT.Stage.RETREAT)
			and fight.deck_locked and not room.state.hauler_first_cleared and not room.hauler_first.health_hud.visible,
			"The deck should stay locked and the story flag unset during retreat"):
		return false
	if not expect(await until(func(): return room.transmission.visible and room.transmission._message == "跑掉了……还会再回来吗？", 12),
			"The retreat shows Xiaoyi's reaction"):
		return false
	return expect(await until(func(): return room.state.hauler_first_cleared, 1000)
		and finishes == 1 and hero.controls_enabled and not fight.deck_locked,
		"Pipe retreat did not unlock the deck exactly once")


func retry_at_service(beacon: Node2D) -> bool:
	hero.invulnerability_remaining = 0.0
	hero.apply_damage(hero.max_health)
	if not expect(hero.is_dead and paused and room.menus.death_at_checkpoint, "Story death menu missed the checkpoint"):
		return false
	room.menus.retry_requested.emit()
	return expect(not paused and hero.controls_enabled and not hero.is_dead and not room.hauler_first.active
		and not room.state.hauler_first_cleared and hero.global_position.distance_to(beacon.global_position) < 1.0,
		"Mid-fight retry did not restore the checkpoint and reset the encounter")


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
	if not verify_no_first_sentry():
		return
	hero.invulnerability_remaining = 45.0
	stand(beacon.global_position)
	if not await enter_fight():
		return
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
	hero.pulse_gun.wave_resolved.connect(pulse_resolved)
	var adapter = room.hauler_first
	var hud = adapter.health_hud
	if not expect(await until(func(): return (room.transmission.visible and room.transmission._name == "神明"
			and room.transmission._message == room.RADIO.OPENING.trim_prefix("神明：")), 450)
			and not room.boss_intro.visible and not room.status_notice.visible,
			"The warning must play during the climb, before the first charge"):
		return
	if not expect(await until(func(): return armor_hud(ARMOR_PLATES), 450)
			and hud.tactical_prompt == room.RADIO.LURE and hero.controls_enabled
			and first_boss.is_physics_processing() and not paused and not room.status_notice.visible and not room.transmission.visible,
			"The armor meter replaces the opening transmission on landing"):
		return
	var start: Vector2 = hero.global_position
	Input.action_press(&"move_left")
	var moved := await until(func(): return hero.global_position.distance_to(start) > 2.0, 8)
	Input.action_release(&"move_left")
	if not expect(moved and hud.tactical_prompt == room.RADIO.LURE and hero.controls_enabled and not room.transmission.visible,
			"Only the armor objective remains while the player moves"):
		return
	hero.invulnerability_remaining = 180.0
	if not await armor_impact(VALVE_BAIT, VALVE_DODGE, &"valve_front"):
		return
	if not expect(await until(func(): return armor_hud(ARMOR_PLATES - 1), 10)
			and adapter.status_text().is_empty(), "The armor HUD should show two plates after the first impact"):
		return
	if not await verify_armored_pulse():
		return
	if not expect(first_boss.first_charge.armor_remaining() == 2 and first_boss.first_fight.combat_health == EXPOSED_HP
		and room._save_progress(false), "The interrupted fixture needs one valid hit and a live checkpoint save"):
		return
	interrupted = SAVE.read_save(save_path)
	if not retry_at_service(beacon) or not await enter_fight():
		return
	var boss = room.hauler_first.boss
	boss.encounter_finished.connect(func(): finishes += 1)
	if not expect(boss.first_charge.armor_hits == 0 and boss.first_charge.armor_remaining() == ARMOR_PLATES
		and boss.first_fight.combat_health == EXPOSED_HP and not boss.first_fight.vulnerable,
		"Retry must restore three plates with a fresh 10 HP exposed pool"):
		return
	armor_contacts.clear()
	print("SPINE_HAULER_FIRST_RETRY_PASS armor=", boss.first_charge.armor_remaining(),
		" exposed_cap=", boss.first_fight.combat_health)
	if not await defeat_hauler():
		return
	if not expect(room._current_goal() == "继续探索脊柱区域", "Retreat should restore the exploration objective"):
		return
	var saved := SAVE.read_save(save_path)
	if not expect(saved.get("spine_flow", {}).get("hauler_first_cleared") == true,
			"Combat completion did not persist in the journey"):
		return
	await create_timer(5.3).timeout
	if not expect(not room.transmission.visible and room.sprint_hint_delay < 0.0, "Standing still must not start the sprint hint"):
		return
	Input.action_press(&"move_right")
	var started := await until(func(): return room.sprint_hint_delay > 0.0, 15)
	Input.action_release(&"move_right")
	await create_timer(4.8).timeout
	if not expect(started and not room.transmission.visible, "The hint waits five seconds after movement"):
		return
	await create_timer(0.4).timeout
	if not expect(room.transmission.visible and room.transmission._name == "小一"
			and room.transmission._message == "这条路好长，可以按住[Shift]跑起来。", "The sprint hint follows the first movement"):
		print(room.transmission._message)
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
			and not room.hauler_first.combat.deck_locked
			and room.hauler_first.boss.first_charge.armor_remaining() == ARMOR_PLATES
			and room.hauler_first.combat.combat_health == EXPOSED_HP,
			"Continuing an interrupted attempt must restore a safe approach outside the barricades"):
		return
	room.queue_free()
	await process_frame
	SAVE.erase(save_path)
	print("SPINE_HAULER_FIRST_PASS checkpoint, no first sentry, walking trigger, death/retry, contacts ", armor_contacts, ", ", combat_damage,
		" real pulse damage, pipe retreat, completed and interrupted save/reload")
	quit()
