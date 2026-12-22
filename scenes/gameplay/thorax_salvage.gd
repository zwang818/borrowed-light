extends RefCounted
## Right-chest progression starts with the startup chip carried from Spine.

const CATALOG := preload("res://scenes/gameplay/inventory_items.gd")
const PARTS_COLLECTED := "parts_collected"
const UNLOCKED := "unlocked"
const SEEK_MODULE := "seek_module"
const COOLING := "cooling"
const COOLED := "cooled"
const MODULE := "module"
const FILLED := "filled"
const RUNNING := "running"
const MOVED := "moved"
const CARRYING := "carrying"
const READY := "ready"
const OPEN := "open"
const OPEN_LINE := "门开了……等着我，我马上就到了。"
const OPEN_VOICE := preload("res://assets/audio/voices/xiaoyi/x59.wav")
const ORDER := [PARTS_COLLECTED, UNLOCKED, SEEK_MODULE, COOLING, COOLED, MODULE,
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
	return PARTS_COLLECTED


static func reached(data: Dictionary, milestone: String) -> bool:
	return ORDER.find(phase(data)) >= ORDER.find(milestone)


static func inventory_items(data: Dictionary) -> Array[StringName]:
	var items: Array[StringName] = []
	var room: Dictionary = data.get("snapshot", {}).get("room", {})
	var twin: Variant = room.get("thorax_twin")
	if twin is Dictionary and twin.get("phase") == "SEAT_BRIDGE":
		items.append(CATALOG.LEFT_BRIDGE)
	if phase(data) == PARTS_COLLECTED:
		items.append(CATALOG.STARTUP_CHIP)
	if reached(data, MODULE):
		items.append(CATALOG.THERMAL_MODULE)
	if phase(data) == CARRYING:
		items.append(CATALOG.RIGHT_BRIDGE)
	return items
