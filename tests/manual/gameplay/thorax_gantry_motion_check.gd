extends SceneTree
## Uninterrupted physics input from the console to the cabinet. No pose
## changes during the solution. Exercise edge cases before and after it.

const MODEL := preload("res://scenes/levels/thorax/gantry/gantry_motion.gd")
const DT := 1.0 / 60.0
var m := MODEL.new()
var failed := false
var events := {}
var ticks := 0


func _initialize() -> void:
	m.cue.connect(record)
	m.boot()
	wait_idle()
	check(m.target() == "", "not in range at full height")
	check(not m.grab(), "miss at height")
	wait_idle()
	check(m.held == "" and events.has("miss"), "failed grab")
	take("C")
	check(m.action == "" and m.held == "C", "clamped before overload")
	drive(1, 0, 1)
	check(m.action == "overload_fail", "overweight lift")
	wait_idle()
	check(events.has("impact") and m.held == "" and m.pads.C == "origin" and not m.done, "overload rollback")
	raise_hook()
	change_row()
	move_to(m.PADS.store.x)
	take("A")
	lift()
	check(m.snapshot().pads.A == "store", "suspended snapshot")
	raise_hook()
	move_to(m.PADS.pressure.x)
	drop("pressure")
	check(m.pressure and not m.heavy, "pressure only")
	raise_hook()
	move_to(m.PADS.socket.x)
	take("D")
	lift()
	# The first few pixels of D's lift do not clear B.
	drive(85, -1)
	check(m.hook().x > 1933 and m.hook().x < 1936, "cargo blocked at low height")
	raise_hook()
	move_to(m.PADS.socket.x)
	change_row()
	m.actor_blocked = func(_rect: Rect2): return true
	check(not m.grab() and m.held == "D", "actor on pad")
	m.actor_blocked = Callable()
	drop("temp")
	raise_hook()
	change_row()
	move_to(m.PADS.store.x)
	take("B")
	lift()
	raise_hook()
	check(not m.rotate_step(1), "swept west clearance")
	move_to(1930.0)
	rotate(-1)
	rotate(1)
	move_to(m.PADS.socket.x)
	check(m.grab() and m.action == "reject", "wrong polarity")
	wait_idle()
	check(m.held == "B" and not m.power and events.has("wrong_way"), "repelled not dropped")
	raise_hook()
	rotate(1)
	rotate(1)
	drop("socket")
	check(m.pressure and m.power and m.heavy, "upgrade")
	var upgraded := m.snapshot()
	raise_hook()
	move_to(m.PADS.origin.x)
	change_row()
	take("C")
	lift()
	raise_hook()
	check(m.snapshot() == upgraded, "do not save suspended plate")
	move_to(m.PADS.drop.x)
	drop("drop")
	check(m.done and m.snapshot().done, "cabinet exposed")
	check(events.get("completed", 0) == 1, "one completion")
	check(not m.grab() and not m.switch_row(), "finished lockout")
	print("INPUT SOLUTION elapsed=%.2f" % [ticks * DT])
	m.restore(upgraded)
	take("C")
	lift()
	raise_hook()
	move_to(m.PADS.drop.x)
	# Simulate a cut supply during transport; never allow a payout at drop.
	m.power = false
	m.heavy = false
	check(not m.can_release() and not m.grab(), "unpowered delivery")
	drive(440, -1)
	drop("origin")
	check(not m.done and m.pads.C == "origin", "emergency return")
	m.restore(upgraded)
	change_row()
	move_to(m.PADS.pressure.x)
	take("A")
	lift()
	check(not m.pressure and not m.heavy and m.power, "pressure rebound")
	var rollback := m.snapshot()
	m.restore(rollback)
	check(m.heavy and m.held == "" and m.pads.A == "pressure", "restored stable upgrade")
	change_row()
	move_to(m.PADS.socket.x)
	take("B")
	lift()
	check(not m.power and not m.heavy, "unplug")
	m.reset()
	change_row()
	move_to(m.PADS.socket.x)
	take("D")
	lift()
	raise_hook()
	check(not m.switch_row() and m.reason == "stopper", "raised limit stops unpowered cargo")
	# The longer east route avoids the locked direct lane.
	move_to(m.PADS.origin.x)
	change_row()
	move_to(m.PADS.temp.x)
	drop("temp")
	check(m.pads.D == "temp" and not m.pressure and not m.heavy, "alternate order")
	m.reset()
	drive(8, 1)
	check(m.angle < 0.0 and m.hook().x < m.x, "sway trails acceleration")
	drive(16)
	check(m.angle > 0.0, "sway leads brake")
	drive(60)
	check(absf(m.hook().x - m.x) < 1.0, "sway settles")
	print("THORAX_GANTRY_MOTION_", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)


func record(name: String) -> void:
	events[name] = events.get(name, 0) + 1
	match name:
		"lock": check(m.frame == 12, "grab marker")
		"pressure_on": check(m.frame == 16, "spring marker")
		"power_on": check(m.frame == 13, "circuit marker")
		"heavy_on": check(m.frame == 44, "engagement marker")
		"lift": check(m.frame == (18 if m.held == "C" else 10), "lift marker")
		"impact": check(m.frame == 25, "overload contact")
		"landed":
			if m.action == "heavy_land":
				check(m.frame == 13 and not m.done, "not unlocked during landing")
		"completed": check(m.action == "" and m.pads.C == "drop", "unlock after lock")


func check(ok: bool, why: String) -> void:
	if not ok and not failed:
		printerr("FAIL ", why, " tick=", ticks, " hook=", m.hook(), " held=", m.held,
				" action=", m.action, " reason=", m.reason, " pads=", m.pads)
		failed = true


func drive(count: int, axis := 0.0, vertical := 0.0) -> void:
	for i in count:
		m.step(DT, axis, vertical)
		ticks += 1
		var anchor := m.hook()
		if m.action == "claw_grab" and m.frame >= 5:
			check(is_equal_approx(m.turn, float(m.turns[m.candidate])), "open swivel alignment")
		if m.airborne:
			check((m.pose(m.held) + Vector3(0, 0, m.HEIGHT[m.held])).distance_to(anchor) < 0.001, "payload drift")
		var guide := Vector3(m.x, m.y, 126.0 + (m.y - 481.0))
		check(absf(anchor.distance_to(guide) - m.cable_length()) < 0.001, "cable drift")
		if m.action == "heavy_mode_transform" and m.frame < 44:
			check(not m.heavy, "early clutch")


func wait_idle() -> void:
	for i in 240:
		if m.action == "":
			return
		drive(1)
	check(false, "timeline stuck")


func raise_hook() -> void:
	drive(95, 0, 1)
	check(m.z > 91.9, "winch upper stop")


func change_row() -> void:
	check(m.switch_row(), "switch row")
	wait_idle()


func take(id: String) -> void:
	drive(60, 0, -1)
	check(m.target() == id, "target " + id)
	check(m.grab(), "grab " + id)
	wait_idle()
	check(m.held == id, "latch " + id)


func lift() -> void:
	drive(1, 0, 1)
	wait_idle()
	check(m.airborne, "lift off")


func move_to(goal: float) -> void:
	for i in 450:
		var dx := goal - m.x
		if absf(dx) < 1.8 and absf(m.vx) < 4.0:
			break
		drive(1, clampf(dx / 27.0, -1.0, 1.0))
	drive(28)
	check(absf(goal - m.hook().x) < 5.0, "move to " + str(goal))


func drop(pad: String) -> void:
	check(m.destination() == pad, "drop target " + pad)
	check(m.can_release(), "legal landing " + pad)
	check(m.grab(), "release " + pad)
	wait_idle()
	check(m.held == "", "landed " + pad)


func rotate(dir: int) -> void:
	check(m.rotate_step(dir), "rotation " + str(dir))
	wait_idle()
