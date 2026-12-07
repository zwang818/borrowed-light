extends "second_stride_check.gd"

const RIM_EXIT_TICKS := 180
const CONTACT_ATTACK_TICKS := 480


func run() -> void:
	create_timer(85.0, true, false, true).timeout.connect(func(): quit(1))
	assert(await open_room())
	stride = room.stride
	for dy: float in [0.0, -3.0, 3.0]:
		assert(await leaves_rim(dy))
	print("SECOND_RIM_CHASE_PASS")
	quit()


func leaves_rim(dy: float) -> bool:
	room._restart_at(room.Stage.COMBAT)
	stride.attack_window = Callable()
	assert(await settle_frontal_opening_fixture())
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
	var left_rim := false
	for tick in CONTACT_ATTACK_TICKS:
		if tick < RIM_EXIT_TICKS and stride.origin.distance_to(landing) > 18.0:
			left_rim = true
		if tick == RIM_EXIT_TICKS:
			assert(left_rim and (dy < 0.0 or baked), "Boss remained at the rim for three seconds")
		if room.skills.active != SKILL.Skill.NONE:
			assert(room.skills.active in [SKILL.Skill.CLAW, SKILL.Skill.DASH], "Expected a contact attack after leaving the rim")
			print("RIM_ATTACK baked=", baked, " offset=", dy, " tick=", tick, " root_travel=", stride.origin.distance_to(landing))
			assert(dy < 0.0 or baked)
			return left_rim and stride.origin.distance_to(landing) > 18.0 and hero.global_position.is_equal_approx(target)
		if stride.state == stride.State.FLANK:
			baked = baked or stride.flank_step_cell.has("clip")
			assert(stride._hull_fits(stride._section_positions(), true))
			assert(not stride.pins[0].is_empty() or not stride.pins[1].is_empty())
			for side in 2:
				for toe in stride.pins[side].size():
					assert(stride.pins[side][toe].distance_to(stride.art.visible_tips[side][toe]) < 0.1)
		await physics_frame
	return false
