extends "second_stride_check.gd"

const DEMO_ROOT := Vector2(195.61, 95.532)
const DEMO_HERO := Vector2(-46.46, 137.631)
const WAVE := preload("res://scenes/weapons/directional_pulse/wave.gd")
var mechanism
var turret
var observed_skill := 0


func run() -> void:
	create_timer(85.0, true, false, true).timeout.connect(func(): quit(1))
	assert(await open_room())
	room.preview_remnant_laser = true
	stride = room.stride
	mechanism = stride.cover_pivot
	turret = room.skills.remnant
	_fixed_camera()
	physics_frame.connect(_caption)
	assert(await start_suction())
	assert(await walk_to(COVER))
	assert(await until(func(): return room.stage == room.Stage.CLIMB, 320))
	assert(await walk_to(Vector2(866, 14), 400))
	assert(await until(func(): return room.stage == room.Stage.COMBAT, 440))
	print("TAKE_ENTRY ", Engine.get_process_frames())
	assert(await until(func(): return stride.state == stride.State.IDLE, 140))
	print("TAKE_STAGE ", Engine.get_process_frames())
	_place_live(DEMO_ROOT, 3, DEMO_HERO)
	assert(await _cover_and_pivot())
	assert(await _break_eye())
	print("TAKE_END ", Engine.get_process_frames())
	assert(await _edge_choices())
	assert(await _restart_cleanup())
	print("SECOND_COVER_REMNANT_PASS")
	await frames(8)
	quit()


func _lock_camera() -> void:
	room.camera.global_position = room.second.to_global(Vector2(150, 42))
	room.camera.zoom = Vector2.ONE * 0.89
	room.camera.force_update_scroll()


func _place_live(at: Vector2, heading: int, player_at: Vector2) -> void:
	stride.origin = room.second.to_global(at)
	stride.direction = heading
	stride.wanted = heading
	hero.global_position = room.second.to_global(player_at)
	for hand in stride.pins:
		hand.clear()
	stride._enter_idle()
	stride.retry_left = INF
	stride.debug = true
	room.skills.available_at = INF
	stride.attack_window = room.skills.try_start


func _cover_and_pivot() -> bool:
	var skills = room.skills
	shot = "货厢残头 · 半血复电"
	await frames(4)
	var maximum: int = room.combat.combat_health
	room.combat.hit_shell(skills.hurtboxes[3], ceili(maximum / 2.0) - 1, 0)
	assert(not turret.pending and turret.state == turret.State.OFF)
	room.combat.hit_shell(skills.hurtboxes[3], 1, 0)
	assert(turret.pending and room.combat.health * 2 <= maximum)
	assert(await until(func(): return turret.state == turret.State.LOCK, 140))
	shot = "红线锁向 · 阀背有掩护"
	var locked_axis: Vector2 = turret.axis
	var lock_start := Engine.get_physics_frames()
	assert(await until(func(): return turret.shot_count == 1, 30))
	var lock_time := (Engine.get_physics_frames() - lock_start) / 60.0
	assert(absf(lock_time - 0.348) <= 1.0 / 60.0 + 0.001)
	assert(turret.axis.is_equal_approx(locked_axis) and turret.reboot_count == 1)
	assert(turret.last_shot.wall.get("collider") == room.covers[-1].get_parent())
	assert(not turret.last_shot.player and hero.health == hero.max_health)
	print("BLOCKED_LASER_PASS ", room.second.to_local(turret.last_shot.at))
	shot = "同一座阀 · 扣地换侧"
	stride.retry_left = 0.0
	assert(await until(func(): return stride.state == stride.State.PIVOT, 90))
	var pivot_start := Engine.get_physics_frames()
	var pivot_seconds := ART.motion_count(stride.clip) / ART.motion_fps(stride.clip)
	print("PIVOT_START ", stride.clip)
	var peak := 0.0
	var mounted := Vector2.INF
	while stride.state == stride.State.PIVOT:
		if stride.frame >= 8 and stride.frame <= 23:
			var side := ART.SIDES.find(stride.art.presented_pose.anchor_side)
			for toe in 3:
				peak = maxf(peak, mechanism.last_support[toe].distance_to(stride.art.visible_tips[side][toe])
					/ stride.pixel_scale)
			var bay: Vector2 = stride.art.global_transform * (ART.socket(stride.art.presented_pose.rear_segments[0]) + Vector2(0,-12))
			mounted = turret.global_position
			assert(bay.distance_to(mounted) < 0.01)
		if stride.frame >= 33:
			skills.available_at = 0.0
		await physics_frame
	var pivot_time := (Engine.get_physics_frames() - pivot_start) / 60.0
	assert(absf(pivot_time - pivot_seconds / 1.65) <= 1.0 / 60.0 + 0.001)
	assert(peak < 1.0 and mounted.is_finite() and mechanism.finished == 1)
	assert(mechanism.last_support.size() == 3 and mechanism.outer_contact.size() == 3 and not mechanism.scuffs.is_empty())
	print("PIVOT_HANDOFF_PASS drift=", peak, " dir=", stride.direction, " at=", room.second.to_local(stride.origin))
	print("FASTER_PIVOT_AND_LOCK_PASS pivot_seconds=", pivot_time, " laser_lock_seconds=", lock_time)
	shot = "落爪后 · 继续选招"
	var at: Vector2 = stride.origin
	var travel := 0.0
	for tick in 300:
		if skills.active != SKILL.Skill.NONE:
			break
		travel = maxf(travel, at.distance_to(stride.origin))
		if tick == 159:
			assert(travel >= 16.0)
		await physics_frame
	assert(skills.active != SKILL.Skill.NONE)
	observed_skill = skills.active
	print("NEXT_SKILL ", skills.CLIPS[observed_skill])
	if observed_skill == SKILL.Skill.BREATH:
		for point in skills.shelter:
			await approach(point)
		assert(await until(func(): return skills.frame >= 37 and skills.active == SKILL.Skill.BREATH, 260))
		assert(skills.patches.size() == 1)
		var feet: Vector2 = room.runner.feet.global_position
		assert(not skills.breath.burning(skills.patches[0], feet))
		assert(hero.health > 0)
	else:
		assert(await until(func(): return skills.frame >= 16, 70))
	await frames(10)
	skills.available_at = INF
	assert(await until(func(): return skills.active == SKILL.Skill.NONE, 200))
	return true


func _break_eye() -> bool:
	var skills = room.skills
	stride.retry_left = INF
	hero.health = hero.max_health
	shot = "脉冲瞄准 · 暴露的红眼"
	var aim: Vector2 = turret.global_position
	var bait := aim + Vector2(108, 14)
	assert(room.combat.body_fits(bait, room.combat.player_radius))
	hero.global_position = bait
	assert(await until(func(): return turret.state == turret.State.TRACKING, 55))
	assert(await until(func(): return turret.state == turret.State.LOCK, 37))
	assert(turret.eye.health == 1)
	var found := false
	var probe := WAVE.new()
	root.add_child(probe)
	probe.set_physics_process(false)
	var space := room.get_world_2d().direct_space_state as PhysicsDirectSpaceState2D
	for d: float in [-0.7, -1.0, -0.4, -1.25, -0.15, 0.08, 0.35, 0.65, 1.0, -1.5, 1.25, -1.8, -2.0, -2.25]:
		var point := Vector2(turret.eye.global_position) + Vector2.from_angle(d) * 87.0
		if not room.combat.body_fits(point, room.combat.player_radius):
			continue
		hero.global_position = point
		var target: Vector2 = turret.eye.global_position
		hero.aim_at(target)
		var muzzle := _pulse_muzzle(target)
		if muzzle.blocked:
			continue
		probe.global_position = muzzle.position
		probe.global_rotation = Vector2(muzzle.axis).angle()
		if _pulse_target(probe, space, target) == turret.eye.get_instance_id():
			found = true
			break
	probe.queue_free()
	assert(found)
	var shots: int = turret.shot_count
	var body_health: int = room.combat.health
	var resolved: Array[Node2D] = []
	hero.pulse_gun.wave_resolved.connect(func(_kind, _at, actor, _damage): resolved.append(actor), CONNECT_ONE_SHOT)
	var target: Vector2 = turret.eye.global_position
	hero.aim_at(target)
	hero.pulse_gun.pending_direction = hero.global_position.direction_to(target)
	hero.pulse_gun.launch_wave(target, 100.0)
	if not await until(func(): return turret.break_count == 1, 25):
		print("PULSE_BLOCKED ", resolved, " eye=", turret.eye.health, " sector=", turret.sector)
		return false
	assert(not resolved.is_empty() and resolved[0] == turret.eye and turret.shot_count == shots)
	assert(room.combat.health == body_health and turret.warning.is_empty() and turret.fired.is_empty())
	shot = "红眼报废 · 本场保持损毁"
	assert(await until(func(): return turret.state == turret.State.WRECK, 68))
	assert(await _skill_after_wreck())
	assert(turret.reboot_count == 1 and turret.shot_count == shots and turret.eye.health == 0)
	print("EYE_PULSE_LOCK_CANCEL_PASS")
	return true


func _skill_after_wreck() -> bool:
	var skills = room.skills
	assert(await until(func(): return skills.patches.is_empty(), 240))
	var head: Vector2 = stride._head()
	var axis := Vector2.from_angle(stride.direction * TAU / 8.0)
	skills.available_at = 0.0
	skills.decision_age = 0.0
	for attack in [SKILL.Skill.FIRE, SKILL.Skill.CLAW, SKILL.Skill.TAIL]:
		for distance: float in [165.0, 195.0, 140.0, 112.0, 92.0]:
			for lateral: float in [0.0, 22.0, -22.0, 48.0, -48.0]:
				var target := head + axis * distance + axis.orthogonal() * lateral
				if not room.combat.body_fits(target, room.combat.player_radius):
					continue
				if skills.patches.any(func(patch): return skills.breath.burning(patch, target)):
					continue
				hero.global_position = target
				if not skills.try_start(attack, true):
					continue
				assert(skills.try_start(attack))
				assert(await until(func(): return skills.frame >= 15, 60))
				assert(turret.state == turret.State.WRECK)
				for sign_value: float in [-1.0, 1.0]:
					var dodge := target + axis.orthogonal() * 100.0 * sign_value
					if room.combat.body_fits(dodge, room.combat.player_radius) and room.combat.cast_wall(target, dodge).is_empty():
						await approach(dodge, true)
						break
				skills.available_at = INF
				assert(await until(func(): return skills.active == SKILL.Skill.NONE, 150))
				print("WRECK_PERSISTS_DURING ", skills.CLIPS[attack])
				return true
	# A successful flank can leave the head facing a rail. Release the
	# aiming fixture's movement lock and let combat find the next stance.
	hero.global_position = room.second.to_global(DEMO_HERO)
	stride.retry_left = 0.0
	if not await until(func(): return skills.active != SKILL.Skill.NONE, 720):
		return false
	var chosen: int = skills.active
	if not await until(func(): return skills.active == chosen and skills.frame >= 15, 300):
		return false
	assert(turret.state == turret.State.WRECK)
	skills.available_at = INF
	if not await until(func(): return skills.active == SKILL.Skill.NONE, 360):
		return false
	print("WRECK_PERSISTS_DURING ", skills.CLIPS[chosen])
	return true


func _pulse_muzzle(target: Vector2) -> Dictionary:
	var gun = hero.pulse_gun
	var state: int = gun.state
	var facing: Vector2 = gun.locked_direction
	var aim := hero.global_position.direction_to(target)
	gun.state = gun.State.FIRING
	gun.locked_direction = aim
	var muzzle: Dictionary = hero.get_shot_origin(1)
	var adjusted := Vector2(muzzle.position).direction_to(target)
	if not aim.is_equal_approx(adjusted):
		gun.locked_direction = adjusted
		muzzle = hero.get_shot_origin(1)
		adjusted = Vector2(muzzle.position).direction_to(target)
	gun.state = state
	gun.locked_direction = facing
	muzzle.axis = adjusted
	return muzzle


func _pulse_target(wave: WAVE, space: PhysicsDirectSpaceState2D, target: Vector2) -> int:
	var step := wave.global_position.direction_to(target) * (WAVE.SPEED / 60.0)
	for i in 14:
		var hit := wave.first_contact(space, step, 4)
		var wall := wave.first_contact(space, step, 1)
		if not wall.is_empty() and (hit.is_empty() or wall.fraction <= hit.fraction):
			return 0
		if not hit.is_empty():
			return int(hit.collider_id)
		wave.global_position += step
	return 0


func _edge_choices() -> bool:
	shot = ""
	_place_live(DEMO_ROOT, 3, DEMO_HERO)
	mechanism.cooldown = 0.0
	mechanism.reconsider = 0.0
	await frames(93)
	var plan: Dictionary = mechanism.pick()
	assert(not plan.is_empty() and plan.valve == room.covers[-1] and plan.clip == "pivot/SW_S")
	assert(not stride._preflight("pivot/SW_W", 0, 35, stride.origin))
	_place_live(Vector2(-128.476, 39.594), 0, Vector2(23.678, 155.055))
	mechanism.reconsider = 0.0
	await frames(93)
	assert(mechanism.cover == room.covers[-1] and mechanism.blocked_for >= 1.5)
	assert(not stride._preflight("pivot/E_NE", 0, 35, stride.origin))
	assert(not stride._preflight("pivot/E_SE", 0, 35, stride.origin))
	assert(mechanism.pick().is_empty() and stride.state == stride.State.IDLE)
	hero.global_position = room.second.to_global(Vector2(-124, -90))
	await frames(3)
	assert(mechanism.cover == null and mechanism.blocked_for == 0.0)
	print("PIVOT_EDGE_CHOICES_PASS")
	return true


func _restart_cleanup() -> bool:
	hero.die_from_environment()
	await frames(2)
	assert(hero.is_dead and turret.fired.is_empty())
	key(KEY_R)
	assert(room.stage == room.Stage.COMBAT and turret.state == turret.State.OFF and not turret.pending)
	assert(turret.shot_count == 0 and turret.warning.is_empty() and turret.reboot_count == 0)
	assert(mechanism.scuffs.is_empty() and mechanism.cover == null and mechanism.finished == 0)
	print("RETRY_CLEAN_PASS")
	return true


func _caption() -> void:
	if not is_instance_valid(turret):
		return
	var name: String = turret.LABELS[turret.state]
	bench_label.text = "%s   %s   %s   小一 %d/%d" % [
		shot, "%s F%02d" % [name, turret.frame + 1] if not name.is_empty() else "",
		stride.debug_line() if stride.state == stride.State.PIVOT else "", hero.health, hero.max_health]
