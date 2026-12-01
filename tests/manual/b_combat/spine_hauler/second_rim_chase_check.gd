extends "second_stride_check.gd"


func run() -> void:
	assert(await open_room())
	stride = room.stride
	for dy: float in [0.0, -3.0, 3.0]:
		assert(await leaves_rim(dy))
	print("SECOND_RIM_CHASE_PASS")
	quit()


func leaves_rim(dy: float) -> bool:
	room._restart_at(room.Stage.COMBAT)
	stride.attack_window = Callable()
	assert(await until(func(): return stride.state == stride.State.IDLE, 180))
	var valve: Vector2 = room._valve_center(room.covers[1])
	var landing := valve + Vector2(115, -46 + dy)
	var walk := ART.motion_key("walk", 3)
	stride.direction = 3
	stride.wanted = 3
	stride.origin = landing - ART.motion_delta(walk, 15) * stride.pixel_scale
	hero.global_position = valve + Vector2(-130, -120)
	var target: Vector2 = hero.global_position
	stride._begin_motion(stride.State.WALK, walk, 15)
	stride._replant_visible()
	if dy >= 0.0:
		assert(stride.pins[0].is_empty() and stride.pins[1].size() == 3)
	stride.attack_window = room.skills.try_start
	var baked := false
	for tick in 180:
		if room.skills.active != SKILL.Skill.NONE:
			print("RIM_ATTACK baked=", baked, " offset=", dy, " tick=", tick, " root_travel=", stride.origin.distance_to(landing))
			assert(dy < 0.0 or baked)
			return stride.origin.distance_to(landing) > 18.0 and hero.global_position.is_equal_approx(target)
		if stride.state == stride.State.FLANK:
			baked = baked or stride.flank_step_cell.has("clip")
			assert(stride._hull_fits(stride._section_positions(), true))
			assert(not stride.pins[0].is_empty() or not stride.pins[1].is_empty())
			for side in 2:
				for toe in stride.pins[side].size():
					assert(stride.pins[side][toe].distance_to(stride.art.visible_tips[side][toe]) < 0.1)
		await physics_frame
	return false
