extends RefCounted
## Journey persistence. JSON contains data only, never executable resources.
const DEFAULT_PATH := "user://journey_save.json"
const CLOCK := preload("res://scenes/gameplay/journey_clock.gd")
const DISK := preload("res://scenes/gameplay/journey_disk.gd")
const SCENE := "res://scenes/gameplay/abdomen_level.tscn"
const SPINE := "res://scenes/gameplay/spine_level.tscn"
const CORE := "res://scenes/gameplay/core_entry.tscn"
const THORAX := "res://scenes/gameplay/thorax_level.tscn"
const ABDOMEN_CHECKPOINT := "p1_first_combat"
const ABDOMEN_BOSS_CHECKPOINT := "p1_boss_approach"
const ABDOMEN_CHECKPOINT_IDS := [ABDOMEN_CHECKPOINT, ABDOMEN_BOSS_CHECKPOINT]
const SNAPSHOT := preload("res://scenes/gameplay/journey_snapshot.gd")
const FLAGS := ["blueprint_known", "pulse_learned", "workshop_seen"]
const DUCTS := ["duct_arrival", "duct_weapon", "duct_exit"]

static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 1024 * 1024:
		return {}
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK:
		return {}
	var data = parser.data
	if not data is Dictionary or not data.get("scene") is String:
		return {}
	data.erase("_new_archive")
	data.erase("recovered")
	if not SNAPSHOT.number(data.get("version")) or int(data.version) != data.version:
		return {}
	match int(data.version):
		1:
			if data.get("scene") != SCENE or data.has("snapshot"):
				return {}
		2:
			if data.get("scene") not in [SCENE, SPINE, THORAX, CORE] or not valid_snapshot(data.get("snapshot")):
				return {}
		_:
			return {}
	if not data.get("first_level_cleared", false) is bool:
		return {}
	if data.scene in [SPINE, THORAX, CORE] and not data.get("first_level_cleared", false):
		return {}
	if not data.get("saved_at") is String or not data.get("ducts") is Array or not data.get("explored") is Array:
		return {}
	if data.saved_at.length() > 32 or data.ducts.size() > DUCTS.size():
		return {}
	for flag in FLAGS:
		if not data.get(flag) is bool:
			return {}
	if data.pulse_learned and not data.blueprint_known:
		return {}
	if not _valid_progress(data):
		return {}
	data["first_level_cleared"] = data.get("first_level_cleared", false)
	if data.has("scatter_unlocked") and not data.scatter_unlocked is bool:
		return {}
	var abdomen_checkpoint = data.get("abdomen_checkpoint", "")
	if not abdomen_checkpoint is String or (abdomen_checkpoint != "" and abdomen_checkpoint not in ABDOMEN_CHECKPOINT_IDS):
		return {}
	var abdomen_beacons = data.get("abdomen_saved_beacons", [])
	if not abdomen_beacons is Array or abdomen_beacons.size() > ABDOMEN_CHECKPOINT_IDS.size():
		return {}
	for id in abdomen_beacons:
		if id not in ABDOMEN_CHECKPOINT_IDS or abdomen_beacons.count(id) > 1:
			return {}
	var seen: Dictionary = {}
	for id in data.ducts:
		if not id is String or not (id in DUCTS) or seen.has(id):
			return {}
		seen[id] = true
	if data.explored.size() > 2048:
		return {}
	for point in data.explored:
		if not point is Array or point.size() != 2:
			return {}
		for coordinate in point:
			if not (coordinate is float or coordinate is int) or not is_finite(float(coordinate)) or absf(float(coordinate)) > 10000:
				return {}
	# These are presentation caches. A damaged caption or thumbnail must never
	# prevent an otherwise valid checkpoint from being selected.
	for key in ["created_at", "checkpoint_id", "preview_id", "progress_summary"]:
		if data.has(key) and not data[key] is String:
			data.erase(key)
	if data.has("play_seconds") and (not SNAPSHOT.number(data.play_seconds) or data.play_seconds < 0):
		data.erase("play_seconds")
	return data


static func _valid_progress(data: Dictionary) -> bool:
	for section in ["spine_flow","thorax_flow","thorax_entry"]:
		if not data.get(section, {}) is Dictionary:
			return false
	if not data.get("achievements", []) is Array:
		return false
	for id in data.get("achievements", []):
		if not id is String:
			return false
	var spine: Dictionary = data.get("spine_flow", {})
	if not spine.get("room", "") is String or not spine.get("checkpoint", "") is String:
		return false
	for flag in ["hatch_open","hauler_first_cleared","record_read","receipt_learned","scatter_blueprint",
			"assembled","calibrated","hauler_second_cleared","hauler_parts_collected","completed"]:
		if not spine.get(flag,false) is bool:
			return false
	var flow: Dictionary = data.get("thorax_flow", {})
	if not flow.get("phase", "") is String or not flow.get("spine_visit",false) is bool:
		return false
	var room: Dictionary = data.get("snapshot", {}).get("room", {})
	for flag in ["terminal_activated","terminal_powered","mainframe_engaged"]:
		if not room.get(flag,false) is bool:
			return false
	for field in ["story_runtime","parallel_cleaner","thorax_twin","right_gantry"]:
		if not room.get(field,{}) is Dictionary:
			return false
	var runtime: Dictionary = room.get("story_runtime",{})
	return runtime.get("hauler_second_combat",false) is bool and runtime.get("hauler_first_active",false) is bool \
		and room.get("parallel_cleaner",{}).get("defeated",false) is bool \
		and room.get("thorax_twin",{}).get("phase","") is String \
		and room.get("right_gantry",{}).get("heavy",false) is bool

static func resume_scene(data: Dictionary) -> String:
	if data.get("version") == 2:
		return data.scene
	return SPINE if data.get("first_level_cleared", false) else SCENE

static func before_spine(data: Dictionary) -> Dictionary:
	var previous := data.duplicate(true)
	for key in ["spine_flow", "scatter_unlocked", "snapshot", "thorax_flow", "thorax_entry"]:
		previous.erase(key)
	return previous

static func valid_snapshot(snapshot: Variant) -> bool:
	if not snapshot is Dictionary or not snapshot.get("player") is Dictionary or not snapshot.get("enemies") is Dictionary:
		return false
	var player: Dictionary = snapshot.player
	if not SNAPSHOT.point(player.get("global_position")) or not SNAPSHOT.number(player.get("health")):
		return false
	if not player.get("pose", {}) is Dictionary or not player.get("gun", {}) is Dictionary:
		return false
	var gun: Dictionary = player.get("gun", {})
	if not gun.get("damaged", []) is Array or not gun.get("beam_points", []) is Array:
		return false
	for id in gun.get("damaged", []):
		if not id is String:
			return false
	for point in gun.get("beam_points", []):
		if not SNAPSHOT.point(point):
			return false
	for enemy in snapshot.enemies.values():
		if not enemy is Dictionary or not SNAPSHOT.point(enemy.get("global_position")) or not SNAPSHOT.number(enemy.get("health")):
			return false
		if not SNAPSHOT.number(enemy.get("state")) or not enemy.get("pose", {}) is Dictionary:
			return false
	var projectiles = snapshot.get("projectiles", [])
	if not projectiles is Array:
		return false
	for item in projectiles:
		if not item is Dictionary or not item.get("state") is Dictionary or item.get("kind") not in ["bullet", "silk", "scatter", "pulse_wave", "split_scatter"]:
			return false
		if not SNAPSHOT.point(item.state.get("global_position")) or not item.get("source", "") is String:
			return false
		if item.kind == "scatter":
			if not item.get("pellets") is Array:
				return false
			for pellet in item.pellets:
				if not pellet is Dictionary or not SNAPSHOT.point(pellet.get("point")) or not SNAPSHOT.number(pellet.get("distance")) or not pellet.get("spent") is bool:
					return false
		elif item.kind == "pulse_wave":
			if not SNAPSHOT.point(item.state.get("axis")) or not SNAPSHOT.number(item.state.get("distance")) or not SNAPSHOT.number(item.state.get("shot_reach")):
				return false
		elif item.kind == "split_scatter" and not _valid_split(item):
			return false
	return snapshot.get("room") is Dictionary

static func _valid_split(item: Dictionary) -> bool:
	if not item.get("pellets") is Array or item.pellets.size() > 5:
		return false
	if item.state.has("heavy_position"):
		return item.pellets.is_empty() and SNAPSHOT.point(item.state.heavy_position) and SNAPSHOT.number(item.state.get("heavy_remaining"))
	if item.pellets.is_empty():
		return false
	for pellet in item.pellets:
		if not pellet is Dictionary or not SNAPSHOT.point(pellet.get("point")) or not SNAPSHOT.point(pellet.get("axis")) or not SNAPSHOT.number(pellet.get("remaining")) or not pellet.get("excluded") is String:
			return false
	return true

# One-time conversion for saves made during the retired Thorax-to-Spine trip.
static func _upgrade_thorax_trip(data: Dictionary) -> void:
	data.erase("spine_departure")
	var flow: Variant = data.get("thorax_flow")
	if not flow is Dictionary:
		return
	var room: Variant = flow.get("parked_room")
	if data.get("scene") == SPINE and flow.get("spine_visit") == true and room is Dictionary and room.get("thorax_twin") is Dictionary:
		data.scene = THORAX
		var player: Dictionary = data.snapshot.player
		data.snapshot = {"player": {"global_position": [1425.04, 1596.12], "health": player.health,
			"attack_mode": player.get("attack_mode", 0)}, "enemies": {}, "room": room}
	flow.erase("parked_room")
	flow.erase("spine_visit")
	if flow.get("phase") in ["await_cross_connect", "await_salvage"]:
		data.erase("thorax_flow")


static func read_save(path: String = DEFAULT_PATH) -> Dictionary:
	if CLOCK.id_for(path) != 0 and DISK.recover_pending(path) != OK:
		return {}
	var data := _read(path)
	if data.is_empty():
		data = _read(path + ".bak")
		if not data.is_empty():
			data["recovered"] = true
	_upgrade_thorax_trip(data)
	return data

static func write_save(path: String, knowledge: Dictionary, scene: String = SCENE) -> Error:
	var data := knowledge.duplicate(true)
	data.erase("recovered")
	data.erase("_new_archive")
	data["version"] = 2 if data.has("snapshot") else 1
	data["scene"] = scene
	data["saved_at"] = Time.get_datetime_string_from_system(false, true)
	if CLOCK.id_for(path) != 0:
		var error := CLOCK.prepare(path, data)
		if error != OK:
			return error
		var fresh := data.erase("_new_archive")
		error = install(path, data, fresh)
		if error == OK:
			CLOCK.saved(path, data)
		return error
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(data, "", true, true))
	file.flush()
	var result := file.get_error()
	file.close()
	if result != OK or _read(temporary).is_empty():
		return ERR_FILE_CANT_WRITE
	# Preserve the last readable main file; a corrupt main must not replace a backup.
	if not _read(path).is_empty():
		if FileAccess.file_exists(path + ".bak"):
			result = DirAccess.remove_absolute(path + ".bak")
			if result != OK:
				return result
		result = DirAccess.rename_absolute(path, path + ".bak")
	elif FileAccess.file_exists(path):
		result = DirAccess.remove_absolute(path)
	if result != OK:
		return result
	return DirAccess.rename_absolute(temporary, path)


static func _validated(file: String) -> bool:
	return not _read(file).is_empty()


# Copying or replacing an entire journey must not resurrect the previous
# occupant's progress on a later recovery. Autosaves retain the last good main.
static func install(path: String, data: Dictionary, replace_journey: bool) -> Error:
	if DISK.recover_pending(path) != OK:
		return ERR_FILE_CANT_WRITE
	var main := JSON.stringify(data, "", true, true).to_utf8_buffer()
	var backup := main
	if not replace_journey:
		for file in [path, path + ".bak"]:
			if _validated(file):
				backup = FileAccess.get_file_as_bytes(file)
				break
	return DISK.commit(path, main, backup, _validated)

static func erase(path: String) -> Error:
	if CLOCK.id_for(path) != 0:
		return DISK.commit(path, PackedByteArray(), PackedByteArray())
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			var error := DirAccess.remove_absolute(path + suffix)
			if error != OK:
				return error
	return OK
