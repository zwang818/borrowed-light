extends SceneTree
## Run in a temporary APPDATA with --headless --fixed-fps 60. For captures,
## use GL Compatibility and -- --shots <external-directory>.
const DECK := preload("res://scenes/gameplay/thorax_level.tscn")
const FIGHT := preload("res://scenes/gameplay/thorax_finale.tscn")
const PRACTICE := preload("res://tests/manual/b_combat/thorax_mainframe/thorax_mainframe_playtest.tscn")
const SIZES := [Vector2i(1280,720), Vector2i(1600,900), Vector2i(1920,1080),
	Vector2i(2560,1440), Vector2i(1024,768), Vector2i(1440,900)]
var issues: Array[String] = []
var arena
var actor
var meter
var captures := ""


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, context: String) -> void:
	if not ok:
		issues.append(context)
		printerr(context)


func _ticks(n: int) -> void:
	for i in n: await physics_frame


func _key(code: Key) -> void:
	for down in [true,false]:
		var input := InputEventKey.new()
		input.physical_keycode = code
		input.pressed = down
		root.push_input(input,true)


func _install(scene: PackedScene, transfer: Dictionary) -> void:
	arena = scene.instantiate()
	if not transfer.is_empty():
		arena.transfer_payload = transfer
	root.add_child(arena)
	current_scene = arena
	while not arena.entry_ready or (scene == FIGHT and not arena.initialized):
		await physics_frame
	await _ticks(3)


func _dispose() -> void:
	paused = false
	arena.queue_free()
	await process_frame
	OS.delay_msec(100)
	await process_frame


func _panels() -> Array:
	var health: Control = arena.get_node("HUD/PlayerDurability")
	var ammunition: Control = health.get_node("RightArmPressure")
	return [health.get_script(),health.get_global_rect(),ammunition.get_script(),ammunition.get_global_rect(),
		health.theme, health.get_theme_font("font","Label"),ammunition.get_theme_font("font","Label")]


func _capture(name: String) -> void:
	if captures.is_empty(): return
	await process_frame
	RenderingServer.force_draw(false)
	var image := root.get_texture().get_image()
	_check(image.save_png(captures.path_join(name+".png"))==OK,"Screenshot "+name)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--shots":
		captures = args[1]
		DirAccess.make_dir_recursive_absolute(captures)
		RenderingServer.viewport_set_update_mode(root.get_viewport_rid(),RenderingServer.VIEWPORT_UPDATE_ALWAYS)
	await _install(DECK,{"state":{"assembled":true,"ammo":3,"hauler_parts_collected":true}})
	var baseline := _panels()
	await _dispose()
	await _install(FIGHT,{"path":"","data":{"spine_flow":{"assembled":true,"ammo":3,"capacity":5},
		"thorax_flow":{"phase":"ready"},"snapshot":{"room":{"thorax_twin":{"phase":"COMPLETE"}}}}})
	actor = arena.boss
	meter = arena._boss_health
	var player = arena.player
	var hearts = arena.get_node("HUD/PlayerDurability")
	_check(baseline == _panels(),"Official HUD must use the exploration components, fonts and margins")
	_check(arena.selector == null and arena.contacts == null and not meter.visible,"No practice tools")
	_check(arena.controls.visible and arena.controls.label.text.ends_with("启动维护总机"), "Keep pre-fight interaction")
	arena.on_entry_revealed()
	await _ticks(3)
	_check(not arena._transmission.visible and not arena._dialogue.current, "Silent weapon setup")
	var opening_at_top := false
	for i in 1400:
		if actor.phase != actor.Phase.INTRO: break
		if arena._dialogue.current == 2 and arena._transmission.is_visible_in_tree():
			var rect: Rect2 = arena._transmission.get_global_rect()
			opening_at_top = is_equal_approx(rect.position.y, 16.0) and absf(rect.get_center().x - root.get_visible_rect().size.x / 2.0) < 1.0
		_check(not arena.get_node("HUD/Panel").visible and not arena.get_node("HUD/Help").visible,"No stage during assembly")
		await physics_frame
	_check(opening_at_top, "Opening centered in top notice stack")
	_check(arena._dialogue.seen.has(2) and not arena._transmission.is_visible_in_tree(), "Opening expires before combat")
	_check(actor.phase == actor.Phase.READY and meter.visible,"Reveal at first combat beat")
	await _ticks(30)
	_check(meter.health == actor.battle_health().x and meter.modulate.a > 0.99,"Fully lit in 0.45 seconds")
	_check(not arena.controls.visible and meter.targets.size()==3,"Temporary tutorial, three mechanical pins")
	_key(KEY_F2)
	_key(KEY_F1)
	_key(KEY_P)
	_check(arena._encounter_started and not arena.get_node("HUD/Panel").visible,"Debug keys disabled")
	actor.set_physics_process(false)
	for size in SIZES:
		root.size = size
		await _ticks(5)
		var view: Vector2 = root.get_visible_rect().size
		var panel: Rect2 = hearts.get_global_rect()
		_check(is_equal_approx(panel.position.x,20.0) and is_equal_approx(view.y-panel.end.y,20.0),"Player inset "+str(size))
		_check(is_equal_approx(hearts.position.y-arena.ammo.get_global_rect().end.y,8.0),"Pressure gap")
		_check(meter.size.is_equal_approx(view) and meter.caption_top()<view.y*0.11,"Meter fit "+str(size))
		_check(not arena.controls.visible and not arena.get_node("HUD/Panel").visible,"No debug labels on resize")
		print("HUD_VIEW ",size," logical=",view," player=",panel," ammo=",arena.ammo.get_global_rect())
		await _capture("%dx%d"%[size.x,size.y])
	for code in [KEY_2,KEY_3,KEY_1]:
		_key(code)
		await _ticks(2)
		_check(arena.ammo.visible and arena.ammo._remaining==3 and arena.ammo._capacity==5,"Shared pressure on weapon change")
	player.pressure -= 3
	player.pressure_changed.emit(player.pressure)
	_check(arena.ammo._remaining==0,"Spent pressure")
	player.pressure = 3
	player.pressure_changed.emit(3)
	_check(arena.ammo._remaining==3,"Pressure restored")
	player.apply_damage(1)
	_check(hearts.current_health==player.health and hearts._damage_remaining>0,"Damage flash")
	arena._dialogue = arena.DIALOGUE.new()
	actor._enter(actor.Phase.WRIST_LOCK,actor.B.PIN_WINDOW)
	await _ticks(3)
	_check(arena._caption.is_visible_in_tree() and not arena._transmission.visible and not arena.controls.visible
			and arena._caption.text == arena.DIALOGUE.LINES[5]
			and arena._caption.get_parent().offset_top == meter.caption_top(), "Only wrist cue under health bar")
	_check(meter.targets.all(func(t): return t.live),"Pins mirror weak points")
	var counter: float = meter.counter_left
	_key(KEY_ESCAPE)
	var line_time: float = arena._dialogue.remaining
	await _ticks(30)
	_check(line_time == arena._dialogue.remaining, "Pause freezes dialogue")
	_check(paused and counter==meter.counter_left,"Pause freezes counter")
	_key(KEY_ESCAPE)
	for i in 3:
		var key = actor.PINS[i]
		var target = actor.parts[key]
		target.take_directional_pulse_contact(2,player,target.global_position,Vector2.UP)
		_check(meter.health == actor.battle_health().x and meter.targets[i].broken and meter._breaks.has(key),"Broken pin "+str(i))
	_check(meter.health==34 and meter._hit_left>0.0,"Permanent health, hit trail")
	await _ticks(18)
	_check(meter._breaks.is_empty() and meter._hit_left==0.0,"Trail expires")
	actor._transition_pending = false
	actor.form = actor.Form.PULSE
	actor._enter(actor.Phase.PALM_LOCK,actor.B.CLASP_WINDOW)
	_check(meter.targets.size()==3 and meter.targets[0].live and not meter.targets[2].live,"Latch gates palm")
	actor.form = actor.Form.MAINTENANCE
	actor.service.active = true
	actor.service.deployment = 1.0
	actor._enter(actor.Phase.MAINTAIN,INF)
	var left: Dictionary = actor.service.sides[0]
	left.state = "repair"
	await _ticks(3)
	_check(meter.targets[0].repairing,"Repair cue follows the controller")
	left.state = "open"
	left.age = actor.service.SHUTTER+0.2
	await _ticks(3)
	_check(not meter.targets[0].repairing and meter.targets[0].live and meter.counter_left>0,"Interrupt stops repair pulse")
	left.state = "revived"
	left.revived = true
	await _ticks(2)
	_check(meter.targets[0].revived and not meter.targets[0].repairing,"Revived indicator")
	left.state = "broken"
	await _ticks(2)
	_check(meter.targets[0].broken and not meter.targets[0].revived,"Broken arm")
	actor.form = actor.Form.OVERLOAD
	for phase in [actor.Phase.FOCUS,actor.Phase.EXPOSED]:
		actor._enter(phase,3.0)
		await _ticks(3)
		_check(meter.targets[0].live and meter.counter_left == 3.0 and not arena.get_node("HUD/Panel").visible,"Focus / exposed")
	actor._enter(actor.Phase.CLOSING,0.5)
	_check(meter.counter_left==0 and not meter.targets[0].live,"Close on the same tick")
	_check_dialogue_branches()
	_check_extra_lines()
	arena.set_physics_process(false)
	arena._present_line(16)
	await _ticks(3)
	var closing: Rect2 = arena._transmission.get_global_rect()
	_check(arena._transmission.is_visible_in_tree() and is_equal_approx(closing.position.y, 16.0)
		and absf(closing.get_center().x - root.get_visible_rect().size.x / 2.0) < 1.0, "Door line centered at top")
	arena.reset_playtest()
	_check(arena._dialogue.seen.is_empty() and not arena._caption.get_parent().visible, "Retry clears dialogue")
	await _dispose()
	await _install(PRACTICE,{})
	_check(not arena.get_node("HUD/Panel").visible and arena.ammo._capacity==8,"F6 default HUD")
	_key(KEY_F2)
	_check(arena.contacts.visible and arena.get_node("HUD/Panel").visible,"F2 diagnostics")
	_key(KEY_F2)
	_check(not arena.contacts.visible and not arena.get_node("HUD/Panel").visible,"F2 returns to formal display")
	_key(KEY_F1)
	_check(arena.selector.screen.visible,"F1 practice selector")
	_key(KEY_ESCAPE)
	await _dispose()
	print("THORAX_BOSS_HUD_", "PASS" if issues.is_empty() else "FAIL", " failures=",issues)
	quit(0 if issues.is_empty() else 1)


func _check_dialogue_branches() -> void:
	var lines = arena.DIALOGUE.new()
	actor.form = actor.Form.PALMS
	actor.pin_health[0] = 1
	actor.phase = actor.Phase.WINDUP
	actor.attack_name = &"bait"
	_check(lines.advance(actor, 0.1) == 4, "Left lure")
	actor.phase = actor.Phase.WRIST_LOCK
	_check(lines.advance(actor, 0.1) == 5, "Wrist locked")
	_check(lines.advance(actor, 7.0) == 0 and lines.current == 5, "Hold through long window")
	actor.phase = actor.Phase.RECOVERY
	_check(lines.advance(actor, 0.1) == arena.DIALOGUE.RETRY_WRIST, "Left timeout replaces wrist guide")
	_check(lines.advance(actor, 4.5) == arena.DIALOGUE.CLEAR, "Retry reminder expires")
	actor.phase = actor.Phase.WRIST_LOCK
	_check(lines.advance(actor, 4.0) == 0 and lines.current == 0, "No repeated wrist cue")
	actor.form = actor.Form.PULSE
	actor.phase = actor.Phase.WINDUP
	actor.attack_name = &"heavy"
	_check(lines.advance(actor, 0.1) == 7, "Right lure")
	actor.phase = actor.Phase.PALM_LOCK
	actor.latches = 3
	_check(lines.advance(actor, 0.1) == 8, "Latch cue")
	actor.latches = 1
	_check(lines.advance(actor, 0.1) == 0 and lines.current == 8, "One latch left")
	actor.latches = 0
	_check(lines.advance(actor, 0.1) == 0 and lines.current == 8, "Keep combined cue when both latches break")
	actor.form = actor.Form.MAINTENANCE
	actor.phase = actor.Phase.MAINTAIN
	var service = actor.service
	service.clearing = true
	service.deployment = 0.0
	service.pair.units[0].health = 1
	_check(lines.advance(actor, 0.1) == arena.DIALOGUE.CLEAR, "Discard previous form")
	_check(lines.advance(actor, 3.0) == 0 and not lines.current, "No reveal guide")
	service.clearing = false
	service.deployment = 1.0
	var left: Dictionary = service.sides[0]
	left.state = "repair"
	left.revived = false
	_check(lines.advance(actor, 0.1) == 10, "Repair")
	left.state = "revived"
	left.revived = true
	_check(lines.advance(actor, 5.9) == 0 and lines.advance(actor, 0.1) == arena.DIALOGUE.CLEAR
		and lines.advance(actor, 2.9) == 0 and lines.advance(actor, 0.1) == 11, "Restart guide")
	actor.form = actor.Form.OVERLOAD
	actor.phase = actor.Phase.FOCUS
	_check(lines.advance(actor, 0.1) == arena.DIALOGUE.CLEAR and lines.advance(actor, 3.0) == 13, "Focus")
	actor.phase = actor.Phase.EXPOSED
	actor.health = 6
	_check(lines.advance(actor, 6.1) == 0 and lines.current == 13, "Hold through exposure")
	actor.phase = actor.Phase.CLOSING
	_check(lines.advance(actor, 0.1) == arena.DIALOGUE.CLEAR and lines.advance(actor, 3.0) == 14, "Half health")
	_check(lines.advance(actor, 5.0, true) == 0 and lines.current == 14, "Wait for voice")
	_check(lines.advance(actor, 0.1) == arena.DIALOGUE.CLEAR and lines.advance(actor, 0.1) == 15, "Immediate reply")
	actor.phase = actor.Phase.FOCUS
	_check(lines.advance(actor, 4.5) == arena.DIALOGUE.CLEAR and lines.advance(actor, 3.0) == 0, "No repeated focus")


func _check_extra_lines() -> void:
	actor.health = actor.B.OVERLOAD_AT
	var cues = arena.DIALOGUE
	_check(cues.LINES.size() == 25, "25 journey lines")
	actor.form = actor.Form.PULSE
	actor.phase = actor.Phase.WINDUP
	actor.attack_name = &"snatch"
	_check(cues.new().advance(actor, 0.1) == 0, "No grab warning")
	for trial in [[actor.Form.PALMS, &"hammer", cues.HAMMER],
			[actor.Form.OVERLOAD, &"head_fan", cues.LASER]]:
		var attempt = cues.new()
		actor.form = trial[0]
		actor.attack_name = trial[1]
		actor.variant = 0
		actor.phase = actor.Phase.WINDUP
		_check(attempt.advance(actor, 0.1) == trial[2], "Reaction " + str(trial[1]))
		actor.phase = actor.Phase.RECOVERY
		attempt.advance(actor, 5.0)
		actor.phase = actor.Phase.WINDUP
		_check(attempt.advance(actor, 3.0) == 0, "No repeated reaction")
	var lines = cues.new()
	actor.form = actor.Form.PALMS
	actor.attack_name = &"hammer"
	actor.phase = actor.Phase.WINDUP
	lines.advance(actor, 0.1)
	actor.phase = actor.Phase.WRIST_LOCK
	_check(lines.advance(actor, 0.1) == 5, "Wrist guide takes priority")
	actor.phase = actor.Phase.RECOVERY
	_check(lines.advance(actor, 0.1) == cues.RETRY_WRIST, "Left retry bypasses minimum guide duration")
	actor.phase = actor.Phase.WRIST_LOCK
	lines.advance(actor, 3.1)
	actor.phase = actor.Phase.RECOVERY
	_check(lines.advance(actor, 0.1) == 0, "No repeated left timeout")
	lines = cues.new()
	actor.form = actor.Form.PULSE
	actor.phase = actor.Phase.TRANSITION
	actor.elapsed = 0.0
	_check(lines.advance(actor, 0.1) == cues.LEFT_DOWN, "Left arm down")
	actor.phase = actor.Phase.WINDUP
	actor.attack_name = &"search"
	_check(lines.advance(actor, 0.1) == cues.SEARCH, "Search beam")
	_check(lines.advance(actor, 0.1) == 0, "No repeated search")
	lines = cues.new()
	actor.form = actor.Form.PALMS
	lines.seen[5] = true
	actor.phase = actor.Phase.WRIST_LOCK
	lines.advance(actor, 0.1)
	actor.phase = actor.Phase.RECOVERY
	_check(lines.advance(actor, 0.1) == cues.RETRY_WRIST, "Unfinished wrist")
	lines = cues.new()
	actor.form = actor.Form.PULSE
	actor.phase = actor.Phase.PALM_LOCK
	actor.latches = 0
	actor.palm_health = 1
	_check(lines.advance(actor, 0.1) == 8, "Palm emitter remaining")
	actor.phase = actor.Phase.RECOVERY
	_check(lines.advance(actor, 0.1) == cues.RETRY_PALM, "Right retry after both latches removed")
	actor.phase = actor.Phase.PALM_LOCK
	lines.advance(actor, 4.6)
	actor.phase = actor.Phase.RECOVERY
	_check(lines.advance(actor, 3.1) == 0, "No repeated right retry")
	lines = cues.new()
	actor.form = actor.Form.PULSE
	actor.attack_name = &""
	lines.advance(actor, 0.1)
	actor.form = actor.Form.MAINTENANCE
	actor.phase = actor.Phase.TRANSITION
	actor.elapsed = 0.0
	_check(lines.advance(actor, 0.1) == cues.PALM_DOWN, "Palm disabled")
	actor.elapsed = 1.5
	_check(lines.advance(actor, 0.1) == cues.REPAIR_START, "Repair starts")
	_check(arena._can_overlap_protocol(cues.REPAIR_START, actor.service._voice), "Protocol overlap")
	_check(not arena._can_overlap_protocol(cues.CLEANERS, actor.service._voice), "Only repair can overlap")
	actor.elapsed = 3.2
	_check(lines.advance(actor, 0.1) == cues.CLEANERS, "Two cleaners released")
	actor.phase = actor.Phase.MAINTAIN
	actor.service.clearing = true
	actor.service.deployment = 0.0
	actor.service.pair.units[0].health = 1
	actor.service.pair.units[1].health = 1
	_check(lines.advance(actor, 0.1) == 0 and lines.current == cues.CLEANERS, "Reveal does not replace reaction")
	lines = cues.new()
	actor.service.pair.link.outline = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN])
	_check(lines.advance(actor, 0.1) == cues.FIELD, "Linked cleaners")
	actor.service.pair.link.outline.clear()
	lines.advance(actor, 5.0)
	lines.advance(actor, 3.0)
	actor.form = actor.Form.OVERLOAD
	actor.phase = actor.Phase.TRANSITION
	actor.elapsed = 0.0
	_check(lines.advance(actor, 0.1) == cues.ARMS_DOWN, "Both arms offline")
