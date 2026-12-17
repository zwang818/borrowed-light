extends "res://scenes/gameplay/thorax_level.gd"
## F6 only. Use the production rescue and real powered marker, without a save path.
const CONSOLE := preload("res://tests/manual/b_combat/thorax_interactions/instruments.gd")
const BREAKER_FOOT := Vector2(2084, 1242)
var selected := 0
var commits := [0, 0, 0]
var instruments


func _ready() -> void:
	transfer_payload = {"state": {"assembled": true, "ammo": 5}}
	await super._ready()
	instruments = CONSOLE.new()
	instruments.host = self
	add_child(instruments)
	calibrator.powered.connect(_count.bind(0))
	left_rescue.puzzle.committed.connect(_count.bind(1))
	left_rescue.sync_puzzle.committed.connect(_count.bind(2))
	restart_trial(0)


func _count(index: int) -> void:
	commits[index] += 1


func restart_trial(kind: int) -> void:
	_reset_breaker()
	left_rescue.close_puzzles_for_death()
	menus.close_and_resume()
	if inventory.visible:
		inventory.dismiss()
	if item_submission.visible:
		item_submission.dismiss()
	if item_acquisition.visible:
		item_acquisition.dismiss()
	selected = kind
	if kind == 0:
		commits.fill(0)
		_calibrated.clear()
		_locked_reels.clear()
	else:
		commits[kind - 1] = 0
	if kind <= 1:
		lighting.reset_lighting()
		night_encounter.reset_encounter()
	var phase_key: String = ["GATE", "GATE", "CALIBRATE", "SYNC"][kind]
	left_rescue.restore_snapshot({"phase": phase_key, "rescue_version": 2})
	_refresh_salvage_points()
	var foot: Vector2 = spawn.global_position if kind == 0 else map.to_global(BREAKER_FOOT)
	if kind == 2:
		foot = left_rescue.get_objective_position() + Vector2.DOWN * 28
	elif kind == 3:
		foot = left_rescue.get_objective_position() + Vector2.DOWN * 32
	player.restore_player(foot, player.max_health, [&"pulse_gun"])
	player.pressure = state.capacity
	player.clear_paralysis()
	player.controls_enabled = true
	player.velocity = Vector2.ZERO
	player.reset_physics_interpolation()
	$HUD.show()
	_update_camera()
	camera.reset_smoothing()
	camera.force_update_scroll()
	arrival_notice_left = 0
	status.hide()
	switch_prompt.hide()
	match kind:
		1:
			var handle: Marker2D = lighting.switch_near(foot)
			_calibrated.erase(lighting.circuit_id(handle))
			_locked_reels.erase(lighting.circuit_id(handle))
			_begin_breaker(handle)
		2, 3:
			left_rescue._interact_with_story()
