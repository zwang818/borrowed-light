extends SceneTree
## Boundary fixtures complement four_phase/playthrough.gd, which uses only ordinary inputs.

const ENTRY := preload("res://tests/manual/b_combat/thorax_mainframe/thorax_mainframe_playtest.tscn")
const B := preload("res://tests/manual/b_combat/thorax_mainframe/four_phase/balance.gd")
const PLANS := preload("res://tests/manual/b_combat/thorax_mainframe/four_phase/attacks.gd")
const DIAGNOSTICS := preload("res://tests/manual/b_combat/thorax_mainframe/four_phase/diagnostics.gd")
const CAMERA_SIZES := [Vector2(1152, 648), Vector2(1920, 1080), Vector2(1024, 768)]

var room
var boss
var player
var failures: Array[String] = []
var stops := 0
var hits: Array[Dictionary] = []
var field_audio: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	room = ENTRY.instantiate()
	root.add_child(room)
	current_scene = room
	if not await until(func(): return room.entry_ready, 1200):
		printerr("MAINFRAME_NOT_READY")
		quit(1)
		return
	boss = room.boss
	player = room.player
	boss.stopped.connect(func(): stops += 1)
	boss.weapon_contact.connect(func(part, weapon, applied, at):
		hits.append({"id":part, "source":weapon, "damage":applied, "at":at}))
	await switch_start_points()
	await intro_and_deck()
	check_combat_camera()
	await attack_geometry()
	_check_tracking_fan()
	_check_scan_cooling()
	await capture_checks()
	await gate_focus_checks()
	await traps_and_parts()
	head_lasers()
	await maintenance_and_repair()
	await final_handover()
	await core_and_weapons()
	await retries_and_passage()
	room.queue_free()
	await process_frame
	# An uncapped headless frame can finish before the mixer retires the room's voices.
	if DisplayServer.get_name() == "headless":
		OS.delay_msec(90)
		await process_frame
	print("FOUR_PHASE_F6_", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	quit(0 if failures.is_empty() else 1)


func check(ok: bool, what: String) -> void:
	if not ok:
		failures.append(what)
		printerr("FOUR_PHASE_ASSERT ", what)


func until(condition: Callable, frames: int) -> bool:
	for i in frames:
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func ticks(count: int) -> void:
	for i in count:
		await physics_frame


func key(code: Key) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)


func aim(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = player.get_canvas_transform() * at
	root.push_input(event, true)


func trigger(at: Vector2, down: bool) -> void:
	aim(at)
	var event := InputEventMouseButton.new()
	event.position = player.get_canvas_transform() * at
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	if down and player.selected_mode == player.AttackMode.SCATTER and not player.is_thermal_selected():
		# Scatter reads the live cursor on press. Dispatch through the real
		# input handler so an arm holstered between volleys is raised first.
		var canvas := root.canvas_transform
		root.canvas_transform = canvas.translated_local(player.get_global_mouse_position() - at)
		root.push_input(event, true)
		root.canvas_transform = canvas
		return
	root.push_input(event, true)


func stand(point: Vector2) -> void:
	player.global_position = point
	player.velocity = Vector2.ZERO
	player.reset_physics_interpolation()


func _click_button(button: Button) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = button.get_global_rect().get_center()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)


func _player_audio() -> Array:
	var gun = player.pulse_gun
	var result: Array = [player.scatter_audio]
	for voice in [gun.get_node("Audio/Charge"), gun.get_node("Audio/Laser"),
			gun.effects.impact_voice, gun.effects.charge_voice]:
		result.append([voice.stream, voice.volume_db, voice.pitch_scale])
	return result


func switch_start_points() -> void:
	var original := [room.map, player, room.camera, boss]
	var menu = room.selector
	await process_frame
	check(room.start_point == 0 and not menu.screen.visible, "F6 opens at the usual boss console")
	check(not room._boss_health.visible and boss.battle_health() == Vector2i(40, 40),
		"Full-fight health is ready but hidden before using the console")
	var score = room.music
	for id in boss.effects.SOUNDS:
		var sample: AudioStreamWAV = boss.effects.SOUNDS[id]
		check(boss.effects.GAIN_DB.has(id) and sample.loop_mode == AudioStreamWAV.LOOP_DISABLED
			and sample.format == AudioStreamWAV.FORMAT_16_BITS and sample.mix_rate == 44100
			and sample.stereo, "Physical cue is a one-shot with a mixer gain " + str(id))
	for accent: AudioStreamWAV in [score.BRASS, score.CALL, score.DRUM]:
		check(accent.loop_mode == AudioStreamWAV.LOOP_DISABLED and accent.stereo
			and accent.mix_rate == 44100, "Orchestral accents have no independent loop")
	check(score.song.mix_rate == 44100 and score.song.loop_mode == AudioStreamWAV.LOOP_FORWARD
		and score.song.loop_begin == 24 * 44100 and score.song.loop_end == 36 * 44100
		and is_equal_approx(score.outro.get_length(), 6.0), "Sample-exact drum loop and separate ending")
	check(not score.fighting and not room.overture.visible, "No music accents over exploration")
	var pilot = score.get_node("PilotMix")
	field_audio = _player_audio()
	check(field_audio[2][0] != pilot.TAP and field_audio[1][0] != pilot.HOLD
		and not pilot.is_physics_processing(), "Original pulse and thermal audio before entering combat")
	_click_button(menu.launcher)
	await process_frame
	await process_frame
	check(paused and menu.screen.visible, "Mouse opens a modal without firing")
	check(menu.buttons.keys() == [0, 1, 2, 3, 4], "Only the full fight and four Boss forms are selectable")
	key(KEY_5)
	check(paused and menu.screen.visible and room.start_point == 0, "Other number keys cannot switch scenes")
	_click_button(menu.buttons[2])
	await process_frame
	check(room.start_point == 2 and not paused and not menu.screen.visible, "Mouse selects the second form")
	room.select_start(5)
	await ticks(2)
	check(room.start_point == 2 and room._near_console() and player.has_thermal_module()
		and player.pressure == 8 and not room._gate_shape.disabled, "Boss presets use the same arena and equipment")
	for stage in [1, 2, 3, 4]:
		key(KEY_F1)
		key((KEY_0 + stage) as Key)
		check(not paused and room.start_point == stage and boss.phase == boss.Phase.STANDBY
			and room._near_console() and room.has_required_bridges(), "Direct start at console %d" % stage)
		key(KEY_E)
		check(boss.form == stage and room._encounter_started, "Selected phase begins on one E press %d" % stage)
		await ticks(4)
		var expected := Vector2i([0, 40, 34, 26, 14][stage], 40)
		var start: float = [0.0, 24.0, 24.0, 19.5, 31.5][stage]
		check(score.fighting and score.battle.stream == score.song and absf(score.playhead - start) < 0.30,
			"F1 enters the matching musical phrase in form %d" % stage)
		var battle_audio := _player_audio()
		check(player.scatter_audio.stream == pilot.SPLIT and battle_audio[1][0] == pilot.HOLD
			and battle_audio[2][0] == pilot.TAP and battle_audio[3][0] == pilot.STRIKE
			and battle_audio[4][0] == pilot.COCK, "Only E enables the Boss voices in form %d" % stage)
		check(boss.battle_health() == expected and room._boss_health.visible
			and room._boss_health.health == expected.x and room._boss_health._maximum_health == expected.y,
			"Practice starts keep the same total and show only remaining HP in form %d" % stage)
		if stage == 1:
			score.answer(&"shot")
			check(score._duck == 0 and not score._brass_pending, "Ember ticks leave the music level alone")
			score.answer(&"steel")
			var small: float = score._duck
			score.answer(&"fracture")
			score.answer(&"servo")
			check(small > 0.0 and score._duck > small and score._pending == 5 and score._brass_pending,
				"The strongest contact wins and queues one brass answer")
			await ticks(22)
			score.answer(&"fracture")
			check(score._brass_rest > 0.0 and not score._brass_pending,
				"A second break cannot retrigger a sustained brass note")
		if stage == 2:
			await ticks(96)
			var lens_clips: Array = room.overture._events.map(func(e): return e.id)
			check(lens_clips == [&"seal", &"lens"], "The gold eye ring overlaps the blue lens flash")
		elif stage in [3, 4]:
			await ticks(164)
			check(room.overture._events.is_empty() and not room.overture.visible,
				"No second-form eye lights on later transitions %d" % stage)
		key(KEY_P)
		check(not room._boss_health.visible and room._boss_health._hit_left == 0.0
			and boss.effects._strikes.is_empty(), "Reset removes all hit feedback")
		check(not score.fighting and score._pending == 0 and not score.battle.playing
			and not score._brass_pending and score._brass_rest == 0.0 and not score._handoff and score._duck == 0.0
			and not score._outgoing.playing and room.overture._events.is_empty(), "No old notes or light trails on retry")
		check(_player_audio() == field_audio and not pilot._burn.playing and pilot._originals.is_empty(),
			"Reset restores field streams, pitch, level and scatter node")
		if stage == 1:
			# The player normally instantiates its scatter sound only on first use.
			key(KEY_2)
			await ticks(4)
			trigger(player.global_position + Vector2.DOWN * 160, true)
			trigger(player.global_position + Vector2.DOWN * 160, false)
			await ticks(3)
			check(player.scatter_audio != null and player.scatter_audio.stream == player.SCATTER_AUDIO,
				"First shot outside the battle creates the original field scatter voice")
			field_audio = _player_audio()
			key(KEY_P)
		key(KEY_E)
		check(boss.form == stage and player.health == player.max_health and player.pressure == 8, "P keeps the selected practice start %d" % stage)
		if stage == 3:
			await ticks(332)
			check(boss.service.clearing and boss.service.pair.living() == 2 and boss.service.danger().is_empty(),
				"Practice starts with both revealed cleaners and no Boss attacks")
			_finish_pair()
			check(await until(func(): return boss.service.laser.locked, 300), "Test interrupts a live laser warning")
			key(KEY_F2)
			check(room.contacts.visible and room.contacts._plans().size() == 3, "F2 shows both tracks and the lens")
			key(KEY_F2)
			key(KEY_F1)
			var clock: float = boss.fight_clock
			var tick: int = score.last_tick
			await process_frame
			await process_frame
			check(paused and boss.fight_clock == clock and score.last_tick == tick, "Selection pauses combat and score")
			key(KEY_ESCAPE)
			check(not paused and not menu.screen.visible and boss.service.laser.locked, "Esc resumes the current fight")
	key(KEY_F1)
	key(KEY_0)
	await ticks(2)
	check(not room.intro_seen and not room.contacts.visible and not boss.service.active
		and boss.service.danger().is_empty() and not room.passage_open and player.controls_enabled, "Selecting full run clears practice state")
	check(original == [room.map, room.player, room.camera, room.boss] and room._fence.collision_layer != 0,
		"All modes share the original floor, player, camera and Boss")
	print("BOSS_STARTS end")


func walk(point: Vector2) -> bool:
	var actions := [&"move_left", &"move_right", &"move_up", &"move_down"]
	for i in 470:
		if player.global_position.distance_to(point) <= 6.0:
			break
		var axis: Vector2 = player.global_position.direction_to(point)
		var directions := [-axis.x, axis.x, -axis.y, axis.y]
		for index in 4:
			if directions[index] > 0.01:
				Input.action_press(actions[index],directions[index])
			else:
				Input.action_release(actions[index])
		await physics_frame
	for action in actions:
		Input.action_release(action)
	return player.global_position.distance_to(point) <= 8.0


func intro_and_deck() -> void:
	var gate: Sprite2D = room.map.get_node("Art/CoreGate")
	var basis := gate.global_transform
	var expected_top := gate.to_global(gate.get_rect().position + Vector2(gate.get_rect().size.x / 2.0, 0))
	for side in [0,1]:
		room.set_bridges_ready(side == 1,side == 0)
		key(KEY_E)
		check(boss.phase == boss.Phase.STANDBY and gate.visible, "Each missing bridge blocks the start")
	room.set_bridges_ready(true,true)
	var ledge:Vector2=room.map.get_node("Markers/CoreMaintenanceConsole").global_position
	stand(Vector2(1425.04,1070))
	key(KEY_E)
	check(not room.has_node("StartConsole") and boss.phase==boss.Phase.STANDBY,"No secondary starter on the deck")
	stand(ledge)
	key(KEY_E)
	var run_id: int = boss.encounter_id
	key(KEY_E)
	check(boss.phase == boss.Phase.INTRO and boss.encounter_id == run_id, "Single start")
	check(boss.rig.anchor(&"gate_top").distance_to(expected_top) < 0.1 and gate.global_transform == basis, "True gate alignment")
	await ticks(32)
	check(room.music.fighting and room.music.playhead < 1.0 and room.overture._events.is_empty(),
		"The opening bars leave the original gate unobstructed")
	key(KEY_P)
	await ticks(2)
	check(not room.intro_seen and gate.visible and not boss.rig.visible and player.controls_enabled, "Interrupted intro resets")
	key(KEY_E)
	await ticks(287)
	check(room.overture._events.is_empty() and not room.overture.visible,
		"The original mechanical head wakes without the second-form eye lights")
	await ticks(198)
	check(room.left_seat.state == room.left_seat.State.BROKEN and room.left_seat.visible
		and room.right_seat.state == room.right_seat.State.EQUIPMENT
		and not room.left_seat._pieces.is_empty() and room.overture._events.is_empty(),
		"First slam shows the original cabinet fragments without a score overlay")
	for viewport in CAMERA_SIZES:
		var framing: Dictionary = room.camera_frame_for_size(viewport)
		var world := Rect2(framing.position - viewport * 0.5 / framing.zoom, viewport / framing.zoom)
		check(world.has_point(room.left_seat.global_position) and world.has_point(room.right_seat.global_position)
			and world.has_point(player.global_position) and world.has_point(boss.rig.anchor(&"eye", 0)),
			"Establishing shot includes the head, both seats and player " + str(viewport))
	key(KEY_P)
	await ticks(3)
	var collision: CollisionPolygon2D = room.map.get_node("Facilities/LeftInnerIsland/Body/Collision")
	check(not collision.disabled and not room.intro_seen, "P restores the destroyed island")
	key(KEY_E)
	check(await until(func(): return room.intro_seen, 880), "First intro reaches ready")
	check(not gate.visible and player.controls_enabled and player.health == player.max_health, "Safe intro handoff")
	for side in ["LeftInnerIsland","RightInnerIsland"]:
		check(room.map.get_node("Facilities/" + side + "/Body/Collision").disabled
			and not room.map.get_node("Facilities/" + side + "/Occluder").visible
			and not room.map.get_node("Art/" + side).visible, "Clear physical island " + side)
	boss.set_physics_process(false)
	var console: Vector2 = room.map.get_node("Markers/CoreMaintenanceConsole").global_position
	for seat in [room.left_seat, room.right_seat]:
		check(await walk(seat.global_position), "Walk to raised " + String(seat.name))
		check(await walk(console), "Retreat from " + String(seat.name))
	check(not room.get_node("HUD/Help").visible, "Bottom row is clear for play")
	boss.set_physics_process(true)
	key(KEY_ESCAPE)
	var elapsed: float = boss.elapsed
	var music_at: float = room.music.playhead
	await ticks(21)
	check(paused and boss.elapsed == elapsed and room.music.playhead == music_at, "Pause freezes combat and music")
	key(KEY_ESCAPE)
	if paused:
		room._toggle_pause()
	await ticks(3)
	check(boss.elapsed > elapsed, "Unpause advances combat")
	print("FOUR_PHASE_INTRO_SEATS_AND_CAMERA end, intro_seen=",room.intro_seen)


func check_combat_camera() -> void:
	var deck: Rect2 = room.arena_bounds
	for form in [1, 2, 3, 4]:
		_make_form(form)
		if form == 3:
			boss._physics_process(boss.duration)
		for viewport: Vector2 in CAMERA_SIZES:
			# The close deck composition is still tested at every corner.
			# The opening beat now already holds the full giant shot below.
			var baseline: Dictionary = room._deck_frame(viewport, player.global_position) if form == 1 else room.camera_frame_for_size(viewport)
			var scale := minf(viewport.x / 1152.0, viewport.y / 648.0)
			check(baseline.zoom >= 0.60 * scale, "Readable player size in form %d at %s" % [form, viewport])
			for corner in 4:
				stand(Vector2(deck.position.x if corner < 2 else deck.end.x,
					deck.position.y if corner % 2 == 0 else deck.end.y))
				var frame: Dictionary = room._deck_frame(viewport, player.global_position) if form == 1 else room.camera_frame_for_size(viewport)
				var visible := Rect2(frame.position - viewport * 0.5 / frame.zoom, viewport / frame.zoom)
				check(visible.encloses(deck) and is_equal_approx(frame.zoom, baseline.zoom),
					"Whole deck with no zoom pumping in form %d corner %d" % [form, corner])
				var foot: Vector2 = (player.global_position - frame.position) * frame.zoom + viewport * 0.5
				check(foot.y < viewport.y - 90.0 * scale and foot.y > 190.0 * scale, "Player clear of HUD and rear edge")
	# The full palm sequence shares one wide shot. Check the actual raised
	# wrist, face, floor clearance and the transition to live collision.
	for viewport: Vector2 in CAMERA_SIZES:
		_make_form(1)
		var first_frame: Dictionary = room.camera_frame_for_size(viewport)
		for attack in [&"slam", &"sweep", &"cage", &"clamp", &"hammer", &"bait"]:
			_lock(attack, deck.get_center(), 1)
			var shot: Dictionary = room.camera_frame_for_size(viewport)
			var extent: Vector2 = viewport / shot.zoom
			var view := Rect2(shot.position - extent * 0.5, extent)
			check(view.encloses(deck) and view.has_point(boss.rig.anchor(&"left_wrist"))
				and view.has_point(boss.rig.anchor(&"right_wrist")), "Show windup and whole deck " + attack)
			var eye_y: float = (boss.rig.anchor(&"eye", 0).y - view.position.y) * shot.zoom
			check(eye_y >= 70.0 * viewport.y / 648.0 and (view.end.y - deck.end.y) * shot.zoom >= 40.0 * viewport.y / 648.0
				and shot.zoom >= 0.30 * viewport.y / 648.0, "Face and player clear of margins " + attack)
			stand(deck.end - Vector2(32, 32))
			boss._start_strike()
			var strike: Dictionary = room.camera_frame_for_size(viewport)
			check(first_frame.position == strike.position and first_frame.zoom == strike.zoom
				and shot.position == strike.position and shot.zoom == strike.zoom, "Stable palm sequence " + attack)
			if attack in B.PALM_DROPS:
				check(boss.rig.anchor(&"left_contact").distance_to(boss.target) < 0.5, "Hand lands on lock " + attack)
	for attack in [&"search", &"eyes"]:
		var form: int = 2 if attack == &"search" else 4
		_lock(attack, deck.get_center(), form)
		var locked: Dictionary = room.camera_frame_for_size(CAMERA_SIZES[0])
		stand(deck.end - Vector2(32, 32))
		boss._start_strike()
		var firing: Dictionary = room.camera_frame_for_size(CAMERA_SIZES[0])
		check(locked.zoom >= 0.50 and locked.zoom < 0.60 and locked.zoom == firing.zoom
			and locked.position == firing.position, "Stable framing through impact " + attack)
	print("FOUR_PHASE_CAMERA end, all four forms, three viewport sizes, locked attacks")


func _new_turn() -> void:
	key(KEY_P)
	key(KEY_E)
	boss.set_physics_process(false)


func _make_form(form: int) -> void:
	_new_turn()
	DIAGNOSTICS.start_fixture(room, form)


func _lock(kind: StringName, target: Vector2, stage: int, variant := 0) -> void:
	_make_form(stage)
	stand(target)
	boss.attack_name = kind
	boss.variant = variant
	boss.hand_side = -1 if kind == &"bait" or target.x<=room.arena_bounds.get_center().x else 1
	boss.target = boss._bounded(target)
	boss._enter(boss.Phase.WINDUP, float(B.TELL[kind]))
	if kind in [&"sweep", &"clamp"]:
		check(boss.parts[&"left_armor"].global_position.is_finite()
			and boss.parts[&"right_armor"].global_position.is_finite(), "Valid palm colliders before the first tell " + kind)
	boss._show_aim(false)
	boss._lock_attack()


func _center(points: PackedVector2Array) -> Vector2:
	var total := Vector2.ZERO
	for point in points:
		total += point
	return total / points.size()


func _inside(regions: Array, point: Vector2) -> bool:
	for polygon in regions:
		if Geometry2D.is_point_in_polygon(point,polygon):
			return true
	return false


func attack_geometry() -> void:
	var sample_at := Vector2(1425,959)
	check(B.skill_damage(&"cannon") == 3 and B.skill_damage(&"heavy") == 2
		and B.skill_damage(&"hammer") == 1, "Final cannon, heavy pulse and combo hits have separate costs")
	var fixture := PLANS.new()
	root.add_child(fixture)
	fixture.setup(room.arena_bounds)
	for kind: StringName in B.TELL:
		var stage := 1
		if kind in [&"fan", &"bands", &"heavy",&"search",&"blackout",&"snatch"]:
			stage = 2
		elif kind in [&"columns",&"rows",&"inhale",&"exhale",&"steam",&"shock"]:
			stage = 4
		elif kind in [&"eyes",&"cannon",&"head_fan"]:
			stage = 4
		_lock(kind, sample_at, stage)
		var warnings: Array = boss.attacks.warning_regions()
		check(not warnings.is_empty() and boss.attacks.active_regions().is_empty(), "Tell is harmless " + kind)
		stand(Vector2(1690,1130))
		boss._physics_process(0.08)
		check(boss.target.is_equal_approx(sample_at) and warnings == boss.attacks.warning_regions(), "Independent lock " + kind)
		fixture.prepare(kind, sample_at, boss.attacks.source, boss.attacks.second_source, 0,boss.hand_side)
		var step := 0.083
		var t := 0.0
		var point := Vector2.INF
		var safe := Vector2.INF
		for y in range(605,1250,50):
			for x in range(610,2260,60):
				if not _inside(warnings, Vector2(x,y)):
					safe = Vector2(x,y)
					break
			if safe.is_finite():
				break
		while t < fixture.length and not point.is_finite():
			fixture.strike(t, t + step)
			if not fixture.active_regions().is_empty():
				point = _center(fixture.active_regions().front())
				if kind==&"shock":
					point=fixture.active_regions().front()[0].lerp(fixture.active_regions().front()[-1],.5).lerp(point,.15)
			t += step
		if not point.is_finite():
			check(false,"Actual swept region present " + kind)
			continue
		check(_inside(warnings,point), "Damage at telegraphed point " + kind)
		if kind == &"rows":
			# At the first row, the outermost row is the unlit escape.
			safe = Vector2(1010,1200)
		check(safe.is_finite(), "Escape exists " + kind)
		stand(point)
		boss._start_strike()
		var prior: int = player.health
		for i in 55:
			if boss.phase != boss.Phase.STRIKE:
				break
			player.invulnerability_remaining = 0.0
			boss._physics_process(step)
		check(player.health == prior - B.skill_damage(kind), "Real damage exactly once at 12 Hz " + kind)
		_lock(kind,sample_at,stage)
		# A fixed gap is no longer safe against homing rounds. Walk sideways
		# at normal speed through the volley rather than teleporting away.
		stand(sample_at if kind == &"head_fan" else safe)
		boss._start_strike()
		for i in 55:
			if boss.phase != boss.Phase.STRIKE:
				break
			if kind == &"head_fan":
				stand(player.global_position + Vector2.RIGHT * player.move_speed * step)
			if kind == &"rows" and boss.elapsed >= 1.48:
				stand(Vector2(1010, 690))
			boss._physics_process(step)
		check(player.health == player.max_health, "Leaving before impact protects the player " + kind)
		print("FOUR_PHASE_GEOMETRY ",kind, " damage=",B.skill_damage(kind)," hit=",point," escape=",safe)
	for corner in [Vector2(565,575),Vector2(2285,1245)]:
		fixture.prepare(&"slam",corner,Vector2.ZERO,Vector2.ZERO,0)
		fixture.strike(0,0.06)
		check(fixture.hits(corner) and not fixture.hits(corner + Vector2.UP * 146.0), "Deck corners are targetable")
	fixture.queue_free()
	await ticks(2)


func _check_tracking_fan() -> void:
	var cues: Array[StringName] = []
	var observe := func(id: StringName): cues.append(id)
	boss.effects.sounded.connect(observe)
	var at := Vector2(1425, 960)
	for hz in [12, 60]:
		var dt := 1.0 / float(hz)
		for dodge in [false, true]:
			_lock(&"head_fan", at, 4)
			var plan = boss.attacks
			var initial: Array = plan.warning_regions()
			cues.clear()
			check(plan._centres.size() == 5 and not boss.hud_status().threat.contains("已锁定"),
				"Five guided pulses give a tracking warning")
			boss._start_strike()
			var frozen := Vector2.ZERO
			var changed := false
			var remaining := 0.0
			for frame in 3 * hz:
				if boss.phase != boss.Phase.STRIKE:
					break
				# Both paths first move into the same gap. Only one moves again on gold.
				if boss.elapsed < 0.5 or (dodge and not plan._steering[2]):
					stand(player.global_position + Vector2.RIGHT * player.move_speed * dt)
				player.invulnerability_remaining = 0.0
				boss._physics_process(dt)
				if boss.phase != boss.Phase.STRIKE or plan.pulse_direction(2) == Vector2.ZERO:
					continue
				if plan._steering[2] and boss.elapsed > 0.55 and boss.elapsed < 0.85:
					changed = not _inside(initial, player.global_position) and plan.pulse_direction(2).x > 0.04 \
						and _inside(plan.warning_regions(), player.global_position)
				if not plan._steering[2]:
					if frozen == Vector2.ZERO:
						frozen = plan.pulse_direction(2)
						remaining = plan._centres[2].distance_to(player.global_position) / B.FAN_SPEED
					check(plan.pulse_direction(2) == frozen, "A gold guide can never turn again")
			check(changed and remaining > 0.14 and remaining <= B.HEAD_FAN_RELEASE,
				"Guidance moves the real warning, then leaves a dodge window at %d Hz" % hz)
			check(player.health == player.max_health - int(not dodge),
				"Early stop is hit once, walking on gold escapes at %d Hz (dodge=%s)" % [hz,dodge])
			check(plan._centres.is_empty() and plan._steering.is_empty(), "No guided pulses survive recovery")
			check(cues.count(&"fan") == 1 and cues.count(&"flyby") == 1
				and cues.find(&"fan") < cues.find(&"flyby"), "One launch and one pass per volley")
	boss.effects.sounded.disconnect(observe)
	for pos in [Vector2(562, 575), Vector2(2286, 1240)]:
		_lock(&"head_fan", pos, 4)
		boss._start_strike()
		for frame in 180:
			if boss.phase != boss.Phase.STRIKE:
				break
			boss._physics_process(1.0 / 60.0)
		check(player.health == player.max_health - 1, "Guided middle round reaches corner " + str(pos))
	_lock(&"head_fan", at, 4)
	boss._start_strike()
	boss._physics_process(0.6)
	key(KEY_P)
	check(boss.attacks._head_directions.is_empty() and boss.attacks.warning_regions().is_empty()
		and boss.attacks.active_regions().is_empty(), "Retry clears the flight and the moving tell")
	print("FOUR_PHASE_GUIDED_FAN end hz=12,60 corners=2 retry=true")


func _check_scan_cooling() -> void:
	var scan = room.get_node("ReactionArt").deck_scan
	var delta := 1.0 / 60.0
	for kind in [&"rows", &"blackout", &"columns", &"bands", &"search", &"eyes"]:
		_lock(kind, Vector2(1410, 944), 2 if kind in [&"blackout", &"bands", &"search"] else 4)
		scan.step(delta)
		check(scan.marks.is_empty(), "No sparks from a harmless windup " + kind)
		var gap: Rect2 = boss.attacks.safe_lane
		boss._start_strike()
		# Advance the real encounter and the late art pass in their game order.
		var in_bounds := true
		var peak := 0
		for frame in 200:
			scan.step(delta)
			peak = maxi(peak, scan.marks.size())
			for mark in scan.marks:
				in_bounds = in_bounds and room.arena_bounds.has_point(mark.at) and not gap.has_point(mark.at)
			if boss.phase != boss.Phase.STRIKE:
				break
			boss._physics_process(delta)
		check(peak > 0 and peak <= scan.MAX_MARKS and in_bounds, "Floor marks avoid the clear corridor " + kind)
		check(not scan.marks.is_empty() and boss.attacks.active_regions().is_empty(),
			"Cosmetic embers linger after the last damage slice " + kind)
		scan.step(scan.COOL_TIME + 0.1)
		check(scan.marks.is_empty(), "No lingering particle batch " + kind)
	_lock(&"rows", room.arena_bounds.get_center(), 4)
	boss._start_strike()
	scan.step(delta)
	check(not scan.marks.is_empty(), "Retry fixture starts in a live row")
	key(KEY_P)
	check(scan.marks.is_empty(), "Retry removes burn marks immediately")
	print("FOUR_PHASE_SCAN_PASS warnings=6 safe_lane=true retry=true")


func _hit_bait(at: Vector2, kind: StringName) -> void:
	_lock(kind, at, 1 if kind == &"bait" else 2)
	stand(at + Vector2.DOWN * 150.0)
	boss._start_strike()
	boss._physics_process(boss.duration + 0.01)


func _start_heavy(at: Vector2) -> void:
	_make_form(2)
	stand(at)
	boss._step = boss.PULSE_SEQUENCE.find(&"heavy")
	boss._next_attack()


func _heavy_cadence() -> void:
	var pad: Vector2 = room.right_seat.global_position
	_start_heavy(pad)
	boss._physics_process(0.38)
	check(boss.phase == boss.Phase.WINDUP, "Heavy pulse always telegraphs before locking")
	boss._physics_process(0.02)
	check(boss.phase == boss.Phase.LOCKED and boss._seat_armed and boss.duration <= 0.55,
		"Standing inside the right pad earns a short fixed lock")
	var dodge: float = boss.duration + boss.attacks.flight_time
	check(dodge >= 0.85, "Lock plus flight allows a reaction and a walking dodge")
	for tick in range(3 * 60):
		if tick >= 12:
			stand(player.global_position.move_toward(pad + Vector2.DOWN * 140, player.move_speed / 60.0))
		boss._physics_process(1.0 / 60.0)
		if boss.phase == boss.Phase.RETURNING:
			break
	check(boss.phase == boss.Phase.RETURNING and player.health == player.max_health,
		"Walking after a 0.2s reaction avoids the locked shot and still returns it")

	_start_heavy(pad + Vector2.LEFT * 660)
	boss._physics_process(1.20)
	check(boss.phase == boss.Phase.LOCKED and not boss._seat_armed, "Off-pad stalling cannot hold the cannon")
	_start_heavy(pad + Vector2.LEFT * 1300)
	for tick in range(9 * 60):
		stand(player.global_position.move_toward(pad, player.move_speed / 60.0))
		boss._physics_process(1.0 / 60.0)
		if boss.phase == boss.Phase.LOCKED:
			break
	check(boss.phase == boss.Phase.LOCKED and boss._seat_armed,
		"Continuous approach lets a distant walker reach the pad before lock")
	_start_heavy(pad + Vector2.LEFT * 660)
	for tick in range(2 * 60):
		if tick < 60:
			stand(player.global_position.move_toward(pad, player.move_speed / 60.0))
		boss._physics_process(1.0 / 60.0)
		if boss.phase == boss.Phase.LOCKED:
			break
	check(boss.phase == boss.Phase.LOCKED and not boss._seat_armed, "Abandoning the approach stops renewal")
	print("FOUR_PHASE_HEAVY_CADENCE idle=", B.HEAVY_SEEK, " lock=", B.HEAVY_SEAT_LOCK, " dodge=", dodge)


func traps_and_parts() -> void:
	_heavy_cadence()
	var off := Vector2(1425,1040)
	for kind in [&"bait",&"heavy"]:
		_hit_bait(off,kind)
		check(boss.phase == boss.Phase.RECOVERY and boss.weak_points().is_empty(), "Missed seat " + kind)
		boss._physics_process(1.0)
		check(boss.phase == boss.Phase.READY and boss.form == (1 if kind == &"bait" else 2), "Repeat attack after miss")
	_hit_bait(room.left_seat.global_position, &"bait")
	check(boss.phase == boss.Phase.WRIST_LOCK and boss.weak_points().size() == 3, "Three physical wrist pins")
	var pin = boss.parts[&"pin0"]
	pin.receive_scatter_fragment(1,202,0,pin.global_position,Vector2.ZERO)
	check(boss.pins == 7 and boss.pin_health[0] == 1 and room._boss_health.health == 39
		and room._boss_health._hit_left > 0.0 and boss.weak_points().size() == 3,
		"First fragment cracks one pin and takes a single cell off the total")
	pin.receive_scatter_fragment(1,202,1,pin.global_position,Vector2.ZERO)
	boss.parts[&"pin1"].receive_scatter_fragment(1,202,1,pin.global_position,Vector2.ZERO)
	check(boss.pins == 6 and room._boss_health.health == 38, "Repeated fragment cannot chip a second pin")
	for i in range(2, 5):
		boss.parts[&"pin1"].receive_scatter_fragment(1,202,i,pin.global_position,Vector2.ZERO)
	check(boss.pin_health == [0, 1, 2] and room._boss_health.health == 37, "One spread is capped across the wrist")
	boss._physics_process(B.PIN_WINDOW)
	check(boss.pin_health == [0, 1, 2] and not room.left_seat.captured, "Broken and cracked pins persist after escape")
	var impact: Vector2 = room.right_seat.global_position + Vector2(-80.0, 21.0)
	_hit_bait(impact, &"heavy")
	check(boss.phase == boss.Phase.RETURNING and boss.weak_points().is_empty(), "Heavy impact returns before palm exposure")
	check(room.right_seat.to_global(room.right_seat._return_from).is_equal_approx(impact)
		and room.right_seat.to_global(room.right_seat._return_at).distance_to(boss.rig.anchor(&"right_muzzle")) < 0.5,
		"Off-centre impact follows the actual ray back to the muzzle")
	boss._physics_process(boss.duration)
	check(boss.phase == boss.Phase.PALM_LOCK and room.right_seat.captured, "Returned heavy locks the palm")
	var first = boss.parts[&"latch0"]
	first.apply_damage(1)
	check(boss.latches == 2 and boss.palm_health == B.PALM_HP, "One clasp opens independently")
	boss._physics_process(B.CLASP_WINDOW)
	check(boss.latches == 2 and not room.right_seat.captured, "Clasp progress survives timeout")
	boss.attack_name = &"heavy"
	stand(room.right_seat.global_position)
	boss.target = player.global_position
	boss._lock_attack()
	stand(room.right_seat.global_position + Vector2.DOWN * 160.0)
	boss._start_strike()
	boss._physics_process(boss.duration)
	boss._physics_process(boss.duration)
	check(boss.phase == boss.Phase.PALM_LOCK and boss.weak_points().size() == 1, "Reacquire the second clasp")
	var last = boss.parts[&"latch1"]
	last.receive_scatter_fragment(1,303,0,last.global_position,Vector2.UP)
	var palm = boss.parts[&"palm"]
	palm.receive_scatter_fragment(1,303,1,palm.global_position,Vector2.UP)
	check(boss.latches == 0 and boss.palm_health == B.PALM_HP, "Burst cannot pierce the final clasp")
	for i in 5:
		palm.receive_scatter_fragment(1,304,i,palm.global_position,Vector2.UP)
	check(boss.palm_health == B.PALM_HP - B.MAX_BURST, "One burst leaves the reinforced emitter intact")
	check(boss.effects._strikes.back().kind == boss.effects.Strike.HEAVY and room._boss_health.health == 29,
		"Three pellets give heavy feedback and remove exactly three cells")
	check(boss.battle_health().x == B.CORE_HP + B.PALM_HP - B.MAX_BURST, "Meter counts the palm once per pellet")
	for i in 5:
		palm.receive_scatter_fragment(1,305,i,palm.global_position,Vector2.UP)
	check(boss.palm_health == 0 and boss.battle_health().x == B.CORE_HP, "A second full spread breaks the emitter")
	boss._physics_process(0.017)
	check(boss.form == boss.Form.MAINTENANCE and boss.pins == 0 and boss.latches == 0, "Destruction hands off to the emergency relay")
	print("FOUR_PHASE_SEATS_AND_BURSTS end")
	await ticks(2)


func _start_service() -> void:
	_make_form(3)
	boss._physics_process(4.50)
	check(boss.phase == boss.Phase.MAINTAIN and player.controls_enabled, "Controls resume after flash")
	_finish_pair()


func _finish_pair() -> void:
	for unit in boss.service.pair.units:
		for _hit in unit.MAX_HEALTH:
			unit.take_directional_pulse_contact(1, player, unit.global_position, Vector2.UP)
	check(boss.service.pair.living() == 0, "Both revealed cleaners defeated")


func _service_until(condition: Callable, seconds: float) -> bool:
	# Advance only the encounter, including timers that should stall during a counter window.
	for _frame in ceili(seconds * 60.0):
		if condition.call():
			return true
		if boss.phase != boss.Phase.MAINTAIN:
			return false
		boss._physics_process(1.0 / 60.0)
	return condition.call()


func _service_fx_count(clip: StringName) -> int:
	var fx = boss.service.fx
	var count := 0
	for flash in fx._flashes:
		if flash.clip == fx.META.data.clips[clip]:
			count += 1
	return count


func _check_head_transition() -> void:
	var head: Node2D = boss.rig._head
	var laser = boss.service.laser
	var hp: int = player.health
	var face_visible := true
	var safe := true
	for i in ceili(boss.duration * 60.0) + 1:
		if boss.phase != boss.Phase.TRANSITION:
			break
		face_visible = face_visible and head.is_visible_in_tree() and head.modulate.a > 0.95
		safe = safe and laser.warning_regions().is_empty() and laser.active_regions().is_empty()
		boss._physics_process(1.0 / 60.0)
	check(boss.phase != boss.Phase.TRANSITION, "Head sequence gives control back")
	check(face_visible and head.is_visible_in_tree(), "Head stays visible through transition to form " + str(boss.form))
	check(safe and player.health == hp, "Transition lights are harmless in form " + str(boss.form))


func head_lasers() -> void:
	var laser = boss.service.laser
	for id in [&"search", &"eyes", &"service_laser"]:
		check(id not in boss.PALM_SEQUENCE, "First form uses no head beam " + id)
	check(&"search" in boss.PULSE_SEQUENCE and &"eyes" in boss.LAST_SEQUENCE, "Original search and twin lasers remain scheduled")
	# The centre of the lock and the two near corners must not be dead zones.
	for kind: StringName in [&"search", &"eyes"]:
		for point: Vector2 in [Vector2(1425, 910), Vector2(571, 590), Vector2(2279, 590)]:
			_lock(kind, point, 2 if kind == &"search" else 4)
			check(_inside(boss.attacks.warning_regions(), point), "Beam covers lock point " + kind + str(point))
			boss._start_strike()
			boss._physics_process(0.2)
			check(player.health == player.max_health - 2, "Overlapping beams hit once at lock " + kind)
			if kind == &"eyes":
				check(boss.attacks.source.distance_to(boss.rig.anchor(&"eye", 0)) < 1.0
					and boss.attacks.second_source.distance_to(boss.rig.anchor(&"eye", 1)) < 1.0,
					"Twin beams stay attached to both eyes throughout recoil")
			else:
				check(boss.attacks.source.distance_to(boss.rig.anchor(&"lens")) < 1.0, "Search beam stays on the lamp")
	_make_form(3)
	_check_head_transition()
	boss._change_form(4)
	_check_head_transition()
	# Advance only the boss clock so we can sample the exact moment aim becomes fixed.
	for outcome in [&"hit", &"evade", &"interrupt", &"reset", &"death"]:
		_start_service()
		# Keep the left repair active and stay outside the right-side guard's lane.
		stand(Vector2(1115, 1030))
		var tracked := false
		for i in 300:
			boss._physics_process(1.0 / 60.0)
			if laser.locked:
				break
			if laser.name_id == &"service_laser" and not tracked:
				tracked = true
				stand(player.global_position + Vector2(65,0))
		var aim: Vector2 = laser.target
		var plan: Array = laser.warning_regions()
		check(tracked and laser.locked and not laser.firing and laser.active_regions().is_empty(), "Laser tracks before a harmless lock")
		check(player.health == player.max_health, "No contact damage during laser tracking")
		check(_inside(plan, player.global_position) and _inside(boss.service.danger(), player.global_position), "Locked beam covers the new foot position")
		var origin: Vector2 = boss.rig.anchor(&"eye", 0).lerp(boss.rig.anchor(&"eye", 1), 0.5)
		check(laser.source.distance_to(origin) < 1.0, "Laser begins at the original head lamp")
		if outcome != &"hit":
			stand(player.global_position + Vector2.RIGHT * 190)
		for i in 85:
			boss._physics_process(1.0 / 60.0)
			if laser.firing:
				break
		check(laser.firing and laser.target.is_equal_approx(aim) and laser.active_regions() == plan, "Live beam stays on its telegraph")
		check(laser.source.distance_to(boss.rig.anchor(&"lens")) < 1.0, "The lamp holds the locked direction when firing")
		match outcome:
			&"interrupt":
				check(boss.service.sides[0].state == "repair", "Lens targets while the near side repairs")
				boss.parts[&"relay_left"].apply_damage(2)
				boss._physics_process(1.0 / 60.0)
				check(boss.service.sides[0].state == "open", "Interrupted maintenance opens the cover")
			&"reset":
				key(KEY_P)
			&"death":
				player.apply_damage(player.health)
			_:
				# Remove player invulnerability so duplicate ticks cannot mask a hit bug.
				for i in 30:
					player.invulnerability_remaining = 0.0
					boss._physics_process(1.0 / 60.0)
				check(player.health == player.max_health - 2 * int(outcome == &"hit"), "One hit per laser or a clean dodge " + outcome)
		check(not laser.is_displaying() and laser.active_regions().is_empty(), "Beam and contacts clear after " + outcome)
	print("FOUR_PHASE_HEAD_LASERS end")


func _enter_link_fight() -> void:
	_make_form(3)
	check(is_equal_approx(boss.duration, 4.5), "The complete phase-two handoff remains 4.5s")
	boss._physics_process(3.79)
	check(not player.controls_enabled and not boss.service.pair.link.is_displaying(), "No discharge during blackout")
	boss._physics_process(0.71)
	stand(room.arena_bounds.get_center())
	check(player.controls_enabled, "Control before the first link")


func _combo_checks() -> void:
	var prior_failures := failures.size()
	var service = boss.service
	var pair = service.pair
	var link = pair.link
	_enter_link_fight()
	check(_service_until(func(): return link.locked, 2.0), "Both live rods lock together")
	var footprint: Array = link.warning_regions()
	check(not link.firing and link.active_regions().is_empty() and _inside(footprint, player.global_position)
		and _inside(service.danger(), player.global_position), "Ground ellipse is announced before damage")
	check(service._threats() == 1 and pair.attacking() and pair.living() == 2, "Team cast uses one attack slot")
	check(link.tips[0].distance_to(link.tips[1]) > 80.0 and room.contacts._plans().has(link),
		"The two real batons and one F2 plan power the field")
	var old_target: Vector2 = link.target
	var prior: int = player.health
	stand(old_target + Vector2.DOWN * (link.RADIUS.y + 16.0))
	check(_service_until(func(): return link.firing, 1.35) and link.target == old_target
		and link.active_regions() == footprint, "A dodge leaves the fixed field in the advertised position")
	check(not player.is_paralyzed() and player.health == prior, "Foot outside is safe")
	stand(old_target)
	boss._physics_process(1.0/60.0)
	check(player.health == prior - 1 and player.is_paralyzed() and player.map_movement_direction(Vector2.RIGHT) == Vector2.ZERO,
		"Entering a live field costs one health and stops movement")
	check(is_equal_approx(player._paralysis_left, 0.30), "The player owns the original 0.30 s stun")
	var remaining: float = service.clear_left
	for i in 20:
		player.invulnerability_remaining = 0.0
		boss._physics_process(1.0 / 60.0)
	check(player.health == prior - 1, "Twin rods cannot double hit even if hit protection expires")
	check(service.clear_left < remaining - 0.30, "The repair deadline keeps advancing during paralysis")
	key(KEY_P)
	check(not player.is_paralyzed() and not link.is_displaying() and link.fx._bursts.is_empty(),
		"Retry clears stun, hit area and local sparks")
	for i in 2:
		_enter_link_fight()
		check(_service_until(func(): return link.locked, 2.0), "Second fixture reaches joint lock")
		var victim = pair.units[i]
		for shot in victim.MAX_HEALTH:
			victim.take_directional_pulse_contact(1, player, victim.global_position, Vector2.UP)
		check(pair.living() == 1 and not link.is_displaying() and not link.firing and service.danger().is_empty(),
			"Either conductor immediately breaks the link")
		# Stay inside the old lock through its scheduled discharge. A lone
		# enemy can reach the actor with a normal baton after that.
		check(not _service_until(func(): return link.is_displaying(), link.WARNING + 0.10)
			and player.health == player.max_health and not player.is_paralyzed(), "No stale discharge after severing")
		var lone = pair.units[1-i]
		var solo := false
		var relinked := false
		for step in 3 * 60:
			boss._physics_process(1.0 / 60.0)
			relinked = relinked or link.is_displaying()
			solo = solo or lone.get_encounter_state() in [lone.WINDUP, lone.STRIKE]
		check(not relinked and solo, "Survivor can only use a solo baton attack")
		key(KEY_P)
	_enter_link_fight()
	check(_service_until(func(): return link.locked, 2.0), "A third lock can be dodged")
	var center: Vector2 = link.target
	stand(center + Vector2.DOWN * (link.RADIUS.y + 16.0))
	check(_service_until(func(): return link.firing, 1.35), "The field discharges without a target inside")
	var source = pair.units[0]
	for shot in source.MAX_HEALTH:
		source.take_directional_pulse_contact(1, player, source.global_position, Vector2.UP)
	stand(center)
	boss._physics_process(1.0 / 60.0)
	check(link.active_regions().is_empty() and not link.is_displaying() and player.health == player.max_health,
		"Killing a source during discharge makes immediate re-entry safe")
	key(KEY_P)
	if failures.size() == prior_failures:
		print("FOUR_PHASE_COMBO_PASS target=locked triggers=1 stun=0.30 disconnect=left,right live_cut=true reset=true")


func _cleaner_timeout() -> void:
	_make_form(3)
	boss._physics_process(boss.duration)
	var service = boss.service
	stand(Vector2(1730, 1060))
	player.invulnerability_remaining = 20.0
	var isolated := true
	var pursued := false
	var origin: Vector2 = service.pair.units[1].global_position
	check(is_equal_approx(service.CLEAR_SECONDS, 8.0), "Eight-second interception window")
	for _frame in range(roundi(service.CLEAR_SECONDS * 60.0) - 1):
		boss._physics_process(1.0 / 60.0)
		isolated = isolated and service.clearing and not service.laser.is_displaying()
		for i in 2:
			isolated = isolated and service.sides[i].state == "guard" and not service.vulnerable(i) \
				and not service.tracks[i].is_displaying() and not boss.parts[service.IDS[i]].collision_layer
		pursued = pursued or origin.distance_to(service.pair.units[1].global_position) > 8.0
	check(isolated and pursued and service.clear_left > 0.0 and service.clear_left <= 0.03,
		"Only the cleaners pursue until the final tick of the countdown")
	boss._physics_process(1.0 / 60.0)
	check(not service.clearing and service.pair.living() == 2, "Deployment starts on time with both cleaners still active")
	check(_service_until(func(): return service.sides[1].state == "repair", 1.0)
		and service.pair.living() == 2 and not service.clearing and service.sides[0].state == "guard",
		"Timeout preserves the surviving pair and starts only the nearer right controller")
	var peak := 0
	for _frame in 6 * 60:
		boss._physics_process(1.0 / 60.0)
		var threats := int(service.laser.is_displaying())
		threats += int(service.pair.link.is_displaying())
		for track in service.tracks:
			threats += int(track.is_displaying())
		for unit in service.pair.units:
			threats += int(unit.get_encounter_state() in [unit.WINDUP, unit.STRIKE])
		peak = maxi(peak, threats)
	check(peak == 2, "Two simultaneous threats at most even when both cleaners survive")
	key(KEY_P)
	check(not service.active and not service.clearing and service.pair.living() == 0 and not player.is_paralyzed(),
		"Retry clears live cleaners, paralysis and the timeout")


func _repair_rotation() -> void:
	_start_service()
	var service = boss.service
	stand(Vector2(1080, 970))
	check(_service_until(func(): return service.sides[0].state == "repair", 1.2), "First repair follows an early clear")
	var left = boss.parts[&"relay_left"]
	left.apply_damage(2)
	check(_service_until(func(): return left.accepts_thermal_burn(), 0.5), "Opening exposes the controller")
	left.apply_damage(1)
	var quiet := true
	for _frame in 200:
		boss._physics_process(1.0 / 60.0)
		quiet = quiet and service.sides[0].state == "open" and service.sides[1].state == "guard" \
			and not service.laser.is_displaying() and not service.tracks[1].is_displaying()
	check(quiet, "Interrupted repair gives a full counter window without new warnings")
	check(_service_until(func(): return service.sides[1].state == "repair", 1.7)
		and service.sides[0].state == "guard" and service.sides[0].hp == B.RELAY_HP - 1 and not left.accepts_thermal_burn(),
		"An unfinished controller retains damage and yields the next repair to the opposite side")
	# Emulate the left arm overheating while the right repair clock is already running.
	service._revive(0)
	boss._physics_process(0.95)
	service._open(0)
	var age: float = service.sides[1].age
	var seal: int = service.sides[1].seal
	check(not service.vulnerable(1) and service.contact(1, 2) == 0 and service.sides[1].seal == seal,
		"Paused lock stays sealed while the other side is exposed")
	boss._physics_process(2.5)
	check(service.sides[0].state == "open" and service.sides[1].state == "repair"
		and is_equal_approx(age, service.sides[1].age) and not service.laser.is_displaying(),
		"Overheating pauses an active repair and the head beam")
	check(_service_until(func(): return service.sides[1].age > age, 1.6) and service.sides[0].state == "revived"
		and service.vulnerable(1) and service.sides[1].seal == seal,
		"Repair resumes when the hot controller closes")


func maintenance_and_repair() -> void:
	var service = boss.service
	var pair = service.pair
	_make_form(3)
	check(boss.duration == 4.5 and not player.controls_enabled and room.left_seat.captured, "Safe handover retains left fixture")
	boss._physics_process(3.33)
	check(pair.living() == 2 and not room.right_seat.captured and not room.passage_open, "Both silhouettes before reveal")
	for unit in pair.units:
		check(unit.health == 7 and unit.collision_layer == 0, "Seven-point shadow has no damage layer")
		check(unit.take_directional_pulse_contact(1, player, unit.global_position, Vector2.UP) == 0, "Shadow immune")
	boss._physics_process(0.61)
	check(not player.controls_enabled and pair.units[0].exposed and pair.units[1].exposed
		and _service_fx_count(&"reveal") == 2, "Each revealed cleaner gets a scan effect in the cinematic")
	boss._physics_process(0.56)
	for unit in pair.units:
		unit.set_zone_lit(false)
		check(unit.health == unit.MAX_HEALTH and unit.exposed and unit.collision_layer == 4, "Later blackout cannot hide either unit")
		for j in 6:
			unit.receive_scatter_fragment(1, 43, j, unit.global_position, Vector2.UP)
		check(unit.health == 4, "One spread only removes three cells")
		for j in 6:
			unit.receive_scatter_fragment(1, 44, j, unit.global_position, Vector2.UP)
		check(unit.health == 1 and unit.collision_layer == 4, "A cleaner survives two full spreads")
		unit.take_directional_pulse_contact(1, player, unit.global_position, Vector2.UP)
	pair.release_pair()
	check(pair.living() == 0 and boss.health == B.CORE_HP, "Cleaners die permanently with independent health")
	stand(Vector2(1100, 1030))
	check(_service_until(func(): return service.sides[0].state == "repair", 1.2) and not service.clearing,
		"Early clear skips the remaining cleaner countdown")
	check(_service_until(func(): return service.tracks[1].is_displaying(), 2.8) and service.tracks[1].tool
		and not service.tracks[0].is_displaying() and service.sides[0].state == "repair" and service.sides[1].state == "guard",
		"Only the opposite tool attacks during a repair")
	check(_service_until(func(): return _service_fx_count(&"weld") == 1, 0.8), "Working tools emit weld sparks")
	key(KEY_P)
	check(not service.active and pair.living()==0 and service.danger().is_empty() and not service.art.visible
		and service.fx._flashes.is_empty(), "Reset clears tools, particles and enemies")
	_combo_checks()
	_cleaner_timeout()
	_repair_rotation()
	_service_damage_checks()
	_test_joint_restart()
	_start_service()
	stand(Vector2(1100, 1030))
	for i in 2:
		var panel: Vector2 = service.sides[i].controller
		for delta in [Vector2(0,110),Vector2(66,92),Vector2(-66,92)]:
			var ray := PhysicsRayQueryParameters2D.create(panel+delta,panel,1)
			check(player.get_world_2d().direct_space_state.intersect_ray(ray).is_empty(), "Controller clear of console and walls")
	check(_service_until(func(): return service.sides[0].state == "repair", 1.2), "Near left seal can be interrupted")
	var left = boss.parts[&"relay_left"]
	var right = boss.parts[&"relay_right"]
	for j in 5:
		left.receive_scatter_fragment(1, 101, j, left.global_position, Vector2.UP)
	check(service.sides[0].state=="open" and not left.accepts_thermal_burn()
		and _service_fx_count(&"cut") == 1, "Breaking both seals flashes once before exposing the controller")
	check(boss.battle_health() == Vector2i(26, 40) and room._boss_health.health == 26,
		"Repairable locks do not spend permanent HP")
	boss._physics_process(0.42)
	left.receive_scatter_fragment(1,101,5,left.global_position,Vector2.UP)
	check(service.sides[0].hp == B.RELAY_HP and boss.health == B.CORE_HP, "The opening salvo cannot pierce through a lock")
	for j in 5:
		left.receive_scatter_fragment(1,102,j,left.global_position,Vector2.UP)
	check(service.sides[0].hp == B.RELAY_HP - B.MAX_BURST and boss.health == B.CORE_HP - B.MAX_BURST
		and service.sides[1].hp == B.RELAY_HP, "Independent service damage and cap")
	left.apply_damage(9)
	check(_service_fx_count(&"shutdown") == 1, "Destroyed controller sparks once")
	check(_service_until(func(): return service.sides[1].state == "repair", 2.0), "Right repair follows left shutdown")
	check(not _service_until(func(): return service.sides[1].revived, service.REPAIR - 0.1), "Repair takes the full timer")
	check(_service_until(func(): return service.sides[1].revived, 0.2) and _service_fx_count(&"restart") == 1,
		"Uninterrupted repair reboots the right cannon once")
	check(service.sides[0].state == "broken" and service.sides[1].revived and boss.health == B.CORE_HP - B.RELAY_HP, "Only the repaired side can restart")
	right.apply_damage(9)
	check(service.sides[1].hp == B.RELAY_HP, "Restarted arm needs a cooldown")
	stand(Vector2(1630,1024))
	var seen := {}
	var lane = service.tracks[1]
	check(boss.attacks.palm_rendered and lane.palm_rendered and boss.attacks.heavy_landed.has_connections()
		and lane.heavy_landed.has_connections(), "Both right arms use the palm art and landing effect")
	var impacts: Array[Vector2] = []
	var record_hit := func(at: Vector2): impacts.append(at)
	lane.heavy_landed.connect(record_hit)
	var locked_shots := {}
	for i in 600:
		boss._physics_process(1.0/60.0)
		if lane.name_id in [&"heavy", &"fan"]:
			if not lane.locked:
				check(lane.source.distance_to(boss.rig.anchor(&"right_muzzle")) < 0.1, "The tell follows the wrist")
			elif not locked_shots.has(lane.name_id):
				locked_shots[lane.name_id] = [lane.source, lane.target]
			else:
				check(locked_shots[lane.name_id] == [lane.source, lane.target], "Recoil keeps the telegraphed shot")
		if lane.locked:
			seen[lane.name_id] = true
			stand(Vector2(1280 if lane.target.x > 1500 else 1880,1115))
		if right.accepts_thermal_burn():
			break
	lane.heavy_landed.disconnect(record_hit)
	check(impacts.size() == 1 and locked_shots.has(&"heavy") and impacts[0] == locked_shots[&"heavy"][1],
		"The restarted cannon plays a single impact at the locked point")
	check(seen.has(&"fan") and seen.has(&"heavy") and right.accepts_thermal_burn()
		and service.sides[1].tool_extension < 0.01, "Right cannon replaces its tools, fires both pulse patterns and vents")
	right.apply_damage(9)
	check(boss.health == B.OVERLOAD_AT and not room.passage_open, "Controller damage clamps at overload boundary")
	boss._physics_process(0.02)
	boss._physics_process(B.TRANSITIONS[boss.Form.OVERLOAD])
	check(boss.form==boss.Form.OVERLOAD and not service.active and not service.art.visible and not room.passage_open, "Relay withdraws before the final directive")
	_start_service()
	var overlaps := false
	var dual_attacks := false
	var extra_attack := false
	player.invulnerability_remaining = 30.0
	for _frame in 30 * 60:
		boss._physics_process(1.0 / 60.0)
		overlaps = overlaps or (service.sides[0].state == "repair" and service.sides[1].state == "repair")
		if service.sides[0].revived and service.sides[1].revived:
			extra_attack = extra_attack or service.laser.is_displaying() or service.tracks[0].tool or service.tracks[1].tool
			if service.tracks[0].is_displaying() and service.tracks[1].is_displaying():
				dual_attacks = true
				break
	check(not overlaps, "Repairs alternate even if the player ignores both sides")
	check(service.sides[0].revived and service.sides[1].revived and not room.left_seat.captured, "Both previous arms restored")
	var dual_view: Dictionary = room.camera_frame_for_size(CAMERA_SIZES[0])
	check(dual_view.zoom >= 0.50 and dual_view.zoom < 0.60, "Both restored arms share a wider shot")
	check(dual_attacks and not extra_attack, "The paired opening reserves both slots for the two arms")
	_check_dual_recovery()
	# The manual clock advanced through a beam but never ticked the player's invulnerability.
	player.invulnerability_remaining = 0.0
	player.apply_damage(player.health)
	check(not service.active and boss.phase==boss.Phase.PLAYER_DOWN and not service.tracks[0].is_displaying() and not service.tracks[1].is_displaying(), "Death cancels both clocks")
	key(KEY_P)
	await ticks(3)
	print("FOUR_PHASE_SERVICE_PASS_DUAL_TRACKS")


func _service_damage_checks() -> void:
	# Run the actual track clock without the partner or head. Ignore the
	# player's invulnerability so it cannot conceal duplicate contacts.
	var expected := {&"slam":2, &"sweep":2, &"hammer":1, &"heavy":2, &"fan":1, &"disc":2}
	for kind: StringName in expected:
		_start_service()
		var index := 0 if kind in [&"slam", &"sweep", &"hammer"] else 1
		var track = boss.service.tracks[index]
		stand(Vector2(1090 if index == 0 else 1760, 998))
		track.begin(kind, boss.service.sides[index].controller)
		for step in 300:
			player.invulnerability_remaining = 0.0
			if track.step(1.0 / 60.0):
				break
		check(player.health == player.max_health - expected[kind] and not track.is_displaying(),
			"One hit at the right damage on maintenance track " + kind)
	print("FOUR_PHASE_SERVICE_DAMAGE ", expected)


func _test_joint_restart() -> void:
	for i in 2:
		_start_service()
		var service = boss.service
		stand(service.sides[i].controller)
		check(_service_until(func(): return service.sides[i].state == "repair", 1.2), "Prepare first arm")
		service._revive(i)
		service._start_repair(1 - i)
		service.sides[1 - i].age = service.REPAIR - 0.08
		service.sides[i].wait = 0.0
		service.sides[i].sequence = 1
		var combined := _service_until(func():
			return service.tracks[0].name_id == &"sweep" and service.tracks[1].name_id == &"fan", 0.75)
		check(combined and not service._counter_open(), "No solo overheat just before the pair is ready")
		# The first arm has one attack left before it overheats. The linked
		# beam must complete before that pending window, in either order.
		player.invulnerability_remaining = 10.0
		var laser = service.laser
		check(_service_until(func(): return laser.locked, 2.6), "Linked beam acquires after the first arm clears")
		if not laser.locked:
			continue
		var target: Vector2 = laser.target
		var regions: Array = laser.warning_regions()
		for viewport in CAMERA_SIZES:
			var shot: Dictionary = room.camera_frame_for_size(viewport)
			var extents: Vector2 = viewport / shot.zoom
			var visible := Rect2(shot.position - extents * 0.5, extents)
			check(visible.encloses(room.arena_bounds) and visible.has_point(boss.rig.anchor(&"lens")),
				"Repaired hands keep lamp and escape routes framed at %s" % viewport)
			check((boss.rig.anchor(&"lens").y - visible.position.y) * shot.zoom >= 80.0,
				"Head laser begins below the top meter at %s" % viewport)
		if i == 1:
			stand(target + Vector2.LEFT * 205)
		# Keep the fixture invulnerable through the previous fan, then allow
		# damage on the actual beam frame so a collision-only mock cannot pass.
		var dt := 1.0 / 60.0
		for advance in 48:
			if laser._age + dt + 0.00001 >= laser.FIRE_AT:
				break
			boss._physics_process(dt)
		var hp: int = player.health
		player.invulnerability_remaining = 0.0
		check(_service_until(func(): return laser.firing, 0.8) and laser.active_regions() == regions
			and laser.target.is_equal_approx(target), "Dual relay fires on the locked line before venting")
		check(laser._spent == (i == 0) and player.health == hp - 2 * int(i == 0),
			"Standing in the dual beam costs two cells and sidestepping avoids it")
		check(_service_until(func(): return service._counter_open(), 1.1) and not laser.is_displaying(),
			"Pending counter opens at full length after the beam")


func _check_dual_recovery() -> void:
	var service = boss.service
	var windows := 0
	var recovery := 0
	var longest := 0
	var after_cover := false
	var resumed := false
	var beam_fired := false
	var max_threats := 0
	var counter_quiet := true
	for tick in range(18 * 60):
		var was_open: bool = service._counter_open()
		boss._physics_process(1.0 / 60.0)
		var simultaneous := int(service.tracks[0].is_displaying()) + int(service.tracks[1].is_displaying()) \
			+ int(service.laser.is_displaying()) + int(service.pair.attacking())
		max_threats = maxi(max_threats, simultaneous)
		beam_fired = beam_fired or service.laser.firing
		if service._counter_open():
			counter_quiet = counter_quiet and not service.laser.is_displaying()
			if not was_open:
				windows += 1
			recovery = 0
			continue
		after_cover = after_cover or was_open
		if simultaneous > 0:
			resumed = resumed or after_cover
			recovery = 0
		else:
			recovery += 1
			longest = maxi(longest, recovery)
	check(beam_fired and counter_quiet and max_threats == 2,
		"Dual relay includes a real laser, no third threat and no beam in a counter window")
	check(windows > 0 and resumed and longest <= 17,
		"Restored arms or lens resume within 0.28s with both shutters closed after a counter")
	print("FOUR_PHASE_DUAL_RECOVERY max_idle_ticks=", longest, " windows=", windows,
		" paired_laser=", beam_fired, " peak_threats=", max_threats)


func final_handover() -> void:
	var service = boss.service
	var left: Vector2 = boss.rig.wrist_for_palm(&"left", room.left_seat.global_position, 0.0)
	var right: Vector2 = room.right_seat.global_position + Vector2(57, -98)
	for mask in 4:
		_make_form(3)
		boss._physics_process(boss.duration)
		# Keep live cleaners for the shutdown assertion, but let their exclusive interval expire.
		boss._physics_process(service.CLEAR_SECONDS)
		for side in 2:
			if mask & (1 << side):
				service._revive(side)
		boss._physics_process(0.94)
		for side in 2:
			service._open(side)
		boss._physics_process(0.42)
		var before: Array = [boss.rig.anchor(&"left_wrist"), boss.rig.anchor(&"right_wrist")]
		for key in service.IDS:
			boss.parts[key].apply_damage(B.RELAY_HP)
		boss._physics_process(0.02)
		check(boss.form == 4 and boss.phase == boss.Phase.TRANSITION and boss.duration == 4.50
			and not player.controls_enabled and not boss.core.visible and not room.passage_open,
			"Final handover starts sealed, mask %d" % mask)
		check(boss.rig.anchor(&"left_wrist").distance_to(before[0]) < 0.1
			and boss.rig.anchor(&"right_wrist").distance_to(before[1]) < 0.1, "No wrist cut, mask %d" % mask)
		check(service.pair.living() == 0 and service.danger().is_empty()
			and boss.weak_points().is_empty() and boss.hud_status().parts == "", "Old attacks and bar stop")
		boss._physics_process(1.44)
		check(boss.rig.anchor(&"left_wrist").distance_to(left) < 0.1 and room.left_seat.captured
			and boss.rig.anchor(&"right_wrist").distance_to(right) < 0.1, "Wrists settle on deck, mask %d" % mask)
		boss._physics_process(1.50)
		check(not service.art.visible and not boss.core.visible, "Ring clears before the carriage is deployed")
		boss._physics_process(1.14)
		check(boss.core.visible and boss.core.global_position.y < room.core_marker.global_position.y
			and not boss.accepts_thermal_burn() and boss.health == B.OVERLOAD_AT and not boss.parts[&"core"].collision_layer,
			"Locked core slides down before receiving contact")
		boss._physics_process(0.42)
		check(boss.phase == boss.Phase.READY and player.controls_enabled and boss.health == B.OVERLOAD_AT
			and boss.core.global_position.is_equal_approx(room.core_marker.global_position), "Handover ends at 4.5 seconds")
	key(KEY_P)
	room.select_start(4)
	key(KEY_E)
	boss.set_physics_process(false)
	boss._physics_process(2.18)
	check(service.art.visible and not boss.core.visible and boss.rig.anchor(&"right_wrist").distance_to(right) < 0.1,
		"Practice includes the failed maintenance system and the dropped right wrist")
	key(KEY_P)
	await ticks(2)
	check(player.controls_enabled and not service.active and not boss.core.visible and not room.passage_open
		and not room.get_node("ReactionArt").directive_fx.visible, "P cancels the entire transfer")
	room.select_start(0)
	room.intro_seen = true
	print("LAST_DIRECTIVE_HANDOVER_PASS masks=0,1,2,3 practice=4 retry=true")


func _open_core() -> void:
	_make_form(4)
	boss._enter(boss.Phase.OPENING, boss.core.cue_seconds(&"opening",&"core_exposed"))
	boss._physics_process(boss.duration)
	await ticks(3)


func core_and_weapons() -> void:
	await _open_core()
	var at: Vector2 = room.core_marker.global_position
	check(boss.phase == boss.Phase.EXPOSED and boss.duration == B.EXPOSURE, "Only full exposure starts the timer")
	stand(at + Vector2.DOWN * 95)
	check(room.camera_frame_for_size(CAMERA_SIZES[0]).zoom > 0.70, "Push in when both Xiaoyi and the exposed core fit")
	check(boss.core.global_position.is_equal_approx(at)
		and boss.parts[&"core"].get_thermal_burn_anchor().global_position.is_equal_approx(at)
		and not room.map.get_node("CoreGateBlocker/Collision").disabled, "Visible carriage and burn share the reachable anchor")
	var cover_z: int = boss.core.z_index + boss.core.get_node("Shutters").z_index
	check(cover_z < boss.attacks.z_index and boss.attacks.z_index < player.z_index,
		"Point-blank eye beams and crown warnings remain visible over the closed shutters and below Xiaoyi")
	for offset: Vector2 in [Vector2(0,95),Vector2(-65,73),Vector2(65,73)]:
		stand(at + offset)
		await ticks(3)
		var q := PhysicsRayQueryParameters2D.create(player.global_position, at, 5)
		q.collide_with_areas = true
		var ray: Dictionary = player.get_world_2d().direct_space_state.intersect_ray(q)
		check(ray.get("collider") == boss.parts[&"core"], "Front and diagonal core access behind a closed gate " + str(offset))
	var core = boss.parts[&"core"]
	boss._enter(boss.Phase.CLOSING, 0.73)
	var before: int = boss.health
	var rejected: int = core.take_directional_pulse_contact(2,player,at,Vector2.UP)
	check(rejected == 0 and boss.health == before and not core.accepts_thermal_burn(), "Closed armor rejects weapons")
	check(boss.effects._strikes.back().kind == boss.effects.Strike.BLOCK and room._boss_health.health == B.OVERLOAD_AT,
		"Deflection shows only cold sparks and no lost health")
	boss._enter(boss.Phase.EXPOSED,B.EXPOSURE)
	stand(at + Vector2(0, 100))
	key(KEY_1)
	await ticks(8)
	trigger(at,true)
	await ticks(6)
	trigger(at,false)
	check(await until(func(): return boss.health < before, 60), "Real pulse from the rig")
	await ticks(40)
	var pressure: int = player.pressure
	before = boss.health
	key(KEY_2)
	await ticks(3)
	var origin: Dictionary = player.get_shot_origin(player.AttackMode.SCATTER)
	check(not origin.blocked and player.fire_scatter(Vector2(origin.position).direction_to(at)), "Real scatter launch")
	await ticks(39)
	check(before - boss.health == 3 and player.pressure == pressure - 1, "Actual three-fragment cap and one pressure debit")
	check(boss.health == B.OVERLOAD_AT - 4, "Pulse and scatter remove four from the final core")
	await _open_core()
	stand(at+Vector2(0,100))
	core=boss.parts[&"core"]
	pressure=player.pressure
	key(KEY_3)
	await ticks(4)
	trigger(at, true)
	for i in 95:
		aim(at)
		await physics_frame
		if player.has_active_thermal_burns():
			break
	check(player.is_spraying() and player.has_active_thermal_burns() and player.last_thermal_trace.get("collider") == core, "Real stream reaches exposed copper")
	trigger(at,false)
	before = boss.health
	boss._enter(boss.Phase.CLOSING,0.7)
	await ticks(34)
	check(boss.health == before - 1 and not core.accepts_thermal_burn() and player.pressure == pressure,
		"Residual burn ticks through closed armor without pressure debit")
	_make_form(3)
	check(not player.has_active_thermal_burns() and not player.is_spraying(), "Old heat cannot cross encounters")
	print("FOUR_PHASE_NATIVE_WEAPONS end pressure=",pressure,"->",player.pressure)


func retries_and_passage() -> void:
	var strikes: Array[StringName] = [&"slam", &"fan", &"columns", &"eyes"]
	for stage in range(1,5):
		if stage == 3:
			_start_service()
			check(_service_until(func(): return boss.service.tracks[1].is_displaying(), 3.8),
				"Maintenance threat before death")
		else:
			_lock(strikes[stage - 1], Vector2(1425, 1050), stage)
			boss._start_strike()
			boss.attacks.strike(0.0, 0.11)
			check(boss.attacks.firing and boss.attacks.is_displaying(), "Strike scheduled for form " + str(stage))
		player.apply_damage(player.health)
		check(boss.phase == boss.Phase.PLAYER_DOWN and boss.weak_points().is_empty()
			and not boss.attacks.is_displaying() and not room.passage_open, "Death cleans form " + str(stage))
		check(_player_audio() == field_audio, "Player death restores field audio in form %d" % stage)
		key(KEY_P)
		await ticks(2)
		check(player.controls_enabled and player.health == player.max_health and player.pressure == 8
			and not player.has_active_thermal_burns() and not player.is_spraying() and boss.pins == 7 and boss.latches == 3
			and boss.health == B.CORE_HP and boss.phase == boss.Phase.STANDBY and player.selected_mode == player.AttackMode.LASER,
			"Safe retry restores form " + str(stage))
	_start_service()
	stand(Vector2(1710, 1010))
	check(_service_until(func(): return boss.service.sides[1].state == "repair", 1.2), "Right repair selected on right half")
	var relay = boss.parts[&"relay_right"]
	relay.apply_damage(2)
	boss._physics_process(0.41)
	var at: Vector2 = relay.global_position
	stand(at + Vector2(0, 100))
	key(KEY_3)
	await ticks(6)
	trigger(at, true)
	for tick in 90:
		aim(at)
		await physics_frame
		if player.has_active_thermal_burns():
			break
	check(player.has_active_thermal_burns(), "Start a real burn before retry")
	key(KEY_P)
	trigger(at, false)
	await ticks(133)
	check(not player.is_spraying() and not player.has_active_thermal_burns() and boss.health == B.CORE_HP
		and boss.phase == boss.Phase.STANDBY and boss.effects._sparks.is_empty(), "P clears fire and old effects for the whole burn lifetime")
	for attempt in 2:
		await _open_core()
		boss.parts[&"core"].apply_damage(B.OVERLOAD_AT)
		check(room.music.battle.stream == room.music.outro and room.music.playhead == 36.0,
			"Defeat immediately releases the six-second musical ending")
		check(boss.phase == boss.Phase.SHUTDOWN and not room.passage_open and not boss.attacks.is_displaying(),
			"Defeat cancels all attacks before opening")
		boss._physics_process(5.2)
		await ticks(2)
		check(not room.passage_open and not room.map.get_node("CoreGateBlocker/Collision").disabled, "Partial door stays solid")
		if attempt == 0:
			key(KEY_P)
			await ticks(2)
			check(not room.passage_open and stops == 0 and room.map.get_node("Art/CoreGate").visible, "Cancel an opening door")
	boss._physics_process(3.0)
	await ticks(3)
	check(stops == 1 and room.passage_open and room.map.get_node("CoreGateBlocker/Collision").disabled
		and not room.map.get_node("CoreGateBlocker/Occluder").visible and not room.get_node("DeckLimit/Rim").visible,
		"Gate clears on completion once")
	check(_player_audio() == field_audio, "Opening the gate restores field audio before leaving the arena")
	check(await walk(room.map.get_node("Markers/CoreExit").global_position), "Walk through the real opening")
	check(room.completed and stops == 1 and not room.music.fighting and not room.overture.visible,
		"Completion at CoreExit restores exploration audio and clears the last particles")
	print("FOUR_PHASE_LIFECYCLE end stops=",stops)

func capture_checks() -> void:
	for side in [-1,1]:
		var where:=Vector2(1425+side*440,965)
		var kind:=&"snatch" if side>0 else &"cage"
		_lock(kind,where,1 if side<0 else 2)
		boss._start_strike()
		boss._physics_process(B.CAPTURE_CUE+.005)
		check(boss.phase==boss.Phase.CAPTURE and not player.controls_enabled and not player.visible,"Centre commits grip")
		boss._physics_process(.93)
		check(boss.grab_center.y < where.y-207 and not player.is_dead,"Hand lifts before squeeze")
		boss._physics_process(.19)
		check(player.is_dead and boss.grip.visible and boss.phase==boss.Phase.PLAYER_DOWN and not room.passage_open,"Crush is lethal at frame 26, before release")
		boss._physics_process(.72)
		check(not boss.grip.visible,"Inert fingers reopen after death")
		key(KEY_P)
		check(player.visible and not boss.grip.visible and player.controls_enabled,"Grip releases on retry")
		_lock(kind,where,1 if side<0 else 2)
		boss._start_strike()
		boss._physics_process(.64)
		key(KEY_P)
		check(boss.phase==boss.Phase.STANDBY and player.visible and not player.is_dead,"Reset mid-grab cancels execution")
	await ticks(1)


func _after_cannon() -> void:
	_make_form(4)
	check(boss.LAST_SEQUENCE == [&"rows", &"head_fan", &"eyes", &"cannon"], "Final volley uses only the deck and head")
	boss._step = boss.LAST_SEQUENCE.size() - 1
	boss.attack_name = &"cannon"
	boss._enter(boss.Phase.RECOVERY, B.RECOVERY)
	boss._physics_process(B.RECOVERY)
	var focus = boss.parts[&"gate_focus"]
	focus.apply_damage(1)
	check(boss.phase == boss.Phase.DOCK and focus.collision_layer == 0, "No unlocking during approach")
	boss._physics_process(B.DOCK_TIME)
	check(boss.phase == boss.Phase.FOCUS and focus.collision_layer == 4 and boss.weak_points() == [focus]
		and focus.global_position.is_equal_approx(boss.core.global_position)
		and focus.global_position.is_equal_approx(boss.gate_focus_position()), "Door light and target share one position")


func _check_parked() -> void:
	check(room.left_seat.captured and boss.rig.anchor(&"left_palm").distance_to(room.left_seat.global_position) < 0.1
		and boss.rig.anchor(&"right_wrist").distance_to(room.right_seat.global_position + Vector2(57, -98)) < 0.1,
		"Both wrists stay parked during " + boss.Phase.keys()[boss.phase])


func gate_focus_checks() -> void:
	_after_cannon()
	_check_parked()
	var focus = boss.parts[&"gate_focus"]
	var at: Vector2 = focus.global_position
	boss.parts[&"core"].apply_damage(B.OVERLOAD_AT)
	boss.contact(&"gate_focus", 1, at, &"burn")
	check(boss.health == B.OVERLOAD_AT and boss.phase == boss.Phase.FOCUS, "Armor hits and lingering burns do not release the lock")
	boss._physics_process(B.FOCUS_TIME)
	focus.apply_damage(1)
	check(boss.phase == boss.Phase.FOCUS_MISSED and not focus.collision_layer and boss.health == B.OVERLOAD_AT, "Timeout closes the focus")
	boss._physics_process(B.RELEASE_TIME)
	boss._physics_process(boss.duration)
	check(boss.attack_name == &"rows" and boss.phase == boss.Phase.WINDUP and not room.passage_open,
		"Missed focus restarts the volley without a free opening")
	_check_parked()
	for weapon in [KEY_1, KEY_2, KEY_3]:
		_after_cannon()
		var offset := Vector2(0, 110) if weapon == KEY_1 else Vector2(-72 if weapon == KEY_2 else 72, 94)
		stand(at + offset)
		key(weapon as Key)
		await ticks(8)
		var pressure: int = player.pressure
		var first := hits.size()
		trigger(at, true)
		if weapon != KEY_3:
			await ticks(5)
			trigger(at, false)
		check(await until(func(): return boss.phase == boss.Phase.UNLOCK, 70), "Actual weapon reaches focus " + str(weapon))
		if weapon == KEY_3:
			trigger(at, false)
		await ticks(32)
		var events := 0
		for hit in hits.slice(first):
			if hit.id == &"gate_focus":
				events += 1
		check(events == 1 and not focus.collision_layer and not player.has_active_thermal_burns()
			and player.pressure == pressure - int(weapon == KEY_2), "Exactly one unlock, no extra ammo or stale burn")
		_check_parked()
		boss._physics_process(B.RELEASE_TIME)
		check(boss.phase == boss.Phase.OPENING and boss.health == B.OVERLOAD_AT and not boss.accepts_thermal_burn(), "Unlock deals no damage")
		boss._physics_process(boss.duration)
		check(boss.phase == boss.Phase.EXPOSED and boss.duration == 3.15 and boss.core.global_position.is_equal_approx(room.core_marker.global_position)
			and not room.passage_open and not room._gate_shape.disabled, "Only the copper shutter opens")
		_check_parked()
	_after_cannon()
	key(KEY_P)
	check(not focus.collision_layer and not boss.core.visible and room.left_seat.captured == false, "Retry clears focus and old arm locks")
	print("GATE_FOCUS_CHECK end weapons=3 timeout=rows retry=yes")
