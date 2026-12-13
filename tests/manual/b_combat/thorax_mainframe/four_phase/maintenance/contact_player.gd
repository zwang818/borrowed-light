extends "res://scenes/gameplay/thorax_thermal_player.gd"
## A maintenance lock or cleaner can touch the nozzle before the flame begins.
## Only the first collider from the player's unobstructed muzzle trace qualifies.

const PART := preload("../hit_part.gd")
const CLEANER := preload("revealed_cleaner.gd")


func _draw_stream(effective: bool) -> void:
	super._draw_stream(effective)
	if not effective or last_thermal_trace.is_empty():
		return
	var hit = last_thermal_trace.collider
	if hit is PART and hit.part_id == &"gate_focus":
		# Intercept only a live stream's first contact. Persistent burn
		# ticks never unlock the door and cannot pass through the shutter.
		if aim_direction.dot(hit.global_position - global_position) > 0:
			hit.encounter.contact(hit.part_id, 1, last_thermal_trace.endpoint, &"thermal")
		return
	if not (hit is CLEANER or (hit is PART and hit.part_id in [&"relay_left", &"relay_right", &"core"])):
		return
	var origin: Vector2 = last_thermal_trace.origin
	if origin.is_equal_approx(last_thermal_trace.endpoint) and aim_direction.dot(hit.global_position - global_position) > 0:
		_refresh_burn(hit)
