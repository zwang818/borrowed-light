extends SceneTree
## Search stable placements, including same-pad rotations. An edge is a
## pick / optional swivel / put-down. A reset is deliberately NOT an edge.

const MODEL := preload("res://scenes/levels/thorax/gantry/gantry_motion.gd")
var failed := false
var motion := MODEL.new()
var trace := ""
var physical_count := 0
const DT := 1.0 / 60.0


func expect(ok: bool, why: String) -> void:
	if not ok:
		printerr("FAIL ", why)
		failed = true


func _initialize() -> void:
	var puzzle := MODEL.new()
	var start := puzzle.snapshot()
	var queue := [start]
	var seen := {encode(start): 0}
	var predecessors := [[]]
	var parent := [-1]
	var move := [""]
	var solved: Array[int] = []
	var edges := 0
	var cursor := 0
	while cursor < queue.size():
		var state: Dictionary = queue[cursor]
		var pads: Dictionary = state.pads
		puzzle.restore(JSON.parse_string(JSON.stringify(state)))
		expect(encode(puzzle.snapshot()) == encode(state), "round trip " + encode(state))
		expect(puzzle.heavy == (pads.A == "pressure" and pads.B == "socket" and state.turns.B == 2), "early upgrade")
		if pads.C == "drop":
			expect(puzzle.heavy and puzzle.done, "illegal heavy shipment")
			solved.append(cursor)
		else:
			for id in MODEL.SIZE:
				for dest in MODEL.PADS:
					for quarter in 4:
						if not MODEL.can_transfer(pads, id, dest, quarter):
							continue
						var next := state.duplicate(true)
						next.pads[id] = dest
						next.turns[id] = quarter
						var key := encode(next)
						if key == encode(state):
							continue
						edges += 1
						if not seen.has(key):
							seen[key] = queue.size()
							queue.append(next)
							predecessors.append([])
							parent.append(cursor)
							move.append("%s: %s -> %s (%d deg)" % [id, pads[id], dest, quarter * 90])
						predecessors[seen[key]].append(cursor)
		cursor += 1
	# Reverse reachability rejects cycles without a path to a solution, as
	# well as ordinary dead ends. Every reached stable state is checked.
	var recoverable := {}
	var successor := {}
	var backward := solved.duplicate()
	for i in solved:
		recoverable[i] = true
	while not backward.is_empty():
		var node: int = backward.pop_back()
		for prev in predecessors[node]:
			if not recoverable.has(prev):
				backward.append(prev)
				recoverable[prev] = true
				successor[prev] = node
	expect(not solved.is_empty(), "no complete solution")
	expect(recoverable.size() == seen.size(), "permanent deadlock")
	var path: Array[String] = []
	if solved.size() > 0:
		var i := solved.front() as int
		while i > 0:
			path.push_front(move[i])
			i = parent[i]
	expect(path.size() >= 4, "short circuit")
	expect("B: store -> socket (180 deg)" in path, "polarity was not required")
	expect("D: socket -> temp (0 deg)" in path, "temporary pad bypassed")
	print("BFS states=%d edges=%d solved=%d deadlocks=%d shortest=%d" % [
		seen.size(), edges, solved.size(), seen.size() - recoverable.size(), path.size()])
	for step in path:
		print(step)
	# A graph without physical witnesses can miss trapped placements. For
	# each reachable vertex replay a shortest escape edge with the winch
	# and actual collision sweeps. The next vertex has strictly smaller
	# distance to victory. --all-edges also checks every optional detour.
	var exhaustive := "--all-edges" in OS.get_cmdline_user_args()
	for dest_index in queue.size():
		for source_index in predecessors[dest_index]:
			if exhaustive or successor.get(source_index, -1) == dest_index:
				check_motion(queue[source_index], queue[dest_index])
				if failed: break
		if failed: break
	print("PHYSICS verified_edges=%d mode=%s" % [physical_count, "all" if exhaustive else "recovery"])
	expect(not MODEL.can_transfer(start.pads, "B", "temp", 0), "buried plate")
	expect(not MODEL.can_transfer(start.pads, "C", "drop", 0), "unpowered heavy lift")
	var tampered := start.duplicate(true)
	tampered.heavy = true
	tampered.power = true
	tampered.done = true
	puzzle.restore(tampered)
	expect(puzzle.snapshot() == start, "unverified flags granted power")
	for bad in [{"pads": {}, "turns": {}}, {"pads": {"C": "drop"}}, {"pads": "error"}, {"done": true}]:
		puzzle.restore(bad)
		expect(puzzle.snapshot() == start, "malformed save")
	tampered.pads.C = "drop"
	puzzle.restore(tampered)
	expect(puzzle.snapshot() == start, "unpowered final placement")
	print("THORAX_GANTRY_PUZZLE_", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)


func encode(state: Dictionary) -> String:
	var key := ""
	for id in MODEL.SIZE:
		key += "%s%d/" % [state.pads[id], state.turns[id]]
	return key


func check_motion(initial: Dictionary, final: Dictionary) -> void:
	motion.restore(initial)
	var id := ""
	for item in MODEL.SIZE:
		if initial.pads[item] != final.pads[item] or initial.turns[item] != final.turns[item]:
			id = item
			break
	var dest: String = final.pads[id]
	trace = encode(initial) + " -> " + encode(final)
	var source: Vector2 = MODEL.PADS[initial.pads[id]]
	if source.y == 612:
		change_row()
	travel(source.x)
	expect(motion.pickup_candidate() == id and motion.auto_grab(), trace + " align " + str(motion.hook()))
	idle()
	expect(motion.airborne and motion.z > 91.9, trace + " raise " + str(motion.hook()))
	if failed: return
	if source.y == 481 and id != "C":
		travel(MODEL.PADS.origin.x)
		change_row()
	if initial.turns[id] != final.turns[id]:
		travel(1930.0)
		for i in posmod(final.turns[id] - initial.turns[id], 4):
			expect(motion.rotate_step(1), trace + " yaw " + str(motion.hook()))
			idle()
	if dest == "temp":
		travel(MODEL.PADS.origin.x)
		change_row()
	travel(MODEL.PADS[dest].x)
	expect(motion.can_release() and motion.auto_grab(), trace + " seat " + str(motion.hook()))
	idle()
	expect(motion.done or is_equal_approx(motion.z, MODEL.TOP), trace + " retract")
	expect(encode(motion.snapshot()) == encode(final), trace + " commit")
	if not failed: physical_count += 1


func change_row() -> void:
	expect(motion.switch_row(), trace + " cross " + str(motion.hook()))
	idle()


func run(n: int, axis := 0.0, vertical := 0.0) -> void:
	for i in n:
		motion.step(DT, axis, vertical)


func idle() -> void:
	for i in 350:
		if motion.action == "": return
		motion.step(DT, 0, 0)
	expect(false, trace + " timeout")


func travel(goal: float) -> void:
	for i in 450:
		var dx := goal - motion.x
		if absf(dx) < 1.8 and absf(motion.vx) < 4.0: break
		motion.step(DT, clampf(dx / 27.0, -1.0, 1.0), 0)
	run(26)
	expect(absf(goal - motion.hook().x) < 6.0, trace + " travel " + str(goal) + " " + str(motion.hook()))
