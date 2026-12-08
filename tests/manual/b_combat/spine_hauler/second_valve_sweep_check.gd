extends "second_stride_check.gd"

# These contact fixtures use the original 2.0 world units per atlas pixel.
# Root, player feet, optional transverse shift of the test valve, first hit.
const EXAMPLES := [
	[Vector2(580.833, -78.120), Vector2(709.169, 33.001), 0.0, 25],
	[Vector2(671.282, 33.535), Vector2(681.745, 174.306), 150.0, 25],
	[Vector2(755.701, 26.808), Vector2(675.551, 136.904), 118.0, 27],
	[Vector2(808.281, -24.461), Vector2(648.827, -14.678), 0.0, 25],
	[Vector2(785.516, -45.976), Vector2(645.205, -150.097), -118.0, 25],
	[Vector2(675.607, -32.150), Vector2(665.394, -170.384), -118.0, 25],
	[Vector2(597.532, -54.467), Vector2(676.242, -166.143), -118.0, 28],
	[Vector2(560.601, -3.625), Vector2(716.346, -7.236), 0.0, 25],
]
const RIM_ROOT := Vector2(580.833, 90.88)
const RIM_FEET := Vector2(709.169, 205.001)
const RIM_VALVE_OFFSET := 172.0
const APPROACH_ROOT := Vector2(531.8555, 63.63721)

var skills: SKILL
var fixture: Node2D
var artwork: Node2D
var valve: CollisionPolygon2D
var valve_origin: Vector2
var artwork_origin: Vector2


func run() -> void:
	create_timer(100.0, true, false, true).timeout.connect(func(): quit(1))
	assert(await open_room(true, 1.0))
	stride = room.stride
	skills = room.skills
	fixture = room.get_node("Map/Covers/LowSweepValve")
	artwork = room.valve_art(&"LowSweepValve")
	valve = fixture.get_node("Body/Collision")
	valve_origin = fixture.global_position
	artwork_origin = artwork.global_position
	assert(await standing_hit(0, true))
	assert(await dodge_case())
	assert(await open_rim_case())
	assert(await cover_step_case())
	assert(await second_obstacle_case())
	assert(await interrupted_case())
	if not record_only:
		for heading in range(1, 8):
			assert(await standing_hit(heading))
	assert(await out_of_range_case())
	print("SECOND_VALVE_SWEEP_PASS")
	quit()


func arrange(heading: int, feet := Vector2.INF, boss_origin := Vector2.INF) -> bool:
	room._restart_at(room.Stage.COMBAT)
	var offer: Callable = skills.try_start
	stride.attack_window = Callable()
	assert(await settle_frontal_opening_fixture())
	var example: Array = EXAMPLES[heading]
	var deck_y: Vector2 = room.second.global_transform.y.normalized()
	fixture.global_position = valve_origin + deck_y * float(example[2])
	artwork.global_position = artwork_origin + deck_y * float(example[2])
	await frames(1)
	stride.origin = boss_origin if boss_origin.is_finite() else room.second.to_global(example[0])
	stride.direction = heading
	stride.wanted = heading
	hero.global_position = feet if feet.is_finite() else room.second.to_global(example[1])
	stride._enter_idle()
	stride._replant_visible()
	stride.attack_window = offer
	assert(stride.stance_fits(stride.art.presented_pose, stride.art.global_transform))
	assert(room.combat.body_fits(room.runner.feet.global_position, room.combat.player_radius))
	return true


func fixed_valve_camera() -> void:
	room.set_process(false)
	if not physics_frame.is_connected(room._refresh_hud):
		physics_frame.connect(room._refresh_hud)
	room.camera.position_smoothing_enabled = false
	room.camera.zoom = Vector2.ONE * 1.10
	room.camera.offset = Vector2.ZERO
	room.camera.global_position = room._valve_center(valve).lerp(stride.origin, 0.35)
	room.camera.force_update_scroll()


func await_crossing() -> bool:
	assert(await until(func(): return skills.over_valve, 75))
	assert(skills.active == SKILL.Skill.CLAW and skills.sweep_valve == valve)
	assert(not skills.locked_zone.is_empty())
	return true


func arrange_rim(root_at := RIM_ROOT) -> bool:
	assert(await arrange(0))
	# Let the physics server publish the relocated valve before pursuit reads it.
	room.set_physics_process(false)
	var offset: Vector2 = room.second.global_transform.y.normalized() * RIM_VALVE_OFFSET
	fixture.global_position = valve_origin + offset
	artwork.global_position = artwork_origin + offset
	stride.origin = room.second.to_global(root_at)
	hero.global_position = room.second.to_global(RIM_FEET)
	stride._enter_idle(1.0)
	await frames(2)
	room.set_physics_process(true)
	assert(stride._both_planted() and not stride.held_footing)
	assert(skills.valve_sweep.only_valve(skills.space, stride._head(), room.runner.feet.global_position) == valve)
	return true


func open_rim_case() -> bool:
	assert(await arrange_rim())
	fixed_valve_camera()
	var world: Transform2D = stride.art.global_transform
	var probes := skills.valve_sweep.right_arm(0, 18)
	var before := skills.valve_sweep.right_arm(0, 17)
	var found_high := false
	for i in 3:
		var a := skills.valve_sweep.world_probe(before[i], world)
		var b := skills.valve_sweep.world_probe(probes[i], world)
		var floor_from := Vector2(a.x, a.y)
		var floor_to := Vector2(b.x, b.y)
		var hit := skills.space.wall_sweep(floor_from, floor_to, 2.4 * world.x.length())
		if hit.is_empty():
			continue
		assert(hit.collider_id == room.map.get_node("Boundaries/Perimeter00").get_instance_id())
		assert(skills.space.claw_wall(a, b, 2.4 * world.x.length(), 1.35 * world.x.length(), false, valve).is_empty())
		found_high = true
		print("VALVE_OPEN_RIM F18 tooth height=", lerpf(a.z, b.z, hit.fraction))
		break
	assert(found_high)
	var feet: Vector2 = room.runner.feet.global_position
	var health: int = hero.health
	print("TAKE_BEGIN rim ", Engine.get_process_frames())
	stride.retry_left = 0.30
	assert(await await_crossing())
	assert(await until(func(): return not skills.last_valve_hit.is_empty(), 100))
	assert(hero.health == health - room.combat.claw_damage)
	assert(feet.is_equal_approx(room.runner.feet.global_position))
	assert(stride._hull_fits(stride._section_positions(), false))
	print("VALVE_RIM_HIT ", skills.last_valve_hit)
	await frames(300 - 30)
	print("TAKE_END rim ", Engine.get_process_frames())
	return true


func cover_step_case() -> bool:
	assert(await arrange_rim(APPROACH_ROOT))
	fixed_valve_camera()
	var feet: Vector2 = room.runner.feet.global_position
	var initial: Vector2 = stride.origin
	assert(not skills.valve_sweep.reaches(skills.space, 0, stride.art.global_transform, feet))
	print("TAKE_BEGIN approach ", Engine.get_process_frames())
	stride.retry_left = 0.30
	# The player stays still while the Boss approaches a legal sweep stance.
	assert(await until(func(): return skills.over_valve, 440),
		"No approach sweep from %s: %s travel=%.1f route_pending=%s rejection=%s" % [
			APPROACH_ROOT, stride.debug_line(), stride.origin.distance_to(initial),
			stride.route_pending, skills.last_cover_rejection])
	assert(stride.origin.distance_to(initial) > 32.0)
	assert(await until(func(): return not skills.last_valve_hit.is_empty(), 100))
	assert(feet.is_equal_approx(room.runner.feet.global_position))
	print("VALVE_STEP_HIT travel=", stride.origin.distance_to(initial), " ", skills.last_valve_hit)
	await frames(95)
	print("TAKE_END approach ", Engine.get_process_frames())
	return true


func standing_hit(heading: int, record := false) -> bool:
	assert(await arrange(heading))
	if record or heading in [5, 7]:
		fixed_valve_camera()
	if record:
		print("TAKE_BEGIN hit ", Engine.get_process_frames())
	assert(await await_crossing())
	var expected: int = EXAMPLES[heading][3]
	var pins := skills.art.visible_tips[0].duplicate()
	var before: int = hero.health
	var stance: Vector2 = skills.origin
	var observed := 0
	while skills.over_valve:
		assert(skills.heading == heading and skills.origin.is_equal_approx(stance))
		assert(skills.art.visible_tips[0] == pins)
		if hero.health != before and observed == 0:
			observed = skills.frame
			if record:
				await capture("actual_hit")
		if skills.frame == 21 and (record or heading in [5, 7]):
			await capture("over_lip_" + ART.DIRECTIONS[heading])
		await frames(1)
	assert(observed == expected and skills.last_valve_hit.get("frame", -1) == expected,
		"expected F%d, observed F%d, contact %s, wall %s" % [
			expected, observed, skills.last_valve_hit, skills.last_claw_contact])
	assert(before - hero.health == room.combat.claw_damage)
	assert(skills.last_claw_contact.is_empty() and skills.recoveries == 1)
	assert(stride.direction == heading and stride.origin.is_equal_approx(stance))
	print("VALVE_HIT ", ART.DIRECTIONS[heading], " F", observed, " hp=", hero.health,
		" contact=", skills.last_valve_hit.point, " support_fixed=true")
	if record:
		await frames(24)
		print("TAKE_END hit ", Engine.get_process_frames())
	return true


func dodge_case() -> bool:
	assert(await arrange(0))
	fixed_valve_camera()
	print("TAKE_BEGIN dodge ", Engine.get_process_frames())
	assert(await await_crossing())
	var start: Vector2 = room.runner.feet.global_position
	var world := skills.art.global_transform
	var lateral := skills.axis.orthogonal()
	var exit := Vector2.INF
	for sign_value: float in [1.0, -1.0]:
		for distance: float in [66.0, 83.0]:
			var at := start + lateral * distance * sign_value
			if (room.combat.body_fits(at, room.combat.player_radius) and room.combat.cast_wall(start, at).is_empty()
					and not skills.valve_sweep.reaches(skills.space, 0, world, at)):
				exit = at
				break
		if exit.is_finite():
			break
	assert(exit.is_finite())
	assert(await until(func(): return skills.frame == 12, 55))
	assert(await walk_to(room.second.to_local(exit), 45))
	assert(await until(func(): return skills.counter_kind == &"sweep", 100))
	assert(await until(func(): return skills.counter_remaining == 0.0,
		ceili(SKILL.SWEEP_COUNTER_SECONDS * Engine.physics_ticks_per_second) + 2))
	assert(await until(func(): return skills.recoveries == 1, 130))
	assert(hero.health == hero.max_health and skills.last_valve_hit.is_empty() and skills.last_claw_contact.is_empty())
	await capture("after_side_step")
	await frames(24)
	print("VALVE_DODGE_PASS moved=", start.distance_to(room.runner.feet.global_position))
	print("TAKE_END dodge ", Engine.get_process_frames())
	return true


func out_of_range_case() -> bool:
	assert(await arrange(0))
	var setup := {}
	for heading: int in [7, 0, 3, 4]:
		setup = far_setup(heading)
		if not setup.is_empty():
			break
	assert(not setup.is_empty())
	var heading: int = setup.heading
	var root_at: Vector2 = setup.root
	var far: Vector2 = setup.far
	assert(await arrange(heading, far, root_at))
	fixed_valve_camera()
	print("TAKE_BEGIN far ", Engine.get_process_frames())
	assert(skills.valve_sweep.only_valve(skills.space, stride._head(), far) == valve)
	assert(not skills.valve_sweep.reaches(skills.space, heading, stride.art.global_transform, far))
	# Isolate the locomotion fallback from the other four legal attacks.
	skills.next_time[SKILL.Skill.BREATH] = skills.clock + 4.0
	assert(not skills.try_start(SKILL.Skill.CLAW, true))
	var moved := await until(func(): return stride.origin.distance_to(root_at) >= 16.0, 195)
	assert(moved, "No chase: %s / %s, %s" % [stride.state, stride.turn_history, stride.blocked_turns])
	assert(not skills.over_valve and skills.last_valve_hit.is_empty())
	await frames(9)
	print("TAKE_END far ", Engine.get_process_frames())
	print("VALVE_FAR_PASS moved=", stride.origin.distance_to(root_at))
	return true


func far_setup(heading: int) -> Dictionary:
	var idle := ART.data("idle", heading, 0)
	var scale: float = stride.pixel_scale
	var center: Vector2 = room._valve_center(valve)
	var forward := Vector2.from_angle(heading * TAU / 8.0)
	for rear: float in [185.0, 145.0, 225.0, 110.0]:
		for lateral: float in [0.0, -24.0, 24.0, -40.0, 40.0]:
			var head := center - forward * rear + forward.orthogonal() * lateral
			var at := head - ART.socket(idle.head_ground) * scale
			var world := Transform2D(0.0, Vector2.ONE * scale, 0.0, at)
			if not stride.stance_fits(idle, world):
				continue
			var far := center + head.direction_to(center) * 92.0
			if (not room.combat.body_fits(far, room.combat.player_radius)
					or skills.valve_sweep.only_valve(skills.space, head, far) != valve
					or skills.valve_sweep.reaches(skills.space, heading, world, far)):
				continue
			for phase: int in [0, 16]:
				var start := ART.motion_key("start", heading, stride._phase_suffix(phase))
				var walk := ART.motion_key("walk", heading)
				if (stride._preflight(start, 0, ART.motion_count(start) - 1, at)
						and stride._preflight(walk, phase, 16, at)):
					return {"root": at, "far": far, "heading": heading}
	return {}


func second_obstacle_case() -> bool:
	assert(await arrange(0))
	var head: Vector2 = stride._head()
	var foot: Vector2 = room.runner.feet.global_position
	assert(skills.valve_sweep.only_valve(skills.space, head, foot) == valve)
	var cover := barrier(head.lerp(room._valve_center(valve), 0.39))
	await frames(1)
	assert(skills.valve_sweep.only_valve(skills.space, head, foot) == null)
	assert(not skills.try_start(SKILL.Skill.CLAW, true))
	assert(not skills.over_valve)
	cover.free()
	print("VALVE_SECOND_OBSTACLE_PASS")
	return true


func interrupted_case() -> bool:
	assert(await arrange(0))
	assert(await await_crossing())
	assert(await until(func(): return skills.frame == 12, 55))
	var wrist := skills.valve_sweep.world_probe(skills.valve_sweep.right_arm(0, 21)[8], skills.art.global_transform)
	var obstruction := barrier(Vector2(wrist.x, wrist.y))
	assert(await until(func(): return skills.rebound_from > 0, 55))
	assert(skills.frame < int(skills.last_claw_contact.frame))
	assert(int(skills.last_claw_contact.frame) < skills.VALVE_SWEEP.FIRST_HIT)
	assert(hero.health == hero.max_health)
	var contact: Dictionary = skills.last_claw_contact.duplicate()
	obstruction.free()
	assert(await until(func(): return skills.recoveries == 1, 130))
	assert(skills.last_valve_hit.is_empty() and not skills.over_valve)
	print("VALVE_REBOUND_PASS F", contact.frame, " ", contact.part, " at=", contact.point)
	return true


func barrier(at: Vector2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = at
	body.collision_layer = 1
	body.collision_mask = 0
	var plate := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = 6.0
	plate.shape = shape
	body.add_child(plate)
	room.add_child(body)
	return body
