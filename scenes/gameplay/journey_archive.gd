extends RefCounted
## The title and clock share one storage policy. Never infer the current slot
## from a hovered row or from the most recently written checkpoint.
const SAVE := preload("res://scenes/gameplay/journey_save.gd")
const DISK := preload("res://scenes/gameplay/journey_disk.gd")
const CLOCK := preload("res://scenes/gameplay/journey_clock.gd")
const ROOT := "user://journeys"
const IDS := [1, 2, 3]

var migration_state := "none"
var _root: String
var _legacy: String
var _index: String


func _init(folder := ROOT, source := SAVE.DEFAULT_PATH) -> void:
	_root = folder
	_legacy = source
	_index = folder.path_join("archive_index.json")


func path(id: int) -> String:
	if id not in IDS:
		return ""
	return _root.path_join("slot_%02d/journey.json" % id)


func setup() -> Error:
	if not DISK.safe_dir(_root):
		return ERR_FILE_BAD_PATH
	for id in IDS:
		var folder := path(id).get_base_dir()
		if not DISK.safe_dir(folder):
			return ERR_FILE_BAD_PATH
		var error := DirAccess.make_dir_recursive_absolute(folder)
		if error != OK:
			return error
	var result := DISK.recover_pending(_index)
	if result != OK:
		return result
	return _migrate()


func _slot(id: int) -> Dictionary:
	var file := path(id)
	var info := {"id":id, "status":"corrupt", "data":{}}
	if not DISK.safe_dir(file.get_base_dir()) or DISK.recover_pending(file) != OK:
		return info
	var data := SAVE.read_save(file)
	if not data.is_empty():
		info.status = "recoverable" if data.get("recovered", false) else "valid"
		info.data = data
	elif not FileAccess.file_exists(file) and not FileAccess.file_exists(file + ".bak"):
		info.status = "empty"
	return info


func slots() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id in IDS:
		result.append(_slot(id))
	return result


func _metadata() -> Dictionary:
	if DISK.recover_pending(_index) != OK:
		return {}
	for name in [_index, _index + ".bak"]:
		if not FileAccess.file_exists(name):
			continue
		var file := FileAccess.open(name, FileAccess.READ)
		if file == null or file.get_length() > 4096:
			continue
		var json := JSON.new()
		if json.parse(file.get_as_text()) == OK and json.data is Dictionary:
			return json.data
	return {}


func _save_index(index: Dictionary) -> Error:
	var bytes := JSON.stringify(index).to_utf8_buffer()
	return DISK.commit(_index, bytes, bytes)


func _order(index: Dictionary) -> Array[int]:
	var order: Array[int] = []
	var raw = index.get("played")
	if raw is Array:
		for number in raw:
			if (number is int or number is float) and number >= 1 and number <= 3 and int(number) == number:
				if not order.has(int(number)):
					order.append(int(number))
	return order


func latest() -> int:
	var entries := slots()
	for id in _order(_metadata()):
		if entries[id-1].status == "valid":
			return id
	# Fresh install / missing index. Only valid primaries can auto-continue.
	var fallback := 0
	for item in entries:
		if item.status == "valid" and (fallback == 0 or item.data.saved_at > entries[fallback-1].data.saved_at):
			fallback = item.id
	return fallback


func mark_played(id: int) -> Error:
	if id not in IDS:
		return ERR_INVALID_PARAMETER
	if _slot(id).status != "valid":
		return ERR_FILE_CORRUPT
	var index := _metadata()
	var order := _order(index)
	if not order.is_empty() and order.front() == id:
		return OK
	order.erase(id)
	order.push_front(id)
	index.played = order
	return _save_index(index)


func _forget(id: int) -> void:
	var index := _metadata()
	var order := _order(index)
	if id in order:
		order.erase(id)
		index.played = order
		if _save_index(index) != OK:
			push_warning("未能更新记忆档案的最近游玩顺序。")


func _install(id: int, source: Dictionary) -> Error:
	var data := source.duplicate(true)
	data.erase("recovered")
	data.erase("_new_archive")
	data.slot_id = id
	if not data.get("created_at") is String:
		data.created_at = data.saved_at
	if not data.has("play_seconds"):
		data.play_seconds = 0.0
	var result := CLOCK.prepare(path(id),data)
	if result != OK:
		return result
	data.erase("_new_archive")
	return SAVE.install(path(id),data,true)


func copy_slot(src: int, dst: int, overwrite := false) -> Error:
	if src not in IDS or dst not in IDS or src == dst:
		return ERR_INVALID_PARAMETER
	if CLOCK.active_slot() != 0:
		return ERR_BUSY
	var original := _slot(src)
	if original.status != "valid":
		return ERR_FILE_CORRUPT
	if not overwrite and _slot(dst).status != "empty":
		return ERR_ALREADY_IN_USE
	var error := _install(dst, original.data)
	if error == OK:
		_forget(dst)
	return error


func delete_slot(id: int) -> Error:
	if id not in IDS:
		return ERR_INVALID_PARAMETER
	if CLOCK.active_slot() != 0:
		return ERR_BUSY
	var file := path(id)
	var folder := file.get_base_dir()
	if not DISK.safe_dir(folder):
		return ERR_FILE_BAD_PATH
	# No recursive removal. Unknown files, settings and the original legacy
	# save are outside the exact allowlist, even in a user-modified directory.
	for asset in [file + ".corrupt", folder.path_join("preview.webp")]:
		var error := DISK.remove_if_exists(asset)
		if error != OK:
			return error
	var result := DISK.commit(file,PackedByteArray(),PackedByteArray())
	if result == OK:
		_forget(id)
		if migration_state == "full":
			migration_state = "skipped"
	return result


func recover(id: int) -> Error:
	if id not in IDS:
		return ERR_INVALID_PARAMETER
	if CLOCK.active_slot() != 0:
		return ERR_BUSY
	var slot := _slot(id)
	if slot.status != "recoverable":
		return ERR_FILE_CORRUPT
	var file := path(id)
	# Quarantine the unreadable bytes before the confirmed restore. Never
	# rewrite the source backup merely because a player opened the archive.
	if FileAccess.file_exists(file):
		var folder := DirAccess.open(file.get_base_dir())
		if folder == null or folder.is_link(file.get_file()+".corrupt"):
			return ERR_FILE_BAD_PATH
		var copied := DirAccess.copy_absolute(file,file + ".corrupt")
		if copied != OK or FileAccess.get_sha256(file) != FileAccess.get_sha256(file + ".corrupt"):
			return ERR_FILE_CANT_WRITE
	return _install(id,slot.data)


func _migrate() -> Error:
	var index := _metadata()
	if is_same(index.get("legacy_imported"),true):
		migration_state = "done"
		return OK
	if is_same(index.get("legacy_skipped_full"),true):
		migration_state = "full" if slots().all(func(slot): return slot.status != "empty") else "skipped"
		return OK
	if not FileAccess.file_exists(_legacy) and not FileAccess.file_exists(_legacy+".bak"):
		return OK
	var legacy := SAVE.read_save(_legacy)
	if legacy.is_empty():
		migration_state = "invalid"
		return OK
	migration_state = "pending"
	var first_empty := 0
	var imported := 0
	var source := _legacy + (".bak" if legacy.get("recovered",false) else "")
	var fingerprint := FileAccess.get_sha256(source)
	if fingerprint.is_empty():
		return ERR_FILE_CANT_READ
	for slot in slots():
		# The process may have closed after verifying the slot but before
		# publishing archive_index.json. Reuse that slot rather than duplicating it.
		if slot.status in ["valid","recoverable"] and is_same(slot.data.get("legacy_origin"),fingerprint):
			imported = slot.id
			break
		if slot.status == "empty" and first_empty == 0:
			first_empty = slot.id
	if not imported:
		if not first_empty:
			migration_state = "full"
			# A player may delete a slot later to start a new journey. Do not
			# refill it on restart with an unrelated old single-file save.
			index.legacy_skipped_full = true
			return _save_index(index)
		legacy.legacy_origin = fingerprint
		var written := _install(first_empty,legacy)
		if written != OK:
			return written
		imported = first_empty
	var restored := _slot(imported)
	if restored.status not in ["valid","recoverable"] or not is_same(restored.data.get("legacy_origin"),fingerprint):
		return ERR_FILE_CORRUPT
	index.legacy_imported = true
	index.legacy_slot = imported
	var error := _save_index(index)
	if error == OK:
		migration_state = "done"
	return error
