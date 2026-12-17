extends RefCounted
## Resting poses are the only source of power, weight and cabinet progress.
## A lifted item has an empty pad until the landing event. Serialization uses
## the last complete placement, never the mutable pose being animated.

const PADS := {
	"store": Vector2(1840, 612), "socket": Vector2(2004, 612), "pressure": Vector2(2248, 612),
	"temp": Vector2(2004, 481), "origin": Vector2(2116, 481), "drop": Vector2(2248, 481),
}
const PAD_SIZE := {
	"store": Vector2(114, 62), "socket": Vector2(110, 58), "pressure": Vector2(56, 50),
	"temp": Vector2(94, 46), "origin": Vector2(132, 96), "drop": Vector2(132, 96),
}
const SIZE := {"A": Vector2(44, 38), "B": Vector2(100, 48), "C": Vector2(124, 90), "D": Vector2(92, 44)}
const MASS := {"A": 1.0, "B": 2.0, "C": 5.0, "D": 1.5}
const HEIGHT := {"A": 24.0, "B": 18.0, "C": 40.0, "D": 16.0}
const ACCEPTS := {
	"store": ["A", "B", "D"], "socket": ["B", "D"], "pressure": ["A"],
	"temp": ["A", "D"], "origin": ["C"], "drop": ["C"],
}
const INITIAL := {"A": "store", "B": "store", "C": "origin", "D": "socket"}
const ZERO := {"A": 0, "B": 0, "C": 0, "D": 0}

var pads: Dictionary
var turns: Dictionary
var pressure := false
var power := false
var heavy := false
var done := false
var _stable: Dictionary


func _init() -> void:
	_restore_layout({})


func snapshot() -> Dictionary:
	return _stable.duplicate(true)


func _remember() -> void:
	_stable = {
		"pads": pads.duplicate(), "turns": turns.duplicate(),
		"pressure": pressure, "power": power, "heavy": heavy, "done": done
	}


func _restore_layout(data: Dictionary) -> void:
	pads = INITIAL.duplicate()
	turns = ZERO.duplicate()
	if _valid_layout(data):
		for id in SIZE:
			pads[id] = data.pads[id]
			turns[id] = int(data.turns[id])
	pressure = pads.A == "pressure"
	power = pads.B == "socket" and turns.B == 2
	heavy = pressure and power
	done = pads.C == "drop"
	_remember()


static func _valid_layout(data: Dictionary) -> bool:
	if not (data.get("pads") is Dictionary and data.get("turns") is Dictionary):
		return false
	var layout: Dictionary = data.pads
	for id in SIZE:
		var dest = layout.get(id)
		var rot = data.turns.get(id)
		if not dest is String or not (rot is float or rot is int):
			return false
		# Godot's JSON reader loads all numbers as floats, including 0..3.
		if not is_finite(float(rot)) or rot < 0 or rot > 3 or int(rot) != rot:
			return false
		if not fits(layout, id, dest, int(rot)):
			return false
	# A five-ton plate cannot reach the receiving cradle under ordinary power.
	return layout.C != "drop" or (layout.A == "pressure" and layout.B == "socket")


static func top_item(layout: Dictionary, pad: String) -> String:
	if not pad.is_empty():
		# A is the sole item with a keyed saddle on the top of B.
		for id in ["A", "B", "C", "D"]:
			if layout[id] == pad:
				return id
	return ""


static func oriented_size(id: String, quarter: int) -> Vector2:
	var footprint: Vector2 = SIZE[id]
	return footprint if quarter % 2 == 0 else Vector2(footprint.y, footprint.x)


static func fits(layout: Dictionary, id: String, pad: String, quarter: int) -> bool:
	if not PADS.has(pad) or not id in ACCEPTS[pad]:
		return false
	if (id == "C" and quarter != 0) or (pad == "socket" and id == "B" and quarter != 2):
		return false
	var footprint := oriented_size(id, quarter)
	var bounds: Vector2 = PAD_SIZE[pad]
	if footprint.x > bounds.x or footprint.y > bounds.y:
		return false
	for other in SIZE:
		if other == id or layout.get(other) != pad:
			continue
		if pad != "store" or not id in ["A", "B"] or not other in ["A", "B"]:
			return false
		# An existing stack is legal in a save, but cannot be built bottom-up
		# by sliding B underneath an occupied A.
		if id == "B" and layout.get("B") != "store":
			return false
	return true


static func can_transfer(layout: Dictionary, id: String, pad: String, quarter: int) -> bool:
	# The discrete search and the actual release use the same support rules.
	var source: String = layout[id]
	if source.is_empty() or top_item(layout, source) != id or layout.C == "drop":
		return false
	if id == "C" and (layout.A != "pressure" or layout.B != "socket"):
		return false
	# With the stopper raised, the direct lane to temp is closed to D.
	# Lifting over the cabinet and approaching from the east still works.
	return fits(layout, id, pad, quarter)


func support(id: String, pad: String) -> float:
	if id == "A" and pad == "store" and pads.B == "store":
		return HEIGHT.B
	return 0.0
