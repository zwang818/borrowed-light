extends RefCounted
## A journal is present only while a verified replacement is being installed.
## Paths come from the caller, never from JSON or the recovery marker. On an
## interrupted swap the next reader restores the previous pair before reading.

const SUFFIXES := ["", ".bak"]


static func safe_dir(path: String) -> bool:
	if not path.begins_with("user://") or path.trim_prefix("user://").is_empty():
		return false
	var parent := "user://"
	for name in path.trim_prefix("user://").split("/"):
		if name in ["", ".", ".."] or name.contains(":") or name.contains("\\"):
			return false
		if DirAccess.dir_exists_absolute(parent):
			var folder := DirAccess.open(parent)
			if folder == null or folder.is_link(name):
				return false
		parent = parent.path_join(name)
	return true


static func _preflight(path: String) -> Error:
	if not safe_dir(path.get_base_dir()):
		return ERR_INVALID_PARAMETER
	var directory := DirAccess.open(path.get_base_dir())
	if directory == null:
		return ERR_FILE_BAD_PATH
	for suffix in ["", ".tmp", ".previous", ".bak", ".bak.tmp", ".bak.previous", ".txn", ".txn.tmp"]:
		var name: String = path.get_file() + suffix
		if directory.is_link(name) or directory.dir_exists(name):
			return ERR_FILE_CANT_WRITE
	return OK


static func remove_if_exists(path: String) -> Error:
	if FileAccess.file_exists(path):
		return DirAccess.remove_absolute(path)
	return OK


static func write_checked(path: String, bytes: PackedByteArray) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_buffer(bytes)
	file.flush()
	var result := file.get_error()
	file.close()
	if result != OK or FileAccess.get_file_as_bytes(path) != bytes:
		return ERR_FILE_CANT_WRITE
	return OK


static func recover_pending(path: String) -> Error:
	var marker := path + ".txn"
	if not FileAccess.file_exists(marker):
		return OK
	var result := _preflight(path)
	if result != OK:
		return result
	var file := FileAccess.open(marker, FileAccess.READ)
	if file == null or file.get_length() != 2:
		return ERR_FILE_CORRUPT
	var mask := file.get_as_text()
	file.close()
	if mask not in ["00", "10", "01", "11"]:
		return ERR_FILE_CORRUPT
	for i in SUFFIXES.size():
		var target := path + String(SUFFIXES[i])
		var previous := target + ".previous"
		var has_old := FileAccess.file_exists(previous)
		if mask[i] == "1" and not has_old:
			if not FileAccess.file_exists(target):
				return ERR_FILE_CORRUPT
			continue # Not yet moved, or already restored before a second interruption.
		result = remove_if_exists(target)
		if result != OK:
			return result
		if mask[i] == "1":
			result = DirAccess.rename_absolute(previous, target)
			if result != OK:
				return result
	return DirAccess.remove_absolute(marker)


static func _swap(path: String, deleting: bool) -> Error:
	var mask := ""
	for suffix: String in SUFFIXES:
		mask += "1" if FileAccess.file_exists(path + suffix) else "0"
	var marker := path + ".txn"
	var result := write_checked(marker + ".tmp", mask.to_utf8_buffer())
	if result == OK:
		result = DirAccess.rename_absolute(marker + ".tmp", marker)
	if result != OK:
		return result
	for suffix: String in SUFFIXES:
		var target := path + suffix
		if FileAccess.file_exists(target):
			result = DirAccess.rename_absolute(target, target + ".previous")
			if result != OK:
				break
		if not deleting:
			result = DirAccess.rename_absolute(target + ".tmp", target)
			if result != OK:
				break
	if result == OK:
		result = DirAccess.remove_absolute(marker)
	if result != OK:
		var rollback := recover_pending(path)
		return rollback if rollback != OK else result
	for suffix: String in SUFFIXES:
		remove_if_exists(path + suffix + ".previous")
	return OK


static func commit(path: String, main: PackedByteArray, backup: PackedByteArray, validate := Callable()) -> Error:
	var result := _preflight(path)
	if result == OK:
		result = recover_pending(path)
	if result != OK:
		return result
	# A stale uncommitted candidate is never promoted without its journal.
	for suffix in [".tmp", ".previous", ".bak.tmp", ".bak.previous", ".txn.tmp"]:
		result = remove_if_exists(path + suffix)
		if result != OK:
			return result
	if main.is_empty():
		return _swap(path, true)
	for suffix: String in SUFFIXES:
		var staged := path + suffix + ".tmp"
		result = write_checked(staged, main if suffix.is_empty() else backup)
		if result != OK:
			return result
		if validate.is_valid() and not validate.call(staged):
			return ERR_FILE_CANT_WRITE
	return _swap(path, false)
