extends "second_stride_check.gd"

const LEFT := Vector2(339, 31)
const RIGHT := Vector2(800, 181)


func run() -> void:
	create_timer(65.0, true, false, true).timeout.connect(func(): quit(1))
	assert(await open_room())
	stride = room.stride
	assert(await start_suction())
	assert(await walk_to(COVER))
	assert(await until(func(): return room.stage == room.Stage.CLIMB, 320))
	hero.global_position = room.second.to_global(LEFT)
	assert(await until(func(): return room.entry_frame == 144, 350))
	for expected in range(144, 171):
		assert(await until(func(): return room.entry_frame == expected, 8))
		assert(room.entry.visible and room.entry.shown_frame == expected)
	assert(await check_original_handoff())
	var original_direction: int = stride.direction
	for place in [RIGHT, COVER]:
		room.second.get_node("CombatRetry").position = place
		key(KEY_R)
		assert(await check_original_handoff())
		assert(stride.direction == original_direction)
	print("ORIGINAL_ENTRY_144_TO_170_AND_RETRY_PASS")
	quit()


func check_original_handoff() -> bool:
	assert(room.stage == room.Stage.COMBAT and room.entry.visible and room.entry.shown_frame == 170)
	var facing: Vector2 = room.boss.parts[-1].global_position.direction_to(room.boss.parts[0].global_position)
	assert(stride.direction == stride._sector(facing) and stride.turn_history.is_empty())
	assert(await until(func(): return stride.state == stride.State.RISE, 4))
	assert(stride.art.visible and not room.entry.visible and stride.shown_clip == "rise")
	return true
