extends SceneTree
## Use an empty temporary APPDATA named hud-<unique> and run -- write, then
## -- read with that same directory. Never seed a live or previously used slot.
const SAVE := preload("res://scenes/gameplay/journey_save.gd")
const ARCHIVE := preload("res://scenes/gameplay/journey_archive.gd")
const FIXTURE := preload("res://tests/manual/gameplay/journey_archive_check.gd")
const TITLE := "res://scenes/main.tscn"
const CLOCK := SAVE.CLOCK
var archive := ARCHIVE.new()
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> bool:
	if not condition:
		failures.append(message)
		printerr("FAIL ",message)
	return condition


func ticks(n: int) -> void:
	for i in n: await process_frame


func arrive(path: String) -> bool:
	var until := Time.get_ticks_msec()+180000
	while Time.get_ticks_msec()<until:
		await process_frame
		if not root.has_node("EntryLoading") and current_scene and current_scene.scene_file_path==path:
			await ticks(2)
			return true
	return check(false,"Load "+path)


func enter(id: int, from_continue := false, from_new := false) -> bool:
	var home = current_scene
	if from_continue:
		home.start_button.pressed.emit()
		await ticks(12)
		if not check(home.archive_overlay.visible and home.archive_panel.selected_id == archive.latest(),"Continue selects latest without loading"): return false
		home.archive_panel.action_buttons[id-1].pressed.emit()
	elif from_new:
		home.restart_button.pressed.emit()
		await ticks(12)
		var resume: Button = home.archive_panel.resume_buttons[id-1]
		if not check(resume.is_visible_in_tree() and not resume.disabled,"Occupied slot offers Continue"): return false
		resume.pressed.emit()
	else:
		home.archive_button.pressed.emit()
		await ticks(12)
		home.archive_panel.action_buttons[id-1].pressed.emit()
	if not check(root.has_node("EntryLoading"),"Archive opens actual loader"): return false
	var session: Dictionary = get_meta("journey_session")
	check(session.path==archive.path(id) and session.slot_id==id,"Explicit slot and path")
	if not await arrive([SAVE.SCENE,SAVE.SPINE,SAVE.THORAX][id-1]): return false
	var owner = current_scene
	check((owner.journey_save_path if id==1 else owner.save_path)==archive.path(id),"Room writes bound slot")
	check(archive.latest()==id and CLOCK.active_slot()==id,"Only real play updates recent")
	print("ENTERED ",id," ",owner.scene_file_path)
	return true


func fingerprint(id: int) -> String:
	var path := archive.path(id)
	return FileAccess.get_sha256(path)+FileAccess.get_sha256(path+".bak")


func verify(id: int) -> void:
	var saved := SAVE.read_save(archive.path(id))
	check(saved.get("slot_id")==id,"Identity "+str(id))
	check(saved.snapshot.player.health==4,"Saved damage "+str(id))
	check(saved.play_seconds > [1739,4092,8198][id-1],"Played time")
	if id>1:
		check(saved.spine_flow.ammo==(4 if id==2 else 2),"Pressure "+str(id))
	if id==3:
		check(saved.snapshot.room.right_gantry.done and saved.thorax_flow.phase=="ready","Right cabinet after close")


func menu_exit(menu) -> bool:
	menu.toggle_pause()
	await ticks(2)
	for b in menu._content.get_children():
		if b is Button and b.text=="返回首页":
			b.pressed.emit()
			return await arrive(TITLE)
	return check(false,"Pause return button")


func verify_clock(menu) -> void:
	var running := root.get_node("JourneyClock")
	var before: float = running.seconds
	OS.delay_msec(80)
	await ticks(2)
	check(running.seconds>=before+0.07,"Real-time play")
	menu.toggle_pause()
	await ticks(2)
	before = running.seconds
	OS.delay_msec(70)
	await ticks(2)
	check(running.seconds==before,"Paused clock")
	menu.close_and_resume()
	var modal := preload("res://scenes/gameplay/interaction_time_controller.gd").new()
	current_scene.add_child(modal)
	check(modal.begin_pause(current_scene),"Modal owns paused tree")
	await ticks(2)
	before = running.seconds
	OS.delay_msec(80)
	await ticks(2)
	check(running.seconds>=before+0.07 and paused,"Puzzle clock")
	modal.release()
	modal.queue_free()


func run() -> void:
	var home := OS.get_environment("APPDATA").replace("\\","/").simplify_path()
	var user := OS.get_user_data_dir().replace("\\","/").simplify_path()
	if not home.get_file().begins_with("hud-") or not user.begins_with(home+"/"):
		printerr("Set a fresh temporary APPDATA named hud-<unique> before running archive isolation.")
		quit(2)
		return
	var mode := OS.get_cmdline_user_args()
	check(archive.setup()==OK,"Storage")
	if "write" in mode or "checkpoints" in mode:
		for row in archive.slots():
			if not check(row.status=="empty","Expected isolated empty slots"):
				quit(2)
				return
		if "checkpoints" in mode:
			check(FIXTURE.seed_slot(archive,3),"Seed pre-boss checkpoint")
		else:
			for id in ARCHIVE.IDS: check(FIXTURE.seed_slot(archive,id),"Create "+str(id))
			archive.mark_played(2)
	if change_scene_to_file(TITLE)!=OK or not await arrive(TITLE):
		quit(1)
		return
	if "checkpoints" in mode: await checkpoint_route()
	elif "write" in mode: await write_route()
	else: await read_route()
	if not failures.is_empty(): quit(1)


func checkpoint_route() -> void:
	var third := fingerprint(3)
	current_scene.restart_button.pressed.emit()
	var panel = current_scene.archive_panel
	check(panel.selected_id==1,"First empty is preferred")
	panel.action_buttons[0].pressed.emit()
	await ticks(3)
	if not check(current_scene.has_method("_finish"),"Blank slot starts the intro"): return
	current_scene._finish()
	if not await arrive(SAVE.SCENE): return
	check(archive.latest()==1 and third==fingerprint(3),"Independent first save")
	if not await menu_exit(current_scene.game_menus): return
	var first := fingerprint(1)
	if not await enter(3): return
	for down in [true,false]:
		var event := InputEventAction.new()
		event.action = &"interact"
		event.pressed = down
		root.push_input(event,true)
		await process_frame
	if not await arrive("res://scenes/gameplay/thorax_finale.tscn"): return
	check(current_scene.transfer_payload.path==archive.path(3) and current_scene._encounter_started,"Bound finale transfer")
	var checkpoint := SAVE.read_save(archive.path(3))
	OS.delay_msec(100)
	await ticks(3)
	if not await menu_exit(current_scene.menus): return
	var saved := SAVE.read_save(archive.path(3))
	check(saved.play_seconds>checkpoint.play_seconds and saved.preview_id=="mainframe","Mid-fight play clock and thumbnail")
	check(saved.snapshot.player==checkpoint.snapshot.player and saved.thorax_flow.phase=="ready","Combat retains safe checkpoint")
	check(archive.latest()==3 and archive.slots()[1].status=="empty" and first==fingerprint(1),"No cross-slot effects")
	print("ARCHIVE_CHECKPOINTS_", "PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)


func write_route() -> void:
	for id in ARCHIVE.IDS:
		var untouched := {}
		for n in ARCHIVE.IDS:
			if n!=id: untouched[n] = fingerprint(n)
		if not await enter(id, id == 1, id == 2): return
		var room = current_scene
		var player = room.hero() if id==2 else room.player
		var menu = room.game_menus if id==1 else room.menus
		if id==1:
			await verify_clock(menu)
			check(SAVE.write_save(archive.path(2),SAVE.read_save(archive.path(2)),SAVE.SPINE)==ERR_BUSY,"Reject stale writer")
		player.apply_damage(1)
		check(player.health==4,"Live damage")
		if id>1:
			check(player.pressure >= 1,"Pressure available")
			player.pressure -= 1
			player.pressure_changed.emit(player.pressure)
		menu.unlock_achievement("first_terminal" if id==1 else "first_retry",false)
		if id<3:
			if not await menu_exit(menu): return
			verify(id)
		for n in untouched:
			check(fingerprint(n)==untouched[n],"No mutation of "+str(n))
	print("ISOLATION_WRITE ",failures)
	if failures.is_empty(): root.close_requested.emit()


func read_route() -> void:
	for id in ARCHIVE.IDS: verify(id)
	if not check(archive.latest()==3,"Window-close selection"): return
	var untouched := fingerprint(2)
	if not await enter(3,true): return
	# READY is a full-health retry checkpoint. Verify the actual saved damage
	# separately from the existing post-load heal at the service console.
	var checkpoint = current_scene.get_node("Map/Markers/CoreMaintenanceConsole")
	check(current_scene.player.pressure==2 and current_scene.player.health==current_scene.player.max_health
		and current_scene.player.global_position.distance_to(checkpoint.global_position)<1.0
		and SAVE.read_save(archive.path(3)).snapshot.player.health==4,"Third slot READY resume")
	if not await menu_exit(current_scene.menus): return
	if not await enter(1): return
	var level = current_scene
	check(level.pulse_learned and level.player.health==4,"Abdomen resume")
	check(level.game_menus.achievements.has("first_terminal") and not level.game_menus.achievements.has("first_retry"),"Achievements isolated")
	check(untouched==fingerprint(2),"Middle slot unchanged across relaunch")
	await menu_exit(level.game_menus)
	var first := fingerprint(1)
	var third := fingerprint(3)
	current_scene.restart_button.pressed.emit()
	var panel = current_scene.archive_panel
	panel.action_buttons[1].pressed.emit()
	check(root.gui_get_focus_owner()==panel.cancel_button,"Restart safe focus")
	panel.confirm_button.pressed.emit()
	await ticks(3)
	check(fingerprint(2)==untouched,"Prior slot retained during intro")
	check(get_meta("journey_session",{}).get("slot_id")==2,"New journey explicit target")
	if not check(current_scene.has_method("_finish"),"Intro playing"): return
	current_scene._finish()
	if not await arrive(SAVE.SCENE): return
	check(not current_scene.pulse_learned and current_scene.game_menus.achievements.is_empty(),"Restarted with fresh progress")
	check(archive.latest()==2 and SAVE.read_save(archive.path(2)).play_seconds<4092,"New played slot and timer")
	check(not SAVE.read_save(archive.path(2)+".bak").first_level_cleared,"Previous progress cannot return via backup")
	check(first==fingerprint(1) and third==fingerprint(3),"Restart affects only selected slot")
	await menu_exit(current_scene.game_menus)
	await ticks(4)
	print("JOURNEY_ARCHIVE_ISOLATION_", "PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)
