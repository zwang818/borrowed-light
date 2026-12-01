extends RefCounted
## Arc-length follow for the ground shells. Only committed plans advance history.

const SAMPLE_SPACING := 3.0
const HISTORY_MARGIN := 64.0
const RESUME_TOLERANCE := 2.0
const HEAD_TOLERANCE := 0.02
const EPSILON := 0.001

var history_path: Array[Vector2] = []
var ground := PackedVector2Array()
var commits := 0
var _offsets := PackedFloat32Array()
var _following := false


func reset() -> void:
	history_path.clear()
	ground.clear()
	_offsets.clear()
	_following = false
	commits = 0


func observe_authored(body: PackedVector2Array) -> void:
	if not body.is_empty():
		_append(history_path, body[0])
		_trim(history_path, _body_length(body) + HISTORY_MARGIN)
	ground = body
	_following = false


func preview(before: PackedVector2Array, head_goal: Vector2, backwards: bool, clear: Callable) -> Dictionary:
	if before.size() < 2:
		return {}
	var track: Array[Vector2] = history_path.duplicate()
	var offsets := _offsets
	if not _following or track.is_empty() or not track[-1].is_equal_approx(before[0]):
		offsets = _gaps(before)
		if not _matches(track, before, offsets):
			track.clear()
			for i in range(before.size() - 1, -1, -1):
				_append(track, before[i])
	var start := before[0]
	var distance := start.distance_to(head_goal)
	var shape := before
	var travelled := 0.0
	while travelled < distance - EPSILON:
		var step := minf(SAMPLE_SPACING, distance - travelled)
		if backwards:
			if track.size() < 2 or _length(track) - offsets[-1] < step - EPSILON:
				return {}
			step = minf(step, track[-1].distance_to(track[-2]))
			if track[-1].distance_to(track[-2]) <= step + EPSILON:
				track.pop_back()
			else:
				track[-1] = track[-1].move_toward(track[-2], step)
		else:
			_append(track, start.lerp(head_goal, (travelled + step) / distance))
		var next := _sample_body(track, offsets)
		if not clear.call(shape, next):
			return {}
		shape = next
		travelled += step
	if shape[0].distance_to(head_goal) > HEAD_TOLERANCE:
		return {}
	_trim(track, offsets[-1] + HISTORY_MARGIN)
	return {"history": track, "offsets": offsets, "ground": shape}


func commit(plan: Dictionary) -> void:
	history_path = plan.history
	_offsets = plan.offsets
	ground = plan.ground
	_following = true
	commits += 1


func following() -> bool:
	return _following


func _append(track: Array[Vector2], point: Vector2) -> void:
	if track.is_empty():
		track.append(point)
		return
	var at: Vector2 = track[-1]
	if at.distance_to(point) <= EPSILON:
		return
	if track.size() > 1:
		var last_edge: Vector2 = at - track[-2]
		var next_edge := point - at
		var both := last_edge + next_edge
		if both.length() <= SAMPLE_SPACING + EPSILON and last_edge.dot(next_edge) > 0.0:
			if absf(both.normalized().cross(last_edge)) <= EPSILON:
				track[-1] = point
				return
	while at.distance_to(point) > SAMPLE_SPACING:
		at = at.move_toward(point, SAMPLE_SPACING)
		track.append(at)
	track.append(point)


func _trim(track: Array[Vector2], keep: float) -> void:
	var retain := keep
	for i in range(track.size() - 1, 0, -1):
		var span := track[i].distance_to(track[i - 1])
		if span >= retain:
			track[i - 1] = track[i].move_toward(track[i - 1], retain)
			for unused in range(i - 1):
				track.pop_front()
			return
		retain -= span


func _length(track: Array[Vector2]) -> float:
	var total := 0.0
	for i in range(1, track.size()):
		total += track[i].distance_to(track[i - 1])
	return total


func _body_length(body: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(1, body.size()):
		total += body[i].distance_to(body[i - 1])
	return total


func _gaps(body: PackedVector2Array) -> PackedFloat32Array:
	var result := PackedFloat32Array([0.0])
	for i in range(1, body.size()):
		result.append(result[-1] + body[i].distance_to(body[i - 1]))
	return result


func _matches(track: Array[Vector2], body: PackedVector2Array, offsets: PackedFloat32Array) -> bool:
	if track.is_empty() or _length(track) < offsets[-1] - EPSILON:
		return false
	for i in body.size():
		if body[i].distance_to(_at(track, offsets[i])) > RESUME_TOLERANCE:
			return false
	return true


func _sample_body(track: Array[Vector2], offsets: PackedFloat32Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for offset in offsets:
		result.append(_at(track, offset))
	return result


func _at(track: Array[Vector2], behind: float) -> Vector2:
	for i in range(track.size() - 1, 0, -1):
		var span := track[i].distance_to(track[i - 1])
		if behind <= span:
			return track[i].move_toward(track[i - 1], behind)
		behind -= span
	return track[0]
