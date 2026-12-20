extends SceneTree
## Assist boundaries, fail-safe retraction and stable-only checkpoint coverage.
const MOTION := preload("res://scenes/levels/thorax/gantry/gantry_motion.gd")
const DT := 1.0 / 60.0
var m := MOTION.new()
var failed := false
var events: Array[String] = []


func _initialize() -> void:
	m.cue.connect(_record)
	var start := m.snapshot()
	_at("temp")
	_expect(not m.auto_grab() and m.action == "claw_miss", "no cross-rail reach")
	_idle()
	_at("store", 32)
	_expect(not m.auto_grab() and m.reason == "covered", "plate underneath")
	_at("socket", MOTION.ASSIST_RADIUS + 1)
	_expect(m.pickup_candidate() == "" and not m.auto_grab(), "outside assist")
	_idle()
	_at("store", MOTION.ASSIST_RADIUS)
	_expect(m.pickup_candidate() == "A" and m.auto_grab(), "top eye at tolerance")
	_expect(not m.switch_row() and not m.auto_grab() and not m.rotate_step(1), "busy lock")
	for i in 240:
		if m.action == "": break
		m.step(DT, 1, 0)
		_expect(m.snapshot() == start, "no airborne saves")
	_expect(m.held == "A" and m.airborne and m.z == MOTION.TOP, "single input auto raise")
	_expect(events.has("lock") and events.has("lift"), "physical attachment events")
	_expect(is_equal_approx(m.hook().x, m.PADS.store.x), "centered on eye")
	_at("socket")
	_expect(not m.auto_grab() and m.reason == "occupied" and m.held == "A", "occupied")
	_at("pressure", MOTION.DROP_TOLERANCE + 1)
	_expect(not m.auto_grab() and m.reason == "align", "no destination search")
	_at("pressure", MOTION.DROP_TOLERANCE)
	_expect(m.auto_grab(), "local drop assist")
	m.actor_blocked = func(_rect: Rect2): return true
	_idle()
	_expect(m.airborne and not m.pressure and m.snapshot() == start, "actor interrupts landing")
	m.actor_blocked = Callable()
	_expect(m.auto_grab(), "retry after interruption")
	_idle()
	_expect(m.held.is_empty() and m.pressure and m.snapshot().pads.A == "pressure", "land and retract")
	m.restore(start)
	_at("origin")
	_expect(m.auto_grab(), "overload attempt")
	_idle()
	_expect(m.held.is_empty() and events.has("impact") and m.snapshot() == start, "overload recoil")
	_at("socket")
	_expect(m.auto_grab(), "pick D")
	_idle()
	_expect(not m.switch_row() and m.reason == "stopper", "stopper still blocks rail")
	_at("pressure")
	_expect(not m.auto_grab() and m.reason == "size", "too large")
	m.restore(start)
	_at("store")
	_expect(m.auto_grab(), "lowering")
	for i in 13: m.step(DT, 0, 0)
	_expect(m.z < m.TOP and m.snapshot() == start, "interrupt lower")
	m.restore(m.snapshot())
	_expect(not m.airborne and m.held == "" and m.action == "" and m.z == m.TOP, "stable load")
	print("THORAX_GANTRY_ASSIST_", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)


func _record(event: String) -> void:
	events.append(event)


func _expect(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		printerr("ASSIST ", label, " action=", m.action, " reason=", m.reason, " pose=", m.hook())


func _at(pad: String, dx := 0.0) -> void:
	m.x = m.PADS[pad].x + dx
	m.y = m.PADS[pad].y


func _idle() -> void:
	for i in 360:
		if m.action == "": break
		m.step(DT, 0, 0)
	_expect(m.action == "" and is_equal_approx(m.z, MOTION.TOP), "winch retracted")
