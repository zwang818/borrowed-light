extends RefCounted
## One ordered journey state shared by the two exploration maps and the arena.

const CATALOG := preload("res://scenes/gameplay/inventory_items.gd")
const AWAIT_CROSS_CONNECT := "await_cross_connect"
const AWAIT_SALVAGE := "await_salvage"
const PARTS_COLLECTED := "parts_collected"
const UNLOCKED := "unlocked"
const FILLED := "filled"
const RUNNING := "running"
const MOVED := "moved"
const CARRYING := "carrying"
const READY := "ready"
const OPEN := "open"
const ORDER := [AWAIT_CROSS_CONNECT, AWAIT_SALVAGE, PARTS_COLLECTED, UNLOCKED,
	FILLED, RUNNING, MOVED, CARRYING, READY, OPEN]


static func restart_chapter(room: Node, path: String, data: Dictionary, achievements: Array) -> void:
	var fresh := data.duplicate(true)
	for key in ["scene", "snapshot", "thorax_flow"]:
		fresh.erase(key)
	fresh.achievements = achievements
	preload("res://scenes/gameplay/spine_flow_loading.gd").restart_level(
		room, preload("res://scenes/gameplay/journey_save.gd").THORAX, path, fresh)


static func phase(data: Dictionary) -> String:
	var flow: Variant = data.get("thorax_flow")
	if flow is Dictionary and flow.get("phase") in ORDER:
		return String(flow.phase)
	return AWAIT_CROSS_CONNECT


static func reached(data: Dictionary, milestone: String) -> bool:
	return ORDER.find(phase(data)) >= ORDER.find(milestone)


static func visiting_spine(data: Dictionary) -> bool:
	var flow: Variant = data.get("thorax_flow")
	if not flow is Dictionary or flow.get("spine_visit") != true or flow.get("phase") not in ORDER:
		return false
	var room: Variant = flow.get("parked_room")
	if not room is Dictionary or not room.get("thorax_twin") is Dictionary:
		return false
	var twin_phase: Variant = room.thorax_twin.get("phase")
	if flow.phase == AWAIT_CROSS_CONNECT:
		return twin_phase is String and not twin_phase.is_empty()
	return twin_phase == "COMPLETE"


static func inventory_items(data: Dictionary) -> Array[StringName]:
	var items: Array[StringName] = []
	var room: Dictionary = data.thorax_flow.parked_room if visiting_spine(data) else data.get("snapshot", {}).get("room", {})
	var twin: Variant = room.get("thorax_twin")
	if twin is Dictionary and twin.get("phase") == "SEAT_BRIDGE":
		items.append(CATALOG.LEFT_BRIDGE)
	if phase(data) == PARTS_COLLECTED:
		items.append(CATALOG.STARTUP_CHIP)
	if reached(data, PARTS_COLLECTED):
		items.append(CATALOG.THERMAL_MODULE)
	if phase(data) == CARRYING:
		items.append(CATALOG.RIGHT_BRIDGE)
	return items
