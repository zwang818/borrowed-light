extends "second_stride_check.gd"

const SKILLS := preload("second_skills.gd")
var skills: SKILLS


func run() -> void:
	create_timer(200.0, true, false, true).timeout.connect(func(): quit(1))
	assert(await open_room())
	assert(await start_suction())
	stride = room.stride
	skills = room.skills
	assert(await walk_to(COVER))
	assert(await until(func(): return room.stage == room.Stage.CLIMB, 320))
	assert(await walk_to(Vector2(866, 14), 400))
	assert(await until(func(): return room.stage == room.Stage.COMBAT, 430))
	assert(room.entry_frame == 170 and stride.state == stride.State.LANDING)
	assert(await until(func(): return stride.state == stride.State.RISE, 45))
	await capture("skills_rise")
	assert(await park())
	if OS.get_cmdline_user_args().has("--claw-weapon"):
		assert(await claw_weapon_case())
		assert(await claw_case())
		assert(await retry())
		print("CLAW_HURTBOX_PASS")
		quit()
		return
	assert(await claw_case())
	assert(await tail_case())
	assert(await dash_case(false))
	assert(await lure_to_cover())
	assert(await breath_case(false))
	assert(await fire_case())
	if record_only:
		await frames(42)
		print("SECOND_SKILLS_RECORD_PASS")
		quit()
		return
	assert(await weapon_case())
	assert(await retry())
	assert(await lure_to_cover())
	assert(await breath_case(true))
	assert(death_count == 1 and paused)
	assert(await retry())
	assert(await dash_case(true))
	assert(death_count == 2 and paused)
	assert(await retry())
	assert(pick(SKILLS.Skill.FIRE))
	assert(await until(func(): return is_instance_valid(room.combat.fire.shot), 60))
	assert(await retry())
	assert(room.combat.health == room.combat.combat_health)
	print("SKILL_R_MID_FIRE_PASS")
	assert(await claw_weapon_case())
	print("SECOND_SKILLS_PASS")
	quit()


func park() -> bool:
	skills.available_at = INF
	var choose_attack: Callable = stride.attack_window
	stride.attack_window = func(_only := 0, preview := false, _melee_only := false): return preview
	assert(await settle_frontal_opening_fixture())
	var settled := func(): return (stride.state == stride.State.IDLE
		or (stride.state == stride.State.HOLD and not stride.recovering and stride._both_planted()))
	var parked := await until(settled, 340)
	stride.attack_window = choose_attack
	assert(parked)
	stride.retry_left = 99.0
	if not stride.debug:
		key(KEY_O)
	return true


func pick(skill: SKILLS.Skill, claw_side := -1) -> bool:
	var head: Vector2 = stride._section_positions()[0]
	var start: Vector2 = room.second.to_local(head)
	var held_at := hero.global_position
	var points: Array[Vector2] = []
	for x in range(-560, 620, 20):
		for y in range(-130, 160, 15):
			points.append(room.second.to_global(Vector2(start.x + x, y)))
	points.sort_custom(func(a: Vector2, b: Vector2):
		return a.distance_squared_to(held_at) < b.distance_squared_to(held_at))
	for p in points:
		if skill == SKILLS.Skill.CLAW and p.distance_to(head) >= 141.0:
			continue
		if not room.combat.body_fits(p, room.combat.player_radius):
			continue
		if room.boss.parts.any(func(part): return part.global_position.distance_to(p) < part.radius + 18.0):
			continue
		hero.global_position = p
		skills.available_at = 0.0
		skills.decision_age = 0.0
		if claw_side >= 0:
			var world: Transform2D = stride._world(stride.art.global_position, stride.angle)
			var plan := skills._melee_plan(world, stride.direction, stride._section_positions(),
				room.runner.feet.global_position, skills.clock, skill, stride.pins[0], stride.pins[1])
			if plan.get("side", -1) != claw_side:
				continue
		if skills.try_start(skill):
			assert(skills.active == skill)
			print("SKILL_SELECTED ", skills.CLIPS[skill], " player=", room.second.to_local(p),
				" head=", start, " ", skills.debug_line())
			return true
	print("SKILL_NO_POSITION ", skills.CLIPS[skill], " head=", start)
	return false


func claw_case() -> bool:
	assert(pick(SKILLS.Skill.CLAW, 0))
	assert(stride.state == stride.State.ACTION)
	var started := skills.clock
	var previous_hp: int = hero.health
	assert(await until(func(): return skills.frame == 18, 60))
	assert(check_windup("claw F18", started, 0.85))
	assert(claw_shapes_match_pose(skills.art))
	assert(skills.claw_heading == skills.heading and skills.claw_world.determinant() > 0.0)
	assert(hero.health == previous_hp)
	await capture("skills_claw")
	assert(await until(func(): return skills.frame == SKILLS.CLAW_SWEEP.LAST, 120))
	assert(hero.health == previous_hp - room.combat.claw_damage)
	var impact: int = skills.last_melee_hit.frame
	assert(impact >= SKILLS.CLAW_SWEEP.FIRST_HIT and impact <= SKILLS.CLAW_SWEEP.LAST_HIT)
	assert(await until(func(): return skills.active == SKILLS.Skill.NONE, 5))
	assert(stride.state == stride.State.IDLE)
	print("SKILL_CLAW_PASS HP=", hero.health, " contact=", skills.last_contact)
	return true


func tail_case() -> bool:
	hero.health = hero.max_health
	assert(pick(SKILLS.Skill.TAIL))
	var started := skills.clock
	assert(await until(func(): return skills.frame == 11, 35))
	var world := skills._world()
	for i in range(13, 21):
		var p := world * skills.ART.socket(skills.assets.sockets("tail", skills.heading, i).tail_ground)
		if room.combat.body_fits(p, room.combat.player_radius) and room.combat.cast_wall(skills.hull[4], p).is_empty():
			hero.global_position = p
			break
	assert(await until(func(): return skills.frame >= 12, 4))
	assert(check_windup("tail F12", started, 0.407))
	assert(await until(func(): return skills.frame >= 18, 25))
	await capture("skills_tail")
	assert(not skills.scuffs.is_empty())
	assert(await until(func(): return skills.active == SKILLS.Skill.NONE, 120))
	assert(stride.state == stride.State.IDLE)
	print("SKILL_TAIL_PASS HP=", hero.health, " world_scuffs=", skills.scuffs.size())
	return true


func dash_case(lethal: bool) -> bool:
	hero.health = hero.max_health
	assert(pick(SKILLS.Skill.DASH))
	var started := skills.clock
	assert(await until(func(): return skills.frame == 8, 35))
	assert(skills.ground_telegraph.has_warning())
	var launch := skills.origin
	await capture("skills_dash_warning")
	if lethal:
		hero.global_position = skills.hull[0].lerp(skills.dash_end, 0.65)
		var target := hero.global_position
		assert(dash_warning_reaches(room.runner.feet.global_position))
		var hit_time := [0]
		hero.died.connect(func():
			hit_time[0] = Time.get_ticks_usec()
			assert(room.death_menu.page != room.MENUS.Page.DEATH)
		, CONNECT_ONE_SHOT)
		hero.invulnerability_remaining = 10.0
		if not await until(func(): return hero.is_dead, 125):
			print("DASH_MISSED start=", room.second.to_local(skills.dash_start), " end=", room.second.to_local(skills.dash_end),
				" set=", room.second.to_local(target), " foot=", room.second.to_local(hero.global_position),
				" true_head=", room.second.to_local(skills.hull[0]), " travel=", skills.dash_travel.length())
			return false
		assert(room.death_menu.page != room.MENUS.Page.DEATH)
		assert(skills.last_melee_hit.skill == SKILLS.Skill.DASH)
		assert(Vector2(skills.last_melee_hit.point).is_finite())
		assert(int(skills.last_melee_hit.frame) in range(SKILLS.DASH_FIRST_HIT, SKILLS.DASH_LAST_HIT + 1))
		assert(not skills.ground_telegraph.has_warning())
		var deadline: int = hit_time[0] + 900000
		while room.death_menu.page != room.MENUS.Page.DEATH and Time.get_ticks_usec() < deadline:
			await process_frame
		var delay: float = (Time.get_ticks_usec() - hit_time[0]) / 1000000.0
		assert(room.death_menu.page == room.MENUS.Page.DEATH and delay >= 0.4 and delay < 0.9)
		print("DASH_DEATH_DELAY_PASS seconds=", delay, " contact=", skills.last_melee_hit.point)
	else:
		var axis := skills.axis
		var player_at := hero.global_position
		var dodge := player_at
		for distance: float in [68.0, 85.0, 110.0, 145.0]:
			for sign_value: float in [-1.0, 1.0]:
				var safe := skills.dash_end + axis.orthogonal() * sign_value * distance
				if (room.combat.body_fits(safe, room.combat.player_radius) and not dash_warning_reaches(safe)
						and room.combat.cast_wall(player_at, safe).is_empty()):
					dodge = safe
					break
			if dodge != player_at:
				break
		assert(dodge != player_at)
		hero.global_position = dodge
		assert(await until(func(): return skills.frame >= 10, 8))
		assert(not skills.ground_telegraph.has_warning())
		assert(check_windup("dash F10", started, 0.360))
		var travel_started := skills.clock
		var travel_frames := 15 + skills.dash_repeats * 8
		assert(await until(func(): return skills.frame >= 19, 100))
		await capture("skills_dash_active")
		assert(await until(func(): return skills.frame >= 25, 55))
		var travel_seconds := skills.clock - travel_started
		assert(absf(travel_seconds - travel_frames / 23.0) <= 1.0 / 60.0 + 0.001)
		assert(skills.hull[0].distance_to(skills.dash_end) < 6.0)
		print("DASH_TRAVEL_TIMING_PASS seconds=", travel_seconds, " distance=", skills.dash_travel.length())
		assert(await until(func(): return skills.counter_kind == &"dash", 45))
		assert(await until(func(): return skills.counter_remaining == 0.0,
			ceili(SKILLS.DASH_COUNTER_SECONDS * Engine.physics_ticks_per_second) + 2))
		assert(await until(func(): return skills.active == SKILLS.Skill.NONE, 110))
		assert(hero.health == hero.max_health and skills.origin.distance_to(launch) > 75.0)
		assert(skills.origin.is_equal_approx(stride.origin))
	print("SKILL_DASH_PASS lethal=", lethal, " travel=", skills.dash_travel.length())
	return true


func dash_warning_reaches(feet: Vector2) -> bool:
	var radius: float = room.combat.player_radius
	for band in skills.dash_warning:
		if Geometry2D.is_point_in_polygon(feet, band):
			return true
		for i in band.size():
			var edge := Geometry2D.get_closest_point_to_segment(feet, band[i], band[(i + 1) % band.size()])
			if edge.distance_squared_to(feet) <= radius * radius:
				return true
	return false


func breath_case(lethal: bool) -> bool:
	hero.health = hero.max_health
	assert(pick(SKILLS.Skill.BREATH))
	var started := skills.clock
	assert(await until(func(): return skills.frame >= 11, 50))
	assert(check_windup("breath F11", started, 0.357))
	var route := skills.shelter.duplicate()
	assert(not route.is_empty())
	if lethal:
		var foot := hero.global_position
		for radius: float in [25, 55, 95, 155, 200]:
			for i in 12:
				var p := foot + Vector2.from_angle(i * TAU / 12.0) * radius
				if room.combat.body_fits(p, room.combat.player_radius) and not room._cover_blocks(skills.mouth_world, p):
					hero.global_position = p
					break
			if not room._cover_blocks(skills.mouth_world, hero.global_position):
				break
		assert(await until(func(): return skills.capturing, 187))
		assert(room.capture_art.frame == 1 and hero.health == hero.max_health)
		await capture("skills_absorbed")
		assert(await until(func(): return hero.is_dead, 80))
		assert(room.capture_art.frame == 36)
	else:
		for p in route:
			await approach(p)
		print("SHELTER_ROUTE ", Array(route).map(func(p): return room.second.to_local(p)),
			" found=", room.sheltered, " foot=", room.second.to_local(hero.global_position),
			" mouth=", room.second.to_local(skills.mouth_world), " age=", skills.inhale_age)
		assert(room.sheltered and room.pull.is_zero_approx())
		await capture("skills_shelter")
		assert(await until(func(): return skills.frame == 31, 230))
		var jet_changeover := skills.clock
		assert(await until(func(): return skills.frame == 37, 230))
		assert(check_windup("breath F31→F37", jet_changeover, 0.214))
		var batch: Dictionary = skills.patches[-1]
		var starts: int = batch.next_lit
		assert(starts < batch.tiles.size() and batch.tiles.size() > 15)
		assert(await until(func(): return skills.frame >= 42, 230))
		assert(batch.next_lit > starts and batch.next_lit < batch.tiles.size())
		assert(not skills.breath.burning(batch, room.runner.feet.global_position))
		await capture("skills_jet")
		assert(await until(func(): return skills.active == SKILLS.Skill.NONE, 90))
		assert(hero.health == hero.max_health and not skills.patches.is_empty())
		var patch_at: Vector2 = skills.patches[0].at
		await frames(12)
		assert(patch_at.is_equal_approx(skills.patches[0].at))
	assert(is_equal_approx(skills.inhale_age, room.battle_suction_seconds))
	print("SKILL_BREATH_PASS lethal=", lethal, " seconds=", skills.inhale_age)
	return true


func lure_to_cover() -> bool:
	skills.available_at = INF
	stride.retry_left = 0.0
	hero.global_position = room.second.to_global(Vector2(906, -94))
	await frames(145)
	var reaches_cover := func(): return stride.direction in [3, 4, 5] and room.second.to_local(stride.origin).x < 121.0
	for waypoint in [Vector2(617, -108), Vector2(325, -75), Vector2(80, 18),
			Vector2(77, 152), Vector2(-64, 152), Vector2(-70, 40)]:
		if reaches_cover.call():
			break
		if not await walk_to(waypoint, 340, reaches_cover):
			# A pursuing hull can cut across the runner's straight path.
			# Approach along the other side of the fixture with normal inputs.
			var outside: Vector2 = waypoint + Vector2(-95, -24)
			assert(await walk_to(outside, 240, reaches_cover))
			assert(await walk_to(waypoint, 240, reaches_cover))
		await frames(120)
		print("LURE ", waypoint, " ", room.second.to_local(stride.origin), " ", stride.debug_line())
	if not await until(reaches_cover, 1500):
		print("LURE STOP ", room.second.to_local(stride.origin), " ", stride.debug_line())
		return false
	var head: Vector2 = stride._head()
	var local: Vector2 = room.second.to_local(head)
	for offset: Vector2 in [Vector2(-55, 56), Vector2(-60, -55), Vector2(45, 65)]:
		var at: Vector2 = room.second.to_global(local + offset)
		if room.combat.body_fits(at, room.combat.player_radius):
			hero.global_position = at
			break
	assert(await park())
	return true


func fire_case() -> bool:
	hero.health = hero.max_health
	assert(pick(SKILLS.Skill.FIRE))
	var started := skills.clock
	assert(await until(func(): return skills.frame == 24, 55))
	assert(skills.charge.visible and room.combat.fire.shot == null)
	await capture("skills_fire_f24")
	assert(await until(func(): return skills.last_fire_count == 1, 5))
	assert(check_windup("fire F25", started, 0.593))
	assert(skills.last_fire_frame == 25 and not skills.charge.visible)
	var projectile = room.combat.fire.shot
	assert(is_instance_valid(projectile) and not room.combat.fire.grows_from_mouth)
	var offset: float = projectile.global_position.distance_to(skills.last_fire_origin)
	assert(offset < 1.0)
	await capture("skills_fire_f25")
	var from := hero.global_position
	for side: float in [-1.0, 1.0]:
		var safe := from + skills.axis.orthogonal() * side * 83.0
		if room.combat.body_fits(safe, room.combat.player_radius) and room.combat.cast_wall(from, safe).is_empty():
			hero.global_position = safe
			break
	assert(await until(func(): return skills.frame == 48, 55))
	await capture("skills_fire_f48")
	assert(await until(func(): return skills.active == SKILLS.Skill.NONE, 6))
	var before: float = room.combat.fire.flight_age
	await frames(8)
	assert(room.combat.fire.flight_age > before or not room.combat.fire.patches.is_empty())
	print("SKILL_FIRE_PASS muzzle_error=", offset, " release_frame=", skills.last_fire_frame, " shot_count=1")
	return true


func check_windup(label: String, started: float, expected: float) -> bool:
	var elapsed := skills.clock - started
	print("WINDUP ", label, " seconds=", elapsed)
	return absf(elapsed - expected) <= 1.0 / 60.0 + 0.001


func weapon_case() -> bool:
	var target := skills.hurtboxes[3]
	var at := target.global_position
	var fired := false
	hero.health = hero.max_health
	var old_hp: int = room.combat.health
	for i in 16:
		var p := at + Vector2.from_angle(i * TAU / 16.0) * 78.0
		if not room.combat.body_fits(p, room.combat.player_radius):
			continue
		if not room.combat.cast_wall(p, at).is_empty():
			continue
		hero.global_position = p
		await frames(1)
		hero.aim_at(at)
		hero.pulse_gun.pending_direction = hero.global_position.direction_to(at)
		hero.pulse_gun.launch_wave(at, 220.0)
		fired = true
		break
	var hit := await until(func(): return room.combat.health < old_hp, 48)
	if not fired or not hit:
		print("HURTBOX_SHOT ", fired, " player=", room.second.to_local(hero.global_position),
			" target=", room.second.to_local(at), " layer=", target.collision_layer,
			" damage=", hero.pulse_gun.last_wave_damage)
		return false
	var after_pulse: int = room.combat.health
	assert(after_pulse == old_hp - 1)
	assert(await until(func(): return hero.pulse_gun.state == hero.pulse_gun.State.IDLE, 20))
	assert(hero.set_attack_mode(hero.AttackMode.SCATTER))
	hero.aim_at(at)
	assert(hero.fire_scatter(Vector2(hero.get_shot_origin(hero.AttackMode.SCATTER).position).direction_to(at)))
	assert(await until(func(): return room.combat.health < after_pulse, 45))
	var after_scatter: int = room.combat.health
	target.receive_scatter_hit(1, 999999)
	skills.hurtboxes[4].receive_scatter_hit(1, 999999)
	assert(room.combat.health == after_scatter - 1)
	target.apply_damage(99)
	assert(await until(func(): return room.stage == room.Stage.COMPLETE, 5))
	assert(room.combat.barriers[0].get_child(0).disabled)
	assert(is_equal_approx(hero.pulse_gun.minimum_shot_interval, 0.40) and hero.pulse_gun.extra_pulse_target_mask == 0)
	print("SKILL_HURTBOX_PASS pulse=", old_hp - after_pulse, " scatter=", after_pulse - after_scatter,
		" scatter_group=1, stopped=true")
	# Return to the combat checkpoint for the two lethal outcomes.
	room._restart_at(room.Stage.COMBAT)
	return true


func claw_weapon_case() -> bool:
	var old_position := hero.global_position
	var old_health: int = room.combat.health
	var old_pressure: int = hero.pressure
	assert(claw_shapes_match_pose(stride.art))
	var at := aim_at_exposed_claw(1)
	assert(at.is_finite())
	var pulse_actors: Array[Node2D] = []
	hero.pulse_gun.wave_resolved.connect(func(_kind, _at, actor, _damage): pulse_actors.append(actor), CONNECT_ONE_SHOT)
	hero.pulse_gun.pending_direction = hero.global_position.direction_to(at)
	hero.pulse_gun.launch_wave(at, 220.0)
	assert(await until(func(): return not pulse_actors.is_empty(), 35))
	assert(pulse_actors[0] == skills.claw_hurtboxes[1] and room.combat.health == old_health - 1)
	assert(await until(func(): return hero.pulse_gun.state == hero.pulse_gun.State.IDLE, 20))
	assert(hero.set_attack_mode(hero.AttackMode.SCATTER))
	at = aim_at_exposed_claw(0)
	assert(at.is_finite())
	var muzzle: Vector2 = hero.get_shot_origin(hero.AttackMode.SCATTER).position
	var shell_feedback: Array[Dictionary] = []
	room.combat.scatter_contact.connect(func(point: Vector2, normal: Vector2, damage: int):
		shell_feedback.append({"at": point, "normal": normal, "damage": damage}), CONNECT_ONE_SHOT)
	assert(hero.fire_scatter(muzzle.direction_to(at)))
	var flash := get_nodes_in_group("b_scatter_flashes")[-1]
	var fragments: Array[Node2D] = []
	var contact_points := PackedVector2Array()
	flash.fragment_resolved.connect(func(_kind, point: Vector2, actor):
		fragments.append(actor)
		if is_instance_valid(actor):
			contact_points.append(point))
	assert(await until(func(): return fragments.size() == 5, 45))
	assert(shell_feedback.size() == 1 and shell_feedback[0].damage == 1)
	assert(contact_points.has(shell_feedback[0].at) and Vector2(shell_feedback[0].normal).is_normalized())
	assert(fragments.has(skills.claw_hurtboxes[0]) and room.combat.health == old_health - 2)
	var burst := flash.get_instance_id() if is_instance_valid(flash) else 0
	assert(burst != 0)
	skills.hurtboxes[0].receive_scatter_hit(1, burst)
	assert(room.combat.health == old_health - 2)
	hero.global_position = old_position
	hero.pressure = old_pressure
	hero.selected_mode = hero.AttackMode.LASER
	print("CLAW_WEAPON_PASS pulse=RightClawHurtbox (-1) scatter=LeftClawHurtbox (-1)")
	return true


func aim_at_exposed_claw(side: int) -> Vector2:
	var claw := skills.claw_hurtboxes[side]
	for at: Vector2 in stride.art.visible_tips[side]:
		var outward := skills.hurtboxes[0].global_position.direction_to(at)
		for i in 16:
			var p := at + outward.rotated(float(i) * TAU / 16.0) * 75.0
			if not room.combat.body_fits(p, room.combat.player_radius):
				continue
			if room.boss.parts.any(func(part): return p.distance_to(part.global_position) < part.radius + 12.0):
				continue
			hero.global_position = p
			hero.aim_at(at)
			var muzzle: Dictionary = hero.get_shot_origin(hero.selected_mode)
			if muzzle.blocked:
				continue
			var query := PhysicsRayQueryParameters2D.create(muzzle.position, at, 5)
			var hit: Dictionary = room.get_world_2d().direct_space_state.intersect_ray(query)
			if hit.get("collider") == claw:
				return at
	return Vector2.INF


func claw_shapes_match_pose(current_art: Node2D) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.collision_mask = 4
	for side in 2:
		if (skills.claw_hurtboxes[side].collision_layer & hero.collision_mask) != 0:
			return false
		for tip: Vector2 in current_art.visible_tips[side]:
			query.position = tip
			var hits: Array[Dictionary] = room.get_world_2d().direct_space_state.intersect_point(query)
			if not hits.any(func(hit: Dictionary): return hit.collider == skills.claw_hurtboxes[side]):
				return false
	return true


func retry() -> bool:
	if paused:
		var button := room.death_menu._content.find_children("*", "Button", false, false)[0] as Button
		button.pressed.emit()
	else:
		key(KEY_R)
	assert(room.stage == room.Stage.COMBAT and room.entry_frame == 170 and stride.state == stride.State.LANDING)
	assert(not paused and not hero.is_dead and hero.controls_enabled and hero.visible)
	assert(skills.patches.is_empty() and room.combat.fire.patches.is_empty() and room.combat.fire.shot == null)
	assert(not skills.capturing and not room.capture_art.visible and room.pull.is_zero_approx())
	assert(skills.claw_hurtboxes.all(func(claw): return not claw.solid))
	return await park()
