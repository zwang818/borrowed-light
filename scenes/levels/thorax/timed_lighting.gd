extends RefCounted

signal phase_changed(circuit_id: StringName, phase: Phase)

enum Phase { READY, LIT, WARNING, COOLDOWN }

const LIT_SECONDS := 18.0
const WARNING_SECONDS := 3.0
const COOLDOWN_SECONDS := 8.0

var _time_left: Dictionary[StringName, float] = {}
var _feeds: Dictionary[StringName, StringName] = {}


func register(circuit_id: StringName, zone: StringName = &"") -> void:
	_time_left.get_or_add(circuit_id, 0.0)
	if not zone.is_empty() and zone != circuit_id:
		_feeds[zone] = circuit_id


# Each handle cools independently. The longer timer controls the shared lamp and pipe.
func light_source(zone: StringName) -> StringName:
	var backup: StringName = _feeds.get(zone, &"")
	if not backup.is_empty() and _time_left[backup] > _time_left.get(zone, 0.0):
		return backup
	return zone


func pull(circuit_id: StringName) -> bool:
	if not _time_left.has(circuit_id) or phase(circuit_id) != Phase.READY:
		return false
	_time_left[circuit_id] = LIT_SECONDS + COOLDOWN_SECONDS
	phase_changed.emit(circuit_id, Phase.LIT)
	return true


func advance(delta: float) -> void:
	if delta <= 0.0:
		return
	for circuit_id in _time_left:
		if _time_left[circuit_id] <= 0.0:
			continue
		var before := phase(circuit_id)
		_time_left[circuit_id] = maxf(_time_left[circuit_id] - delta, 0.0)
		var after := phase(circuit_id)
		if before != after:
			phase_changed.emit(circuit_id, after)


func phase(circuit_id: StringName) -> Phase:
	var seconds := float(_time_left.get(circuit_id, 0.0))
	if seconds > COOLDOWN_SECONDS + WARNING_SECONDS:
		return Phase.LIT
	if seconds > COOLDOWN_SECONDS:
		return Phase.WARNING
	return Phase.COOLDOWN if seconds > 0.0 else Phase.READY


func seconds_remaining(circuit_id: StringName) -> float:
	var seconds := float(_time_left.get(circuit_id, 0.0))
	return seconds - COOLDOWN_SECONDS if seconds > COOLDOWN_SECONDS else seconds


func lit_circuits() -> Array[StringName]:
	var lit: Array[StringName] = []
	for circuit_id in _time_left:
		if _time_left[circuit_id] > COOLDOWN_SECONDS:
			lit.append(circuit_id)
	return lit


func snapshot_remaining() -> Dictionary:
	var snapshot := {}
	for circuit_id in _time_left:
		if _time_left[circuit_id] > 0.0:
			snapshot[String(circuit_id)] = _time_left[circuit_id]
	return snapshot


func restore_remaining(snapshot: Dictionary) -> void:
	for circuit_id in _time_left:
		var value: Variant = snapshot.get(String(circuit_id), 0.0)
		var remaining := 0.0
		if (value is float or value is int) and is_finite(float(value)):
			remaining = clampf(float(value), 0.0, LIT_SECONDS + COOLDOWN_SECONDS)
		var previous := phase(circuit_id)
		_time_left[circuit_id] = remaining
		var restored := phase(circuit_id)
		if previous != restored:
			phase_changed.emit(circuit_id, restored)


func reset() -> void:
	for circuit_id in _time_left:
		_time_left[circuit_id] = 0.0
