extends "second_suction_check.gd"


func run() -> void:
	create_timer(30.0, true, false, true).timeout.connect(func(): quit(1))
	assert(await open_room())
	assert(room.scatter_stations.size() == 2)
	var refill_ticks := roundi(1.25 * Engine.physics_ticks_per_second)
	assert(is_equal_approx(room.REFILL_CHARGING.get_length(), 1.25))
	for i in room.scatter_stations.size():
		check_cover(room.scatter_stations[i], room.covers[i + 2])
	print("SCATTER_STATIONS_COVER_PASS")

	hero.pressure = 0
	var refills: Array[int] = []
	hero.pressure_changed.connect(func(value: int): refills.append(value))
	stand_on(room.scatter_stations[0].global_position)
	await frames(2)
	assert(room._refill_sound.playing and room._refill_sound.stream == room.REFILL_CHARGING)
	await frames(28)
	assert(hero.pressure == 0 and room._refill_elapsed > 0.4)
	stand_on(room.scatter_stations[0].to_global(Vector2(-32, 0)))
	await frames(2)
	assert(room._refill_elapsed == 0.0)
	assert(not room._refill_sound.playing and room._refill_sound.stream == room.REFILL_CHARGING)
	stand_on(room.scatter_stations[0].global_position)
	await frames(refill_ticks - 1)
	assert(hero.pressure == 0, "Returning to a station starts its timer over")
	await frames(1)
	assert(hero.pressure == room.starting_pressure, "The refill completes after 1.25 seconds")
	assert(room._refill_sound.playing and room._refill_sound.stream == room.REFILL_COMPLETE)
	assert(refills == [room.starting_pressure])
	await frames(100)
	assert(refills.size() == 1, "A full tank does not trigger another refill")

	hero.aim_at(hero.global_position - room.second.global_transform.x * 140.0)
	assert(hero.set_attack_mode(hero.AttackMode.SCATTER))
	assert(hero.fire_scatter(-room.second.global_transform.x))
	assert(hero.pressure == room.starting_pressure - 1)

	room._restart_at(room.Stage.COMBAT)
	hero.pressure = 0
	stand_on(room.scatter_stations[1].global_position)
	await frames(48)
	assert(hero.pressure == 0 and room._refilling_station == room.scatter_stations[1])
	assert(await until(func(): return hero.pressure == room.starting_pressure, refill_ticks - 48 + 2))
	assert(refills == [room.starting_pressure, room.starting_pressure - 1, room.starting_pressure])
	print("SCATTER_STATIONS_REFILL_PASS")

	hero.pressure = 0
	await frames(24)
	assert(room._refill_elapsed > 0.0)
	hero.invulnerability_remaining = 0.0
	hero.apply_damage(hero.max_health)
	assert(hero.is_dead and room._refill_elapsed == 0.0 and room._refilling_station == null)
	assert(not room._refill_sound.playing)
	await frames(100)
	assert(hero.pressure == 0)
	key(KEY_R)
	assert(not hero.is_dead and room._refill_elapsed == 0.0 and hero.pressure == room.starting_pressure)
	print("SCATTER_STATIONS_RETRY_PASS")
	room.queue_free()
	await process_frame
	quit()


func check_cover(station: Node2D, cover: CollisionPolygon2D) -> void:
	var from: Vector2 = room._valve_center(cover) + room.second.global_transform.x * 100.0
	for x in [-17.0, 0.0, 17.0]:
		for y in [-15.0, 0.0, 15.0]:
			var point := station.to_global(Vector2(x, y))
			assert(room.combat.body_fits(point, room.combat.player_radius))
			assert(room.combat.cast_wall(from, point).get("collider") == cover.get_parent())


func stand_on(point: Vector2) -> void:
	hero.global_position += point - room.runner.feet.global_position
