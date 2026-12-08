extends "second_cover_remnant_check.gd"

const STEP := 1.0 / 60.0
const TICK_INTERVAL := 24
const SIDE_PLAYER := Vector2(-36, 38)
const TAP := preload("res://tests/manual/b_combat/directional_pulse/tap_probe.gd")

var emissions: Array[Dictionary] = []
var impacts: Array[Dictionary] = []
var observed_tick := -1
var observed_name := ""
var gun
var prior_interval: float
var display_stage := ""
var tail_seen_on_side := false


func run() -> void:
	create_timer(65.0, true, false, true).timeout.connect(func(): quit(1))
	assert(await open_room())
	room.preview_remnant_laser = true
	gun = hero.pulse_gun
	prior_interval = gun.minimum_shot_interval
	assert(is_equal_approx(prior_interval, 0.40))
	stride = room.stride
	turret = room.skills.remnant
	assert(await start_suction())
	assert(await walk_to(COVER))
	assert(await until(func(): return room.stage == room.Stage.CLIMB, 320))
	assert(await walk_to(Vector2(866, 14), 400))
	assert(await until(func(): return room.stage == room.Stage.COMBAT, 440))
	assert(room.entry_frame == 170 and is_equal_approx(gun.minimum_shot_interval, 0.40))
	assert(await until(func(): return stride.state == stride.State.IDLE, 140))
	_fixed_camera()
	physics_frame.connect(_pulse_caption)
	gun.shot_fired.connect(func(at: Vector2):
		emissions.append({"tick": Engine.get_physics_frames(), "at": at, "reach": gun.last_shot_reach}))
	gun.wave_resolved.connect(func(kind, at, actor, damage):
		impacts.append({"tick": Engine.get_physics_frames(), "kind": kind, "point": at,
			"actor": actor.name if is_instance_valid(actor) else &"", "damage": damage}))
	if OS.get_cmdline_user_args().has("--tail-record"):
		assert(await _side_review())
		if not tail_seen_on_side:
			assert(await _tail_review())
		print("SECOND_PULSE_RECORD_PASS")
		quit()
		return
	assert(await _armor_ranges(false))
	assert(await _armor_ranges(true))
	assert(await _copper_cases())
	assert(await _eye_review())
	assert(await _timing_and_retry())
	room._restore_deck_pulse()
	assert(gun.minimum_shot_interval == prior_interval)
	assert(gun.extra_pulse_target_mask == 0)
	print("SECOND_PULSE_PASS")
	quit()


func _lock_camera() -> void:
	room.camera.global_position = room.second.to_global(Vector2(150, 42))
	room.camera.zoom = Vector2.ONE * 0.92
	room.camera.force_update_scroll()


func _clear_log() -> void:
	emissions.clear()
	impacts.clear()


func _aim_pulse(at: Vector2) -> void:
	# Drive the normal gun update with a fixed replay aim without moving
	# the desktop cursor or advancing the gun twice during one physics tick.
	hero.set_physics_process(false)
	hero.aim_at(at)
	hero.holster_remaining = 1.0
	hero.update_combat_mode()


func _advance_mouse(at: Vector2) -> void:
	hero.aim_at(at)
	gun.advance_directional_time(STEP, hero.global_position.direction_to(at), at)


func _tap_pulse(at: Vector2) -> void:
	_aim_pulse(at)
	TAP.click(hero, at)


func _side_review() -> bool:
	display_stage = "侧后方 · 快速点射"
	var skills = room.skills
	var earliest: float = skills.available_at
	_place_live(SCREEN_ROOT, 0, SIDE_PLAYER)
	stride.debug = false
	await frames(2)
	var body: PackedVector2Array = stride._section_positions()
	stride.retry_left = 0.0
	skills.available_at = earliest
	var hp: int = room.combat.health
	var first_hit := -1
	var shell_hp := hp
	var stand: Vector2 = hero.global_position
	print("PULSE_TAKE side ", Engine.get_process_frames(), " stand=", room.second.to_local(stand),
		" head=", room.second.to_local(body[0]), " rear=", room.second.to_local(body[4]))
	for i in 480:
		var at: Vector2 = _closest_shell(stand).global_position
		var threat := _threat_here()
		if not threat.is_empty() and observed_tick < 0:
			observed_tick = Engine.get_physics_frames()
			observed_name = threat
			shell_hp = room.combat.health
			break
		if i % 3 == 0:
			_tap_pulse(at)
		_advance_mouse(at)
		if first_hit < 0 and not impacts.is_empty():
			for hit in impacts:
				if hit.damage > 0:
					first_hit = hit.tick
					break
		await physics_frame
	if first_hit < 0 or observed_tick < first_hit:
		print("SIDE_DIAGNOSTICS hit=", first_hit, " cue=", observed_tick, " shots=", emissions.size(),
			" impacts=", impacts.slice(0, 5), " state=", stride.debug_line(), " ", skills.debug_line(),
			" hero=", room.second.to_local(stand), " body=", room.second.to_local(_closest_shell(stand).global_position))
	assert(first_hit >= 0, "first hit missing")
	if observed_tick < first_hit:
		observed_tick = Engine.get_physics_frames()
		observed_name = "未出现"
		shell_hp = room.combat.health
	var shots := emissions.size()
	var min_gap := 9999
	for i in range(1, shots):
		min_gap = mini(min_gap, emissions[i].tick - emissions[i - 1].tick)
		assert(emissions[i].tick - emissions[i - 1].tick >= TICK_INTERVAL)
		assert(is_equal_approx(emissions[i].reach, 100.0))
	for hit in impacts:
		assert(hit.damage <= 1)
	var armor_hits := impacts.filter(func(hit: Dictionary): return hit.damage > 0)
	assert(armor_hits.size() >= 3)
	assert(armor_hits.slice(0, 3).all(func(hit: Dictionary): return hit.damage == 1))
	print("SECOND_CLOSE_TAPS_PASS interval=%.3f damage=1,1,1" % [min_gap * STEP])
	assert(stand.distance_to(hero.global_position) < 0.5)
	assert(hp - shell_hp == armor_hits.size())
	var from_shot := (observed_tick - int(emissions[0].tick)) * STEP
	print("PULSE_SIDE_RESULT seconds=%.3f from_first_hit=%.3f emitted=%d hits=%d damage=%d cue=%s min_gap=%.3f" %
		[from_shot, (observed_tick - first_hit) * STEP, shots, armor_hits.size(), hp - shell_hp, observed_name, min_gap * STEP])
	display_stage = "%s预警 · 首发后 %.2f 秒 · 出膛 %d / 命中 %d / 扣 %d 格" % [
		observed_name, from_shot, shots, armor_hits.size(), hp - shell_hp]
	if OS.get_cmdline_user_args().has("--tail-record"):
		print("PULSE_FIRST_CUE side ", Engine.get_process_frames())
		tail_seen_on_side = await _until_tail(stand, hp, 390)
		if not tail_seen_on_side:
			print("PULSE_SIDE_NO_TAIL_BY ", Engine.get_process_frames())
			display_stage = "原站位 · 本段未出现抬尾预警"
	gun.cancel()
	await frames(35)
	print("PULSE_END side ", Engine.get_process_frames())
	return true


func _until_tail(stand: Vector2, hp: int, limit: int) -> bool:
	var skills = room.skills
	for i in limit:
		if skills.active == SKILL.Skill.TAIL and skills.frame < skills.WINDUP_END[SKILL.Skill.TAIL]:
			var hits := impacts.filter(func(hit: Dictionary): return hit.damage > 0).size()
			var damage: int = hp - room.combat.health
			var elapsed := (Engine.get_physics_frames() - int(emissions[0].tick)) * STEP
			assert(damage == hits and impacts.all(func(hit: Dictionary): return hit.damage <= 1))
			print("PULSE_TAIL_RESULT seconds=%.3f emitted=%d hits=%d damage=%d stand=%s" %
				[elapsed, emissions.size(), hits, damage, room.second.to_local(stand)])
			print("PULSE_TAIL_CUE ", Engine.get_process_frames())
			display_stage = "抬尾预警 · 首发后 %.2f 秒 · 出膛 %d / 命中 %d / 扣 %d 格" % [
				elapsed, emissions.size(), hits, damage]
			return true
		if hero.is_dead or room.stage != room.Stage.COMBAT:
			return false
		var at: Vector2 = _closest_shell(stand).global_position
		if i % 3 == 0:
			_tap_pulse(at)
		_advance_mouse(at)
		await physics_frame
	return false


func _tail_review() -> bool:
	hero.set_physics_process(true)
	key(KEY_R)
	assert(await settle_frontal_opening_fixture())
	assert(await until(func(): return stride.state == stride.State.IDLE, 140))
	var skills = room.skills
	var earliest: float = skills.available_at
	var found := false
	for setup: Vector3 in [Vector3(160, 40, 0), Vector3(195.61, 95.532, 3), Vector3(244, 45, 7), Vector3(520, 30, 7)]:
		_place_live(Vector2(setup.x, setup.y), int(setup.z), SIDE_PLAYER)
		stride.debug = false
		await until(func(): return skills.clock >= earliest, 40)
		var body: PackedVector2Array = stride._section_positions()
		skills.available_at = earliest
		var candidates: Array[Vector2] = []
		for radius in [46.0, 62.0, 80.0, 96.0, 120.0]:
			for sector in 16:
				candidates.append(body[5] + Vector2.from_angle(sector * TAU / 16.0) * float(radius))
		var old_stand: Vector2 = room.second.to_global(SIDE_PLAYER)
		candidates.sort_custom(func(a: Vector2, b: Vector2): return a.distance_squared_to(old_stand) < b.distance_squared_to(old_stand))
		for at in candidates:
			if not room.combat.body_fits(at, room.combat.player_radius):
				continue
			hero.global_position = at
			if skills.try_start(SKILL.Skill.TAIL, true):
				found = true
				break
		if found:
			break
	assert(found, "no legal tail-side stance for comparison")
	var stand: Vector2 = hero.global_position
	room.camera.global_position = stride.origin.lerp(stand, 0.44)
	room.camera.force_update_scroll()
	_clear_log()
	display_stage = "补拍 · 合法尾侧站位"
	print("PULSE_TAKE tail ", Engine.get_process_frames(), " stand=", room.second.to_local(stand))
	var at: Vector2 = _closest_shell(stand).global_position
	var hp: int = room.combat.health
	_tap_pulse(at)
	assert(emissions.size() == 1)
	stride.retry_left = 0.0
	assert(await _until_tail(stand, hp, 90))
	gun.cancel()
	await frames(42)
	print("PULSE_END tail ", Engine.get_process_frames())
	return true


func _armor_ranges(retried: bool) -> bool:
	if retried:
		hero.set_physics_process(true)
		key(KEY_R)
		assert(await settle_frontal_opening_fixture())
		assert(await until(func(): return stride.state == stride.State.IDLE, 140))
	_place_live(SCREEN_ROOT, 0, SIDE_PLAYER)
	stride.debug = false
	await frames(3)
	_clear_log()
	var target := _closest_shell(hero.global_position)
	var point := target.global_position
	var hp: int = room.combat.health
	_tap_pulse(point)
	assert(emissions.size() == 1)
	assert(await until(func(): return impacts.size() == 1, 20))
	assert(impacts[0].actor == target.name and impacts[0].damage == 1)
	for i in TICK_INTERVAL:
		_advance_mouse(point)
		await physics_frame
	var fits := func(at: Vector2): return room.combat.body_fits(at, room.combat.player_radius)
	assert(TAP.place_at_edge(hero, point, target, fits))
	_tap_pulse(point)
	assert(await until(func(): return impacts.size() == 2, 20))
	assert(impacts[1].actor == target.name and impacts[1].damage == 1 and room.combat.health == hp - 2)
	var origin: Vector2 = emissions[1].at
	var edge: float = (impacts[1].point - origin).dot(origin.direction_to(point))
	assert(edge >= 95.0 and edge <= 101.0)
	print("SECOND_TAP_RANGE_PASS retried=%s close=1 edge=%.2f damage=1" % [retried, edge])
	return true


func _closest_shell(stand: Vector2) -> Node2D:
	var closest = room.skills.hurtboxes[0]
	for part in room.skills.hurtboxes:
		if stand.distance_squared_to(part.global_position) < stand.distance_squared_to(closest.global_position):
			closest = part
	return closest


func _threat_here() -> String:
	var skills = room.skills
	var foot: Vector2 = room.runner.feet.global_position
	var body: Vector2 = hero.global_position
	match skills.active:
		SKILL.Skill.CLAW, SKILL.Skill.TAIL:
			if skills.frame < skills.WINDUP_END[skills.active] and skills._in_zone(skills.locked_zone):
				return skills.LABELS[skills.active]
		SKILL.Skill.DASH:
			if skills.frame < 10 and Geometry2D.get_closest_point_to_segment(foot, skills.dash_start,
					skills.dash_end).distance_to(foot) < room.boss.parts[0].radius + room.combat.player_radius:
				return "双爪冲刺"
		SKILL.Skill.BREATH:
			if skills.frame >= 11 and skills.frame <= 30 and not room._cover_blocks(skills.mouth_world, foot):
				return "吸收"
		SKILL.Skill.FIRE:
			var end: Vector2 = skills.space.visible_point(skills.mouth_world, skills.mouth_world + skills.axis * 460.0)
			if skills.frame < 25 and Geometry2D.get_closest_point_to_segment(body, skills.mouth_world,
					end).distance_to(body) < room.combat.player_radius + room.combat.fireball_contact_radius:
				return "直立吐火"
	return ""


func _copper_cases() -> bool:
	room.camera.global_position = room.second.to_global(Vector2(150, 47))
	room.camera.force_update_scroll()
	hero.set_physics_process(true)
	key(KEY_R)
	assert(await settle_frontal_opening_fixture())
	assert(await until(func(): return stride.state == stride.State.IDLE, 140))
	_place_live(SCREEN_ROOT, 0, SIDE_PLAYER)
	stride.debug = false
	var core = room.skills.copper_core
	assert(not core.visible and core.collision_layer == 0)
	room.preview_exposed_copper_core = true
	await frames(3)
	assert(core.visible and core.collision_layer == room.skills.COPPER_PULSE_LAYER)
	_clear_log()
	display_stage = "铜芯验收开关 · 近距离点射"
	print("PULSE_TAKE core ", Engine.get_process_frames())
	assert(await _hit_core(0.0, 2))
	for i in 20:
		_advance_mouse(core.global_position)
		await physics_frame
	display_stage = "铜芯验收开关 · 近距离蓄力"
	assert(await _hit_core(0.60, 3))
	display_stage = "近距离露芯 · 扣 3 格"
	for i in 25:
		_advance_mouse(core.global_position)
		await physics_frame
	print("PULSE_END core ", Engine.get_process_frames())
	display_stage = "远距离露芯 · 满蓄"
	assert(await _hit_core(0.80, 2, true))
	room.preview_exposed_copper_core = false
	await frames(20)
	assert(not core.visible and core.collision_layer == 0)
	return true


func _hit_core(held: float, expected: int, far := false) -> bool:
	var reach := lerpf(gun.TAP_RANGE, WAVE.REACH, held / gun.CHARGE_DURATION)
	var core: Node2D = room.skills.copper_core
	var target := core.global_position
	var probe := WAVE.new()
	root.add_child(probe)
	probe.set_physics_process(false)
	var found := false
	var space: PhysicsDirectSpaceState2D = room.get_world_2d().direct_space_state
	var distances := [166.0, 192.0, 215.0] if far else [80.0, 96.0]
	for radius: float in distances:
		for sector in 24:
			var at := target + Vector2.from_angle(sector * TAU / 24.0) * radius
			if not room.combat.body_fits(at, room.combat.player_radius):
				continue
			hero.global_position = at
			hero.aim_at(target)
			var muzzle := _pulse_muzzle(target)
			if muzzle.blocked:
				continue
			probe.global_position = muzzle.position
			probe.global_rotation = Vector2(muzzle.axis).angle()
			if _first_pulse_target(probe, space, reach) == core.get_instance_id():
				found = true
				break
		if found:
			break
	probe.queue_free()
	assert(found, "no exposed copper angle")
	_aim_pulse(target)
	await frames(2)
	var before: int = room.combat.health
	var previous := impacts.size()
	hero.holster_remaining = 1.0
	hero.update_combat_mode()
	assert(gun.request_fire(hero.global_position.direction_to(target)))
	var pressed_at := Engine.get_physics_frames()
	var release_tick := roundi(held / STEP)
	for i in 90:
		if i == release_tick and not far:
			gun.release_charge()
		_advance_mouse(target)
		if impacts.size() > previous:
			break
		await physics_frame
	assert(impacts.size() == previous + 1 and impacts[-1].actor == core.name)
	assert(room.combat.health == before - expected and impacts[-1].damage == expected)
	assert(is_equal_approx(emissions[-1].reach, reach))
	if far:
		assert(absi(int(emissions[-1].tick) - pressed_at - 48) <= 1)
	print("PULSE_CORE reach=", reach, " damage=", expected)
	return true


func _first_pulse_target(probe: WAVE, space: PhysicsDirectSpaceState2D, reach: float) -> int:
	var travelled := 0.0
	while travelled < reach:
		var step := minf(WAVE.SPEED * STEP, reach - travelled)
		var motion := Vector2.from_angle(probe.global_rotation) * step
		var hit := probe.first_contact(space, motion, 4 | gun.extra_pulse_target_mask)
		var wall := probe.first_contact(space, motion, 1)
		if not wall.is_empty() and (hit.is_empty() or wall.fraction <= hit.fraction):
			return 0
		if not hit.is_empty():
			return int(hit.collider_id)
		travelled += step
		probe.global_position += motion
	return 0


func _eye_review() -> bool:
	hero.set_physics_process(true)
	key(KEY_R)
	assert(await settle_frontal_opening_fixture())
	assert(await until(func(): return stride.state == stride.State.IDLE, 140))
	_place_live(DEMO_ROOT, 3, DEMO_HERO)
	stride.debug = false
	await frames(3)
	room.combat.hit_shell(room.skills.hurtboxes[3], ceili(room.combat.combat_health / 2.0), 0)
	display_stage = "哨机残头复电"
	print("PULSE_TAKE eye ", Engine.get_process_frames())
	assert(await until(func(): return turret.state == turret.State.LOCK, 140))
	assert(await _break_eye())
	display_stage = "红眼一发报废 · 激光取消"
	await frames(12)
	print("PULSE_END eye ", Engine.get_process_frames())
	return true


func _timing_and_retry() -> bool:
	_clear_log()
	var point := hero.global_position + Vector2.RIGHT * 75.0
	_aim_pulse(point)
	assert(gun.request_fire(Vector2.RIGHT))
	gun.release_charge()
	for i in 18:
		_advance_mouse(point)
		await physics_frame
		if emissions.size() == 1:
			break
	assert(emissions.size() == 1)
	assert(gun.request_fire(Vector2.RIGHT))
	gun.release_charge()
	assert(not gun.request_fire(Vector2.RIGHT))
	for i in 55:
		_advance_mouse(point)
		await physics_frame
	assert(emissions.size() == 2 and is_equal_approx(emissions[1].reach, 100.0))
	assert(emissions[1].tick - emissions[0].tick == TICK_INTERVAL)
	_clear_log()
	assert(gun.request_fire(Vector2.RIGHT))
	gun.release_charge()
	for i in 8:
		_advance_mouse(point)
		await physics_frame
	assert(emissions.size() == 1 and gun.state == gun.State.IDLE)
	assert(hero.set_attack_mode(hero.AttackMode.SCATTER))
	await frames(3)
	assert(hero.set_attack_mode(hero.AttackMode.LASER))
	assert(gun.request_fire(Vector2.RIGHT))
	gun.release_charge()
	for i in 19:
		_advance_mouse(point)
		await physics_frame
	assert(emissions.size() == 2 and emissions[1].tick - emissions[0].tick == TICK_INTERVAL)
	print("PULSE_SWITCH_INTERVAL_PASS")
	for i in 9:
		_advance_mouse(point)
		await physics_frame
	assert(gun.request_fire(Vector2.RIGHT))
	gun.release_charge()
	hero.die_from_environment()
	key(KEY_R)
	assert(room.stage == room.Stage.COMBAT and not hero.is_dead and gun.state == gun.State.IDLE)
	assert(not gun.release_requested and is_equal_approx(gun.minimum_shot_interval, 0.40))
	_clear_log()
	display_stage = "R 重试 · 首发恢复"
	print("PULSE_TAKE retry ", Engine.get_process_frames())
	point = hero.global_position + Vector2.RIGHT * 75.0
	_tap_pulse(point)
	_advance_mouse(point)
	assert(await until(func(): return emissions.size() == 1, 4))
	await frames(24)
	assert(emissions.size() == 1)
	print("PULSE_END retry ", Engine.get_process_frames())
	print("PULSE_RETRY_AND_BUFFER_PASS")
	return true


func _pulse_caption() -> void:
	var caption := display_stage
	if caption == "哨机残头复电" and turret.break_count > 0:
		caption = "红眼一发报废 · 激光取消"
	bench_label.text = "%s   Boss %d/%d" % [caption, room.combat.health, room.combat.combat_health]
