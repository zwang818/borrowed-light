extends SceneTree
## Fixed, open test lane on the actual right deck. Only initial placements and
## the dynamic obstruction are fixtures; pursuit, locking, hits and movement run live.

const ROOM := preload("res://scenes/gameplay/thorax_level.tscn")
const ID := &"p3_right_near_switch"
const ORIGIN := Vector2(1980, 1240)
var room
var actor
var player
var encounter
var hits := 0
var failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	room = ROOM.instantiate()
	root.add_child(room)
	current_scene = room
	for i in 1800:
		if room.is_entry_ready():
			break
		await physics_frame
	if not room.is_entry_ready():
		quit(1)
		return
	encounter = room.night_encounter
	actor = encounter._actors_by_circuit[ID]
	player = room.player
	var entry: Vector2 = player.global_position
	actor.attack_contact.connect(func(_p): hits += 1)
	await _stationary(&"sweep", 74)
	await _stationary(&"lunge", 338)
	await _dodge()
	await _rear()
	await _wall()
	await _hearing()
	await _light()
	await _runaway()
	await _tracking(entry)
	room.queue_free()
	await process_frame
	print("THORAX_HUNT_STRIKE_", "PASS" if failures.is_empty() else "FAIL", " ", failures)
	quit(0 if failures.is_empty() else 1)


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		printerr("HUNT_FAIL ", message, " state=", actor._state, " mode=", actor.hunt.mode,
			" attack=", actor.hunt.attack.kind, " actor=",actor.global_position," player=", player.global_position)


func _prepare(distance: float) -> void:
	encounter.reset_encounter()
	actor.global_position = ORIGIN
	actor._facing = Vector2.RIGHT
	actor.reset_physics_interpolation()
	player.restore_player(ORIGIN + Vector2.RIGHT * distance, player.max_health, [&"pulse_gun"])
	player.reset_physics_interpolation()
	hits = 0
	_check(actor._can_travel(ORIGIN, player.global_position), "open lane")


func _until(condition: Callable, limit := 180) -> bool:
	for i in limit:
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func _wait(ticks: int) -> void:
	for i in ticks:
		await physics_frame


func _stationary(kind: StringName, distance: float) -> void:
	_prepare(distance)
	var before: int = player.health
	_check(await _until(func(): return actor.hunt.mode == &"detect"), "stationary detection")
	_check(await _until(func(): return actor.hunt.attack.locked), "action reaches lock")
	_check(actor.hunt.attack.kind == kind and hits == 0 and before == player.health, "harmless windup " + kind)
	var advance: float = actor.global_position.distance_to(ORIGIN)
	if kind == &"lunge":
		_check(advance >= 115.0, "enemy pursues stationary player before lunging")
	_check(await _until(func(): return hits > 0, 90), "contact on stationary player " + kind)
	_check(actor._state == actor.STRIKE and player.is_paralyzed() and player.health == before - 1, "one actual point and paralysis " + kind)
	_check(player.get_node("PersonalLight").is_visible_in_tree() and actor.hunt.exposure == 0,
		"personal light does not turn an attack into a retreat")
	_check(actor.hunt.attack.contains(player.global_position), "contact occurs inside telegraph " + kind)
	_check(is_equal_approx(player._paralysis_left, 0.30), "0.30 second stun")
	await _wait(20)
	_check(not player.is_paralyzed() and hits == 1 and player.health == before - 1, "single contact and recovery " + kind)
	print("HUNT_CONTACT ",kind, " chase=", advance, " hits=", hits, " hp=", before, "->", player.health)


func _dodge() -> void:
	_prepare(183.0)
	_check(await _until(func(): return actor.hunt.attack.locked), "dodge lock")
	var origin: Vector2 = actor.global_position
	var snapshot: Vector2 = actor.hunt.attack.axis
	var hp: int = player.health
	Input.action_press(&"move_up")
	var same_axis := true
	for i in 66:
		await physics_frame
		same_axis = same_axis and actor.hunt.attack.axis.is_equal_approx(snapshot)
		if actor._state == actor.RECOVERY:
			break
	Input.action_release(&"move_up")
	_check(same_axis and actor._state == actor.RECOVERY, "no retarget after lock and miss enters recovery")
	_check(hits == 0 and hp == player.health, "post-lock sidestep")
	_check(absf(actor.global_position.distance_to(origin) - 120.0) < 1.0, "full physical dash")
	print("HUNT_DODGE sidestep=", ORIGIN.y - player.global_position.y, " dash=", actor.global_position.distance_to(origin), " hits=", hits)


func _rear() -> void:
	_prepare(290.0)
	_check(await _until(func(): return actor.hunt.mode == &"chase"), "rear trial acquired target")
	player.global_position = actor.global_position + Vector2.LEFT * 64
	player.reset_physics_interpolation()
	await _wait(12)
	_check(actor._state == actor.STALK and hits == 0, "brief rear overlap harmless")
	_check(await _until(func(): return actor.hunt.attack.kind == &"rear", 40), "rear dwell starts counter")
	var tick := Engine.get_physics_frames()
	var turn := 0.0
	var last: Vector2 = actor._facing
	for i in 62:
		await physics_frame
		turn = maxf(turn, absf(last.angle_to(actor._facing)))
		last = actor._facing
		if hits > 0:
			break
	var elapsed := float(Engine.get_physics_frames() - tick) / Engine.physics_ticks_per_second
	_check(turn < 0.55 and hits == 1 and elapsed >= 0.47, "turned counter has a windup without single-step flip")
	print("HUNT_REAR first_contact_s=", elapsed, " max_yaw_step_deg=", rad_to_deg(turn))


func _wall() -> void:
	_prepare(180.0)
	_check(await _until(func(): return actor.hunt.attack.locked), "obstruction lock")
	var wall := StaticBody2D.new()
	wall.collision_layer = 1
	wall.collision_mask = 0
	var collider := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(14, 172)
	collider.shape = shape
	wall.add_child(collider)
	room.add_child(wall)
	wall.global_position = ORIGIN + Vector2.RIGHT * 80
	_check(await _until(func(): return actor._state == actor.RECOVERY, 70), "dash stops on a new wall")
	var distance: float = actor.global_position.x - ORIGIN.x
	_check(distance > 40 and distance <= 59.1 and hits == 0, "wall sweep catches the radius before penetration")
	print("HUNT_WALL dash=",distance," face=73 body_radius=14 hits=",hits)
	wall.queue_free()
	await physics_frame


func _hearing() -> void:
	_prepare(300.0)
	var wall := StaticBody2D.new()
	var collider := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(20, 110)
	collider.shape = shape
	wall.add_child(collider)
	room.add_child(wall)
	wall.global_position = ORIGIN + Vector2.RIGHT * 141
	await _wait(22)
	_check(actor.hunt.mode == &"patrol" and not actor.hunt.last_known.is_finite(), "no eyesight through walls")
	player.weapon_noise.emit(ORIGIN + Vector2.RIGHT * 500)
	_check(actor.hunt.mode == &"patrol", "ignore distant gunfire")
	player.pulse_gun.shot_fired.emit(player.global_position)
	_check(actor.hunt.mode == &"listen" and actor.hunt.last_known == player.global_position, "gunfire behind a wall starts investigation")
	var furthest := 0.0
	for i in 200:
		await physics_frame
		furthest = maxf(furthest, absf(actor.global_position.y - ORIGIN.y))
		if actor.hunt.mode == &"chase":
			break
	_check(actor.hunt.mode == &"chase" and furthest >= 54, "walk around the obstacle to acquire sight")
	print("HUNT_HEARING around_wall=", furthest, " mode=", actor.hunt.mode)
	wall.queue_free()
	await physics_frame


func _light() -> void:
	_prepare(213.0)
	_check(await _until(func(): return actor.hunt.mode == &"detect"), "exposure trial detect")
	_check(encounter.clock.pull(ID) and actor.hunt.near_light(), "powered light over the actor")
	var began := Engine.get_physics_frames()
	var was_active := false
	for i in 70:
		await physics_frame
		was_active = was_active or actor._state == actor.STRIKE
		if actor._state == actor.RETREAT:
			break
	var elapsed := float(Engine.get_physics_frames() - began) / Engine.physics_ticks_per_second
	_check(was_active and absf(elapsed - 1.0) < 0.018 and actor._state == actor.RETREAT, "one second of exposure interrupts a live strike")
	await _wait(20)
	_check(actor.hunt.attack.kind.is_empty() and actor.hunt.attack.regions.is_empty() and not actor._ground_warning.visible
		and actor.escort_threat_areas().is_empty() and encounter.attack_owner == null and hits == 0,
		"no lock, hazard or delayed damage after light")
	print("HUNT_LIGHT interrupted=",was_active," seconds=",elapsed," hits=",hits)


func _runaway() -> void:
	_prepare(275.0)
	_check(await _until(func(): return actor.hunt.mode == &"chase"), "walk trial detection")
	var before: Vector2 = player.global_position
	var first: float = actor.global_position.distance_to(before)
	var last: Vector2 = actor.global_position
	var idle := 0
	var pause := 0
	var travelled := 0.0
	Input.action_press(&"move_right")
	for i in 120:
		await physics_frame
		var step: float = actor.global_position.distance_to(last)
		travelled += step
		idle = idle + 1 if step < 0.1 else 0
		pause = maxi(pause,idle)
		last = actor.global_position
	Input.action_release(&"move_right")
	var final: float = actor.global_position.distance_to(player.global_position)
	var walk: float = player.global_position.distance_to(before)
	_check(walk > 295 and travelled > walk and final < first - 25.0, "normal walking loses distance to pursuit")
	_check(pause < 21 and actor._state != actor.RETREAT, "no stalls or personal light retreat")
	print("HUNT_FOOTRACE player=",walk," travelled=",travelled," gap=",first,"->",final," longest_idle_s=",pause/60.0)


func _tracking(entry: Vector2) -> void:
	_prepare(294.0)
	_check(await _until(func(): return actor.hunt.mode == &"chase"), "tracking trial acquired target")
	var last_seen: Vector2 = player.global_position
	# Force initial loss at the deck boundary. A real chase must persist without
	# sight and must never use the new off-leash coordinates as an exact goal.
	var lost := Engine.get_physics_frames()
	player.global_position = entry
	player.reset_physics_interpolation()
	await _wait(35)
	_check(actor.hunt.mode == &"chase" and actor.hunt.last_known.is_equal_approx(last_seen)
		and actor.global_position.distance_to(ORIGIN) > 65, "pursue last seen foot while target is out of range")
	player.global_position = last_seen + Vector2.RIGHT * 38
	player.reset_physics_interpolation()
	_check(await _until(func(): return actor.hunt.last_known.distance_to(player.global_position) < 1.0, 5),
		"reacquire player without running to the pipe")
	# Start a second run so that the previous contact cannot start a lunge
	# before the target disappears for the entire memory interval.
	_prepare(294.0)
	_check(await _until(func(): return actor.hunt.mode == &"chase"), "search trial acquired target")
	player.global_position = entry
	player.reset_physics_interpolation()
	lost = Engine.get_physics_frames()
	_check(await _until(func(): return actor.hunt.mode == &"search", 248), "search after memory expires")
	var search := Engine.get_physics_frames()
	var kept := float(search - lost) / Engine.physics_ticks_per_second
	_check(absf(kept - 4.0) < 0.04 and actor._state == actor.STALK, "retain pursuit for four seconds")
	_check(await _until(func(): return actor.hunt.mode == &"patrol", 165), "search ends at patrol")
	var scanned := float(Engine.get_physics_frames() - search) / Engine.physics_ticks_per_second
	_check(absf(scanned - 2.6) < 0.04 and actor._state == actor.STALK, "search without running to pipe")
	print("HUNT_TRACKING memory_s=",kept," search_s=",scanned," reacquired=true")
