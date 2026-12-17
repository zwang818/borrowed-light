extends "res://tests/manual/b_combat/thorax_twin/hunt_record.gd"
## Lifecycle boundary fixture only. Each marked death invokes the normal damage
## receiver at a live state edge, followed by a real click on the retry menu.
## This operator is never used on either complete rescue or pursuit captures.
var restored := 0
var log_title := ["追击", "扑击", "校准", "强光撤退", "双机接敌"]

func run():
	var entry:=load("res://scenes/gameplay/thorax_level.tscn") as PackedScene
	room=entry.instantiate()
	root.add_child(room)
	current_scene=room
	for i in 1600:
		if room.entry_ready:break
		await physics_frame
	assert(room.entry_ready)
	player=room.player
	rescue=room.left_rescue
	panel=room.calibrator
	ai=room.night_encounter
	install_status()
	if "capture" in OS.get_cmdline_user_args():
		RenderingServer.viewport_set_update_mode(root.get_viewport_rid(),RenderingServer.VIEWPORT_UPDATE_ALWAYS)
		process_frame.connect(force_frame)
	physics_frame.connect(monitor)
	panel.powered.connect(power_up)
	for i in 5:
		actor=ai.cleaner if i==4 else ai._actors_by_circuit[&"p3_right_near_switch"]
		hunter=actor.hunt
		title.text="边界测试   ·   %s中触发致死伤害   ·   自动点按重试" % log_title[i]
		if not await attempt(i):
			print("RETRY_FAILED ",i," ",player.global_position," state=",actor.get_encounter_state())
			break
		restored+=1
	print("HUNT_RESET_COUNT ",restored)
	running=false
	paused=false
	stop()
	physics_frame.disconnect(monitor)
	if process_frame.is_connected(force_frame):process_frame.disconnect(force_frame)
	room.queue_free()
	await process_frame
	quit(0 if restored==5 else 1)

func attempt(scenario:int)->bool:
	player.global_position=[Vector2(2675,1265),Vector2(2465,1268),Vector2(2084,1242),Vector2(2084,1242),Vector2(514,973)][scenario]
	if scenario==1:player.global_position=Vector2(minf(actor.global_position.x+185,2680),1268)
	player.reset_physics_interpolation()
	room._update_camera()
	room.camera.reset_smoothing()
	previous=Vector2.INF
	running=true
	var ready:=false
	var start:=timer
	for step in 650:
		if step==8:
			if scenario in [2,3]:key(KEY_E)
			else: fire(actor.global_position)
		await physics_frame
		match scenario:
			0:ready=hunter.mode==&"chase" and hunter.age>0.30 and actor.get_encounter_state()==&"stalk"
			1:ready=hunter.attack.kind==&"lunge" and actor.get_encounter_state()==&"strike" and actor._state_time>=0.11
			2:ready=panel.phase==&"roll" and step>78
			3:
				var j:int=panel.current_reel()
				if j>=0 and panel.is_lockable(j):key(KEY_SPACE)
				ready=actor.get_encounter_state()==&"retreat" and actor._state_time>=0.32
			4:ready=hunter.mode==&"chase" and ai.blocker.hunt.mode in [&"chase",&"guard"] and step>48
		if ready and player.invulnerability_remaining<=0.0:break
	if not ready or player.is_dead:return false
	print("BOUNDARY ",scenario," at=",timer," after=",timer-start," mode=",hunter.mode," attack=",hunter.attack.kind," state=",actor.get_encounter_state()," panel=",panel.phase," blocker=",ai.blocker.hunt.mode)
	player.apply_damage(player.health)
	if not player.is_dead:return false
	for step in 240:
		if room.menus.recovery_phase==room.menus.RecoveryPhase.WAITING:break
		await physics_frame
	await ticks(30)
	for b in room.menus.find_children("*","Button",true,false):
		if b.text=="重试" and b.is_visible_in_tree() and not b.disabled:
			print("RETRY_KEY ",scenario," ",timer)
			click(b)
			break
	for step in 240:
		await physics_frame
		if not paused and player.controls_enabled and not player.is_dead:break
	var ok:bool=not paused and player.controls_enabled and player.health==player.max_health and not panel.is_open() and not player.is_paralyzed() and ai.attack_owner==null
	for unit in ai._actors_by_circuit.values():
		ok=ok and unit.hunt.attack.kind.is_empty() and unit.hunt.attack.regions.is_empty() and unit.hunt.memory==0 and unit.hunt.exposure==0 and unit.escort_arc_remaining()==0
		print("CLEANUP ",scenario," ",unit.name," old_path=",unit._path.size()," goal=",unit._path_goal," target=",unit.hunt.last_known," voices=",unit.hunt.fx.voices.filter(func(v):return v.playing).size()," audio=",unit._audio.playing," trail=",unit.hunt.fx.trail.size())
		ok=ok and not unit.hunt.last_known.is_finite() and not unit._audio.playing and unit.hunt.fx.trail.is_empty()
		for v in unit.hunt.fx.voices:ok=ok and not v.playing
	print("RETRY_CHECK ",scenario," ok=",ok," hp=",player.health," phase=",panel.phase)
	title.text="边界测试   ·   %s   ·   重试完成" % log_title[scenario]
	await ticks(57)
	return ok
