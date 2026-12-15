extends "second_barrage_check.gd"

# Foot and aim offsets from the first armor collider in deck coordinates.
const BODY_SHOTS := [
	[1, Vector2(-88.0, 92.0), Vector2(0.0, -205.0)],
	[2, Vector2(-123.0, 76.0), Vector2(0.0, -120.0)],
	[3, Vector2(-57.0, 0.0), Vector2(0.0, 135.0)],
	[4, Vector2(-57.0, 0.0), Vector2(0.0, 47.0)],
]


func run() -> void:
	create_timer(70.0, true, false, true).timeout.connect(func(): quit(1))
	chase_active = true
	assert(await open_barrage_room())
	key(KEY_F9)
	assert(await until(func(): return room.stage == room.Stage.COMBAT, 60))
	await frames(3)
	assert(await check_valve_cover())
	assert(await arrange_final_dock())
	for fixture in BODY_SHOTS:
		var contacts: int = fixture[0]
		assert(await check_body_shot(fixture[1], fixture[2], contacts, mini(contacts, 3)))
	barrage.health = CHASE_BODY_MAX
	assert(await check_body_shot(Vector2(-57.0, 0.0), Vector2(0.0, 25.0), 5, 3, true))
	assert(check_duplicate_fragment())
	barrage.health = 22
	assert(await check_body_shot(Vector2(-57.0, 0.0), Vector2.ZERO, 5, 2))
	assert(barrage.health == 20 and not barrage.has_live_core() and not room.exit_door.is_open)
	assert(await check_copper())
	print("BARRAGE_SCATTER_DAMAGE_PASS")
	await finish_room()
	quit()


func check_valve_cover() -> bool:
	var valve: CollisionPolygon2D = room.chase_valves[0]
	var center: Vector2 = room.second.to_local(room._valve_center(valve))
	var dock: Vector2 = room.barrage_position.position
	dock.x = center.x + 83.0
	mount_at(dock)
	await frames(3)
	var target: Area2D = barrage._targets[0]
	var feet: Vector2 = room.second.to_global(center + Vector2(-68.0, 0.0))
	assert(room.combat.body_fits(feet, room.combat.player_radius) and room.cover_is_live(valve))
	stand_at(feet)
	var before: int = barrage.health
	var valve_hp: int = room.chase_valve_health(0)
	var result := await fire_chase_scatter(target.global_position)
	var full_distance: Vector2 = result.origin + result.axis * SPLIT_SHOT.SPLIT_DISTANCE
	var wall: Dictionary = room.combat.cast_wall(result.origin, full_distance)
	assert(wall.get("collider") == valve.get_parent())
	var mask := PhysicsRayQueryParameters2D.create(result.origin, full_distance, 5, [wall.rid])
	mask.collide_with_areas = true
	mask.hit_from_inside = true
	var without_cover: Dictionary = room.get_world_2d().direct_space_state.intersect_ray(mask)
	assert(without_cover.get("collider") == target)
	assert(result.shell == &"wall" and result.shell_at.distance_to(wall.position) < 1.0)
	assert(result.fragments.is_empty() and barrage.health == before and room.chase_valve_health(0) == valve_hp)
	print("BARRAGE_SCATTER_VALVE_COVER_PASS range=", Vector2(result.origin).distance_to(without_cover.position))
	return true


func arrange_final_dock() -> bool:
	key(KEY_P)
	await frames(3)
	assert(room.stage == room.Stage.COMBAT and barrage.health == CHASE_BODY_MAX)
	# Stage the finished advance so the projectile test starts at the real final dock.
	for valve: CollisionPolygon2D in room.chase_valves:
		valve.disabled = true
		valve.get_parent().collision_layer = 0
	barrage.chase_segment = room.chase_valves.size()
	mount_at(chase_expected_stops[-1])
	await frames(3)
	return true


func mount_at(dock: Vector2) -> void:
	var travel: float = absf(room.barrage_position.position.x - dock.x)
	room.present_barrage_advance(dock, room.barrage_art.advance_end_time(travel), travel)
	room.barrage_art.end_advance()
	barrage._set_targets_live(true)
	barrage._rest(30.0)


func check_body_shot(foot_offset: Vector2, aim_offset: Vector2, contacts: int, damage: int, cross_bank := false) -> bool:
	var reference: Vector2 = room.second.to_local(barrage._targets[0].global_position)
	var feet: Vector2 = room.second.to_global(reference + foot_offset)
	assert(room.combat.body_fits(feet, room.combat.player_radius))
	stand_at(feet)
	hero.pressure = room.starting_pressure
	await frames(1)
	var before: int = barrage.health
	var result := await fire_chase_scatter(room.second.to_global(reference + aim_offset))
	var hits := scatter_bank_contacts(result, false)
	assert(hits.size() == contacts, "Expected %d physical body contacts, got %d" % [contacts, hits.size()])
	assert(barrage.health == before - damage, "Expected %d body damage, got %d" % [damage, before - barrage.health])
	var banks := {}
	for hit: Dictionary in hits:
		banks[hit.actor.bank] = true
	assert(not cross_bank or banks.size() >= 2, "Several cannon banks must share the one-shot limit.")
	print("BARRAGE_SCATTER_BODY_PASS contacts=", hits.size(), " damage=", damage, " banks=", banks.keys(),
		" hp=", before, " -> ", barrage.health)
	return true


func check_copper() -> bool:
	barrage._complete_chase_primary()
	assert(await until(func(): return barrage.has_live_core(), 40))
	await frames(1)
	var at := chase_copper_at()
	var feet: Vector2 = at - room.second.global_transform.x.normalized() * 57.0
	assert(room.combat.body_fits(feet, room.combat.player_radius))
	stand_at(feet)
	hero.pressure = room.starting_pressure
	await frames(1)
	assert(barrage.chase_core_health == CHASE_CORE_HEALTH)
	var result := await fire_chase_scatter(at)
	var hits := scatter_bank_contacts(result, true)
	assert(hits.size() >= 2, "Several distinct real pellets must touch the open copper.")
	assert(barrage.chase_core_health == CHASE_CORE_HEALTH - 1 and barrage.health == 20)
	assert(barrage.has_live_core() and not room.exit_door.is_open)
	print("BARRAGE_SCATTER_COPPER_PASS contacts=", hits.size(), " damage=1")
	# A pellet finishing the copper changes the pattern before the next pellet resolves.
	var core: Area2D = barrage._targets[barrage.active_core * 2 + 1]
	var body: Area2D = barrage._targets[0]
	core.receive_scatter_fragment(1, -701, 0, at, Vector2.LEFT)
	assert(barrage.pattern == &"lock" and not barrage.has_live_core())
	body.receive_scatter_fragment(1, -701, 1, body.global_position, Vector2.LEFT)
	assert(barrage.health == 20, "Finishing a copper core must not spill scatter damage into the next form.")
	body.receive_scatter_fragment(1, -702, 0, body.global_position, Vector2.LEFT)
	assert(barrage.health == 19, "The next burst can hit the new form.")
	print("BARRAGE_SCATTER_FORM_BOUNDARY_PASS")
	return true


func check_duplicate_fragment() -> bool:
	var before: int = barrage.health
	var first: Area2D = barrage._targets[0]
	var second: Area2D = barrage._targets[2]
	first.receive_scatter_fragment(1, -700, 0, first.global_position, Vector2.LEFT)
	second.receive_scatter_fragment(1, -700, 0, second.global_position, Vector2.LEFT)
	assert(barrage.health == before - 1, "The same fragment cannot spend two pips on overlapping target areas.")
	second.receive_scatter_fragment(1, -700, 1, second.global_position, Vector2.LEFT)
	assert(barrage.health == before - 2, "A separate fragment of that burst still spends its own pip.")
	print("BARRAGE_SCATTER_FRAGMENT_DEDUP_PASS")
	return true
