extends "second_skills_check.gd"


func run() -> void:
	create_timer(65.0, true, false, true).timeout.connect(func(): quit(1))
	assert(await open_room())
	stride = room.stride
	skills = room.skills
	room._restart_at(room.Stage.COMBAT)
	assert(await until(func(): return stride.state == stride.State.RISE, 40))
	assert(stride.opening_active)
	room.set_physics_process(false)
	var health: int = room.combat.health
	assert(await fire_at_opening_parts())
	assert(room.combat.health == health and not room.combat.vulnerable)
	assert(not skills.try_start() and not room.combat.health_bar.visible)
	assert(not room.combat_text.text.contains("回流清运机 %d/" % health))
	room.set_physics_process(true)
	assert(await park())
	assert(room.combat.vulnerable and room.combat.health_bar.visible)
	assert(room.combat_text.text.contains("回流清运机 %d/" % health))
	assert(await claw_weapon_case())
	var after_claws: int = room.combat.health
	var body = skills.hurtboxes[0]
	assert(body.solid and body.collision_layer == 4)
	body.apply_damage(1)
	body.receive_scatter_hit(1, 11223344)
	assert(room.combat.health == after_claws - 2)
	print("SECOND_OPENING_WEAPONS_PASS opening_pulse_and_scatter_on_body_and_both_claws=true opening_hp=", health,
		" body_and_claw_damage_after_reveal=true")
	room.queue_free()
	await process_frame
	quit()


func fire_at_opening_parts() -> bool:
	assert(skills.hurtboxes.all(func(target): return target.collision_layer == 0))
	assert(skills.claw_hurtboxes.all(func(target): return target.collision_layer == 0))
	assert(room.boss.parts.all(func(part): return part.collision_layer == 0))
	var head: Vector2 = skills.hurtboxes[0].global_position
	var left: Vector2 = stride.art.visible_tips[0][1]
	var right: Vector2 = stride.art.visible_tips[1][1]
	for target in [head, left, right]:
		var found := false
		for angle in 16:
			var at: Vector2 = target + Vector2.from_angle(angle * TAU / 16.0) * 65.0
			if not room.combat.body_fits(at, room.combat.player_radius):
				continue
			if not room.combat.cast_wall(at, target).is_empty():
				continue
			hero.global_position = at
			found = true
			break
		assert(found)
		await frames(1)
		hero.aim_at(target)
		var pulses: Array[Node2D] = []
		hero.pulse_gun.wave_resolved.connect(func(_kind, _point, actor, _damage): pulses.append(actor), CONNECT_ONE_SHOT)
		hero.pulse_gun.pending_direction = hero.global_position.direction_to(target)
		hero.pulse_gun.launch_wave(target, 220.0)
		assert(await until(func(): return pulses.size() == 1, 48))
		assert(not skills.hurtboxes.has(pulses[0]) and not skills.claw_hurtboxes.has(pulses[0]))
		assert(await until(func(): return hero.pulse_gun.state == hero.pulse_gun.State.IDLE, 20))
		hero.pressure = room.starting_pressure
		assert(hero.set_attack_mode(hero.AttackMode.SCATTER))
		var muzzle: Vector2 = hero.get_shot_origin(hero.AttackMode.SCATTER).position
		assert(hero.fire_scatter(muzzle.direction_to(target)))
		var flash := get_nodes_in_group("b_scatter_flashes")[-1]
		var fragments: Array[Node2D] = []
		flash.fragment_resolved.connect(func(_kind, _point, actor): fragments.append(actor))
		assert(await until(func(): return fragments.size() == 5, 48))
		assert(fragments.all(func(actor): return not skills.hurtboxes.has(actor) and not skills.claw_hurtboxes.has(actor)))
		await frames(60)
	hero.pressure = room.starting_pressure
	return true
