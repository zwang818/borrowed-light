extends SceneTree
## A reactive F6 operator. Every gameplay mutation comes from the ordinary player input path.

const SCENE := "res://tests/manual/b_combat/thorax_mainframe/thorax_mainframe_playtest.tscn"
const NAV := preload("res://tests/manual/b_combat/thorax_mainframe/four_phase/playthrough_navigation.gd")
const MATCH_LIMIT := 60 * 360
const TAP_REACH := 100.0
const THERMAL_REACH := 116.0
const CHARGE_REACH := 220.0
const HUMAN_REACTION := 4

enum Weapon { PULSE, SCATTER, THERMAL }

var room
var boss
var player
var navigator: NAV
var variant := "mixed"
var played_forms: Array[int] = []
var damage_from := {"pulse": 0, "scatter": 0, "thermal": 0}
var overload_burn_damage := 0
var active_weapon := Weapon.PULSE
var holding := false
var hold_weapon := Weapon.PULSE
var aim := Vector2.INF
var release_after := -1
var selected_at := -100
var touched_seat := false
var retained_regions: Array[PackedVector2Array] = []
var retained_attack: StringName
var last_phase := -1
var last_form := -1
var last_player_health := -1
var last_progress: Array[int] = []
var last_state_at := 0
var signal_count := 0
var begin_count := 0
var down_count := 0
var retry_count := 0
var lock_tick := -100
var match_tick := 0
var last_service := []
var dual_aim_seen := false
var dual_strike_seen := false
var cleaners_seen := false
var cleaners_down := false
var interrupted_mask := 0
var revived_mask := 0
var service_overlap := false


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var arguments := OS.get_cmdline_user_args()
	if "zero_pressure" in arguments:
		variant = "zero_pressure"
	elif "retry" in arguments:
		variant = "retry"
	elif "dual" in arguments:
		variant = "dual"
	var fixture := load(SCENE) as PackedScene
	if fixture == null:
		fail("Could not load the normal F6 entry")
		return
	room = fixture.instantiate()
	root.add_child(room)
	current_scene = room
	if not await await_room():
		fail("The real F6 room did not become ready")
		return
	boss = room.boss
	player = room.player
	navigator = NAV.new(player, room.arena_bounds)
	room.encounter_completed.connect(func(): signal_count += 1)
	room.encounter_started.connect(func(): begin_count += 1)
	room.player_failed.connect(func(): down_count += 1)
	room.encounter_reset.connect(func(): retry_count += 1)
	boss.weapon_contact.connect(observe_contact)
	player.pulse_gun.wave_resolved.connect(observe_pulse_trace)
	if "record" in arguments:
		label_recording()
	if variant == "zero_pressure" and not await spend_initial_pressure():
		fail("The eight normal scatter inputs could not spend the initial pressure")
		return
	if variant == "retry":
		if not await play_death_and_retry():
			fail("The failure/retry recording could not reproduce a real death and restart")
			return
	else:
		if not await play_match():
			fail("The complete F6 match did not reach CoreExit")
			return
	stop_inputs()
	await ticks(60)
	room.queue_free()
	await process_frame
	# Fixed-FPS test frames can finish before the audio thread releases both
	# looping tracks. Let the mixer drain after the room leaves the tree.
	if DisplayServer.get_name() == "headless":
		OS.delay_msec(65)
		await process_frame
	quit(0)


func await_room() -> bool:
	for tick in 1800:
		if room.entry_ready:
			return true
		await physics_frame
	return false


func label_recording() -> void:
	RenderingServer.viewport_set_update_mode(root.get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_ALWAYS)
	process_frame.connect(draw_recording)
	var layer := CanvasLayer.new()
	layer.layer = 75
	root.add_child(layer)
	var label := Label.new()
	label.theme = preload("res://scenes/gameplay/gameplay_ui_theme.tres")
	label.text = "Godot F6 · 自动操作输入"
	label.add_theme_color_override(&"font_shadow_color", Color.BLACK)
	label.add_theme_constant_override(&"shadow_offset_x", 2)
	label.add_theme_constant_override(&"shadow_offset_y", 2)
	layer.add_child(label)
	label.position = Vector2(root.get_visible_rect().end.x - label.get_combined_minimum_size().x - 14.0, 12.0)


func draw_recording() -> void:
	# Windows can skip the normal render pass for an occluded capture window.
	RenderingServer.force_draw(false)


func spend_initial_pressure() -> bool:
	key(KEY_2)
	await ticks(2)
	var starting: int = player.pressure
	if starting != 8 or player.selected_mode != player.AttackMode.SCATTER:
		return false
	var harmless: Vector2 = player.global_position + Vector2.DOWN * 170.0
	for pressure in range(starting, 0, -1):
		mouse(true, harmless)
		mouse(false, harmless)
		await ticks(48)
		if player.pressure != pressure - 1:
			return false
	key(KEY_1)
	await ticks(12)
	print("MAINFRAME_PLAYTHROUGH_ZERO_PRESSURE_READY pressure=", player.pressure)
	return player.selected_mode == player.AttackMode.LASER


func play_match() -> bool:
	print("MAINFRAME_INPUT_START mode=", variant, " video_frame=", Engine.get_process_frames())
	key(KEY_E)
	for tick in MATCH_LIMIT:
		match_tick = tick
		observe_state()
		if player.is_dead:
			return false
		if room.completed:
			var all_forms := played_forms == [1, 2, 3, 4]
			var weapons: bool = damage_from.pulse > 0 and damage_from.scatter > 0 and damage_from.thermal > 0
			if variant == "zero_pressure":
				weapons = damage_from.pulse > 0 and damage_from.scatter == 0 and damage_from.thermal == 0
				weapons = weapons and player.pressure == 0
			var passed := service_route_passed() and all_forms and weapons and signal_count == 1
			print("MAINFRAME_PLAYTHROUGH_", "PASS" if passed else "FAIL",
				" mode=", variant, " frames=", tick, " forms=", played_forms, " damage=", damage_from,
				" pressure=", player.pressure, " hp=", player.health, " completed=", signal_count)
			return passed
		if room.passage_open:
			finish_shot()
			var exit: Node2D = room.map.get_node("Markers/CoreExit")
			navigator.move(exit.global_position, false)
		elif player.controls_enabled:
			play_current_frame()
		else:
			navigator.stop()
			finish_shot()
		await physics_frame
	return false


func play_current_frame() -> void:
	if boss.form == boss.Form.MAINTENANCE:
		play_maintenance()
		return
	# Move into the opening before the advancing light can trap us against the rim.
	if boss.attack_name==&"blackout" and boss.phase in [boss.Phase.WINDUP,boss.Phase.LOCKED,boss.Phase.STRIKE]:
		finish_shot()
		navigator.move(Vector2(boss.attacks.safe_lane.get_center().x+71,player.global_position.y),true)
		return
	# Wait just outside the first row, then walk back across its extinguished tiles.
	if boss.attack_name==&"rows" and boss.phase in [boss.Phase.WINDUP,boss.Phase.LOCKED,boss.Phase.STRIKE]:
		finish_shot()
		var step_back:bool=boss.phase==boss.Phase.STRIKE and boss.elapsed>.38
		navigator.move(Vector2(player.global_position.x,742.0 if step_back else 829.0),true)
		return
	var weak: Array = boss.weak_points()
	var weapon := preferred_weapon(weak)
	var danger := current_danger()
	var goal := objective(weak, weapon, danger)
	var dodging := false
	if not danger.is_empty():
		var safe := navigator.avoid(danger, goal, 14.0)
		if safe.is_finite():
			dodging = not safe.is_equal_approx(goal) or not navigator.safe_at(goal, danger, 14.0)
			goal = safe
	if can_hold_seat() and not dodging:
		goal = seat().global_position
	var moving := navigator.move(goal, dodging or weak.is_empty())
	if weak.is_empty():
		finish_shot()
		return
	var target := choose_weak_point(weak, weapon)
	if not is_instance_valid(target):
		finish_shot()
		return
	operate_weapon(target, weapon, moving, dodging)


func play_maintenance() -> void:
	if boss.phase != boss.Phase.MAINTAIN or player.is_paralyzed():
		finish_shot()
		navigator.stop()
		return
	var service = boss.service
	var danger: Array[PackedVector2Array] = service.danger()
	var attackers: Array[Node2D] = []
	for enemy in service.pair.units:
		if not is_instance_valid(enemy) or enemy.health <= 0 or not (enemy.collision_layer & 4):
			continue
		attackers.append(enemy)
		if enemy.get_encounter_state() in [enemy.WINDUP, enemy.STRIKE]:
			# Read the revealed baton band, including any shortening against a wall.
			var axis: Vector2 = enemy._locked_direction
			var across: Vector2 = axis.orthogonal() * enemy.SWEEP_HALF_WIDTH
			var first: Vector2 = enemy._attack_origin - axis * enemy.SWEEP_BACK_REACH
			var last: Vector2 = enemy._attack_origin + axis * enemy._sweep_reach
			danger.append(PackedVector2Array([first - across, last - across, last + across, first + across]))
	var target := choose_weak_point(attackers, Weapon.PULSE)
	var weapon := Weapon.PULSE
	var here: Vector2 = player.global_position
	# In the recovery test, leave both repair circuits alone until the restored
	# palm and cannon actually fire together. Still dodge and fight the cleaners.
	var waiting := variant == "dual" and not dual_strike_seen
	if not waiting and (target == null or here.distance_to(target.global_position) > 305.0):
		var relay := choose_weak_point(boss.weak_points(), Weapon.PULSE)
		if relay != null:
			target = relay
			var side: Dictionary = service.sides[0 if relay.part_id == &"relay_left" else 1]
			if variant == "mixed" and side.state == "open":
				weapon = Weapon.THERMAL
	var goal := here
	if target != null:
		goal = navigator.shot_position(target.global_position, 78.0, target, danger)
	else:
		# With both covers closed, move into position for the nearest surviving circuit.
		var nearest := INF
		for side in service.sides:
			if side.state != "broken" and here.distance_to(side.controller) < nearest:
				nearest = here.distance_to(side.controller)
				goal = navigator.shot_position(side.controller, 78.0, null, danger)
	if not danger.is_empty():
		var safe := navigator.avoid(danger, goal, 14.0)
		if safe.is_finite():
			goal = safe
	var moving := navigator.move(goal, true)
	if target == null:
		finish_shot()
		return
	# Keep shooting during a sidestep. Both the enemy and the operator may be moving.
	operate_weapon(target, weapon, moving, false)


func preferred_weapon(weak: Array) -> Weapon:
	if variant == "zero_pressure" or boss.phase == boss.Phase.FOCUS:
		return Weapon.PULSE
	if boss.form == boss.Form.PULSE and boss.latches == 0 and player.pressure > 0 and damage_from.scatter < 3:
		return Weapon.SCATTER
	if boss.form == boss.Form.OVERLOAD:
		if overload_burn_damage == 0:
			return Weapon.THERMAL
		if player.pressure > 0:
			return Weapon.SCATTER
	return Weapon.PULSE


func objective(weak: Array, weapon: Weapon, danger: Array) -> Vector2:
	var target := choose_weak_point(weak, weapon)
	if is_instance_valid(target):
		return navigator.shot_position(target.global_position, preferred_distance(weapon), target, danger)
	if boss.form in [boss.Form.PALMS, boss.Form.PULSE]:
		return seat().global_position
	var core: Node2D = room.core_marker
	return navigator.shot_position(core.global_position, preferred_distance(weapon), null, danger)


func preferred_distance(weapon: Weapon) -> float:
	match weapon:
		Weapon.SCATTER: return 70.0
		Weapon.THERMAL: return 88.0
		_: return 93.0


func seat() -> Node2D:
	return room.left_seat if boss.form == boss.Form.PALMS else room.right_seat


func can_hold_seat() -> bool:
	return boss.attack_name in [&"bait", &"heavy"] and boss.phase == boss.Phase.WINDUP and not touched_seat


func current_danger() -> Array[PackedVector2Array]:
	var locked: bool = boss.phase == boss.Phase.LOCKED and match_tick - lock_tick >= HUMAN_REACTION
	var firing: bool = boss.phase == boss.Phase.STRIKE
	var fixed_floor: bool = boss.phase == boss.Phase.WINDUP and boss.attack_name in [&"columns", &"rows"]
	if not locked and not firing and not fixed_floor:
		return []
	if boss.attack_name not in [&"rows",&"blackout"]:
		return retained_regions
	var now: float = boss.attacks.time if firing else 0.0
	var imminent: Array[PackedVector2Array] = []
	for entry: Dictionary in boss.attacks.slices:
		if float(entry.start) <= now + (0.48 if boss.attack_name==&"blackout" else 0.76) and float(entry.end) >= now - 0.04:
			imminent.append(entry.polygon)
	return imminent


func choose_weak_point(weak: Array, weapon: Weapon) -> Node2D:
	var winner: Node2D
	var best := INF
	for part: Node2D in weak:
		var score: float = player.global_position.distance_to(part.global_position)
		if not navigator.shot_clear(player.global_position, part.global_position, part):
			score += 260.0
		if score < best:
			winner = part
			best = score
	return winner


func operate_weapon(target: Node2D, weapon: Weapon, moving: bool, dodging: bool) -> void:
	var at := target.global_position
	var distance: float = player.global_position.distance_to(at)
	if not navigator.shot_clear(player.global_position, at, target) or dodging:
		finish_shot()
		return
	if holding and hold_weapon != weapon:
		finish_shot()
	if active_weapon != weapon or not weapon_selected(weapon):
		request_weapon(weapon)
		return
	if match_tick - selected_at <= 2:
		return
	if holding:
		aim = at
		motion(aim)
		if release_after >= 0 and match_tick >= release_after:
			finish_shot()
		return
	match weapon:
		Weapon.PULSE:
			var gun = player.pulse_gun
			if gun.state != gun.State.IDLE or gun.shot_cooldown_left() > 0.0 or distance > CHARGE_REACH + 14.0:
				return
			if distance > TAP_REACH + 6.0 and moving:
				return
			begin_shot(weapon, at, 1 if distance <= TAP_REACH + 8.0 else 40)
		Weapon.SCATTER:
			if player.scatter_remaining <= 0.0 and distance <= 95.0:
				begin_shot(weapon, at, 1)
		Weapon.THERMAL:
			if distance <= THERMAL_REACH + 8.0:
				begin_shot(weapon, at, -1)


func weapon_selected(weapon: Weapon) -> bool:
	match weapon:
		Weapon.PULSE: return not player.is_thermal_selected() and player.selected_mode == player.AttackMode.LASER
		Weapon.SCATTER: return not player.is_thermal_selected() and player.selected_mode == player.AttackMode.SCATTER
		Weapon.THERMAL: return player.is_thermal_selected()
	return false


func request_weapon(weapon: Weapon) -> void:
	if match_tick - selected_at < 4:
		return
	key([KEY_1, KEY_2, KEY_3][weapon])
	active_weapon = weapon
	selected_at = match_tick


func begin_shot(weapon: Weapon, at: Vector2, hold_ticks: int) -> void:
	holding = true
	hold_weapon = weapon
	aim = at
	release_after = -1 if hold_ticks < 0 else match_tick + hold_ticks
	mouse(true, at)


func finish_shot() -> void:
	if not holding:
		return
	mouse(false, aim)
	holding = false
	release_after = -1


func observe_state() -> void:
	var form: int = boss.form
	var phase: int = boss.phase
	var name: StringName = boss.attack_name
	if form != last_form:
		if form in [1, 2, 3, 4] and not played_forms.has(form) and phase not in [boss.Phase.STANDBY, boss.Phase.INTRO]:
			played_forms.append(form)
			print("MAINFRAME_INPUT_FORM frame=", match_tick, " form=", boss.Form.keys()[form - 1], " feet=", player.global_position)
	last_form = form
	if played_forms.is_empty() and form == boss.Form.PALMS and phase not in [boss.Phase.STANDBY, boss.Phase.INTRO]:
		played_forms.append(form)
	if name != retained_attack or phase in [boss.Phase.READY, boss.Phase.RECOVERY, boss.Phase.WRIST_LOCK,
			boss.Phase.PALM_LOCK, boss.Phase.EXPOSED, boss.Phase.RETURNING, boss.Phase.TRANSITION, boss.Phase.CLOSING]:
		retained_regions.clear()
		retained_attack = name
	var warning: Array[PackedVector2Array] = boss.attacks.warning_regions()
	var active: Array[PackedVector2Array] = boss.attacks.active_regions()
	if not warning.is_empty():
		retained_regions = warning.duplicate()
	if phase == boss.Phase.STRIKE and not active.is_empty() and name in [&"cage",&"snatch"]:
		retained_regions = warning.duplicate()
	if phase != last_phase:
		if phase in [boss.Phase.CAPTURE, boss.Phase.FOCUS, boss.Phase.UNLOCK, boss.Phase.FOCUS_MISSED]:
			print("DIRECTIVE_EVENT frame=",match_tick," phase=",boss.Phase.keys()[phase])
		if phase == boss.Phase.WINDUP:
			touched_seat = false
		if phase == boss.Phase.LOCKED:
			lock_tick = match_tick
			print("MAINFRAME_INPUT_LOCK frame=", match_tick, " attack=", name, " target=", boss.target,
				" player=", player.global_position)
		if phase in [boss.Phase.WRIST_LOCK, boss.Phase.PALM_LOCK, boss.Phase.EXPOSED]:
			var points: Dictionary = {}
			for part in boss.weak_points():
				points[part.name] = part.global_position
			print("MAINFRAME_INPUT_WINDOW frame=", match_tick, " points=", points, " at=", player.global_position)
		last_state_at = match_tick
	if phase in [boss.Phase.WINDUP, boss.Phase.LOCKED] and name in [&"bait", &"heavy"]:
		touched_seat = touched_seat or player.global_position.distance_to(seat().global_position) < 15.0
	last_phase = phase
	if phase == boss.Phase.MAINTAIN:
		var status := []
		var service = boss.service
		# Observe kills during combat only. The transfer into form IV powers down survivors.
		if service.clearing and service.pair.living() == 2:
			cleaners_seen = true
		if cleaners_seen and service.pair.living() == 0:
			cleaners_down = true
		var repairs := 0
		for i in 2:
			var side: Dictionary = service.sides[i]
			if side.state == "repair":
				repairs += 1
			if side.state == "open" and not side.revived:
				interrupted_mask |= 1 << i
			if side.revived:
				revived_mask |= 1 << i
			status.append([side.state, side.hp, side.revived])
		if repairs > 1 or (service.clearing and repairs > 0):
			service_overlap = true
		for enemy in boss.service.pair.units:
			status.append(enemy.health if is_instance_valid(enemy) else 0)
		if status != last_service:
			print("MAINFRAME_INPUT_SERVICE frame=", match_tick, " circuit/cleaner=", status, " at=", player.global_position)
			last_service = status
		if variant == "dual" and not dual_strike_seen:
			var left = boss.service.tracks[0]
			var right = boss.service.tracks[1]
			if (boss.service.sides[0].revived and boss.service.sides[1].revived
					and left.name_id in [&"slam", &"sweep", &"hammer"] and right.name_id in [&"heavy", &"fan"]):
				if not dual_aim_seen:
					dual_aim_seen = true
					print("MAINFRAME_DUAL_AIM frame=", match_tick, " attacks=", [left.name_id, right.name_id])
				if left.firing and right.firing and not left.active_regions().is_empty() and not right.active_regions().is_empty():
					dual_strike_seen = true
					print("MAINFRAME_DUAL_FIRE frame=", match_tick, " attacks=", [left.name_id, right.name_id],
						" live_regions=", [left.active_regions().size(), right.active_regions().size()],
						" time=", [left.time, right.time], " hp=", boss.health, " at=", player.global_position)
	var progress: Array[int] = [boss.pins, boss.latches, boss.palm_health, boss.health]
	if progress != last_progress:
		print("MAINFRAME_INPUT_PROGRESS frame=", match_tick, " bits/hp=", progress, " actor=", player.global_position,
			" pressure=", player.pressure, " weapon=", Weapon.keys()[hold_weapon], " phase=", phase)
		last_progress = progress
	if last_player_health != player.health:
		print("MAINFRAME_INPUT_PLAYER frame=", match_tick, " hp=", player.health, " attack=", name, " at=", player.global_position)
		last_player_health = player.health
	if match_tick > 0 and match_tick % 600 == 0:
		print("MAINFRAME_INPUT_STATUS frame=", match_tick, " form=", form, " phase=", phase, " attack=", name,
			" boss_hp=", boss.health, " parts=", boss.weak_points().size(), " at=", player.global_position,
			" goal=", navigator.last_goal, " speed=", player.velocity.length(), " seconds_in_phase=", (match_tick - last_state_at) / 60.0)


func service_route_passed() -> bool:
	var passed := cleaners_down and not service_overlap
	if variant == "dual":
		passed = passed and revived_mask == 3 and dual_strike_seen
	else:
		passed = passed and interrupted_mask == 3 and revived_mask == 0
	print("MAINFRAME_SERVICE_", "PASS" if passed else "FAIL", " mode=", variant,
		" cleaners_down=", cleaners_down, " simultaneous_repairs=", service_overlap,
		" interrupted=", interrupted_mask, " revived=", revived_mask, " dual_strike=", dual_strike_seen)
	return passed


func observe_contact(part: StringName, weapon: StringName, applied: int, at: Vector2) -> void:
	var source := "thermal" if weapon == &"burn" else String(weapon)
	if applied > 0 and damage_from.has(source):
		damage_from[source] += applied
		if weapon == &"burn" and boss.form == boss.Form.OVERLOAD:
			overload_burn_damage += applied
		print("MAINFRAME_INPUT_DAMAGE frame=", match_tick, " part=", part,
			" weapon=", source, " damage=", applied, " contact=", at)
	elif not variant == "retry" and boss.phase in [boss.Phase.PALM_LOCK, boss.Phase.EXPOSED]:
		print("MAINFRAME_INPUT_REJECT frame=", match_tick, " part=", part, " weapon=", source, " at=", at)


func observe_pulse_trace(kind: StringName, at: Vector2, actor: Node2D, _damage: int) -> void:
	if kind != &"hit" and boss.phase in [boss.Phase.WRIST_LOCK, boss.Phase.PALM_LOCK, boss.Phase.EXPOSED, boss.Phase.MAINTAIN]:
		print("MAINFRAME_INPUT_PULSE frame=", match_tick, " result=", kind,
			" actor=", actor.name if is_instance_valid(actor) else "", " end=", at, " aim=", aim)


func play_death_and_retry() -> bool:
	print("MAINFRAME_INPUT_START mode=", variant, " video_frame=", Engine.get_process_frames())
	key(KEY_E)
	for tick in 60 * 100:
		match_tick = tick
		observe_state()
		if player.is_dead:
			break
		if player.controls_enabled:
			var region := Vector2.INF
			if boss.phase in [boss.Phase.LOCKED, boss.Phase.STRIKE]:
				region = navigator.closest_danger(retained_regions)
			navigator.move(region, false)
		await physics_frame
	if not player.is_dead or room.passage_open or room.completed or down_count != 1 or signal_count != 0:
		return false
	navigator.stop()
	await ticks(120)
	key(KEY_P)
	await ticks(50)
	if player.is_dead or player.health != player.max_health or player.pressure != 8 or room.passage_open or retry_count != 1:
		return false
	key(KEY_E)
	var began := false
	var recorded_attack: StringName
	for tick in 60 * 15:
		match_tick += 1
		observe_state()
		if boss.phase == boss.Phase.INTRO:
			return false
		if player.controls_enabled:
			began = true
			play_current_frame()
		if began and boss.phase in [boss.Phase.STRIKE, boss.Phase.RECOVERY] and recorded_attack.is_empty():
			recorded_attack = boss.attack_name
		if not recorded_attack.is_empty() and boss.attack_name != recorded_attack:
			break
		await physics_frame
	var recovered: bool = began and not recorded_attack.is_empty() and begin_count == 2 and not player.is_dead and player.health == player.max_health
	print("MAINFRAME_PLAYTHROUGH_RETRY_", "PASS" if recovered else "FAIL",
		" health=", player.health, " pressure=", player.pressure, " passage=", room.passage_open,
		" failures=", down_count, " resets=", retry_count, " wakes=", begin_count, " dodged=", recorded_attack)
	return recovered


func key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event, true)


func motion(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = player.get_canvas_transform() * at
	root.push_input(event, true)


func mouse(pressed: bool, at: Vector2) -> void:
	motion(at)
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = player.get_canvas_transform() * at
	if pressed and not player.is_thermal_selected():
		# Keyboard and mouse are synthetic. Godot's legacy press reads the display cursor, so map
		# that cursor to the same aim for this one dispatch. The camera is restored before drawing.
		var canvas := root.canvas_transform
		var cursor_world: Vector2 = player.get_global_mouse_position()
		root.canvas_transform = canvas.translated_local(cursor_world - at)
		root.push_input(event, true)
		root.canvas_transform = canvas
	else:
		root.push_input(event, true)


func ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func stop_inputs() -> void:
	if is_instance_valid(player):
		finish_shot()
	if navigator != null:
		navigator.stop()


func fail(message: String) -> void:
	stop_inputs()
	printerr("MAINFRAME_PLAYTHROUGH_FAIL mode=", variant, " frame=", match_tick, " ", message)
	quit(1)
