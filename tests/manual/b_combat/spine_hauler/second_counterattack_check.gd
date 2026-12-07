extends "second_skills_check.gd"

var pulse_hits: Array[Dictionary] = []


func run() -> void:
	create_timer(100.0, true, false, true).timeout.connect(func(): quit(1))
	assert(await open_room())
	stride = room.stride
	skills = room.skills
	hero.pulse_gun.wave_resolved.connect(func(kind, _at, actor, damage):
		pulse_hits.append({"kind": kind, "core": actor == skills.copper_core, "damage": damage}))
	_fixed_camera()
	assert(await setup_attempt())
	assert(await sweep_counter(0))
	if not record_only:
		assert(await setup_attempt())
		assert(await sweep_counter(1))
		assert(await setup_attempt())
		assert(await dash_window())
		assert(await setup_attempt())
		assert(pick(SKILLS.Skill.CLAW, 0))
		hero.invulnerability_remaining = 8.0
		var health: int = hero.health
		while skills.active != SKILLS.Skill.NONE:
			assert(skills.counter_remaining == 0.0 and not skills.copper_core.solid)
			await physics_frame
		assert(skills.spent and hero.health == health and skills.last_melee_hit.is_empty())
		print("COUNTER_IMMUNE_CONTACT_PASS")
		assert(await interrupted_windows())
	print("SECOND_COUNTERATTACK_PASS")
	room.queue_free()
	await process_frame
	quit()


func setup_attempt() -> bool:
	room._restart_at(room.Stage.COMBAT)
	return await park()


func sweep_counter(side: int) -> bool:
	pulse_hits.clear()
	var initial_health: int = hero.health
	var boss_health: int = room.combat.health
	assert(not room.preview_exposed_copper_core and not skills.copper_core.solid)
	if side == 1:
		hero.global_position = stride._section_positions()[0] + room.second.global_transform.basis_xform(Vector2(56, 82))
	assert(pick(SKILLS.Skill.CLAW, side))
	stride.debug = false
	var head: Vector2 = room.second.to_local(skills.hull[0])
	room.camera.global_position = room.second.to_global(head + Vector2(-70, -3))
	room.camera.zoom = Vector2.ONE * 1.58
	room.camera.force_update_scroll()
	bench_label.text = "前爪横扫"
	print("COUNTER_MOVIE_BEGIN ", Engine.get_process_frames())
	await frames(8)
	Input.action_press(&"b_sprint")
	var dodge := head + (Vector2(-68, -98) if side == 0 else Vector2(-64, 72))
	var dodged := await walk_to(dodge, 65)
	Input.action_release(&"b_sprint")
	assert(dodged, "Could not run from the sweep to the shooting position")
	var stand: Vector2 = hero.global_position
	assert(await until(func(): return skills.counter_kind == &"sweep", 125))
	var frame: int = skills.frame
	var held := skills.hull.duplicate()
	assert(is_equal_approx(skills.counter_remaining, 1.75) and skills.copper_core.solid)
	assert(not skills.spent and skills.last_melee_hit.is_empty() and hero.health == initial_health)
	bench_label.text = "横扫落空 · 货厢开盖"
	print("COUNTER_MOVIE_OPEN ", Engine.get_process_frames(), " shooter=", room.second.to_local(stand),
		" core=", room.second.to_local(skills.copper_core.global_position))
	var gun = hero.pulse_gun
	var core = skills.copper_core
	# Aim the normal weapon at a fixed world point rather than the desktop cursor.
	# No player or target position changes between the dodge and the hit.
	hero.set_physics_process(false)
	hero.holster_remaining = 1.0
	hero.aim_at(core.global_position)
	hero.update_combat_mode()
	await frames(5)
	assert(gun.request_fire(stand.direction_to(core.global_position)))
	for i in 65:
		hero.aim_at(core.global_position)
		gun.advance_directional_time(1.0 / 60.0, stand.direction_to(core.global_position), core.global_position)
		assert(skills.hull == held and skills.frame == frame and core.solid)
		if not pulse_hits.is_empty():
			break
		await physics_frame
	assert(not pulse_hits.is_empty() and pulse_hits[-1].core and pulse_hits[-1].damage == 3,
		"Charged pulse from %s to %s dealt %s (side %d, mount %s)" % [
		room.second.to_local(stand), room.second.to_local(core.global_position), pulse_hits, side, skills.counter_mount])
	assert(stand.distance_to(hero.global_position) < 0.5 and room.combat.health == boss_health - int(pulse_hits[-1].damage))
	assert(is_equal_approx(gun.last_shot_reach, gun.WAVE.REACH))
	assert(skills.counter_kind == &"kneel" and skills.counter_remaining > 1.06)
	var impact_clock: float = skills.clock
	assert(room.body_layers.kneel_offset(side + 1).y > room.body_layers.kneel_offset(2 - side).y)
	hero.set_physics_process(true)
	bench_label.text = "蓄力脉冲命中铜芯 · −%d" % pulse_hits[-1].damage
	print("COUNTER_MOVIE_HIT ", Engine.get_process_frames(), " damage=", pulse_hits[-1].damage)
	if side == 1:
		key(KEY_R)
		assert(skills.counter_remaining == 0.0 and skills.counter_kind == &"" and not core.solid and not core.visible)
		assert(room.body_layers.kneel_offset(side + 1).is_zero_approx())
		print("COUNTER_RIGHT_RETRY_PASS")
		return true
	assert(await until(func(): return is_equal_approx(Engine.time_scale, 1.0), 240))
	assert(await until(func(): return gun.state == gun.State.IDLE, 32))
	var target: Vector2 = skills.hurtboxes[3].global_position
	hero.aim_at(target)
	assert(hero.set_attack_mode(hero.AttackMode.SCATTER))
	var muzzle: Vector2 = hero.get_shot_origin(hero.AttackMode.SCATTER).position
	assert(hero.fire_scatter(muzzle.direction_to(target)))
	var scatter := get_nodes_in_group("b_scatter_flashes")[-1] as Node
	var contacts := []
	scatter.shell_resolved.connect(func(kind, at): contacts.append([kind, at]))
	scatter.fragment_resolved.connect(func(kind, at, _actor): contacts.append([kind, at]))
	assert(await until(func(): return skills.followup_spent, 40),
		"Followup shot from %s to %s: %s, window %s" % [muzzle, target, contacts, skills.counter_remaining])
	assert(skills.counter_kind == &"kneel" and room.combat.health == boss_health - 4)
	assert(not core.solid and hero.health == initial_health)
	assert(await until(func(): return skills.counter_remaining <= 0.0, 90))
	assert(absf(skills.clock - impact_clock - 1.1) < 0.04)
	assert(skills.frame == frame and room.body_layers.kneel_offset(side + 1).is_zero_approx())
	print("KNEEL_FOLLOWUP_PASS real scatter, fixed footing, one damage, safe recovery")
	assert(not core.solid and not core.visible and skills.counter_kind == &"")
	assert(await until(func(): return skills.active == SKILLS.Skill.NONE, 110))
	bench_label.text = "铜芯关闭 · 清运机再行动"
	assert(await until(func(): return skills.active != SKILLS.Skill.NONE, 420),
		"No follow-up after closing: %s, %s, time=%.2f available=%.2f" %
		[stride.debug_line(), skills.debug_line(), skills.clock, skills.available_at])
	assert(stand.distance_to(hero.global_position) < 0.5, "Boss must re-engage the stationary shooter")
	print("COUNTER_NEXT_SKILL ", skills.CLIPS[skills.active], " tick=", Engine.get_process_frames())
	await frames(24)
	print("COUNTER_MOVIE_END ", Engine.get_process_frames(), " side=", side)
	return true


func open_dash_window() -> bool:
	assert(pick(SKILLS.Skill.DASH))
	assert(await until(func(): return skills.frame == 8, 45))
	var escaped := false
	for sign_value: float in [-1.0, 1.0]:
		var at: Vector2 = skills.dash_end + skills.axis.orthogonal() * sign_value * 95.0
		if room.combat.body_fits(at, room.combat.player_radius) and not dash_warning_reaches(at):
			hero.global_position = at
			escaped = true
			break
	assert(escaped)
	assert(await until(func(): return skills.counter_kind == &"opening", 140))
	var before_open := Engine.get_physics_frames()
	assert(not skills.copper_core.solid)
	assert(await until(func(): return skills.counter_kind == &"dash", 18))
	assert(absi(Engine.get_physics_frames() - before_open - 15) <= 1)
	assert(is_equal_approx(skills.counter_remaining, 1.85) and skills.copper_core.solid)
	return true


func dash_window() -> bool:
	assert(await open_dash_window())
	var opened := Engine.get_physics_frames()
	assert(await until(func(): return skills.counter_remaining <= 0.0, 113))
	assert(absi(Engine.get_physics_frames() - opened - 111) <= 1 and not skills.copper_core.solid)
	print("COUNTER_DASH_PASS ticks=", Engine.get_physics_frames() - opened)
	return true


func interrupted_windows() -> bool:
	assert(await setup_attempt() and await open_dash_window())
	hero.invulnerability_remaining = 0.0
	hero.apply_damage(hero.max_health)
	assert(hero.is_dead and not skills.copper_core.solid and not skills.copper_core.cover.visible)
	key(KEY_R)
	assert(await setup_attempt() and await open_dash_window())
	skills.hurtboxes[3].apply_damage(room.combat.health - 2)
	assert(not skills.remnant.pending)
	var core = skills.copper_core
	assert(core.take_directional_pulse_contact(1, hero, core.global_position, Vector2.UP) == 2)
	assert(await until(func(): return room.stage == room.Stage.COMPLETE, 4))
	assert(skills.counter_remaining == 0.0 and not core.solid and not core.cover.visible)
	print("COUNTER_DEATH_CLEANUP_PASS")
	return true
