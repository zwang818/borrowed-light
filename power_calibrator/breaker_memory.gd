extends RefCounted
## Only the test hosts use this file. A level can keep the same flag in its own save.

static func unlocked(file: String, breaker: String) -> bool:
	if file.is_empty() or not FileAccess.file_exists(file):
		return false
	var config := ConfigFile.new()
	return config.load(file) == OK and config.get_value("calibrated", breaker, false) == true


static func store(file: String, breaker: String, value: bool) -> void:
	if file.is_empty():
		return
	var config := ConfigFile.new()
	if FileAccess.file_exists(file) and config.load(file) != OK:
		push_warning("Cannot read calibrator progress. The existing file was preserved.")
		return
	config.set_value("calibrated", breaker, value)
	if config.save(file) != OK:
		push_warning("Could not save the breaker calibration. It is still available in this session.")
