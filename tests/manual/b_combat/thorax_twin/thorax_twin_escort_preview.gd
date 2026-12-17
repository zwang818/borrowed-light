extends "res://scenes/gameplay/thorax_level.gd"
## F6 starts on the real west deck for shorter escort iteration.

const PREVIEW_SPAWN := Vector2(680, 1490)

class ResetInput extends Node:
	func _input(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_P:
			get_parent().reset_playtest()
			get_viewport().set_input_as_handled()


func _ready() -> void:
	transfer_payload = {"state": {"assembled": true, "ammo": 5}}
	await super._ready()
	var shortcut := ResetInput.new()
	shortcut.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(shortcut)
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_title("借光 · 左胸双清扫者护送灰盒")
	reset_playtest()


func reset_playtest() -> void:
	_reset_breaker()
	left_rescue.close_puzzles_for_death()
	_calibrated.clear()
	_locked_reels.clear()
	menus.close_and_resume()
	left_rescue.reset()
	left_rescue.restore_snapshot({"phase": "UNCOVER"})
	_refresh_salvage_points()
	night_encounter.reset_encounter()
	lighting.reset_lighting()
	player.restore_player(map.to_global(PREVIEW_SPAWN), player.max_health, [&"pulse_gun"])
	player.pressure = state.capacity
	$HUD.show()
	_update_ammo(player.pressure)
	_update_camera()
	camera.reset_smoothing()
	_show_notice("左胸护送灰盒　E 交互　P 重置")
