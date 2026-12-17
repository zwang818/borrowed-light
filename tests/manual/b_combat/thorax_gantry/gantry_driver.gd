extends RefCounted
## Input-only travelling crane operator for both integration checks and movies.
## Reads encoders to decide when to brake. Never assigns a pose or a puzzle flag.
var room
var tree: SceneTree
var m
var failed := false
var showcase := false
var markers := {}
var first_tick := 0
var down := {}

func bind(host) -> void:
	room = host
	tree = host.get_tree()
	m = room.gantry.puzzle.motion
	first_tick = Engine.get_physics_frames()


func mark(section: String) -> void:
	var tick := Engine.get_physics_frames()
	markers[section] = tick
	print("GANTRY ",section," tick=",tick," seconds=",snappedf((tick-first_tick)/60.0,0.01),
		" hook=",m.hook()," angle=",m.turn," held=",m.held," action=",m.action," pads=",m.pads)


func require(ok: bool, step: String) -> bool:
	if not ok and not failed:
		failed = true
		mark("FAIL " + step + " " + m.reason)
		for code in down.keys(): send(code,false)
	return ok


func send(code: int, pressed: bool) -> void:
	if pressed == down.has(code): return
	if pressed: down[code] = true
	else: down.erase(code)
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = pressed
	e.window_id = tree.root.get_window_id()
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func wait(n: int) -> void:
	for i in n: await tree.physics_frame


func press(code: int) -> void:
	if failed: return
	send(code,true)
	await wait(4)
	send(code,false)
	await wait(2)


func settled() -> void:
	if failed: return
	for i in 500:
		if m.action == "": break
		await tree.physics_frame
	require(m.action == "","motion timeout")
	await wait(5)


func drive(target: float) -> void:
	if failed: return
	for i in 360:
		var dx: float = target - m.x
		var stop: float = m.vx * 0.125
		var error := dx - stop
		var steer := absf(error) > 3.0 and absf(dx) > 3.5
		send(KEY_D,steer and error > 0)
		send(KEY_A,steer and error < 0)
		if absf(dx) <= 5 and absf(m.vx) < 1: break
		await tree.physics_frame
	send(KEY_A,false)
	send(KEY_D,false)
	await wait(15)
	require(absf(m.hook().x - target) <= 11,"steer to %s"%target)


func row(y: float) -> void:
	if failed or absf(m.y-y) < 1: return
	await press(KEY_TAB)
	await settled()
	require(absf(m.y-y)<1,"change row to %s"%y)


func above(pad: String) -> void:
	var pos: Vector2 = m.PADS[pad]
	if pos.y == 612: await row(pos.y)
	await drive(pos.x)
	await row(pos.y)


func take(id: String) -> void:
	if failed: return
	if m.z < 88:
		send(KEY_W,true)
		for i in 70:
			if m.z >= 90: break
			await tree.physics_frame
		send(KEY_W,false)
		await wait(5)
	await above(m.pads[id])
	if failed: return
	send(KEY_S,true)
	for i in 105:
		if m.target() == id: break
		await tree.physics_frame
	send(KEY_S,false)
	await wait(5)
	mark("grip "+id)
	await press(KEY_SPACE)
	await settled()
	require(m.held == id,"close "+id)


func lift(overload := false) -> void:
	if failed: return
	send(KEY_W,true)
	for i in 180:
		await tree.physics_frame
		if overload and m.held == "": break
		if not overload and m.z >= 91.95 and m.action == "": break
	send(KEY_W,false)
	await settled()
	require(m.held == "" if overload else m.airborne and m.z > 87,"lift")
	mark("overload" if overload else "lift "+m.held)


func put(pad: String) -> void:
	if failed: return
	var id: String = m.held
	await above(pad)
	await press(KEY_SPACE)
	await settled()
	require(m.pads[id] == pad and m.held == "","release "+id+" at "+pad)
	mark("land "+id)


func rotate(direction: int) -> void:
	await press(KEY_E if direction > 0 else KEY_Q)
	await settled()


func solve(host, demo := false) -> bool:
	bind(host)
	showcase = demo
	await wait(6)
	await settled()
	mark("begin")
	if demo:
		await take("C")
		await lift(true)
		await wait(22)
		await drive(2058)
		await press(KEY_SPACE)
		await settled()
		mark("miss")
	await take("A")
	await lift()
	await put("pressure")
	await take("D")
	await lift()
	await put("temp")
	await take("B")
	await lift()
	if demo:
		mark("blocked rotation")
		await rotate(1)
		await drive(m.PADS.socket.x)
		await press(KEY_SPACE)
		await settled()
		mark("reversed polarity")
		if failed: return false
		send(KEY_W,true)
		await wait(68)
		send(KEY_W,false)
		await settled()
	await drive(1930)
	await rotate(1)
	await rotate(1)
	if demo:
		await rotate(-1)
		await rotate(1)
	mark("rotated")
	await put("socket")
	require(m.heavy,"relay")
	await take("C")
	await lift()
	await put("drop")
	if failed: return false
	await wait(110)
	mark("complete")
	return require(room.gantry.is_baffle_moved(),"cabinet still locked")
