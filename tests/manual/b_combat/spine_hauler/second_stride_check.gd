extends "second_suction_check.gd"

const ART := preload("claw_stride_art.gd")
const SKILL := preload("second_skills.gd")
const SCREEN_ROOT := Vector2(160, 40)
const SCREEN_PLAYER := Vector2(-123, 50)
const SCREEN_TURNS := ["E_SE", "SE_S", "S_SW"]

var stride
var bench_label := Label.new()
var shot := ""
var max_drift := 0.0


func run() -> void:
	create_timer(135.0, true, false, true).timeout.connect(func(): quit(1))
	assert(await open_room())
	room.preview_movement_only = true
	stride = room.stride
	assert(await start_suction())
	assert(await walk_to(COVER))
	assert(await until(func(): return room.stage == room.Stage.CLIMB, 320))
	assert(await walk_to(Vector2(866, 14), 400))
	assert(await until(func(): return room.stage == room.Stage.COMBAT, 430))
	assert(room.entry_frame == 170 and room._tail_landed() and stride.state == stride.State.LANDING)
	assert(await until(func(): return stride.state == stride.State.RISE, 15))
	await capture("stride_entry")
	print("EIGHT_WAY_ENTRY_PASS")
	_fixed_camera()
	physics_frame.connect(_watch_motion)
	assert(await _stationary_turn())
	assert(await _around_valve())
	assert(await _valve_stop())
	assert(await _attack_handoff(SKILL.Skill.DASH, "冲刺"))
	assert(await _dash_into_valve())
	assert(await _attack_handoff(SKILL.Skill.FIRE, "直立吐火"))
	assert(await _valve_corner_replan())
	assert(await _combat_pressure())
	assert(await _combat_turn_speed())
	shot = "按 R 重试"
	key(KEY_R)
	assert(stride.state == stride.State.LANDING and stride.turn_history.is_empty() and stride.trail.is_empty())
	assert(stride.blocked_turns.is_empty() and stride.wanted == stride.direction)
	assert(room.entry.visible and room.entry_frame == 170)
	assert(await until(func(): return stride.state == stride.State.RISE, 15))
	assert(not room.entry.visible)
	print("EIGHT_WAY_R_PASS   planted_error_native_px=", max_drift)
	assert(max_drift <= 1.0)
	print("SECOND_STRIDE_PASS")
	await frames(16)
	quit()


func _fixed_camera() -> void:
	room.set_process(false)
	room.camera.position_smoothing_enabled = false
	room.camera.zoom = Vector2.ONE * 0.99
	_lock_camera()
	room.panel.hide()
	var layer := CanvasLayer.new()
	layer.layer = 60
	root.add_child(layer)
	layer.add_child(bench_label)
	bench_label.position = Vector2(20, 18)
	bench_label.add_theme_font_override("font", room.FONT)
	bench_label.add_theme_font_size_override("font_size", 18)
	bench_label.add_theme_constant_override("outline_size", 6)


func _lock_camera() -> void:
	room.camera.global_position = room.second.to_global(Vector2(210, 25))
	room.camera.force_update_scroll()


func _place(boss_at: Vector2, heading: int, player_at: Vector2, skills_enabled := false) -> bool:
	shot = ""
	room.preview_movement_only = not skills_enabled
	room._restart_at(room.Stage.COMBAT)
	_lock_camera()
	hero.global_position = room.second.to_global(player_at)
	stride.attack_window = Callable()
	assert(await until(func(): return stride.state == stride.State.IDLE, 140))
	stride.origin = room.second.to_global(boss_at)
	stride.direction = heading
	stride.wanted = heading
	for hand in stride.pins:
		hand.clear()
	stride._enter_idle()
	stride.debug = true
	assert(stride._both_planted())
	return true


func _stationary_turn() -> bool:
	assert(await _place(SCREEN_ROOT, 0, SCREEN_PLAYER))
	shot = "原地等待"
	print("TAKE_BEGIN turn ", Engine.get_process_frames())
	assert(await until(func(): return stride.turns >= 3 and stride.half_count >= 1, 335))
	assert(stride.turn_history.slice(0, 3) == SCREEN_TURNS)
	await frames(22)
	print("TAKE_END turn ", Engine.get_process_frames(), " route=", stride.turn_history)
	return true


func _around_valve() -> bool:
	assert(await _place(SCREEN_ROOT, 0, Vector2(78, 41)))
	shot = "绕阀换步"
	print("TAKE_BEGIN around ", Engine.get_process_frames())
	for point: Vector2 in [Vector2(70, 152), Vector2(-64, 152), SCREEN_PLAYER]:
		assert(await walk_to(point, 125))
	assert(await until(func(): return stride.direction in [3, 4] and stride.turns >= 3, 475))
	await frames(20)
	print("TAKE_END around ", Engine.get_process_frames(), " route=", stride.turn_history)
	return true


func _valve_stop() -> bool:
	assert(await _place(Vector2(161, 80), 3, SCREEN_PLAYER))
	shot = "阀角停步"
	print("TAKE_BEGIN valve ", Engine.get_process_frames())
	assert(await until(func(): return stride.stop_count > 0 and stride.state == stride.State.IDLE, 310))
	var stopped: Vector2 = stride.origin
	var old_halves: int = stride.half_count
	await frames(22)
	assert(stopped.is_equal_approx(stride.origin) and stride._both_planted())
	shot = "让出通路"
	for point: Vector2 in [Vector2(-120, -85), Vector2(58, -145), Vector2(245, -125)]:
		assert(await walk_to(point, 125))
	assert(await until(func(): return stride.half_count > old_halves and stride.origin.distance_to(stopped) > 18.0, 330))
	await frames(18)
	print("TAKE_END valve ", Engine.get_process_frames(), " parked=", room.second.to_local(stopped),
		" resumed=", room.second.to_local(stride.origin))
	return true


func _valve_corner_replan() -> bool:
	assert(await _place(Vector2(180.40, 86.80), 3, Vector2(-70, 40)))
	shot = "阀角换位"
	var start_tick := Engine.get_physics_frames()
	var player_at := hero.global_position
	var passes_corner := func(): return stride.direction == 4 and room.second.to_local(stride.origin).x < 140.0
	assert(await until(passes_corner, 460), stride.debug_line())
	assert(hero.global_position.is_equal_approx(player_at) and stride.turn_history.has("SW_W"))
	print("VALVE_CORNER_PASS ticks=", Engine.get_physics_frames() - start_tick, " origin=", room.second.to_local(stride.origin))
	return true


func _combat_pressure() -> bool:
	assert(await _place(Vector2(520, 30), 7, Vector2(648.7754, -18.01416), true))
	shot = "连续近战"
	var skills = room.skills
	var axis := Vector2.from_angle(stride.direction * PI / 4.0)
	var player_at := hero.global_position
	assert(room.combat.body_fits(player_at, room.combat.player_radius))
	hero.global_position = player_at
	hero.invulnerability_remaining = 20.0
	stride.attack_window = skills.try_start
	skills.available_at = skills.clock
	assert(await until(func(): return skills.active == SKILL.Skill.CLAW, 28))
	var follow_ups := PackedFloat32Array()
	for recovery in [1, 2]:
		assert(await until(func(): return skills.recoveries >= recovery, 230))
		var finished_at: float = skills.clock
		assert(await until(func(): return skills.active == SKILL.Skill.CLAW, 30))
		follow_ups.append(skills.clock - finished_at)
	assert(hero.global_position.is_equal_approx(player_at))
	print("CLOSE_PRESSURE_PASS gaps=", follow_ups)

	assert(await _place(Vector2(520, 30), 7, Vector2(670, 20), true))
	shot = "冷却中追击"
	var head: Vector2 = stride._head()
	var ahead := head + axis * 174.0
	player_at = Vector2.INF
	for lateral: float in [0.0, -24.0, 24.0, -48.0, 48.0, -72.0, 72.0]:
		var candidate := ahead + axis.orthogonal() * lateral
		if room.combat.body_fits(candidate, room.combat.player_radius) and room.combat.cast_wall(head, candidate).is_empty():
			player_at = candidate
			break
	assert(player_at.is_finite())
	hero.global_position = player_at
	stride.attack_window = skills.try_start
	skills.next_time.fill(skills.clock + 5.0)
	var start_at: Vector2 = stride.origin
	assert(await until(func(): return stride.origin.distance_to(start_at) >= 24.0, 115))
	assert(skills.active == SKILL.Skill.NONE)
	print("COOLDOWN_PURSUIT_PASS travel=", stride.origin.distance_to(start_at))
	return true


func _combat_turn_speed() -> bool:
	assert(await _place(SCREEN_ROOT, 0, SCREEN_PLAYER, true))
	shot = "战斗转身"
	assert(await until(func(): return stride.state == stride.State.TURN, 135))
	var start := Engine.get_physics_frames()
	var normal_seconds := ART.motion_count(stride.clip) / ART.motion_fps(stride.clip)
	var expected := normal_seconds if stride.clip.begins_with("compact/") else normal_seconds / 1.95
	var completed_turns: int = stride.turns
	assert(await until(func(): return stride.turns > completed_turns, ceili(expected * 60.0) + 3))
	var elapsed := (Engine.get_physics_frames() - start) / 60.0
	assert(absf(elapsed - expected) <= 1.0 / 60.0 + 0.001)
	print("COMBAT_TURN_TIMING_PASS seconds=", elapsed, " expected=", expected)
	return true


func _attack_handoff(skill: int, label: String) -> bool:
	assert(await _place(Vector2(320, 35), 7, Vector2(755, -68), true))
	var skills = room.skills
	skills.available_at = INF
	shot = "追击中接" + label
	print("TAKE_BEGIN ", skills.CLIPS[skill], " ", Engine.get_process_frames())
	assert(await until(func(): return stride.state == stride.State.WALK and stride.frame in [6, 22], 145))
	var head: Vector2 = stride._head()
	var axis := Vector2.from_angle(stride.direction * PI / 4.0)
	skills.available_at = 0.0
	var selected := false
	for length: float in [250.0, 276.0, 214.0, 188.0, 164.0]:
		for side: float in [0.0, 23.0, -23.0, 38.0, -38.0]:
			var at := head + axis * length + axis.orthogonal() * side
			if not room.combat.body_fits(at, room.combat.player_radius):
				continue
			hero.global_position = at
			if skills.try_start(skill, true):
				selected = true
				break
		if selected:
			break
	assert(selected)
	stride.attack_window = func(_only := 0, preview := false, melee_only := false):
		return skills.try_start(skill, preview, melee_only)
	assert(await until(func(): return skills.active == skill, 170))
	assert(stride.state == stride.State.ACTION)
	var attack_at: Vector2 = skills.origin
	if skill == SKILL.Skill.DASH:
		var player: Vector2 = hero.global_position
		for sign_value: float in [1.0, -1.0]:
			var dodge := player + axis.orthogonal() * 102.0 * sign_value
			if room.combat.body_fits(dodge, room.combat.player_radius):
				await approach(dodge, true)
				break
	assert(await until(func(): return skills.active == SKILL.Skill.NONE, 245))
	var stopped: Vector2 = skills.origin
	var handoff_error: float = stopped.distance_to(stride.origin)
	assert(handoff_error < 0.01)
	assert(stride.state == stride.State.IDLE and stride._both_planted())
	if skill == SKILL.Skill.DASH:
		assert(stopped.distance_to(attack_at) > 35.0)
	else:
		assert(skills.last_fire_count == 1 and skills.last_fire_frame == 25)
	skills.available_at = INF
	stride.attack_window = Callable()
	var ahead: Vector2 = stride._head() + axis * 338.0
	if room.combat.body_fits(ahead, room.combat.player_radius):
		hero.global_position = ahead
	assert(await until(func(): return stride.state == stride.State.WALK, 245))
	await frames(18)
	print("TAKE_END ", skills.CLIPS[skill], " ", Engine.get_process_frames(), " root_error=", handoff_error)
	return true


func _dash_into_valve() -> bool:
	assert(await _place(Vector2(210.5313, -6.739014), 3, Vector2(-48.82324, 87.65869), true))
	var skills = room.skills
	skills.available_at = 0.0
	shot = "冲刺撞阀"
	print("TAKE_BEGIN impact ", Engine.get_process_frames())
	assert(skills.try_start(SKILL.Skill.DASH))
	stride.attack_window = skills.try_start
	assert(await until(func(): return skills.last_contact.is_finite(), 90))
	assert(skills.dash_stop.get("wall", false) and skills.dash_stop.obstacle == "Valve4")
	var contact: Vector2 = skills.last_contact
	var stopped: Vector2 = skills.origin
	assert(await until(func(): return skills.active == SKILL.Skill.NONE, 145))
	assert(stopped.is_equal_approx(stride.origin) and stride._both_planted())
	assert(stopped.is_equal_approx(stride.art.global_position))
	assert(stride.stance_fits(stride.art.presented_pose, stride.art.global_transform))
	assert(room._valve_center(room.covers[-1]).distance_to(contact) < 72.0)
	assert(await until(func(): return stopped.distance_to(stride.origin) >= 18.0, 220))
	await frames(22)
	print("TAKE_END impact ", Engine.get_process_frames(), " valve_contact=", room.second.to_local(contact),
		" next_step=", stopped.distance_to(stride.origin))
	return true


func _watch_motion() -> void:
	if shot.is_empty() or not stride.art.visible or stride.state == stride.State.ACTION:
		var skill_text: String = room.skills.debug_line() if room.skills.active != SKILL.Skill.NONE else ""
		bench_label.text = shot + "   " + skill_text
		return
	var skin = stride.art
	var hull: PackedVector2Array
	if stride.body_chain.following():
		hull = stride.body_chain.ground
	else:
		hull = skin.global_transform * ART.ground_sections(
			stride.shown_clip, stride.shown_direction, stride.shown_frame)
	for i in hull.size():
		assert(hull[i].distance_to(room.boss.parts[i].global_position) < 0.01)
	assert(is_zero_approx(skin.global_rotation))
	assert(absf(skin.global_scale.x - stride.pixel_scale) < 0.001 and absf(skin.global_scale.y - stride.pixel_scale) < 0.001)
	if stride.state in [stride.State.START, stride.State.WALK, stride.State.TURN, stride.State.STOP]:
		assert(stride._hull_fits(hull, false))
		for side in 2:
			for toe in stride.pins[side].size():
				var drift: float = stride.pins[side][toe].distance_to(skin.visible_tips[side][toe]) / stride.pixel_scale
				max_drift = maxf(max_drift, drift)
				assert(drift <= 1.0)
	bench_label.text = "%s   %s   落点误差 %.2f px" % [shot, stride.debug_line(), max_drift]


func walk_to(local: Vector2, limit := 210, reached := Callable()) -> bool:
	var goal: Vector2 = room.second.to_global(local)
	for i in limit:
		if not hero.controls_enabled or hero.global_position.distance_to(goal) <= 9.0 or (reached.is_valid() and reached.call()):
			break
		release_movement()
		press_direction(hero.global_position.direction_to(goal))
		await physics_frame
	release_movement()
	if reached.is_valid() and reached.call():
		return true
	if hero.global_position.distance_to(goal) > 9.0:
		print("STRIDE_WALK_BLOCKED goal=", local, " at=", room.second.to_local(hero.global_position))
		return false
	return true
