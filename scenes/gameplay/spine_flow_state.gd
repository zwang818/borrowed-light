extends RefCounted
## Serializable knowledge is separate from room baselines and transient combat.
const FLAGS := ["first_fall", "hatch_open", "hauler_first_cleared", "record_read", "receipt_learned", "scatter_blueprint",
	"assembled", "fluid_tutorial", "hauler_second_cleared", "hauler_parts_collected", "completed", "quiet_transfer", "patrol_cleared"]
const ACHIEVEMENT_FLAGS := {
	"hatch_open": "spine_hatch",
	"record_read": "spine_record",
	"receipt_learned": "spine_receipt",
	"quiet_transfer": "spine_quiet_transfer",
	"assembled": "spine_scatter_assembled",
	"fluid_tutorial": "spine_refill",
	"patrol_cleared": "spine_patrol_clear",
	"completed": "spine_complete",
}
const SPAWN_CHECKPOINT := "spawn_approach"
const SERVICE_CHECKPOINT := "service_exit"
const PATROL_CHECKPOINT := "patrol_approach"
const BLUEPRINT_CHECKPOINT := "blueprint_approach"
const BEACON_CHECKPOINTS := [SPAWN_CHECKPOINT, SERVICE_CHECKPOINT, PATROL_CHECKPOINT, BLUEPRINT_CHECKPOINT]
const SCATTER_CAPACITY := 5

static func restore_achievements(menus: CanvasLayer, state: Dictionary) -> void:
	for flag in ACHIEVEMENT_FLAGS:
		if state[flag]:
			menus.unlock_achievement(ACHIEVEMENT_FLAGS[flag], false)

static func fresh() -> Dictionary:
	var state := {"ammo": 0, "capacity": SCATTER_CAPACITY, "room": "spine", "baseline": {}, "checkpoint": "entry",
		"saved_beacons": [], "hauler_second_valves": 0}
	for flag in FLAGS: state[flag] = false
	return state

static func sanitize(raw: Variant) -> Dictionary:
	var result := fresh()
	if not raw is Dictionary: return result
	for flag in FLAGS:
		if raw.get(flag) is bool: result[flag] = raw[flag]
	var broken_valves: Variant = raw.get("hauler_second_valves")
	if result.hauler_second_cleared and (broken_valves is int or broken_valves is float) and is_finite(float(broken_valves)):
		result.hauler_second_valves = int(clampf(float(broken_valves), 0.0, 4.0))
	var wreck_x: Variant = raw.get("hauler_wreck_x")
	if result.hauler_second_cleared and (wreck_x is int or wreck_x is float) and is_finite(float(wreck_x)):
		result.hauler_wreck_x = float(wreck_x)
	# Earlier saves could track assembly and target practice separately.
	result.assembled = result.assembled or raw.get("calibrated", false) == true
	# Capacity follows the current balance, while old saves retain their usable ammo.
	if raw.get("ammo") is int or raw.get("ammo") is float: result.ammo = clampi(int(raw.ammo),0,SCATTER_CAPACITY)
	result.room = "workshop" if raw.get("room") == "workshop" else "spine"
	result.checkpoint = "return" if raw.get("checkpoint") == "return" else "entry"
	var saved: Variant = raw.get("saved_beacons", [])
	for id in BEACON_CHECKPOINTS:
		if id == SERVICE_CHECKPOINT and not result.hatch_open: continue
		if raw.get("checkpoint") == id:
			result.checkpoint = id
			result.saved_beacons.append(id)
		elif saved is Array and id in saved:
			result.saved_beacons.append(id)
	if raw.get("baseline") is Dictionary:
		var base: Dictionary = raw.baseline
		result.baseline = {"gate":base.get("gate",false)==true,"exit":base.get("exit",false)==true,"units":[]}
		if base.get("units") is Array and base.units.size()<=64:
			for unit in base.units:
				if not unit is Dictionary or not unit.get("id") is String or not unit.get("health") is int and not unit.get("health") is float: continue
				var pos = unit.get("position")
				if not pos is Array or pos.size()!=2: continue
				if not (pos[0] is float or pos[0] is int) or not (pos[1] is float or pos[1] is int): continue
				if not is_finite(float(pos[0])) or not is_finite(float(pos[1])) or absf(float(pos[0]))>20000 or absf(float(pos[1]))>20000: continue
				result.baseline.units.append({"id":unit.id,"health":clampi(int(unit.health),0,999),"position":pos.duplicate()})
	return result

static func save(path: String, original: Dictionary, state: Dictionary) -> Error:
	if path.is_empty(): return OK # Independent F6 session never writes a journey.
	var data := original.duplicate(true)
	data.merge({"blueprint_known": true, "pulse_learned": true, "workshop_seen": false, "ducts": [], "explored": []}, false)
	data.first_level_cleared = true
	data.spine_flow = sanitize(state)
	if data.get("achievements") is Array:
		for flag in ACHIEVEMENT_FLAGS:
			var id: String = ACHIEVEMENT_FLAGS[flag]
			if data.spine_flow[flag] and id not in data.achievements:
				data.achievements.append(id)
	data.scatter_unlocked = data.spine_flow.assembled
	var journey = preload("res://scenes/gameplay/journey_save.gd")
	var room: String = journey.SCENE if state.room == "workshop" or not data.has("snapshot") else journey.SPINE
	return journey.write_save(path, data, room)
