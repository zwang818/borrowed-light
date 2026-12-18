extends Node
## One clock lives across room swaps. UI pauses are distinguished from modal
## story and machine interactions, both of which intentionally pause SceneTree.
const SLOT := "user://journeys/slot_%02d/journey.json"
const SUMMARY := preload("res://scenes/gameplay/journey_summary.gd")
const TITLE := "res://scenes/main.tscn"
const MENU_GROUP := &"journey_pause_menus"

static var _current
var path := ""
var slot_id := 0
var seconds := 0.0
var created := ""
var fresh := false
var _marked := false
var _last_tick := 0
var _running := false
var _archive


static func id_for(file: String) -> int:
	for id in range(1,4):
		if file == SLOT % id: return id
	return 0


static func begin(tree: SceneTree, archive, id: int, data: Dictionary, is_new: bool) -> void:
	finish()
	var clock = new()
	clock.name = "JourneyClock"
	clock.process_mode = Node.PROCESS_MODE_ALWAYS
	clock._archive = archive
	clock.slot_id = id
	clock.path = archive.path(id)
	clock.fresh = is_new
	clock.created = Time.get_datetime_string_from_system(false,true) if is_new else str(data.get("created_at",data.get("saved_at","")))
	clock.seconds = 0.0 if is_new else _duration(data)
	_current = clock
	tree.root.add_child(clock)


static func finish() -> void:
	if is_instance_valid(_current):
		_current.set_process(false)
		_current.queue_free()
	_current = null


static func active_slot() -> int:
	return _current.slot_id if is_instance_valid(_current) else 0


static func _duration(data: Dictionary) -> float:
	var value = data.get("play_seconds",0.0)
	if (value is int or value is float) and is_finite(value) and value >= 0.0:
		return float(value)
	return 0.0


static func prepare(file: String, data: Dictionary) -> Error:
	var id := id_for(file)
	if id == 0: return OK
	if is_instance_valid(_current) and file != _current.path:
		return ERR_BUSY
	var now := Time.get_datetime_string_from_system(false,true)
	data.slot_id = id
	if is_instance_valid(_current):
		_current._sample()
		data.created_at = _current.created
		data.play_seconds = _current.seconds
		if _current.fresh:
			data["_new_archive"] = true
	else:
		data.created_at = data.get("created_at",data.get("saved_at",now))
		data.play_seconds = _duration(data)
	var summary := SUMMARY.describe(data)
	for key in ["chapter_id","checkpoint_id","progress_summary","preview_id"]:
		data[key] = summary[key]
	return OK


static func saved(file: String, _data: Dictionary) -> void:
	if is_instance_valid(_current) and file == _current.path:
		_current.fresh = false


func _counts_time() -> bool:
	var tree := get_tree()
	if tree.current_scene == null or tree.current_scene.scene_file_path == TITLE or tree.root.has_node("EntryLoading"):
		return false
	if tree.paused and not get_window().has_focus() and DisplayServer.get_name() != "headless":
		return false
	for menu in tree.get_nodes_in_group(MENU_GROUP):
		if menu.page != 0 or menu.recovery_phase != 0:
			return false
	return true


func _sample() -> void:
	var now := Time.get_ticks_usec()
	if _running:
		seconds += float(now - _last_tick) / 1000000.0
	_last_tick = now
	_running = _counts_time()


func _process(_delta: float) -> void:
	_sample()
	if _running and not fresh and not _marked:
		_marked = true
		if _archive.mark_played(slot_id) != OK:
			push_warning("无法更新最近游玩的档案 %02d" % slot_id)


func _exit_tree() -> void:
	if _current == self: _current = null
