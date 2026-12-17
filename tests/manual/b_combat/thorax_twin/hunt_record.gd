extends SceneTree
## Auto-input captures. Only the fixtures explicitly marked as such select an initial foot position.
const LEVEL := preload("res://scenes/gameplay/thorax_level.tscn")
const PANEL_INPUTS := preload("res://tests/manual/b_combat/thorax_interactions/panel_inputs.gd")
const ROUTE := preload("res://scenes/enemies/cleaner/cleaner_pathfinder.gd")
const MOVE := [&"move_left", &"move_right", &"move_up", &"move_down"]
var room
var player
var ai
var rescue
var panel
var actor
var timer := 0
var previous := Vector2.INF
var travelled := 0.0
var stalled := 0
var maximum := 0
var running := false
var shot_count := 0
var label:Label
var title:Label
var patrol_icons:Array[Label]=[]
var chase_distance := 0.0
var chase_frames := 0
var attack_count := 0
var contacts := 0
var first_contact := -1
var lit_tick := -1
var cleared_tick := -1
var variant := "straight"
var hunter
var last_mode := ""
var last_state := ""
var utilities:CanvasLayer

func _initialize():
	run.call_deferred()

func run():
	var args:=OS.get_cmdline_user_args()
	if args.has("capture"):
		RenderingServer.viewport_set_update_mode(root.get_viewport_rid(),RenderingServer.VIEWPORT_UPDATE_ALWAYS)
		process_frame.connect(force_frame)
	for option in args:
		if option=="capture":continue
		variant=option
		await capture_trial()
	if process_frame.is_connected(force_frame):process_frame.disconnect(force_frame)
	quit()

func capture_trial():
	timer=0
	travelled=0.0
	stalled=0
	maximum=0
	shot_count=0
	patrol_icons.clear()
	chase_distance=0.0
	chase_frames=0
	attack_count=0
	contacts=0
	first_contact=-1
	lit_tick=-1
	cleared_tick=-1
	last_mode=""
	last_state=""
	previous=Vector2.INF
	print("SEGMENT_START ",variant," frame=",Engine.get_process_frames())
	room=load("res://tests/manual/b_combat/thorax_twin/thorax_twin_escort_preview.tscn").instantiate() if variant.begins_with("f6") else LEVEL.instantiate()
	root.add_child(room)
	current_scene=room
	for i in 2000:
		if room.entry_ready: break
		await physics_frame
	assert(room.entry_ready)
	player=room.player
	rescue=room.left_rescue
	panel=room.calibrator
	ai=room.night_encounter
	actor=ai._actors_by_circuit[&"p3_right_near_switch"]
	hunter=actor.get("hunt")
	room.calibrator.attempted.connect(func(i,ok): print("PANEL ",timer," ",i," ",ok))
	room.calibrator.powered.connect(power_up)
	room.lighting.switch_pulled.connect(func(id): print("BREAKER ",timer," ",id))
	rescue.phase_changed.connect(func(ph):print("STORY ",timer," ",rescue.Phase.keys()[ph]))
	for a in ai._actors_by_circuit.values():
		a.encounter_state_changed.connect(event.bind(a))
		a.attack_contact.connect(hit.bind(a))
	print("SPAWN ",player.global_position," HP=",player.health," circuit=",ai._actors_by_circuit.keys())
	install_status()
	print("READY ",variant," frame=",Engine.get_process_frames())
	physics_frame.connect(monitor)
	match variant:
		"straight", "walk", "evade", "hold", "breaker", "cancel", "blackout", "corner", "reacquire", "death":
			await compare()
		"entry":
			await entry()
		_:
			await play_task()
	stop()
	print("HUNT_FINISH mode=",variant," ticks=",timer," travel_px=",travelled," chase_px=",chase_distance," chase_ticks=",chase_frames," max_wait_s=",maximum/60.0," hp=",player.health," dead=",player.is_dead," shots=",shot_count," tells=",attack_count," contacts=",contacts," power=",lit_tick," retreat=",cleared_tick)
	running=false
	physics_frame.disconnect(monitor)
	paused=false
	utilities.queue_free()
	room.queue_free()
	await process_frame
	print("SEGMENT_END ",variant," frame=",Engine.get_process_frames())

func force_frame():
	RenderingServer.force_draw(false)

func power_up():
	lit_tick=timer
	print("ENERGY ",timer," F",room.calibrator.phase_frame()," hp=",player.health)

func install_status():
	var layer:=CanvasLayer.new()
	utilities=layer
	layer.layer=46
	root.add_child(layer)
	for i in 2:
		var l=Label.new()
		l.theme=preload("res://scenes/gameplay/spine_flow_theme.tres")
		l.add_theme_font_size_override("font_size",17 if i==0 else 15)
		l.add_theme_color_override("font_color",Color("ffda93") if i==0 else Color("abe5ed"))
		l.add_theme_color_override("font_outline_color", Color("09101d"))
		l.add_theme_constant_override("outline_size",5)
		l.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
		l.mouse_filter=Control.MOUSE_FILTER_IGNORE
		layer.add_child(l)
		l.position=Vector2(15,76+i*24)
		l.size=Vector2(578,24)
		if i==0:title=l
		else:label=l
	if variant=="entry":
		for name_ in ["左近","右近","右远","左远"]:
			var l:=Label.new()
			l.theme=title.theme
			l.text="◇ "+name_
			l.add_theme_color_override("font_color",Color("ffaf8e"))
			l.add_theme_constant_override("outline_size",5)
			l.add_theme_font_size_override("font_size",15)
			layer.add_child(l)
			patrol_icons.append(l)

func monitor():
	if not running: return
	timer+=1
	var foot:Vector2=actor.global_position
	var distance:float=foot.distance_to(player.global_position)
	var delta:=foot.distance_to(previous) if previous.is_finite() else 0.0
	var state:StringName=actor.get_encounter_state()
	travelled+=delta
	var detail:=String(state)
	if hunter:
		detail=String(hunter.mode) if state==&"stalk" else String(state)
		if not hunter.attack.kind.is_empty():
			detail=String(hunter.attack.kind)+" · "+String(state)
			if hunter.attack.locked and state==&"windup":detail+=" · 锁定"
		if hunter.exposure>0 and state not in [&"retreat",&"entering_pipe"]:
			detail="曝光 %.2f s" % hunter.exposure
		var mode:=String(hunter.mode)
		if mode!=last_mode or state!=last_state:
			print("AI ",timer," mode=",mode," action=",state," kind=",hunter.attack.kind," gap=",roundi(distance)," hp=",player.health)
			last_mode=mode
			last_state=state
	var pursuing:bool=state==&"stalk" and (hunter==null or hunter.mode==&"chase") and distance>115 and not paused and not rescue.is_dialogue_open()
	if pursuing:
		chase_frames+=1
		chase_distance+=delta
	if delta<0.08 and pursuing:
		stalled+=1
		maximum=maxi(stalled,maximum)
	else:stalled=0
	previous=foot
	for i in patrol_icons.size():
		patrol_icons[i].position=ai._actors_by_circuit.values()[i].get_global_transform_with_canvas().origin-Vector2(15,50)
	title.visible=not paused and not rescue.is_dialogue_open()
	label.visible=title.visible
	label.text="%.1fs     %s    %d px/s    距离 %d px    耐久 %d" % [timer/60.0,detail,roundi(delta*60.0),roundi(distance),player.health]
	if timer%30==0:
		print("TRACE ",timer," actor=",foot.round()," player=",player.global_position.round()," d=",roundi(distance)," speed=",roundi(delta*60)," ps=",roundi(player.velocity.length())," state=",state, " hp=",player.health," panel=",panel.phase," phase=",rescue.phase)
	if timer%120==0:
		var pos: Array=[]
		for a in ai._actors_by_circuit.values(): pos.append([a.name,a.global_position.round(),a.get_encounter_state()])
		print("PATROLS ",timer," ",pos)

func event(state,who):
	if running:
		if state==&"windup" and actor==who:attack_count+=1
		if state==&"retreat" and actor==who:cleared_tick=timer
		print("EVENT ",timer," ",who.name," ",state," foot=",who.global_position.round()," player=",player.global_position.round()," hp=",player.health," panel=",panel.phase)

func hit(at,who):
	if running:
		if actor==who:
			contacts+=1
			if first_contact<0:first_contact=timer
		print("CONTACT ",timer," ",who.name," ",at," hp=",player.health," paralyzed=",player.is_paralyzed())

func key(code:Key):
	for down in [true,false]:
		var e:=InputEventKey.new()
		e.physical_keycode=code
		e.keycode=code
		e.pressed=down
		root.push_input(e,true)

func move(v:Vector2):
	var axes:=[-v.x,v.x,-v.y,v.y]
	for i in 4:
		if axes[i]>0.01:Input.action_press(MOVE[i],axes[i])
		else:Input.action_release(MOVE[i])

func stop():
	move(Vector2.ZERO)
	Input.action_release(&"b_sprint")

func fire(at:Vector2):
	var mouse:=InputEventMouseMotion.new()
	mouse.position=player.get_canvas_transform()*at
	root.push_input(mouse,true)
	for down in [true,false]:
		var e:=InputEventMouseButton.new()
		e.pressed=down
		e.button_index=MOUSE_BUTTON_LEFT
		e.position=mouse.position
		root.push_input(e,true)
	shot_count+=1

func ticks(count:int):
	for i in count:
		await physics_frame

func compare():
	player.global_position=Vector2(2084,1242) if variant in ["breaker","cancel","blackout"] else Vector2(2168,1268)
	if variant=="walk":player.global_position=Vector2(2110,1268)
	if variant in ["evade","hold","death"]:player.global_position=Vector2(2465,1268)
	player.reset_physics_interpolation()
	room._update_camera()
	room.camera.reset_smoothing()
	running=true
	title.text="专项站位   ·   普通步行与自身光源   ·   自动操作"
	if variant in ["breaker","cancel","blackout"]:
		title.text="专项站位   ·   应急拉电   ·   自动操作"
		await breaker()
		return
	if variant in ["corner","reacquire"]:
		await corner()
		return
	if variant=="death":
		await death_retry()
		return
	if variant=="walk":
		title.text="专项站位   ·   普通步行    I    手持灯与开火    I    自动操作"
		for i in 500:
			if player.is_dead:break
			if i==15:move(Vector2.LEFT)
			if i==126:stop()
			if i in [18,74,105,149,188]:fire(actor.global_position if i%2==0 else player.global_position+Vector2.UP*170)
			await physics_frame
		return
	var dodge:=-1
	if variant in ["hold","evade"]:
		title.text="专项站位   ·   "+("锁定后横移" if variant=="evade" else "原地承受扑击")+"   ·   自动操作"
	for i in (550 if variant=="straight" else 420):
		if player.is_dead:break
		if variant=="straight":
			if i==90:move(Vector2.LEFT)
			if i==207:stop()
			if i in [56,136,175,235,286]:fire(actor.global_position if i%2==0 else player.global_position+Vector2.UP*190)
		if variant in ["hold","evade"] and actor.get_encounter_state()==&"windup" and dodge<0:dodge=i+16
		if variant=="evade" and i==dodge:
			move(Vector2.UP)
		if dodge>=0 and i==dodge+35:stop()
		if dodge>=0 and i>dodge+67:break
		await physics_frame

func breaker():
	# A shot within hearing range attracts the patrol before the calibration.
	if variant=="cancel":fire(actor.global_position)
	await ticks(14 if variant=="cancel" else 42)
	key(KEY_E)
	var failed:=false
	for i in 780:
		if not panel.is_open() or player.is_dead: break
		var j:int=panel.current_reel()
		if variant=="cancel" and j==1 and not failed and not panel.is_lockable(j):
			key(KEY_SPACE)
			failed=true
			await ticks(19)
			key(KEY_A)
			move(Vector2.LEFT)
			Input.action_press(&"b_sprint")
			await ticks(49)
			stop()
			await walk(Vector2(2054,1232),11,true)
			await wait_for(func():return not player.is_paralyzed(),30)
			key(KEY_E)
			print("REOPEN ",timer," reel0=",panel.get_reel_state(0)," at=",player.global_position)
		elif j>=0 and panel.is_lockable(j):key(KEY_SPACE)
		await physics_frame
	print("SWITCH ",timer," ",room.lighting.lit_switch_ids())
	if variant=="blackout":
		title.text="冷却前兆   ·   管口观察   ·   自动操作"
		await walk(Vector2(2435,1284),12)
		await ticks(maxi(1,lit_tick+1175-timer))
		move(Vector2.DOWN)
		await ticks(28)
		stop()
		await ticks(70)
	else:
		await ticks(180)

func corner():
	title.text="专项站位   ·   设备岛转角   ·   自动操作"
	await ticks(26)
	for dst in [Vector2(2315,1248),Vector2(2273,1025),Vector2(2261,890),Vector2(1860,857)]:
		if not await walk(dst,10,true):break
	if player.is_dead:return
	await ticks(226)
	if not player.is_dead:
		await walk(Vector2(1870,1120),8)
		if variant=="reacquire":await walk(Vector2(2220,1250),8)
	await ticks(180)

func death_retry():
	title.text="专项站位   ·   死亡与重试   ·   自动操作"
	if not await wait_for(func(): return player.is_dead,1400):return
	await ticks(135)
	for b in room.menus.find_children("*","Button",true,false):
		if b.text=="重试" and b.is_visible_in_tree():
			click(b)
			await ticks(135)
			print("RETRY ",timer," hp=",player.health," control=",player.controls_enabled," state=",actor.get_encounter_state())
			break

func entry():
	room.camera.zoom=Vector2.ONE*.38
	running=true
	title.text="第三关初入   ·   巡逻观察   ·   自动操作"
	await ticks(240)
	for icon in patrol_icons:icon.hide()
	room.camera.zoom=Vector2.ONE*1.0
	await walk(Vector2(2200,1260),10)
	await ticks(145)

func play_task():
	running=true
	actor=ai.cleaner
	hunter=actor.get("hunt")
	title.text="左胸救援   ·   自动操作"
	if not await rescue_run():
		print("RESCUE_BLOCKED ",timer," ",player.global_position," ph=",rescue.phase)
		return
	if not await escort_run():
		print("ESCORT_BLOCKED ",timer," ",player.global_position," ph=",rescue.phase)
		return
	title.text="抵达隔离舱   ·   自动操作"
	if not await objective(): return
	await dialogue()
	if not await wait_for(func():return rescue.phase==rescue.Phase.SEAL,360):return
	if not await objective(): return
	if not await wait_for(func():return rescue.phase==rescue.Phase.TAKE_BRIDGE,420):return
	if not await objective(): return
	await dialogue()
	await ticks(96)
	print("RESCUE_COMPLETE ",timer," bridge=",rescue.has_left_bridge)

func wait_for(fn:Callable,n:=180)->bool:
	for i in n:
		if fn.call():return true
		if player.is_dead:return false
		await physics_frame
	print("WAIT_TIMEOUT ",timer," ",rescue.phase," ",player.global_position)
	return false

func walk(target:Vector2,reach:=38.0,sprint:=false)->bool:
	if not target.is_finite() or player.is_dead:return false
	for i in 4:
		if player.global_position.distance_to(target)<=reach and ROUTE.has_clear_line(player,player.global_position,target):return true
		var stop_at:=minf(reach*.62,reach-6.0)
		var p:=target.move_toward(player.global_position,stop_at)
		var points:=PackedVector2Array([p])
		if not ROUTE.can_travel(player,player.global_position,p) or not ROUTE.has_clear_line(player,p,target):
			points=ROUTE.find_route(player,target,stop_at)
		print("ROUTE ",timer," ",player.global_position.round()," to ",target.round()," ",points)
		for dst in points:
			if sprint:Input.action_press(&"b_sprint")
			var budget:=ceili(player.global_position.distance_to(dst)/2.0)+63
			for j in budget:
				if player.global_position.distance_to(dst)<3.0 or player.is_dead:break
				move(player.global_position.direction_to(dst))
				await physics_frame
			stop()
			if player.is_dead:return false
		await physics_frame
	print("WALK_TIMEOUT ",timer," to ",target," at ",player.global_position)
	return false

func interact():
	for down in [true,false]:
		var e:=InputEventAction.new()
		e.action=&"interact"
		e.pressed=down
		root.push_input(e,true)

func click(button:Button):
	var motion:=InputEventMouseMotion.new()
	motion.position=button.get_global_rect().get_center()
	root.push_input(motion,true)
	for down in [true,false]:
		var e:=InputEventMouseButton.new()
		e.pressed=down
		e.button_index=MOUSE_BUTTON_LEFT
		e.position=motion.position
		root.push_input(e,true)

func objective()->bool:
	if not await walk(rescue.get_objective_position()):return false
	await ticks(8)
	if not await wait_for(func():return rescue.is_interaction_available(),70):
		return false
	interact()
	await ticks(4)
	return true

func dialogue():
	for i in 14:
		if not rescue.is_dialogue_open(): break
		await ticks(42)
		interact()
		await ticks(3)

func rescue_run()->bool:
	var phase=rescue.Phase
	await ticks(44)
	if rescue.phase==phase.GATE:
		if not await walk(room.door_check.global_position):return false
		interact()
		await ticks(3)
		await dialogue()
	if not await objective():return false
	if not await wait_for(func():return rescue.phase==phase.INSPECT):return false
	interact()
	await ticks(4)
	await dialogue()
	if not await objective():return false
	print("PIPE_START ", timer)
	var pipe = rescue.puzzle
	pipe.committed.connect(func(): print("PIPE_COMMIT ", timer, " F", pipe.phase_frame()), CONNECT_ONE_SHOT)
	await ticks(132)
	# Turn the newly filled inlet branch back once to show real drainage.
	for index in [4, -4, 4, 8, 9, 10, 7, 15]:
		if not await wait_for(func(): return pipe.phase == &"idle", 140): return false
		PANEL_INPUTS.click_cell(self, pipe, absi(index), index < 0)
		await ticks(96)
	if not await wait_for(func(): return not pipe.visible, 400): return false
	if not await wait_for(func():return rescue.phase==phase.CLIMB):return false
	print("PIPE_END ", timer)
	if not await objective():return false
	await dialogue()
	if not await wait_for(func():return rescue.phase==phase.TALK_READY):return false
	if not await objective():return false
	await dialogue()
	if not await wait_for(func():return rescue.phase==phase.SYNC,330):return false
	if not await objective():return false
	print("SYNC_START ", timer)
	var sync = rescue.sync_puzzle
	sync.committed.connect(func(): print("SYNC_COMMIT ", timer, " F", sync.phase_frame()), CONNECT_ONE_SHOT)
	for round_index in 3:
		if round_index == 1:
			await ticks(68)
			key(KEY_SPACE)
			print("SYNC_MISS ", timer, " stage=", sync.stage)
		if not await wait_for(func():return sync.can_sync() and sync.stage == round_index,350):return false
		await ticks(6)
		interact()
		await ticks(6)
	if not await wait_for(func():return rescue.phase==phase.DECISION,250):return false
	print("SYNC_END ", timer)
	await dialogue()
	return rescue.phase==phase.ESCORT

func light_at(foot:Vector2)->bool:
	if not await walk(foot,13,true):return false
	if not await wait_for(func():return not player.is_paralyzed(),50):return false
	var marker=room.lighting.switch_near(player.global_position)
	if not is_instance_valid(marker):return false
	var id=room.lighting.circuit_id(marker)
	await ticks(4)
	interact()
	for i in 530:
		await physics_frame
		if not panel.is_open():break
		var target:int=panel.current_reel()
		if target>=0 and panel.is_lockable(target):key(KEY_SPACE)
	print("LIGHT_AT ",id," ",room.lighting.is_switch_on(id)," hp ",player.health)
	return room.lighting.is_switch_on(id)

func escort_run()->bool:
	title.text="双机护送   ·   自动操作"
	if not await light_at(Vector2(410,978)):return false
	if not await walk(Vector2(527,936),12):return false
	await ticks(58)
	if variant.ends_with("lure"):
		await walk(Vector2(515,862),9)
		await wait_for(func(): return ai.blocker.get_encounter_state()==&"windup",140)
		await walk(Vector2(450,893),10,true)
	else:
		for point in [Vector2(450,920),Vector2(444,850),Vector2(473,830),Vector2(557,830),Vector2(579,778),Vector2(696,730)]:
			if not await walk(point,20,true):return false
		if not await light_at(room.map.get_node("Markers/LeftFarSwitch").global_position+Vector2.LEFT*78):return false
	await walk(Vector2(527,917),13)
	for i in 26:
		if rescue.phase==rescue.Phase.MEET_AT_CHAMBER:return true
		if not await walk(rescue.get_objective_position(),20):return false
		await ticks(31)
		print("TWIN ",timer," ",rescue.twin.global_position," cover=",rescue.escort_cover_state)
	return false
