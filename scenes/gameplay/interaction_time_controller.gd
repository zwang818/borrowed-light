extends Node
## One active interaction per SceneTree. This node and its owner process while
## paused. Never schedule restoration on a scaled timer or a stale tween.

const OWNER := &"thorax_interaction_clock"
const SLOW := 0.15
const OPEN_HOLD := 0.50
const LATCH_HOLD := 0.12
const EASE_OUT := 0.30

enum Mode { IDLE, PUZZLE, FREEZE, SLOW_MOTION, CONTACT, RECOVER }
var mode := Mode.IDLE
var remaining := 0.0
var _client: Node
var _previous_scale := 1.0
var _previous_pause := false
var _owns_pause := false
var _scaled := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Consume the freeze after the scene's world nodes, before panel F17.
	process_physics_priority = 90
	set_physics_process(false)


static func real_delta() -> float:
	# time_scale multiplies a physics step's delta, not its real-time frequency.
	return 1.0 / Engine.physics_ticks_per_second


func _acquire(client: Node) -> bool:
	if not is_inside_tree() or mode != Mode.IDLE or not is_instance_valid(client):
		return false
	var tree := get_tree()
	if tree.has_meta(OWNER) and is_instance_valid(tree.get_meta(OWNER)):
		return false
	tree.set_meta(OWNER, self)
	_previous_scale = Engine.time_scale
	_previous_pause = tree.paused
	_client = client
	_client.tree_exiting.connect(release, CONNECT_ONE_SHOT)
	set_physics_process(true)
	return true


func _pause(value: bool) -> void:
	if value and not get_tree().paused:
		get_tree().paused = true
		_owns_pause = true
	elif not value and _owns_pause:
		get_tree().paused = _previous_pause
		_owns_pause = false


func begin_pause(client: Node) -> bool:
	if not _acquire(client):
		return false
	mode = Mode.PUZZLE
	_pause(true)
	return true


func begin_breaker(client: Node) -> bool:
	if not is_inside_tree() or get_tree().paused or not _acquire(client):
		return false
	mode = Mode.FREEZE
	remaining = OPEN_HOLD
	_pause(true)
	return true


func latch() -> void:
	if mode == Mode.SLOW_MOTION:
		mode = Mode.FREEZE
		remaining = LATCH_HOLD
		_pause(true)


func hold_lever() -> void:
	if mode in [Mode.SLOW_MOTION, Mode.FREEZE]:
		mode = Mode.CONTACT
		remaining = 0.0
		_pause(true)


func powered() -> void:
	if mode != Mode.CONTACT:
		return
	mode = Mode.RECOVER
	remaining = EASE_OUT
	_scale(SLOW)
	_pause(false)


func _scale(factor: float) -> void:
	Engine.time_scale = _previous_scale * factor
	_scaled = true


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_client) or _client.is_queued_for_deletion():
		release()
		return
	if mode == Mode.FREEZE:
		remaining -= real_delta()
		if remaining <= 0.000001:
			remaining = 0.0
			mode = Mode.SLOW_MOTION
			_scale(SLOW)
			_pause(false)
	elif mode == Mode.RECOVER:
		remaining -= real_delta()
		if remaining <= 0.000001:
			release()
		else:
			_scale(lerpf(SLOW, 1.0, smoothstep(0.0, EASE_OUT, EASE_OUT - remaining)))


func release() -> void:
	if mode == Mode.IDLE:
		return
	if is_instance_valid(_client) and _client.tree_exiting.is_connected(release):
		_client.tree_exiting.disconnect(release)
	_client = null
	if get_tree().has_meta(OWNER) and get_tree().get_meta(OWNER) == self:
		_pause(false)
		if _scaled:
			Engine.time_scale = _previous_scale
		get_tree().remove_meta(OWNER)
	_scaled = false
	_owns_pause = false
	mode = Mode.IDLE
	remaining = 0.0
	set_physics_process(false)


func _exit_tree() -> void:
	release()
