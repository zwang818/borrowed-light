extends Node2D
## The authored frame and its root displacement are a single physics commit.

const ART := preload("claw_stride_art.gd")
const SPACE := preload("second_skill_space.gd")
const COVER_PIVOT := preload("second_cover_pivot.gd")
const ESCAPE_ROUTE := preload("claw_escape_route.gd")
const FLANK_STEP := preload("claw_flank_step.gd")
const FOOTING_RECOVERY := preload("claw_footing_recovery.gd")
const BODY_CHAIN := preload("hauler_body_chain.gd")
const STEP := TAU / 8.0
const HEADING_MARGIN := deg_to_rad(7.0)
const WALK_HALF := 16
const PRESSURE_STOP_DISTANCE := 82.0
const PRESSURE_START_DISTANCE := 108.0
const PRESSURE_MOVE_RATE := 1.55
const PRESSURE_TURN_RATE := 1.95
const PRESSURE_PIVOT_RATE := 1.65
const RETRY_ROOT_DRIFT := 8.0
const RETRY_TARGET_DRIFT := 22.0
const ROUTE_BUDGET_USEC := 2700
const OPENING_TURN_BUDGET_USEC := 6500
const RESPONSE_LIMIT := 0.25
const VISIBLE_RESPONSE_PX := 0.4
const ROUTE_FOOTING_TOLERANCE_PX := 0.35
const OPENING_FACE_ERROR := STEP * 0.5
const OPENING_PLAYER_GAP := 1.0
const SAME_COVER_DRIFT := 88.0
const RIM_STEP_BAND := 100.0
const BODY_SECTIONS := ["head", "front", "front", "cargo", "rear", "rear", "tail"]

signal turn_blocked(detail: Dictionary)
signal footing_blocked(detail: Dictionary)
signal first_visible_reply(ticks: int, seconds: float, motion: String)
signal reply_budget_missed(ticks: int, seconds: float)
signal opening_finished
signal opening_stage_changed(next: OpeningStage)

enum State { OFF, LANDING, RISE, IDLE, START, WALK, TURN, STOP, HOLD, ACTION, PIVOT, RETREAT, FLANK, FLANK_PLAN, SHUFFLE }
enum OpeningStage { INACTIVE, RISE, TURN, YIELD, RESTORE, READY }

var room
var art := ART.new()
var terrain := SPACE.new()
var cover_pivot := COVER_PIVOT.new()
var escape_planner := ESCAPE_ROUTE.new()
var flank_step := FLANK_STEP.new()
var footing_recovery := FOOTING_RECOVERY.new()
var body_chain := BODY_CHAIN.new()
var retreat_cells: Array[Dictionary] = []
var retreat_from := {}
var turn_reseat := false
var escape_moves: Array[Dictionary] = []
var escape_target := Vector2.INF
var route_job := 0
var route_pending := false
var route_turn_setup := false
var route_response_job := -1
var rise_response := {}
var route_resume := Callable()
var route_results := {}
var route_target := Vector2.INF
var turn_request := {}
var failed_escape := {}
var turn_approach_attempts := {}
var failed_cover_route := {}
var tried_cover_flanks: Array[Vector4i] = []
var flank_cover: CollisionPolygon2D
var flank_target := Vector2.INF
var pressure_cover: CollisionPolygon2D
var pressure_target := Vector2.INF
var pressure_axis := Vector2.ZERO
var flank_step_plan := {}
var prepared_flank := {}
var flank_search_id := 0
var flank_request := {}
var flank_step_cell := {}
var flank_step_history: Array[Dictionary] = []
var failed_flank_step := {}
var failed_flank_side := -1
var held_footing := false
var dash_departure_pending := false
var skill_entry_footing := {}
var state := State.OFF
var origin := Vector2.ZERO
var angle := 0.0
var tip_radius := 3.0
var palm_radius := 5.0
var pixel_scale := 1.0
var direction := 0
var wanted := 0
var frame := 0
var age := 0.0
var clip := "rise"
var pins: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]
var transfer := {}
var trail: Array[Dictionary] = []
var recovering := false
var stopped_for_route := false
var blocked_target := Vector2.INF
var retry_left := 0.0
var cycle_count := 0
var half_count := 0
var turns := 0
var previous_heading := -1
var stop_count := 0
var blocked_count := 0
var turn_side := 0
var turn_destination := 0
var backtrack_from := Vector2.INF
var backtrack_target := Vector2.INF
var turn_history: Array[String] = []
var debug := false
var shown_direction := 0
var shown_frame := 0
var shown_clip := ""
var started_at := -1
var attack_window: Callable
var pursue_player := true
var approach_gain := 0.0
var next_pending_attack := 0.0
var blocked_turns: Array[Dictionary] = []
var pending_heading := -1
var response_started_tick := -1
var response_motion_tick := -1
var response_late := false
var response_footing := {}
var response_head := Vector2.ZERO
var opening_active := false
var opening_stage := OpeningStage.INACTIVE
var opening_epoch := 0
var opening_started_tick := -1
var opening_finished_tick := -1
var opening_turns := {}
var opening_preflight_started := false
var opening_turn_segment := ""
var opening_first_motion_tick := -1
var opening_yield_target := Vector2.INF
var opening_yield_anchors := PackedVector2Array()
var opening_turn_from := -1
var opening_turn_target := Vector2.INF


func _ready() -> void:
	z_index = 12
	add_child(art)
	art.z_as_relative = false
	cover_pivot.stride = self
	add_child(cover_pivot)
	escape_planner.stride = self
	flank_step.stride = self
	footing_recovery.stride = self


func reset() -> void:
	_clear_route_queries()
	_clear_response()
	_reset_opening()
	approach_gain = 0.0
	next_pending_attack = 0.0
	cover_pivot.reset()
	state = State.OFF
	clip = "rise"
	frame = 0
	age = 0.0
	direction = 0
	wanted = 0
	angle = 0.0
	retry_left = 0.0
	recovering = false
	stopped_for_route = false
	blocked_target = Vector2.INF
	cycle_count = 0
	half_count = 0
	turns = 0
	previous_heading = -1
	stop_count = 0
	blocked_count = 0
	turn_side = 0
	previous_heading = -1
	turn_destination = 0
	backtrack_from = Vector2.INF
	backtrack_target = Vector2.INF
	turn_history.clear()
	blocked_turns.clear()
	transfer.clear()
	trail.clear()
	escape_moves.clear()
	failed_escape.clear()
	turn_approach_attempts.clear()
	rise_response.clear()
	failed_cover_route.clear()
	tried_cover_flanks.clear()
	flank_cover = null
	flank_target = Vector2.INF
	pressure_cover = null
	pressure_target = Vector2.INF
	pressure_axis = Vector2.ZERO
	flank_step_plan.clear()
	prepared_flank = {}
	flank_search_id += 1
	flank_request.clear()
	flank_step_history.clear()
	failed_flank_step.clear()
	failed_flank_side = -1
	footing_recovery.clear()
	retreat_cells.clear()
	turn_reseat = false
	retreat_from.clear()
	held_footing = false
	dash_departure_pending = false
	skill_entry_footing.clear()
	for hand in pins:
		hand.clear()
	art.hide()
	queue_redraw()


func begin(owner_room) -> void:
	reset()
	room = owner_room
	terrain.room = room
	started_at = Engine.get_physics_frames()
	pixel_scale = room.entry.global_scale.x
	tip_radius = 3.0 * room.boss_size_ratio
	palm_radius = 5.0 * room.boss_size_ratio
	var body_axis: Vector2 = room.boss.parts[-1].global_position.direction_to(room.boss.parts[0].global_position)
	direction = _sector(body_axis)
	wanted = direction
	var neck := ART.ground_sections("rise", direction, 0)[1]
	origin = _rise_origin(room.boss.parts[1].global_position - neck * pixel_scale)
	state = State.LANDING
	if not room.preview_movement_only and not room.preview_legacy_combat:
		opening_active = true
		opening_started_tick = started_at
		_set_opening_stage(OpeningStage.RISE)
		for part in room.boss.parts:
			part.set_player_passable(true)


func _rise_origin(at: Vector2) -> Vector2:
	var deck: Transform2D = room.second.global_transform
	for across: float in [0.0, 14.0, -14.0, 28.0, -28.0, 46.0, -46.0, 68.0, -68.0]:
		for along: float in [0.0, -18.0, 18.0, -36.0, 36.0]:
			var candidate := at + deck.basis_xform(Vector2(along, across))
			var base := _world(candidate, 0.0)
			if _hull_fits(_hull("rise", direction, 0, base), false) and _hull_fits(_hull("idle", direction, 0, base), false):
				var idle := ART.data("idle", direction, 0)
				if _feet_fit(base * ART.tips(idle, 0), candidate) and _feet_fit(base * ART.tips(idle, 1), candidate):
					return candidate
	return at


func advance(dt: float, pursue := true) -> void:
	if Engine.get_physics_frames() == started_at or state in [State.OFF, State.ACTION]:
		return
	if state == State.LANDING:
		room.entry.hide()
		art.show()
		state = State.RISE
		_present()
		if opening_active:
			_prepare_opening_turns()
		return
	var target := _combat_target(pursue)
	pursue_player = pursue if room.preview_movement_only else target.is_finite()
	if state != State.RISE and not room.preview_movement_only:
		_observe_target(target)
		_poll_route_requests(target)
	if pursue_player and (room.preview_movement_only or (
			state in [State.IDLE, State.HOLD, State.WALK, State.START, State.STOP]
			and not recovering and _both_planted())):
		_update_wanted()
	if route_pending:
		# A planted boss can acquire an attack while a detour is still being
		# checked. Taking the skill cancels that query through take_for_skill().
		next_pending_attack -= dt
		if pursue_player and attack_window == room.skills.try_start and next_pending_attack <= 0.0:
			next_pending_attack = 0.12
			if _offer_melee() or (not route_turn_setup and _offer_attack()):
				return
		_measure_response()
		return
	if route_resume.is_valid():
		var resume := route_resume
		route_resume = Callable()
		resume.call()
		_measure_response()
		return
	if pursue_player and state not in [State.RISE, State.PIVOT] and not room.preview_movement_only and not opening_active:
		cover_pivot.observe(dt)
		_watch_cover()
	elif not pursue_player:
		cover_pivot.clear_cover()
	match state:
		State.RISE:
			age += dt
			frame = mini(27, floori(age * 20.0 + 0.0001))
			_present()
			if age >= 0.75 and rise_response.is_empty() and pursue_player and not room.preview_movement_only:
				_prepare_rise_response()
			if age >= 28.0 / 20.0:
				_enter_idle()
				if pursue_player and not room.preview_movement_only and _both_planted():
					_observe_target(target)
					_update_wanted()
				if opening_active:
					_set_opening_stage(OpeningStage.TURN)
					_tick_opening(target)
		State.IDLE:
			if opening_active:
				_tick_opening(target)
			else:
				_tick_idle(dt)
		State.HOLD:
			if opening_active and not recovering:
				_tick_opening(target)
			else:
				_tick_hold(dt)
		State.RETREAT:
			_tick_footing_retreat(dt)
		State.FLANK:
			var setting_up: bool = opening_active or flank_step_plan.get("plans_turn", false) or flank_step_plan.has("turn_setup")
			var speed := PRESSURE_TURN_RATE if setting_up else 1.0
			_tick_flank_step(dt * speed)
		State.FLANK_PLAN:
			next_pending_attack -= dt
			if pursue_player and next_pending_attack <= 0.0:
				next_pending_attack = 0.10
				_offer_melee()
		_:
			_tick_motion(dt * _motion_rate())
	_measure_response()
	if debug:
		queue_redraw()


func _reset_opening() -> void:
	opening_epoch += 1
	if opening_active and is_instance_valid(room) and is_instance_valid(room.boss):
		for part in room.boss.parts:
			part.set_player_passable(false)
	opening_active = false
	opening_stage = OpeningStage.INACTIVE
	opening_started_tick = -1
	opening_finished_tick = -1
	opening_turns.clear()
	opening_preflight_started = false
	opening_turn_segment = ""
	opening_first_motion_tick = -1
	opening_yield_target = Vector2.INF
	opening_yield_anchors.clear()
	opening_turn_from = -1
	opening_turn_target = Vector2.INF


func _set_opening_stage(next: OpeningStage) -> void:
	if opening_stage != next:
		opening_stage = next
		opening_stage_changed.emit(next)


func _prepare_opening_turns() -> void:
	if opening_preflight_started:
		return
	opening_preflight_started = true
	var epoch := opening_epoch
	var root := origin
	var from := direction
	var pose := ART.data("idle", from, 0)
	var world := _world(root, 0.0)
	var layout := footing_recovery.obstacle_layout()
	var clock := [Time.get_ticks_usec() + ROUTE_BUDGET_USEC]
	var tree := get_tree()
	var budget := func() -> bool:
		if Time.get_ticks_usec() >= int(clock[0]):
			await tree.physics_frame
			clock[0] = Time.get_ticks_usec() + ROUTE_BUDGET_USEC
		return (opening_active and opening_epoch == epoch and origin == root
			and direction == from and state in [State.RISE, State.IDLE, State.HOLD])
	var head := world * ART.socket(pose.head_ground)
	var feet: Vector2 = room.runner.feet.global_position
	var preferred := 1 if Vector2.from_angle(from * STEP).angle_to(feet - head) >= 0.0 else -1
	for side in [preferred, -preferred]:
		var target := posmod(from + side, 8)
		if not await budget.call():
			return
		var plan := await _plan_footed_turn(budget, {"pose": pose, "world": world}, root, from, target, false)
		if not plan.is_empty() and await budget.call() and footing_recovery.obstacle_layout() == layout:
			opening_turns[target] = {"root": root, "from": from, "layout": layout, "plan": plan}


func _take_opening_turn() -> bool:
	var remaining := _heading_distance(direction, wanted)
	var layout := footing_recovery.obstacle_layout()
	for step in [1, -1]:
		var towards := posmod(direction + step, 8)
		if _heading_distance(towards, wanted) >= remaining or not opening_turns.has(towards):
			continue
		var cached: Dictionary = opening_turns[towards]
		if cached.from != direction or cached.root.distance_to(origin) > pixel_scale * ROUTE_FOOTING_TOLERANCE_PX or cached.layout != layout:
			continue
		var plan: Dictionary = cached.plan.duplicate()
		plan.wanted = wanted
		if _start_turn_setup(plan):
			opening_turns.clear()
			return true
	return false


func _plan_adjacent_turn(budget: Callable, footing: Dictionary, root: Vector2, from: int, goal: int,
		remember: bool) -> Dictionary:
	var remaining := _heading_distance(from, goal)
	var preferred := 1 if posmod(goal - from, 8) <= 4 else -1
	for side in [preferred, -preferred]:
		var adjacent := posmod(from + side, 8)
		if _heading_distance(adjacent, goal) >= remaining:
			continue
		var plan := await _plan_footed_turn(budget, footing, root, from, adjacent, remember)
		if not plan.is_empty():
			plan.wanted = goal
			return plan
	return {}


func _plan_turn_from_support(budget: Callable, footing: Dictionary, root: Vector2, from: int, goal: int,
		remember := true) -> Dictionary:
	if opening_active:
		return await _plan_adjacent_turn(budget, footing, root, from, goal, remember)
	return await _plan_footed_turn(budget, footing, root, from, goal, remember)


func _desired_heading(aim: Vector2, fallback: int) -> int:
	return _sector(aim) if opening_active else _wanted_from(aim, fallback)


func _facing_opening_target(target: Vector2) -> bool:
	var aim := target - _head()
	return aim.length_squared() >= 1.0 and absf(Vector2.from_angle(direction * STEP).angle_to(aim)) <= OPENING_FACE_ERROR


func _tick_opening(target: Vector2) -> void:
	if not target.is_finite() or opening_stage == OpeningStage.RESTORE:
		return
	if not _safe_support():
		_set_opening_stage(OpeningStage.YIELD)
		if not _start_flank_step(true):
			_begin_footing_retreat()
		return
	_update_wanted()
	if _opening_player_clearance(target, _section_positions()) <= 0.0:
		_set_opening_stage(OpeningStage.YIELD)
		if _start_opening_yield(target, true):
			return
	if _facing_opening_target(target):
		if _opening_can_restore(target):
			_set_opening_stage(OpeningStage.RESTORE)
			_commit_opening_restore.call_deferred(opening_epoch)
		else:
			_set_opening_stage(OpeningStage.YIELD)
			if not _start_opening_yield(target, false):
				_begin_footing_retreat()
		return
	if _reverses_opening_turn(target):
		_set_opening_stage(OpeningStage.YIELD)
		if not (_start_opening_yield(target, false, true) or _start_opening_yield(target, false)):
			_begin_footing_retreat()
		return
	if _take_opening_turn() or _try_footed_turn():
		return
	_set_opening_stage(OpeningStage.YIELD)
	if not _start_opening_yield(target, false):
		_begin_footing_retreat()


func _reverses_opening_turn(target: Vector2) -> bool:
	return (opening_active and wanted == opening_turn_from and direction != opening_turn_from
		and opening_turn_target.distance_to(target) <= RETRY_TARGET_DRIFT)


func _opening_player_clearance(target: Vector2, sections: PackedVector2Array) -> float:
	var radius: float = room.combat.player_radius + maxf(room.hero.safe_margin, OPENING_PLAYER_GAP)
	var clearance := INF
	for i in sections.size():
		var part = room.boss.parts[i]
		clearance = minf(clearance, target.distance_to(sections[i]) - part.radius - radius)
		if i > 0:
			var contact := Geometry2D.get_closest_point_to_segment(target, sections[i - 1], sections[i])
			clearance = minf(clearance, target.distance_to(contact) - _bridge_width(part) * 0.5 - radius)
	return clearance


func _bridge_width(part) -> float:
	return minf(20.0 * room.boss_size_ratio, part.radius * 0.8)


func _opening_can_restore(target: Vector2) -> bool:
	var sections := _section_positions()
	if _opening_player_clearance(target, sections) <= 0.0:
		return false
	for i in sections.size():
		var part = room.boss.parts[i]
		if not part.solid or not room.combat.body_fits(sections[i], part.radius):
			return false
		if i > 0:
			var radius := _bridge_width(part) * 0.5
			var from := sections[i - 1]
			var to := sections[i]
			if not part.bridge_active or part.bridge.disabled or not terrain.wall_sweep(from, to, radius).is_empty():
				return false
			var samples := maxi(1, ceili(from.distance_to(to) / radius))
			for j in range(1, samples):
				if not room.combat.body_fits(from.lerp(to, float(j) / samples), radius):
					return false
	return true


func _commit_opening_restore(epoch: int) -> void:
	if not opening_active or opening_stage != OpeningStage.RESTORE or opening_epoch != epoch:
		return
	var target := _combat_target()
	# Recheck after the runner's physics turn, before the shapes go live.
	if (not target.is_finite() or not _safe_support() or not _facing_opening_target(target)
			or not _opening_can_restore(target)):
		_set_opening_stage(OpeningStage.YIELD)
		return
	_clear_route_queries()
	escape_moves.clear()
	for part in room.boss.parts:
		part.set_player_passable(false, true)
	opening_turns.clear()
	opening_active = false
	opening_finished_tick = Engine.get_physics_frames()
	_set_opening_stage(OpeningStage.READY)
	opening_finished.emit()


func _start_opening_yield(target: Vector2, clear_player: bool, align_facing := false) -> bool:
	var footing := art.footing_snapshot()
	if footing.material != null:
		return false
	if opening_yield_target.distance_to(target) > RETRY_TARGET_DRIFT:
		opening_yield_target = target
		opening_yield_anchors.clear()
	var request: Variant = _route_query(["opening_yield", origin, direction, _sector(target - origin),
		footing.pose.left.tips, footing.pose.right.tips, footing_recovery.obstacle_layout(), clear_player, align_facing],
		_plan_opening_yield.bind(footing, origin, target, clear_player, align_facing), true)
	if request == null:
		return route_pending
	if request.is_empty():
		return false
	var from := origin
	if not _start_turn_setup({"reposition": request}):
		return false
	opening_yield_anchors.append(from)
	if opening_yield_anchors.size() > 12:
		opening_yield_anchors.remove_at(0)
	return true


func _plan_opening_yield(budget: Callable, footing: Dictionary, root: Vector2, target: Vector2,
		clear_player: bool, align_facing: bool) -> Dictionary:
	var local: Vector2 = room.second.to_local(root)
	var deck: Transform2D = room.second.global_transform
	var inward := deck.y.normalized() * (-1.0 if local.y >= 0.0 else 1.0)
	var back := -Vector2.from_angle(direction * STEP)
	var axes: Array[Vector2] = [inward, back, (inward + back).normalized(), deck.x.normalized(), -deck.x.normalized(), -inward]
	var shape := ART.sections_from_pose(footing.pose)
	var initial := _opening_player_clearance(target, footing.world * shape)
	var head := _head()
	var forward := Vector2.from_angle(direction * STEP)
	var initial_error := absf(forward.angle_to(target - head))
	var moves: Array[Dictionary] = []
	for axis in axes:
		if axis.is_zero_approx():
			continue
		for travel: float in [14.0, 23.0]:
			var end := root + axis * travel
			if _opening_yield_seen(end):
				continue
			var gap := _opening_player_clearance(target, _world(end, 0.0) * shape)
			if align_facing:
				var error := absf(forward.angle_to(target - head - (end - root)))
				if error < initial_error - deg_to_rad(0.8) and gap > 0.0:
					moves.append({"at": end, "gain": initial_error - error})
			elif not clear_player or gap > initial + 0.25:
				moves.append({"at": end, "gain": gap - initial + 0.01 * axis.dot(inward)})
	if clear_player or align_facing:
		moves.sort_custom(func(a, b): return a.gain > b.gain)
	var valid := func() -> bool: return opening_active and origin == root and pursue_player
	var step_budget := {"until": Time.get_ticks_usec() + ROUTE_BUDGET_USEC, "valid": valid}
	for move in moves:
		if not await budget.call():
			return {}
		var route := await _turn_step_path(footing.pose, root, [move.at], step_budget, false, 1, 0.33)
		if not route.is_empty():
			return route
	return {}


func _opening_yield_seen(at: Vector2) -> bool:
	for previous in opening_yield_anchors:
		if at.distance_to(previous) < 10.0:
			return true
	return false


func _combat_target(pursue := true) -> Vector2:
	if (not pursue or not is_instance_valid(room) or room.stage != room.Stage.COMBAT
			or not is_instance_valid(room.hero) or room.hero.is_dead):
		return Vector2.INF
	var target: Vector2 = room.runner.feet.global_position
	return target if room.combat._inside(target) else Vector2.INF


func _clear_response() -> void:
	pending_heading = -1
	response_started_tick = -1
	response_motion_tick = -1
	response_late = false
	response_footing.clear()


func _visible_footing() -> Dictionary:
	return {"at": origin, "left": art.visible_tips[0].duplicate(), "right": art.visible_tips[1].duplicate()}


func _same_visible_footing(footing: Dictionary, threshold_px: float) -> bool:
	var tolerance := pixel_scale * threshold_px
	if footing.is_empty() or origin.distance_to(footing.at) > tolerance:
		return false
	for side in 2:
		var tips: PackedVector2Array = footing[ART.SIDES[side]]
		if tips.size() != art.visible_tips[side].size():
			return false
		for toe in tips.size():
			if tips[toe].distance_to(art.visible_tips[side][toe]) > tolerance:
				return false
	return true


func _observe_target(target: Vector2) -> void:
	if not target.is_finite():
		_clear_response()
		return
	if response_started_tick < 0:
		if state in [State.IDLE, State.HOLD]:
			retry_left = 0.0
		response_started_tick = Engine.get_physics_frames()
		response_footing = _visible_footing()
		response_head = _head()
		pending_heading = direction
	var aim := target - _head()
	if aim.length_squared() >= 1.0:
		var next_heading := _wanted_from(aim, pending_heading)
		if next_heading != pending_heading and state in [State.IDLE, State.HOLD]:
			retry_left = 0.0
		pending_heading = next_heading
	# Active clips retain the chosen heading until the next support boundary.


func _measure_response() -> void:
	if response_started_tick < 0 or response_motion_tick >= 0:
		return
	var elapsed_ticks := Engine.get_physics_frames() - response_started_tick
	var elapsed := float(elapsed_ticks) / Engine.physics_ticks_per_second
	if state in [State.START, State.WALK, State.SHUFFLE, State.TURN, State.FLANK, State.PIVOT, State.RETREAT]:
		if not _same_visible_footing(response_footing, VISIBLE_RESPONSE_PX) or _head().distance_to(response_head) > pixel_scale * VISIBLE_RESPONSE_PX:
			response_motion_tick = Engine.get_physics_frames()
			if opening_active and opening_first_motion_tick < 0:
				opening_first_motion_tick = response_motion_tick
			first_visible_reply.emit(elapsed_ticks, elapsed, "FLANK" if state == State.FLANK else clip)
	if not response_late and elapsed >= RESPONSE_LIMIT and (response_motion_tick < 0 or elapsed > RESPONSE_LIMIT):
		response_late = true
		reply_budget_missed.emit(elapsed_ticks, elapsed)


func _route_snapshot(id: int, target: Vector2, layout: Array) -> Dictionary:
	var head := _head()
	var aim := target - head
	var desired := _wanted_from(aim, wanted) if aim.length_squared() >= 1.0 else wanted
	return {"id": id, "target": target, "head": head, "desired": desired,
		"direction": direction, "footing": _visible_footing(), "layout": layout}


func _route_snapshot_valid(request: Dictionary, target: Vector2, check_start: bool, drift := RETRY_TARGET_DRIFT) -> bool:
	if request.is_empty() or not target.is_finite() or target.distance_to(request.target) > drift:
		return false
	if footing_recovery.obstacle_layout() != request.layout:
		return false
	if not check_start:
		return true
	var aim := target - Vector2(request.head)
	return (direction == request.direction and (aim.length_squared() < 1.0 or _wanted_from(aim, request.desired) == request.desired)
		and _same_visible_footing(request.footing, ROUTE_FOOTING_TOLERANCE_PX))


func _poll_route_requests(target: Vector2) -> void:
	if route_pending and route_turn_setup and turn_request.get("id", -1) == route_job:
		if not _route_snapshot_valid(turn_request, target, true):
			_clear_route_queries()
	if state == State.FLANK_PLAN and flank_request.get("id", -1) == flank_search_id:
		if not _route_snapshot_valid(flank_request, target, true):
			_cancel_unstarted_flank()
	elif state == State.FLANK and not _active_flank_is_current(target):
		flank_step_plan.replan_at_support = true
		flank_step_plan.erase("turn_setup")
		# An accepted step keeps its checked support until the current swing lands.
		if not flank_step_plan.get("rollback", false) and _safe_support():
			_finish_flank_step()


func _active_flank_is_current(target: Vector2) -> bool:
	if flank_step_plan.get("replan_at_support", false):
		return false
	var drift := RETRY_TARGET_DRIFT if flank_step_plan.get("chase", false) else 44.0
	if (flank_step_plan.get("plans_turn", false) or flank_step_plan.has("turn_setup")) and not flank_request.is_empty() and target.is_finite():
		# The cleared path leads around an obstacle. A player walking farther on
		# the same side does not invalidate its footsteps. Recheck the turn at F12.
		var head := _head()
		var initial := Vector2(flank_request.target) - head
		var current := target - head
		# The quantized E/NE border can be crossed by a small lateral move.
		# Compare the underlying bearings rather than their atlas sectors.
		if not initial.is_zero_approx() and not current.is_zero_approx() and absf(initial.angle_to(current)) <= STEP:
			drift = INF
	return _route_snapshot_valid(flank_request, target, false, drift)


func _cancel_unstarted_flank() -> void:
	flank_search_id += 1
	flank_request.clear()
	_clear_route_queries()
	_enter_idle(0.0, art.footing_snapshot())


func _safe_support() -> bool:
	if not _both_planted() or art.presented_pose.is_empty():
		return false
	for side in 2:
		if art.visible_tips[side].size() != 3:
			return false
		for toe in 3:
			if pins[side][toe].distance_to(art.visible_tips[side][toe]) > pixel_scale:
				return false
	return stance_fits(art.presented_pose, art.global_transform)


func _motion_rate() -> float:
	if not pursue_player or room.preview_movement_only:
		return 1.0
	match state:
		State.TURN:
			return 1.0 if clip.begins_with("compact/") else PRESSURE_TURN_RATE
		State.SHUFFLE:
			return 1.0
		State.PIVOT:
			return PRESSURE_PIVOT_RATE
	return PRESSURE_MOVE_RATE


func _update_wanted() -> void:
	var target: Vector2 = room.runner.feet.global_position
	if stopped_for_route and target.distance_squared_to(blocked_target) > 42.0 * 42.0:
		stopped_for_route = false
		previous_heading = -1
	if backtrack_from.is_finite() and target.distance_squared_to(backtrack_target) > 32.0 * 32.0:
		backtrack_from = Vector2.INF
	var offset := target - _head()
	if offset.length_squared() < 1.0:
		return
	if opening_active:
		wanted = _sector(offset)
		return
	var queued := pending_heading if pending_heading >= 0 and _both_planted() and not room.preview_movement_only else wanted
	wanted = _wanted_from(offset, queued)


func _wanted_from(offset: Vector2, current: int) -> int:
	var error := Vector2.from_angle(current * STEP).angle_to(offset)
	return _sector(offset) if absf(error) > STEP * 0.5 + HEADING_MARGIN else current


func _player_needs_turn() -> bool:
	var offset: Vector2 = room.runner.feet.global_position - _head()
	var tolerance := OPENING_FACE_ERROR if opening_active else STEP * 0.5 + HEADING_MARGIN
	return wanted != direction and absf(Vector2.from_angle(direction * STEP).angle_to(offset)) > tolerance


func _tick_idle(dt: float) -> void:
	retry_left -= dt
	if pursue_player and retry_left <= 0.0:
		if held_footing:
			if _resume_footing():
				return
			retry_left = 0.25
			return
		if _offer_landed_attack():
			return
		if _try_footed_turn():
			return
		if _start_flank_step():
			return
		if dash_departure_pending:
			if _start_dash_departure() or _start_from_idle():
				dash_departure_pending = false
				return
			if _begin_footing_retreat():
				dash_departure_pending = false
				return
			retry_left = 0.25
			return
		if not room.preview_movement_only and _start_direct_chase():
			return
		# At a fresh stretch of cover the current stance may already have a
		# ranged opening. Don't search dozens of routes before taking it.
		if (not room.preview_movement_only and not _player_needs_turn() and not cover_pivot.ready_to_try()
				and not has_cover_flank(room.runner.feet.global_position) and _offer_attack()):
			return
		if not room.preview_movement_only and _start_cover_flank():
			return
		if cover_pivot.ready_to_try():
			var entry := ART.motion_key("start", direction, "_01")
			if _preflight(entry, 0, ART.motion_count(entry) - 1, origin) and not cover_pivot.pick().is_empty():
				_begin_motion(State.START, entry, 0, {"phase": 0})
				return
		if _turn_after_step() and _start_from_idle():
			return
		if _offer_attack():
			return
		if _start_flank_step(true):
			return
		var start_distance: float = room.crawl_start_distance if room.preview_movement_only else PRESSURE_START_DISTANCE
		if (not room.preview_movement_only or _player_needs_turn() or _player_distance() >= start_distance) and _start_from_idle():
			return
		retry_left = 0.18 if room.preview_movement_only else 0.10
	if not held_footing:
		age += dt
		var next := posmod(floori(age * 20.0 + 0.0001), 32)
		if next != frame and (room.preview_movement_only or _idle_fits(next)):
			frame = next
			_present()


func _enter_idle(settle := 0.0, current := {}) -> void:
	var usable: bool = room.preview_movement_only or _idle_fits(0)
	if usable and not room.preview_movement_only and not current.is_empty():
		usable = _idle_joins(current)
	state = State.IDLE
	clip = "idle"
	frame = 0
	age = 0.0
	retry_left = settle
	recovering = false
	trail.clear()
	transfer.clear()
	held_footing = not usable
	if held_footing:
		# Keep the displayed support when the idle cell would plant a
		# toe or palm inside a valve. Afterwards join a legal gait phase.
		if not current.is_empty():
			art.restore_footing(current)
		sync_ground_shells(art.global_transform * ART.sections_from_pose(art.presented_pose))
		_replant_visible()
		return
	_present()
	_replant_visible()


func _idle_joins(current: Dictionary) -> bool:
	var from: Transform2D = current.world
	var world := _world(origin, 0.0)
	if not from.origin.is_equal_approx(origin):
		return false
	var idle := ART.data("idle", direction, 0)
	if not stance_fits(current.pose, from):
		return false
	for side in 2:
		var planted := from * ART.tips(current.pose, side)
		var next := world * ART.tips(idle, side)
		for toe in 3:
			if planted[toe].distance_to(next[toe]) > pixel_scale:
				return false
	return terrain.first_body_wall(from * ART.sections_from_pose(current.pose),
		world * ART.sections_from_pose(idle)).is_empty()


func _idle_fits(index: int) -> bool:
	return stance_fits(ART.data("idle", direction, index), _world(origin, 0.0))


func stance_fits(pose: Dictionary, world: Transform2D) -> bool:
	return (_hull_fits(world * ART.sections_from_pose(pose), true)
		and _feet_fit(world * ART.tips(pose, 0), world.origin)
		and _feet_fit(world * ART.tips(pose, 1), world.origin))


func dash_departure(at: Vector2, heading: int) -> Dictionary:
	var target: Vector2 = room.runner.feet.global_position
	var face := _sector(at.direction_to(target))
	var side := posmod(face - heading, 8)
	var toward := "right" if side <= 4 else "left"
	var away := "left" if toward == "right" else "right"
	var options := ["forward", toward, away, "back"] if side == 0 else [toward, "forward", away, "back"]
	for phase: int in [0, WALK_HALF]:
		var start := ART.motion_key("start", heading, _phase_suffix(phase))
		if not _preflight(start, 0, ART.motion_count(start) - 1, at):
			continue
		var end := at + ART.socket(ART.motion_pose(start, ART.motion_count(start) - 1).root_offset) * pixel_scale
		for move: String in options:
			var candidate := escape_planner.next_move(end, heading, phase, move)
			if not candidate.is_empty() and _has_room_to_stop(candidate.dir, candidate.phase, candidate.at):
				return {"start": start, "move": move, "phase": phase, "dir": heading}
	return {}


func _start_dash_departure() -> bool:
	if footing_recovery.attempted("dash_departure"):
		return false
	var plan := dash_departure(origin, direction)
	if plan.is_empty():
		footing_recovery.failed("dash_departure", -1)
		return false
	dash_departure_pending = false
	escape_target = room.runner.feet.global_position
	escape_moves.assign([plan])
	_begin_motion(State.START, plan.start, 0, {"phase": plan.phase})
	return true


func _replant_visible() -> void:
	for side in 2:
		pins[side].clear()
		if _feet_fit(art.visible_tips[side], origin):
			_plant(side, art.visible_tips[side])


func _resume_footing() -> bool:
	if _offer_landed_attack() or _try_footed_turn() or _start_flank_step():
		return true
	# A held pose can be a valid skill handoff even when it cannot join idle.
	var target: Vector2 = room.runner.feet.global_position
	if has_cover_flank(target) and room.combat.cast_wall(_head(), target).is_empty() and _offer_attack():
		return true
	if _both_planted() and _idle_fits(0) and _idle_joins(art.footing_snapshot()):
		_enter_idle()
		_offer_melee()
		return true
	for phase: int in [0, WALK_HALF]:
		if _try_turn_inset(phase) or (_footing_joins(_walk_key(), phase) and _take_direct_chase(phase)):
			return true
	if _start_flank_step(true):
		return true
	for phase: int in [0, WALK_HALF]:
		var walk := _walk_key()
		if _footing_joins(walk, phase):
			if (_plan_cover_flank(origin, phase) and _next_escape()) or route_pending:
				return true
			if (_plan_escape(origin, phase) and _next_escape()) or route_pending:
				return true
	if _recover_start():
		return true
	return _begin_footing_retreat(_both_planted() and not _hull_fits(_section_positions(), false))


func _begin_footing_retreat(release_planted := false) -> bool:
	var action := "blocked_departure" if release_planted else "retreat_footing"
	if footing_recovery.attempted(action, not release_planted):
		return false
	retreat_from = art.footing_snapshot()
	var history_path: Variant = _route_query(["footing_history", origin, direction, frame],
		footing_recovery.retreat.bind(retreat_from))
	if history_path == null:
		return route_pending
	retreat_cells.assign(history_path)
	if retreat_cells.is_empty() and pins[0].is_empty() and pins[1].is_empty():
		var retreat: Variant = _route_query(["retreat", origin, direction, frame],
			footing_recovery.extract.bind(retreat_from, false, Callable()))
		if retreat == null:
			return route_pending
		retreat_cells.assign(retreat)
	if retreat_cells.is_empty() and release_planted and _both_planted():
		var lift: Variant = _route_query(["lift", origin, direction, frame],
			footing_recovery.extract.bind(retreat_from, true, Callable()))
		if lift == null:
			return route_pending
		retreat_cells.assign(lift)
	if retreat_cells.is_empty():
		footing_recovery.failed(action, -1, {}, not release_planted)
		return false
	turn_reseat = false
	state = State.RETREAT
	held_footing = true
	age = 0.0
	return true


func _tick_footing_retreat(dt: float) -> void:
	const CELL_SECONDS := 1.0 / 24.0
	age += dt
	while age >= CELL_SECONDS and not retreat_cells.is_empty():
		age -= CELL_SECONDS
		var next: Dictionary = retreat_cells.pop_front()
		if not footing_recovery.can_retreat(retreat_from, next.cell):
			retreat_cells.clear()
			footing_recovery.failed("turn_footing" if turn_reseat else "retreat_footing", -1, {}, not turn_reseat)
			if turn_reseat:
				escape_moves.clear()
				turn_reseat = false
			_enter_idle(0.25, art.footing_snapshot())
			return
		retreat_from = next.cell
		direction = next.heading
		origin = next.cell.world.origin
		art.restore_footing(next.cell)
		var lift: float = next.cell.get("lift", 0.0)
		art.lift_claws(lift)
		sync_ground_shells(art.global_transform * ART.sections_from_pose(art.presented_pose))
		if lift <= 0.0:
			_replant_visible()
		else:
			for hand in pins:
				hand.clear()
		if retreat_cells.is_empty():
			footing_recovery.history.clear()
			footing_recovery.remember(art.footing_snapshot(), direction)
	if not retreat_cells.is_empty():
		return
	# A pending turn may finish or be invalidated after the last retreat cell.
	# Resume this decision from the actual planted stance on either outcome.
	if pursue_player and _both_planted():
		_update_wanted()
	if _offer_melee() or _try_footed_turn() or (turn_reseat and _next_escape()):
		if state != State.RETREAT:
			turn_reseat = false
		return
	turn_reseat = false
	_enter_idle(0.0, art.footing_snapshot())
	_offer_melee()


func _footing_joins(key: String, index: int) -> bool:
	return _joins_motion(art.presented_pose, art.global_transform, key, index, origin)


func _joins_motion(from_pose: Dictionary, from_world: Transform2D, key: String, index: int, at: Vector2) -> bool:
	var pose := ART.motion_pose(key, index)
	var world := _world(at, 0.0)
	for side in 2:
		var planted := from_world * ART.tips(from_pose, side)
		var toes := world * ART.tips(pose, side)
		for i in toes.size():
			if planted[i].distance_to(toes[i]) > pixel_scale:
				return false
	return stance_fits(pose, world) and terrain.first_body_wall(
		from_world * ART.sections_from_pose(from_pose), world * ART.sections_from_pose(pose)).is_empty()


func _offer_attack(preview := false) -> bool:
	if opening_active or not attack_window.is_valid() or not _both_planted():
		return false
	return attack_window.call(0, true) if preview else attack_window.call()


func _offer_melee() -> bool:
	return (not opening_active and not room.preview_movement_only and attack_window.is_valid() and _both_planted()
		and attack_window.call(0, false, true))


func _offer_landed_attack() -> bool:
	# A stable stance can already support a sweep or a straight dash.
	if not room.preview_movement_only and attack_window == room.skills.try_start:
		return _offer_attack()
	return _offer_melee()


func _both_planted() -> bool:
	return pins[0].size() == 3 and pins[1].size() == 3


func _turn_after_step() -> bool:
	return (not room.preview_movement_only and backtrack_from.is_finite() and _player_needs_turn()
		and origin.distance_squared_to(backtrack_from) > RETRY_ROOT_DRIFT * RETRY_ROOT_DRIFT)


func take_for_skill() -> void:
	approach_gain = 0.0
	_clear_route_queries()
	skill_entry_footing = art.footing_snapshot()
	footing_recovery.remember(skill_entry_footing, direction)
	state = State.ACTION
	age = 0.0
	escape_moves.clear()
	pressure_cover = null
	flank_step_plan.clear()
	prepared_flank = {}
	flank_search_id += 1
	flank_request.clear()
	flank_step_history.clear()
	dash_departure_pending = false
	transfer.clear()
	trail.clear()
	art.hide()
	queue_redraw()


func resume_skill(at: Vector2, heading: int, _yaw: float, resting: Array[PackedVector2Array],
		settle := 0.0, footing := {}, after_dash := false) -> void:
	origin = at
	direction = heading
	wanted = heading
	angle = 0.0
	turn_side = 0
	stopped_for_route = false
	dash_departure_pending = after_dash
	for side in 2:
		_plant(side, resting[side])
	art.show()
	if footing.is_empty() and not skill_entry_footing.is_empty() and (
			Vector2(skill_entry_footing.world.origin).distance_squared_to(at) < 0.01):
		footing = skill_entry_footing
	var target := _combat_target()
	if target.is_finite() and _heading_distance(direction, _sector(target - _head())) >= 2:
		# A prior attack's cooldown still applies in the skill controller. It
		# must not hold the feet stationary when the player finished on a flank.
		settle = 0.0
	_enter_idle(settle, footing)


func request_cover_flank(cover: CollisionPolygon2D, target: Vector2) -> void:
	pressure_cover = cover
	pressure_target = target
	pressure_axis = room._valve_center(cover).direction_to(_head()) if is_instance_valid(cover) else Vector2.ZERO
	failed_cover_route.clear()
	tried_cover_flanks.clear()
	failed_flank_step.clear()
	failed_flank_side = -1


func prepare_cover_flank(cover: CollisionPolygon2D, target: Vector2) -> void:
	if not is_instance_valid(cover) or skill_entry_footing.is_empty() or not prepared_flank.is_empty():
		return
	var pose: Dictionary = skill_entry_footing.pose
	if _idle_joins(skill_entry_footing) and _idle_fits(0):
		pose = ART.data("idle", direction, 0)
	var preparation := {"cover": cover, "target": target, "at": origin, "direction": direction, "pose": pose,
		"layout": footing_recovery.obstacle_layout()}
	prepared_flank = preparation
	var id := flank_search_id
	var valid := func() -> bool:
		return (flank_search_id == id and room.stage == room.Stage.COMBAT and not room.hero.is_dead
			and cover != null and preparation.at == origin
			and target.distance_squared_to(room.runner.feet.global_position) <= RETRY_TARGET_DRIFT * RETRY_TARGET_DRIFT)
	preparation.route = await flank_step.find(cover, target, [], -1, pose, valid, true)


func has_cover_flank(target: Vector2) -> bool:
	if not is_instance_valid(pressure_cover) or pressure_cover.disabled or not room.combat._inside(target):
		return false
	var offset := target - pressure_target
	if offset.length_squared() <= RETRY_TARGET_DRIFT * RETRY_TARGET_DRIFT:
		return true
	var relative: Vector2 = target - room._valve_center(pressure_cover)
	return offset.length_squared() <= SAME_COVER_DRIFT * SAME_COVER_DRIFT and relative.dot(pressure_axis) <= 18.0


func _watch_cover() -> void:
	if state in [State.FLANK, State.FLANK_PLAN] or attack_window != room.skills.try_start:
		return
	var target: Vector2 = room.runner.feet.global_position
	if has_cover_flank(target):
		return
	if (cover_pivot.blocked_for < COVER_PIVOT.COVER_TIME or _head().distance_to(target) > 290.0
			or not room.combat._inside(target)):
		return
	request_cover_flank(cover_pivot.cover, target)


func _start_flank_step(chase := false) -> bool:
	if not pursue_player or attack_window != room.skills.try_start:
		return false
	var release_side := -1
	if not _both_planted():
		if not chase or pins[0].is_empty() == pins[1].is_empty():
			return false
		release_side = 0 if pins[0].is_empty() else 1
	var target: Vector2 = room.runner.feet.global_position
	if chase:
		if release_side < 0 and has_cover_flank(target) and is_finite(room.skills.available_at):
			return false
		if not room.combat._inside(target):
			return false
	elif not has_cover_flank(target) or not is_finite(room.skills.available_at):
		return false
	var footing := art.footing_snapshot()
	if footing.material != null:
		return false
	if release_side >= 0:
		if not _hull_fits(_section_positions(), true) or not _feet_fit(art.visible_tips[1 - release_side]):
			return false
	elif not stance_fits(footing.pose, footing.world):
		return false
	if not chase and not prepared_flank.is_empty():
		var prepared := prepared_flank
		prepared_flank = {}
		if (not prepared.get("route", {}).is_empty() and prepared.cover == pressure_cover
				and prepared.direction == direction and origin.distance_to(prepared.at) < 0.01
				and target.distance_to(prepared.target) <= RETRY_TARGET_DRIFT and prepared.pose == footing.pose
				and prepared.layout == footing_recovery.obstacle_layout()):
			flank_search_id += 1
			if _accept_flank_step(flank_search_id, prepared.route, footing, pressure_cover, prepared.target):
				return true
	var layout := footing_recovery.obstacle_layout()
	if (not failed_flank_step.is_empty() and origin.distance_squared_to(failed_flank_step.at) < 16.0
			and target.distance_squared_to(failed_flank_step.target) < 64.0
			and chase == failed_flank_step.chase and pressure_cover == failed_flank_step.cover and direction == failed_flank_step.heading
			and failed_flank_step.layout == layout and failed_flank_step.left == pins[0] and failed_flank_step.right == pins[1]):
		return false
	flank_search_id += 1
	var previous_state := state
	state = State.FLANK_PLAN
	flank_request = _route_snapshot(flank_search_id, target, layout)
	next_pending_attack = 0.10
	_search_flank_step(flank_search_id, footing, target, layout, previous_state, chase, release_side)
	return true


func _search_flank_step(id: int, footing: Dictionary, target: Vector2, layout: Array, previous_state: State,
		chase: bool, release_side: int) -> void:
	var cover := pressure_cover
	var valid := func() -> bool:
		return (state == State.FLANK_PLAN and id == flank_search_id and pursue_player
			and (target.distance_to(room.runner.feet.global_position) < 70.0 if chase else has_cover_flank(room.runner.feet.global_position)))
	var route: Dictionary
	if chase:
		route = await flank_step.chase_step(footing.pose, target, valid, release_side)
		if route.is_empty() and valid.call() and release_side < 0 and _player_distance() <= 160.0:
			route = await flank_step.find(null, target, tried_cover_flanks, failed_flank_side, footing.pose, valid)
			if not route.is_empty():
				route.chase = true
	else:
		route = await flank_step.find(cover, target, tried_cover_flanks, failed_flank_side, footing.pose, valid)
	if id != flank_search_id or state != State.FLANK_PLAN:
		return
	if not _route_snapshot_valid(flank_request, _combat_target(pursue_player), true):
		_cancel_unstarted_flank()
		return
	if route.is_empty() or not valid.call():
		if valid.call():
			failed_flank_step = {"at": origin, "target": target, "cover": cover,
				"heading": direction, "layout": layout, "left": pins[0].duplicate(), "right": pins[1].duplicate(), "chase": chase}
		# A failed search at touchdown still owes the gait its boundary
		# decision. Resetting to idle here can restart the same half-step.
		if previous_state in [State.WALK, State.START, State.TURN, State.PIVOT]:
			state = previous_state
			if state == State.PIVOT and room.combat.cast_wall(_head(), room.runner.feet.global_position).is_empty():
				pressure_cover = null
				escape_moves.clear()
				if _offer_attack():
					return
			var phase := frame if state == State.WALK else int(transfer.get("phase", 0))
			_walk_boundary(phase)
		else:
			_enter_idle(0.0, footing)
		return
	if not _accept_flank_step(id, route, footing, cover, target):
		_cancel_unstarted_flank()


func _accept_flank_step(id: int, route: Dictionary, footing: Dictionary, cover: CollisionPolygon2D, target: Vector2) -> bool:
	if id != flank_search_id or not _combat_target(pursue_player).is_finite() or route.get("cells", []).is_empty():
		return false
	var start: Dictionary = flank_step.still(origin)
	if not flank_step.edge_clear(footing.pose, start, route.cells[0], route.get("release_side", -1)):
		return false
	flank_request = _route_snapshot(id, target, footing_recovery.obstacle_layout())
	flank_step_plan = route
	flank_step_cell = start
	flank_step_plan.cover = cover
	flank_step_plan.footing = footing
	flank_step_plan.target = target
	flank_step_history.clear()
	escape_moves.clear()
	state = State.FLANK
	age = 0.0
	if route.get("landings", PackedVector2Array()).size() > 1 or route.get("opening_half", false):
		_extend_flank_step(id, footing, route)
	if route.get("plans_turn", false):
		route.awaiting_turn = true
		_plan_flank_turn(id, footing, route.at, direction)
	return true


func _extend_flank_step(id: int, footing: Dictionary, route: Dictionary) -> void:
	var live := func() -> bool:
		return id == flank_search_id and state == State.FLANK and not flank_step_plan.get("rollback", false)
	var append := func(cells: Array[Dictionary]) -> void:
		flank_step_plan.cells.append_array(cells)
	route.awaiting_step = route.get("plans_turn", false)
	if route.get("opening_half", false):
		var previous: Dictionary = route.cells[-1]
		route.awaiting_step = true
		await get_tree().physics_frame
		if not live.call():
			return
		var budget := {"until": Time.get_ticks_usec() + FLANK_STEP.SEARCH_BUDGET_USEC, "valid": live}
		var cells := await flank_step.step_half(footing.pose, footing.world.origin, route.landings[0],
			route.leading, 1, previous, budget)
		if not live.call():
			return
		if cells.is_empty():
			route.awaiting_step = false
			route.rollback = true
			return
		append.call(cells)
	await flank_step.continue_route(footing.pose, route.landings, route.leading, live, append, route.get("lift_scale", 1.0))
	if live.call():
		route.awaiting_step = false


func _plan_flank_turn(id: int, footing: Dictionary, at: Vector2, from: int) -> void:
	await get_tree().physics_frame
	var clock := [Time.get_ticks_usec() + ROUTE_BUDGET_USEC]
	var valid := func() -> bool:
		return (id == flank_search_id and state == State.FLANK and pursue_player
			and not flank_step_plan.get("rollback", false)
			and _active_flank_is_current(_combat_target()))
	var budget := func() -> bool:
		if Time.get_ticks_usec() >= clock[0]:
			await get_tree().physics_frame
			clock[0] = Time.get_ticks_usec() + ROUTE_BUDGET_USEC
		return valid.call()
	var plan := {}
	if valid.call():
		var landing := footing.duplicate()
		landing.world = _world(at, 0.0)
		var desired := _desired_heading(_combat_target() - landing.world * ART.socket(landing.pose.head_ground), wanted)
		plan = await _plan_turn_from_support(budget, landing, at, from, desired, false)
	if id == flank_search_id and state == State.FLANK:
		flank_step_plan.awaiting_turn = false
		if valid.call() and not plan.is_empty():
			flank_step_plan.turn_setup = plan


func _tick_flank_step(dt: float) -> void:
	age += dt
	var base: Dictionary = flank_step_plan.footing.pose
	while age + 0.000001 >= FLANK_STEP.STEP_TIME:
		age -= FLANK_STEP.STEP_TIME
		var pending: Array = flank_step_plan.cells
		var rollback: bool = flank_step_plan.get("rollback", false)
		if pending.is_empty() and flank_step_plan.get("awaiting_step", false) and not rollback:
			return
		if pending.is_empty() and not rollback and flank_step_plan.get("awaiting_turn", false) and _active_flank_is_current(_combat_target()):
			# Preserve the pending endpoint turn search when the last foot lands.
			# A verified lead-in can advance the real stance while a longer search runs.
			var now := Engine.get_physics_frames()
			var landed: int = flank_step_plan.get_or_add("turn_wait_tick", now)
			if now - landed >= ceili(0.12 * Engine.physics_ticks_per_second) and not flank_step_plan.has("lead_checked"):
				flank_step_plan.lead_checked = true
				var lead := ART.motion_key("start", direction, "_17")
				if _footing_joins(lead, 0) and _preflight(lead, 0, ART.motion_count(lead) - 1, origin):
					flank_search_id += 1
					flank_request.clear()
					flank_step_plan = {}
					flank_step_history.clear()
					_begin_motion(State.START, lead, 0, {"phase": WALK_HALF})
			return
		if (pending.is_empty() and not rollback) or (rollback and flank_step_history.is_empty()):
			_finish_flank_step()
			return
		var next: Dictionary = flank_step_history[-1] if rollback else pending[0]
		if not flank_step.edge_clear(base, flank_step_cell, next, flank_step_plan.get("release_side", -1)):
			if rollback:
				_finish_flank_step()
				return
			tried_cover_flanks.append(flank_step_plan.end)
			failed_flank_side = flank_step_plan.side
			if flank_step_plan.get("plans_turn", false):
				# Cache the player position that actually blocked the checked step.
				# If they walk back out during rollback, the lane can be tried anew.
				var blocked_at: Vector2 = room.runner.feet.global_position
				var blocked_lane := flank_request.duplicate()
				blocked_lane.target = blocked_at
				blocked_lane.desired = _wanted_from(blocked_at - Vector2(blocked_lane.head), wanted)
				turn_approach_attempts["turn_lane"] = blocked_lane
			flank_step_plan.rollback = true
			continue
		if rollback:
			flank_step_history.pop_back()
		else:
			pending.pop_front()
			flank_step_history.append(flank_step_cell)
		flank_step_cell = next
		if flank_step_plan.get("chase", false) and not rollback:
			var feet: Vector2 = room.runner.feet.global_position
			approach_gain += maxf(0.0, origin.distance_to(feet) - Vector2(next.at).distance_to(feet))
		origin = next.at
		var world := _world(origin, 0.0)
		if next.has("clip"):
			art.present_rim(next.clip, next.index, next.pose, world)
		elif next.has("pose"):
			art.present_step_pose(flank_step_plan.footing, next.pose, world)
		else:
			var cell: Dictionary = flank_step_plan.footing.duplicate()
			cell.world = world
			art.restore_footing(cell)
			art.offset_claws(Vector2(next.offsets[0]) + Vector2.UP * float(next.lift[0]),
				Vector2(next.offsets[1]) + Vector2.UP * float(next.lift[1]))
		sync_ground_shells(world * ART.sections_from_pose(art.presented_pose))
		for side in 2:
			if next.lift[side] > 0.0:
				pins[side].clear()
			elif pins[side].is_empty():
				_plant(side, art.visible_tips[side])
		var target: Vector2 = room.runner.feet.global_position
		var cover: CollisionPolygon2D = flank_step_plan.cover
		if next.offsets == [Vector2.ZERO, Vector2.ZERO] and _both_planted() and not rollback:
			footing_recovery.remember(art.footing_snapshot(), direction)
			if flank_step_plan.get("replan_at_support", false):
				_finish_flank_step()
				return
			if not flank_step_plan.has("turn_setup") and _offer_landed_attack():
				return
			var cover_route: bool = not flank_step_plan.get("chase", false)
			var limit := 44.0 if cover_route else RETRY_TARGET_DRIFT
			var target_moved: bool = target.distance_to(flank_step_plan.target) > limit
			if flank_step_plan.get("plans_turn", false) or flank_step_plan.has("turn_setup"):
				target_moved = not _active_flank_is_current(target)
			var lost_cover: bool = cover_route and (not is_instance_valid(cover) or cover.disabled or not has_cover_flank(target))
			if target_moved or lost_cover or not pursue_player:
				_finish_flank_step()
				return


func _finish_flank_step() -> void:
	var reached: Vector4i = flank_step_plan.end
	var side: int = flank_step_plan.side
	var chase: bool = flank_step_plan.get("chase", false)
	var lane_opened: bool = flank_step_plan.get("opens_lane", false) and not flank_step_plan.get("rollback", false)
	var start: Vector2 = flank_step_plan.footing.world.origin
	var rim_release: bool = not flank_step_plan.get("rollback", false) and (
		flank_step_plan.has("clip") or (absf(room.second.to_local(start).y) >= RIM_STEP_BAND
		and origin.distance_to(start) >= 18.0))
	var turn_setup: Dictionary = flank_step_plan.get("turn_setup", {})
	var target := _combat_target(pursue_player)
	var turn_ready: bool = _active_flank_is_current(target) and not turn_setup.is_empty() and not flank_step_plan.get("rollback", false) and (
		origin.distance_to(flank_step_plan.at) <= pixel_scale)
	flank_search_id += 1
	flank_request.clear()
	flank_step_plan = {}
	flank_step_history.clear()
	if target.is_finite() and _both_planted():
		_update_wanted()
	if turn_ready and not _reverses_opening_turn(target) and turn_setup.get("wanted", wanted) == wanted and _turn_setup_current(turn_setup, target) and _start_turn_setup(turn_setup):
		return
	_enter_idle(0.0, art.footing_snapshot())
	if not target.is_finite():
		return
	if _offer_melee():
		return
	if chase:
		if approach_gain >= 28.0 or rim_release:
			_offer_attack()
		return
	if lane_opened and room.combat.cast_wall(_head(), room.runner.feet.global_position).is_empty():
		pressure_cover = null
		if _offer_attack():
			return
	if reached not in tried_cover_flanks:
		tried_cover_flanks.append(reached)
		if tried_cover_flanks.size() > 12:
			tried_cover_flanks.pop_front()
		failed_flank_side = side


func _walk_key() -> String:
	return ART.motion_key("walk", direction)


func _phase_suffix(phase: int) -> String:
	return "_01" if phase == 0 else "_17"


func _start_from_idle() -> bool:
	var phases: Array[int] = [0, WALK_HALF]
	var walk := _walk_key()
	if not _player_needs_turn() and _phase_error(walk, WALK_HALF) < _phase_error(walk, 0):
		phases.reverse()
	if not room.preview_movement_only:
		if _combat_start(phases) or _recover_to_turn(-1) or _recover_start():
			return true
		var target: Vector2 = room.runner.feet.global_position
		if _player_distance() >= PRESSURE_STOP_DISTANCE and (
				absf(room.second.to_local(origin).y) >= 92.0 or terrain.first_cover(_head(), target) != null):
			return _begin_footing_retreat(true)
		return false
	var recovery_phase := -1
	for phase in phases:
		var start := ART.motion_key("start", direction, _phase_suffix(phase))
		if not _preflight(start, 0, ART.motion_count(start) - 1, origin):
			continue
		if phase == 0 and _player_needs_turn() and not _pick_turn(origin).is_empty():
			_begin_motion(State.START, start, 0, {"phase": phase})
			return true
		var can_walk := _can_walk_half(walk, phase)
		if can_walk and _player_needs_turn() and _backstep_opens_turn(walk, phase):
			_begin_motion(State.START, start, 0, {"phase": phase, "retreat": true})
			return true
		if can_walk or ((_player_needs_turn() or stopped_for_route or _roomier_backstep(phase)) and _can_backtrack(phase)):
			if stopped_for_route and not can_walk:
				recovery_phase = phase
				continue
			_begin_motion(State.START, start, 0, {"phase": phase})
			return true
	if not _pick_turn(origin).is_empty():
		var start := ART.motion_key("start", direction, "_01")
		if _preflight(start, 0, ART.motion_count(start) - 1, origin):
			_begin_motion(State.START, start, 0, {"phase": 0})
			return true
	if recovery_phase >= 0:
		var start := ART.motion_key("start", direction, _phase_suffix(recovery_phase))
		_begin_motion(State.START, start, 0, {"phase": recovery_phase, "retreat": true})
		return true
	return false


func _direct_chase_move(at: Vector2, phase: int) -> Dictionary:
	if phase not in [0, WALK_HALF]:
		return {}
	var target: Vector2 = room.runner.feet.global_position
	var world := _world(at, 0.0)
	var walking := _walk_key()
	var head := world * ART.socket(ART.motion_pose(walking, phase).head_ground)
	var gap := head.distance_to(target)
	if gap <= PRESSURE_STOP_DISTANCE or has_cover_flank(target):
		return {}
	if gap <= 220.0 and terrain.first_cover(head, target) != null:
		return {}
	if phase == 0 and _player_needs_turn():
		var side := 1 if posmod(wanted - direction, 8) <= 4 else -1
		var next := posmod(direction + side, 8)
		var turn := ART.motion_key("turn", direction, "_" + ART.DIRECTIONS[next])
		var last := ART.motion_count(turn) - 1
		if _turn_clear(turn, at, last):
			return {"clip": turn, "dir": next, "side": side, "start_origin": at}
	var end := _end_of_half(walking, phase, at)
	var next_head := _world(end, 0.0) * ART.socket(ART.motion_pose(walking, WALK_HALF - phase).head_ground)
	if gap - next_head.distance_to(target) < 6.0 or end.distance_squared_to(backtrack_from) < 1.0:
		return {}
	if not _preflight(walking, phase, WALK_HALF, at):
		return {}
	return {"clip": walking}


func _start_direct_chase() -> bool:
	if attack_window != room.skills.try_start or not pursue_player:
		return false
	for phase: int in [0, WALK_HALF]:
		var start := ART.motion_key("start", direction, _phase_suffix(phase))
		var last := ART.motion_count(start) - 1
		var at := origin + ART.socket(ART.motion_pose(start, last).root_offset) * pixel_scale
		if _direct_chase_move(at, phase).is_empty() or not _preflight(start, 0, last, origin):
			continue
		_begin_motion(State.START, start, 0, {"phase": phase})
		return true
	return false


func _take_direct_chase(phase: int) -> bool:
	if attack_window != room.skills.try_start:
		return false
	var chase := _direct_chase_move(origin, phase)
	if chase.is_empty() or not _footing_joins(chase.clip, 0 if chase.has("dir") else phase):
		return false
	if chase.has("dir"):
		turn_destination = wanted
		turn_side = chase.side
		_begin_motion(State.TURN, chase.clip, 0, chase)
	else:
		_begin_motion(State.WALK, chase.clip, phase)
	return true


func _recover_start() -> bool:
	var world := _world(origin, 0.0)
	for moving_side in 2:
		var phase := 0 if moving_side == 0 else WALK_HALF
		var key := ART.motion_key("start", direction, _phase_suffix(phase))
		if footing_recovery.attempted(key):
			continue
		var support := 1 - moving_side
		if not _feet_fit(art.visible_tips[support], origin):
			if held_footing:
				footing_recovery.failed(key, support)
			continue
		var first := ART.motion_pose(key, 0)
		var toes := world * ART.tips(first, moving_side)
		var matches := true
		for i in toes.size():
			if toes[i].distance_to(art.visible_tips[moving_side][i]) > pixel_scale:
				matches = false
				break
		if not matches or not _holds_support_until_plant(key, support, world):
			if held_footing:
				footing_recovery.failed(key, moving_side)
			continue
		var path := _withdrawal_path(key, ART.motion_count(key) - 1, moving_side)
		if path.has("block"):
			footing_recovery.failed(key, moving_side, path.block)
			continue
		var correction: PackedVector2Array = path.offsets
		var end := origin + ART.socket(ART.motion_pose(key, ART.motion_count(key) - 1).root_offset) * pixel_scale
		if not _plan_escape(end, phase):
			if route_pending:
				return true
			var next := escape_planner.departure(end, direction, phase, escape_target)
			if not next.is_empty():
				escape_moves.assign([next])
			elif _feet_fit(art.visible_tips[moving_side], origin):
				footing_recovery.failed(key, moving_side)
				continue
		_plant(support, art.visible_tips[support])
		pins[moving_side].clear()
		_begin_motion(State.START, key, 0, {
			"phase": phase, "withdrawing": moving_side, "claw_offsets": correction,
		})
		return true
	return false


func _plan_escape(at: Vector2, phase: int) -> bool:
	escape_target = room.runner.feet.global_position
	escape_moves.clear()
	var key := Vector2i(direction, phase)
	var prior: Dictionary = failed_escape.get(key, {})
	var layout := footing_recovery.obstacle_layout()
	if not prior.is_empty() and at.distance_squared_to(prior.at) < 25.0 and (
			escape_target.distance_squared_to(prior.target) < 400.0) and layout == prior.layout:
		return false
	var found: Variant = _route_query(["escape", at, direction, phase],
		escape_planner.escape.bind(at, direction, phase, escape_target))
	if found == null:
		return false
	escape_moves.assign(found)
	if escape_moves.is_empty():
		failed_escape[key] = {"at": at, "target": escape_target, "layout": layout}
	else:
		failed_escape.erase(key)
	return not escape_moves.is_empty()


func _start_cover_flank() -> bool:
	var cover := _nearby_low_valve()
	if cover == null:
		return false
	var best := {}
	for phase: int in [0, WALK_HALF]:
		var start := ART.motion_key("start", direction, _phase_suffix(phase))
		var last := ART.motion_count(start) - 1
		if not _preflight(start, 0, last, origin):
			continue
		var at := origin + ART.socket(ART.motion_pose(start, last).root_offset) * pixel_scale
		var route := _cover_flank_plan(at, phase, cover)
		if route_pending:
			return true
		if not route.is_empty() and (best.is_empty() or (route.attack and not best.attack)
				or (route.attack == best.attack and route.distance < best.distance)):
			best = route
			best.merge({"start": start, "phase": phase})
	if best.is_empty():
		return false
	_set_cover_route(best)
	_begin_motion(State.START, best.start, 0, {"phase": best.phase})
	return true


func _nearby_low_valve() -> CollisionPolygon2D:
	if attack_window != room.skills.try_start or not room.skills.cover_reposition_ready():
		return null
	var target: Vector2 = room.runner.feet.global_position
	var head := _head()
	if has_cover_flank(target):
		return pressure_cover
	if head.distance_to(target) > 290.0:
		return null
	if room.skills.needs_cover_detour(head, target):
		return room.skills.valve_sweep.low_valve_on_line(room.skills.space, head, target)
	return room.skills.valve_sweep.only_valve(room.skills.space, head, target)


func _plan_cover_flank(at: Vector2, phase: int) -> bool:
	var cover := _nearby_low_valve()
	if cover == null:
		return false
	var route := _cover_flank_plan(at, phase, cover)
	if route.is_empty():
		return false
	_set_cover_route(route)
	return true


func _cover_flank_plan(at: Vector2, phase: int, cover: CollisionPolygon2D) -> Dictionary:
	var target: Vector2 = room.runner.feet.global_position
	if cover != flank_cover or target.distance_squared_to(flank_target) > 22.0 * 22.0:
		flank_cover = cover
		flank_target = target
		tried_cover_flanks.clear()
	var pressure := has_cover_flank(target)
	var needs_lane: bool = pressure or room.skills.needs_cover_detour(_head(), target)
	var key := Vector2i(direction, phase)
	var prior: Dictionary = failed_cover_route.get(key, {})
	var layout := footing_recovery.obstacle_layout()
	if not prior.is_empty() and at.distance_squared_to(prior.at) < 25.0 and (
			target.distance_squared_to(prior.target) < 64.0) and layout == prior.layout and needs_lane == prior.lane:
		return {}
	var toward_rim: bool = absf(room.second.to_local(at).y) >= 74.0
	var inset: bool = not pressure and toward_rim and room.skills.cover_blocked_by_solid()
	var push: Variant = _route_query(["cover", at, direction, phase, cover, inset, needs_lane, pressure],
		escape_planner.cover_flank.bind(at, direction, phase, target, cover, inset,
			needs_lane, tried_cover_flanks.duplicate(), pressure))
	if push == null:
		return {}
	var route: Dictionary = push
	if route.is_empty():
		failed_cover_route[key] = {"at": at, "target": target, "layout": layout, "lane": needs_lane}
	else:
		failed_cover_route.erase(key)
	return route


func _clear_route_queries() -> void:
	route_job += 1
	route_pending = false
	route_turn_setup = false
	route_resume = Callable()
	route_results.clear()
	route_target = Vector2.INF
	turn_request.clear()


func _route_query(key: Array, search: Callable, opening := false) -> Variant:
	var target: Vector2 = room.runner.feet.global_position
	if target.distance_squared_to(route_target) > RETRY_TARGET_DRIFT * RETRY_TARGET_DRIFT:
		route_results.clear()
		route_target = target
	if route_results.has(key):
		return route_results[key]
	if not route_pending:
		route_pending = true
		route_turn_setup = key[0] == "footed_turn"
		route_job += 1
		if route_turn_setup:
			turn_request = _route_snapshot(route_job, target, footing_recovery.obstacle_layout())
		_search_route(route_job, key, search, target, opening)
	return route_results.get(key)


func _search_route(id: int, key: Array, search: Callable, target: Vector2, opening: bool) -> void:
	var slice_usec := 4200 if room.preview_movement_only else ROUTE_BUDGET_USEC
	var opening_until := Engine.get_physics_frames() + 12 if opening else 0
	var clock := [Time.get_ticks_usec() + (OPENING_TURN_BUDGET_USEC if opening else slice_usec)]
	var tree := get_tree()
	var valid := func() -> bool:
		return (id == route_job and is_inside_tree() and pursue_player and room.stage == room.Stage.COMBAT
			and target.distance_squared_to(room.runner.feet.global_position) <= RETRY_TARGET_DRIFT * RETRY_TARGET_DRIFT)
	var budget := func() -> bool:
		if Time.get_ticks_usec() >= int(clock[0]):
			if room.preview_movement_only:
				await tree.process_frame
			await tree.physics_frame
			var duration := OPENING_TURN_BUDGET_USEC if Engine.get_physics_frames() < opening_until else slice_usec
			clock[0] = Time.get_ticks_usec() + duration
		return valid.call()
	var plan: Variant = await search.call(budget)
	if id != route_job:
		return
	var snapshot_ok := not route_turn_setup or _route_snapshot_valid(turn_request, _combat_target(pursue_player), true)
	route_pending = false
	route_turn_setup = false
	turn_request.clear()
	if snapshot_ok and valid.call():
		route_results[key] = plan


func _set_cover_route(route: Dictionary) -> void:
	escape_target = room.runner.feet.global_position
	escape_moves.assign(route.moves)
	if route.has("end"):
		tried_cover_flanks.append(route.end)
		if tried_cover_flanks.size() > 12:
			tried_cover_flanks.pop_front()


func _next_escape() -> bool:
	if escape_moves.is_empty():
		return false
	var next: Dictionary = escape_moves.pop_front()
	var target: Vector2 = room.runner.feet.global_position
	var limit := RETRY_TARGET_DRIFT if is_instance_valid(pressure_cover) else 70.0
	if not pursue_player or escape_target.distance_to(target) > limit or next.dir != direction:
		escape_moves.clear()
		_clear_route_queries()
		return false
	if next.move == "turn_ready":
		return _try_footed_turn()
	if next.move == "turn_start":
		var start := ART.motion_key("start", direction, "_01")
		if not _preflight(start, 0, ART.motion_count(start) - 1, origin):
			escape_moves.clear()
			return false
		_begin_motion(State.START, start, 0, {"phase": 0})
		return true
	if next.move == "brace":
		var cover := _nearby_low_valve()
		if cover == null:
			return false
		var stop := escape_planner.covered_stop({"at": origin, "dir": direction, "phase": next.phase}, target, cover, has_cover_flank(target))
		if stop.is_empty():
			return false
		_begin_motion(State.STOP, stop.clip, 0, {"phase": next.phase, "cover_brace": true})
		return true
	var move := escape_planner.next_move(origin, direction, next.phase, next.move)
	if move.is_empty():
		escape_moves.clear()
		_clear_route_queries()
		return false
	if move.has("start"):
		_begin_motion(State.STOP, move.clip, 0, {"phase": next.phase, "route_start": move.start})
	elif move.has("side"):
		if not room.preview_movement_only and not _footing_joins(move.clip, 0):
			escape_moves.clear()
			return false
		_begin_motion(State.TURN, move.clip, 0, {"dir": move.dir, "side": move.side})
	else:
		_begin_motion(State.WALK, move.clip, next.phase, {"back": next.move == "back"})
	return true


func _withdrawal_path(key: String, length: int, side: int, phase := 0, back := false) -> Dictionary:
	var plan := PackedVector2Array()
	var count := ART.motion_count(key)
	plan.resize(count)
	var options := PackedVector2Array([Vector2.ZERO])
	for distance in range(2, 19, 2):
		for sector in 8:
			options.append(Vector2.from_angle(sector * STEP) * float(distance))
	var at := origin
	var step := -1 if back else 1
	for index in length:
		var before := posmod(phase + index * step, count)
		var next := posmod(before + step, count)
		var goal := at + ART.motion_delta(key, next if back else before) * (pixel_scale * step)
		var offset := Vector2.INF
		var planted: bool = ART.motion_pose(key, next)[ART.SIDES[side]].planted
		var obstruction := {}
		for candidate in options:
			if candidate.distance_squared_to(plan[before]) > 64.0 or (planted and not candidate.is_zero_approx()):
				continue
			var blocked := _edge_blockage(key, before, next, at, goal, side, plan[before], candidate)
			if blocked.is_empty():
				offset = candidate
				break
			if obstruction.is_empty():
				obstruction = blocked
		if not offset.is_finite():
			obstruction["frame"] = next + 1
			return {"block": obstruction}
		plan[next] = offset
		at = goal
	return {"offsets": plan, "end": at}


func _recover_half_step(phase: int) -> bool:
	var walk := _walk_key()
	if not _both_planted() or not _footing_joins(walk, phase):
		return false
	var best := {}
	var best_distance := INF
	for back: bool in [false, true]:
		var step := -1 if back else 1
		var key := "%s:%d:%d" % [walk, phase + 1, step]
		if footing_recovery.attempted(key):
			continue
		var moving := -1
		for index in range(1, WALK_HALF):
			var cell := ART.motion_pose(walk, posmod(phase + index * step, 32))
			if not cell.left.planted or not cell.right.planted:
				moving = 0 if not cell.left.planted else 1
				break
		if moving < 0:
			continue
		var path := _withdrawal_path(walk, WALK_HALF, moving, phase, back)
		if path.has("block"):
			footing_recovery.failed(key, moving, path.block)
			continue
		if path.end.distance_to(backtrack_from) <= RETRY_ROOT_DRIFT:
			continue
		var target: Vector2 = room.runner.feet.global_position
		var distance: float = path.end.distance_to(target)
		if distance < best_distance:
			best_distance = distance
			best = {"back": back, "withdrawing": moving, "claw_offsets": path.offsets}
	if best.is_empty():
		return false
	backtrack_from = origin
	backtrack_target = room.runner.feet.global_position
	_begin_motion(State.WALK, walk, phase, best)
	return true


func _holds_support_until_plant(key: String, support: int, world: Transform2D) -> bool:
	var released := false
	var stepping_side: String = ART.SIDES[1 - support]
	for index in ART.motion_count(key):
		var pose := ART.motion_pose(key, index)
		if released and pose[stepping_side].planted:
			return _feet_fit(world * ART.tips(pose, 1 - support), world.origin)
		released = released or not pose[stepping_side].planted
		if not pose[ART.SIDES[support]].planted:
			return false
		var toes := world * ART.tips(pose, support)
		for i in toes.size():
			if toes[i].distance_to(art.visible_tips[support][i]) > pixel_scale:
				return false
		world.origin += ART.motion_delta(key, index) * pixel_scale
	return false


func _combat_start(phases: Array[int]) -> bool:
	var needs_turn := _player_needs_turn()
	var close := not needs_turn and _player_distance() < PRESSURE_START_DISTANCE
	var starts: Array[Dictionary] = []
	for phase in phases:
		var start := ART.motion_key("start", direction, _phase_suffix(phase))
		if not _preflight(start, 0, ART.motion_count(start) - 1, origin):
			continue
		starts.append({"clip": start, "phase": phase})
		if footing_recovery.attempted("route/" + start, false):
			continue
		if _large_turn_pending():
			var end := origin + ART.socket(ART.motion_pose(start, ART.motion_count(start) - 1).root_offset) * pixel_scale
			if (phase == 0 and not compact_turn_at(end, direction, wanted).is_empty()) or _plan_turn_approach(end, phase):
				_begin_motion(State.START, start, 0, {"phase": phase})
				return true
			if route_pending:
				return true
			continue
		if close:
			if not _opening_step(phase, true).is_empty():
				_begin_motion(State.START, start, 0, {"phase": phase, "opening": true, "close_step": true})
				return true
			continue
		var can_walk := _can_walk_half(_walk_key(), phase)
		if not needs_turn and can_walk:
			_begin_motion(State.START, start, 0, {"phase": phase})
			return true
		var turn := _pick_turn(origin)
		if not turn.is_empty():
			if phase != 0:
				continue
			_begin_motion(State.START, start, 0, {"phase": 0})
			return true
		if not _opening_step(phase).is_empty():
			_begin_motion(State.START, start, 0, {"phase": phase, "opening": true})
			return true
	for candidate in starts:
		var last := ART.motion_count(candidate.clip) - 1
		var at := origin + ART.socket(ART.motion_pose(candidate.clip, last).root_offset) * pixel_scale
		if _plan_escape(at, candidate.phase):
			_begin_motion(State.START, candidate.clip, 0, {"phase": candidate.phase})
			return true
		if route_pending:
			return true
	return false


func _phase_error(walk: String, phase: int) -> float:
	var pose := ART.motion_pose(walk, phase)
	var body := _world(origin, 0.0)
	var error := 0.0
	for side in 2:
		var toes := body * ART.tips(pose, side)
		var planted := pins[side] if pins[side].size() == 3 else art.visible_tips[side]
		for tip in 3:
			error += toes[tip].distance_squared_to(planted[tip])
	return error


func _pick_turn(at: Vector2) -> Dictionary:
	var diff := posmod(wanted - direction, 8)
	var preferred := 1 if diff <= 4 else -1
	if turn_side != 0 and turn_destination == wanted:
		preferred = turn_side
	var best := {}
	var best_score := INF
	for side: int in [preferred, -preferred]:
		var next := posmod(direction + side, 8)
		var key := ART.motion_key("turn", direction, "_" + ART.DIRECTIONS[next])
		var clear := _clear_turns(at, side)
		if clear == 0:
			continue
		var last := posmod(direction + clear * side, 8)
		var remaining := _heading_distance(last, wanted)
		if next == previous_heading and turn_destination == wanted and next != wanted and remaining > 0:
			continue
		var approach := last if not room.preview_movement_only else next
		if diff != 0 and remaining > 0 and _heading_distance(approach, wanted) > _heading_distance(direction, wanted):
			continue
		var score := float(clear) - 10.0 if remaining == 0 else 2.0 * remaining - clear * 0.75
		if score < best_score:
			best_score = score
			best = {"clip": key, "dir": next, "side": side}
	return best


func _clear_turns(at: Vector2, side: int) -> int:
	var heading := direction
	var count := 0
	for i in (1 if heading == wanted else 6):
		var next := posmod(heading + side, 8)
		var key := ART.motion_key("turn", heading, "_" + ART.DIRECTIONS[next])
		var end := ART.motion_count(key) - 1
		if not _turn_clear(key, at, end):
			break
		at += ART.socket(ART.motion_pose(key, end).root_offset) * pixel_scale
		if not _has_room_to_stop(next, 0, at):
			break
		count += 1
		heading = next
		if heading == wanted:
			break
	return count



func _heading_distance(a: int, b: int) -> int:
	return mini(posmod(a - b, 8), posmod(b - a, 8))


func _large_turn_pending() -> bool:
	return (not room.preview_movement_only and pursue_player and _player_needs_turn()
		and _heading_distance(direction, wanted) >= 2)


func compact_turn_at(at: Vector2, from: int, to: int, remember := true) -> Dictionary:
	var options := ART.compact_choices(from, to)
	var best := {}
	var clearance := -1.0
	for key in options:
		var last := ART.motion_count(key) - 1
		if not _turn_clear(key, at, last, remember):
			continue
		var tail_room := _compact_tail_clearance(key, at) if options.size() > 1 else 0.0
		if tail_room <= clearance:
			continue
		clearance = tail_room
		best = {"clip": key, "dir": ART.compact_handoff(key, last),
			"side": -1 if "_CCW" in key else 1, "tail_clearance": clearance}
	return best


func _compact_tail_clearance(key: String, at: Vector2) -> float:
	var world := _world(at, 0.0)
	var radius: float = room.boss.parts[-1].radius
	var room_left := 64.0
	for i in ART.motion_count(key):
		var tail := world * ART.socket(ART.motion_pose(key, i).rear_segments[-1])
		while room_left > 0.0 and not room.combat.body_fits(tail, radius + room_left):
			room_left -= 2.0
	return room_left


func _try_footed_turn() -> bool:
	if room.preview_movement_only or not pursue_player or not _player_needs_turn() or not _both_planted():
		return false
	var footing := art.footing_snapshot()
	var pose_at: Dictionary = footing.pose
	var first_reply := response_motion_tick < 0 if response_started_tick >= 0 else turns == 0 and half_count == 0
	var needs_clearance := first_reply or (state == State.IDLE and held_footing)
	var fast_setup: bool = (needs_clearance and footing.material == null and not _opening_lane_tried()
		and (opening_active or room.skills.recoveries == 0 or _player_distance() > room.skills.CLOSE_COVER_DISTANCE))
	var direct := fast_setup and _has_joined_turn(footing, origin, direction, wanted)
	var pick: Variant = _route_query(
		["footed_turn", origin, direction, wanted, pose_at.left.tips, pose_at.right.tips,
			footing_recovery.obstacle_layout()],
		_plan_turn_setup.bind(footing, origin, direction, wanted), direct)
	if pick == null:
		if route_turn_setup and route_response_job != route_job and fast_setup and not direct:
			if _take_rise_response(footing):
				return true
			route_response_job = route_job
			_prepare_opening_lane(route_job, footing, origin, direction)
		return route_pending
	if pick.is_empty():
		return false
	var plan: Dictionary = pick
	escape_moves.clear()
	return _start_turn_setup(plan)


func _opening_lane_tried() -> bool:
	var prior: Dictionary = turn_approach_attempts.get("turn_lane", {})
	return not prior.is_empty() and _route_snapshot_valid(prior, _combat_target(pursue_player), true)


func _has_joined_turn(footing: Dictionary, at: Vector2, from: int, to: int) -> bool:
	for turn in _turn_candidates(at, from, to):
		if not _known_turn_blocked(turn.clip, at) and _joins_motion(footing.pose, footing.world, turn.clip, 0, at):
			return true
	return false


func _prepare_rise_response() -> void:
	var at := origin
	var from := direction
	var deck: Transform2D = room.second.global_transform
	var local: Vector2 = room.second.to_local(at)
	var forward := deck.x.normalized()
	var inward := deck.y.normalized() * (-1.0 if local.y >= 0.0 else 1.0)
	var notice := {"at": at, "from": from}
	rise_response = notice
	if absf(local.y) < RIM_STEP_BAND - 12.0:
		return
	var epoch := started_at
	var valid := func() -> bool:
		return started_at == epoch and origin == at and state in [State.RISE, State.IDLE] and is_inside_tree()
	var budget := {"until": Time.get_ticks_usec() + ROUTE_BUDGET_USEC, "valid": valid}
	var pose := ART.data("idle", from, 0)
	var aim: Vector2 = room.runner.feet.global_position - _world(at, 0.0) * ART.socket(pose.head_ground)
	notice.forward = forward * signf(forward.dot(aim))
	notice.pose = pose
	notice.layout = footing_recovery.obstacle_layout()
	notice.route = await _opening_inset(pose, at, notice.forward, inward, budget)


func _take_rise_response(footing: Dictionary) -> bool:
	if (rise_response.get("route", {}).is_empty() or rise_response.at != origin
			or rise_response.from != direction or rise_response.pose != footing.pose
			or rise_response.layout != footing_recovery.obstacle_layout()):
		return false
	var target: Vector2 = room.runner.feet.global_position
	var deck_forward: Vector2 = room.second.global_transform.x.normalized()
	var planned_along := deck_forward.dot(Vector2(rise_response.route.at) - origin)
	if absf(planned_along) > 1.0 and planned_along * deck_forward.dot(target - _head()) < 0.0:
		return false
	var route: Dictionary = rise_response.route
	rise_response.clear()
	turn_approach_attempts["turn_lane"] = _route_snapshot(route_job, target, footing_recovery.obstacle_layout())
	return _start_turn_setup({"reposition": route})


func _opening_inset(pose: Dictionary, at: Vector2, forward: Vector2, inward: Vector2, budget: Dictionary) -> Dictionary:
	# The shortened, low step keeps the joints in reach when an idle arm is
	# already near full extension beside the deck rim. Bring the tail clear
	# into the deck's middle before testing the turn from the new support.
	var across: float = absf(room.second.to_local(at).y)
	var toward_middle := minf(120.0, across + 12.0)
	for reach: float in [toward_middle, maxf(36.0, across - 16.0), 36.0]:
		for axis: Vector2 in [inward, (forward + inward).normalized()]:
			var waypoints: Array[Vector2] = []
			var steps := ceili(reach / 12.0)
			for step in range(1, steps + 1):
				waypoints.append(at + axis * (reach * step / steps))
			var offset := await _turn_step_path(pose, at, waypoints, budget, false, 1, 0.33)
			if not offset.is_empty():
				offset.plans_turn = true
				return offset
	return {}


func _prepare_opening_lane(id: int, footing: Dictionary, at: Vector2, from: int) -> void:
	var target: Vector2 = room.runner.feet.global_position
	await get_tree().physics_frame
	var valid := func() -> bool:
		return (route_job == id and route_pending and route_turn_setup and pursue_player and is_inside_tree()
			and room.stage == room.Stage.COMBAT and origin == at and _both_planted()
			and target.distance_to(room.runner.feet.global_position) <= 2.0 * RETRY_TARGET_DRIFT)
	if not valid.call():
		return
	_record_blocked_shuffle_contacts(footing, at, from)
	var local: Vector2 = room.second.to_local(at)
	var inward: Vector2 = room.second.global_transform.y.normalized() * (-1.0 if local.y >= 0.0 else 1.0)
	var deadline := Engine.get_physics_frames() + 12
	var clock := [Time.get_ticks_usec() + OPENING_TURN_BUDGET_USEC]
	var budget := func() -> bool:
		if Time.get_ticks_usec() >= clock[0]:
			await get_tree().physics_frame
			clock[0] = Time.get_ticks_usec() + OPENING_TURN_BUDGET_USEC
		return Engine.get_physics_frames() < deadline and valid.call()
	var timely := func() -> bool: return Engine.get_physics_frames() < deadline and valid.call()
	var step_budget := {"until": clock[0], "valid": timely, "slice_usec": OPENING_TURN_BUDGET_USEC}
	var forward: Vector2 = room.second.global_transform.x.normalized()
	if forward.dot(target - _head()) < 0.0:
		forward = -forward
	var close_to_rim := absf(local.y) >= RIM_STEP_BAND - 12.0
	var lane := {}
	if close_to_rim:
		var inset := await _opening_inset(footing.pose, at, forward, inward, step_budget)
		if not inset.is_empty():
			lane = {"reposition": inset}
	else:
		lane = await _turn_lane(budget, footing, at, from, wanted, target, inward, step_budget, true)
	if lane.is_empty() and not close_to_rim and await budget.call():
		var diagonal := (forward + inward).normalized()
		for axis: Vector2 in [forward, diagonal, inward, -forward]:
			var offset := await _turn_step_path(footing.pose, at, [at + axis * 17.0], step_budget, true)
			if not offset.is_empty():
				offset.plans_turn = true
				lane = {"reposition": offset}
				break
	if not lane.is_empty() and valid.call():
		turn_approach_attempts["turn_lane"] = _route_snapshot(id, target, footing_recovery.obstacle_layout())
		_start_turn_setup(lane)


func _record_blocked_shuffle_contacts(footing: Dictionary, at: Vector2, from: int) -> void:
	for claw: String in ["_L", "_R"]:
		var key := ART.motion_key("shuffle", from, claw)
		if _known_turn_blocked(key, at) or not _joins_motion(footing.pose, footing.world, key, 0, at):
			continue
		var side := int(claw == "_R")
		var hand: String = ART.SIDES[side]
		for index in range(1, ART.motion_count(key)):
			var pose := ART.motion_pose(key, index)
			if not pose[hand].planted or ART.motion_pose(key, index - 1)[hand].planted:
				continue
			var root := at + ART.motion_offset(key, index) * pixel_scale
			var toes := _world(root, 0.0) * ART.tips(pose, side)
			var blocked := _blocked_foot(toes, root)
			if not blocked.is_empty():
				var wall := terrain.wall_sweep(blocked.point, blocked.point, blocked.radius)
				_remember_turn(key, index, at, _obstacle(wall, hand + "_plant", blocked.point), false)
				break


func _start_turn_setup(plan: Dictionary) -> bool:
	if plan.has("reposition"):
		var next: Dictionary = plan.duplicate()
		next.erase("reposition")
		var move: Dictionary = plan.reposition
		if not next.is_empty():
			move.turn_setup = next
		_clear_route_queries()
		flank_search_id += 1
		var accepted := _accept_flank_step(flank_search_id, move, art.footing_snapshot(), null, room.runner.feet.global_position)
		if accepted and opening_active:
			_set_opening_stage(OpeningStage.YIELD)
		return accepted
	if plan.has("resume_phase"):
		if _offer_melee():
			return true
		var offset: Vector2 = room.runner.feet.global_position - _head()
		if _sector(offset) != direction:
			return false
		wanted = direction
		var phase: int = plan.resume_phase
		if phase >= 0 and _footing_joins(_walk_key(), phase) and _can_walk_half(_walk_key(), phase):
			_begin_motion(State.WALK, _walk_key(), phase)
			return true
		return false
	var first: String = plan.get("lead_in", plan.get("shuffle", plan.clip))
	if not _footing_joins(first, 0):
		return false
	if opening_active:
		_set_opening_stage(OpeningStage.TURN)
	if plan.has("lead_in"):
		_begin_motion(State.START, plan.lead_in, 0, {"phase": WALK_HALF, "turn_setup": plan})
	elif plan.has("shuffle"):
		_begin_shuffle(plan)
	else:
		_begin_selected_turn(plan)
	return true


func _plan_turn_setup(budget: Callable, footing: Dictionary, at: Vector2, from: int, to: int) -> Dictionary:
	var target: Vector2 = room.runner.feet.global_position
	if (not opening_active and footing.material == null and room.skills.recoveries > 0
			and _head().distance_to(target) <= room.skills.CLOSE_COVER_DISTANCE):
		if _heading_distance(from, to) >= 2:
			# Try one checked 45-degree plant before searching for another
			# attack position. Reacquire a circling player when this plant ends.
			var adjacent := await _plan_adjacent_turn(budget, footing, at, from, to, true)
			if not adjacent.is_empty() or not await budget.call():
				return adjacent
		# The dodge may have placed the player alongside the same arm. Look
		# for a reachable strike with both planted hands before a long turn search.
		var job := route_job
		var current := func() -> bool:
			return (route_job == job and pursue_player
				and origin == at and room.stage == room.Stage.COMBAT
				and target.distance_to(room.runner.feet.global_position) <= RETRY_TARGET_DRIFT)
		var samples := {"until": Time.get_ticks_usec() + ROUTE_BUDGET_USEC, "valid": current}
		var away := _sector(_head() - target)
		for radius: float in [18.0, 36.0]:
			for offset: int in [0, 1, -1, 2, -2, 3, -3, 4]:
				if not await flank_step._budget_ready(samples):
					break
				var end := at + Vector2.from_angle((away + offset) * STEP) * radius
				var world := _world(end, 0.0)
				if not stance_fits(footing.pose, world) or not room.skills.melee_after_step(world, from, footing.pose, 0.6):
					continue
				var strike := await _turn_step_path(footing.pose, at, [end], samples, false, 2, 0.55)
				if not strike.is_empty() and current.call():
					return {"reposition": strike}
		# No reachable swing here. Yield the landing to normal retreat/chase
		# if a checked turn also fails; don't hold it for the large detour scan.
		var turn_deadline := Engine.get_physics_frames() + 12
		var turn_budget := func() -> bool:
			return Engine.get_physics_frames() < turn_deadline and await budget.call()
		return await _plan_turn_from_support(turn_budget, footing, at, from, to)
	var normal := await _plan_turn_from_support(budget, footing, at, from, to)
	if opening_active or not normal.is_empty() or footing.material != null or not await budget.call():
		return normal
	var local: Vector2 = room.second.to_local(at)
	var inward: Vector2 = room.second.global_transform.y.normalized() * (-1.0 if local.y >= 0.0 else 1.0)
	var body := ART.sections_from_pose(footing.pose)
	var from_body: PackedVector2Array = footing.world * body
	var job := route_job
	var valid := func() -> bool:
		return (route_job == job and pursue_player and room.stage == room.Stage.COMBAT and origin == at
			and room.runner.feet.global_position.distance_to(target) <= RETRY_TARGET_DRIFT)
	var step_budget := {"until": Time.get_ticks_usec() + ROUTE_BUDGET_USEC, "valid": valid}
	var deadline := Engine.get_physics_frames() + 24
	var enough_time := func() -> bool:
		return Engine.get_physics_frames() < deadline and await budget.call()
	var along_deck: Vector2 = room.second.global_transform.x.normalized()
	var toward := along_deck * signf(along_deck.dot(target - at))
	for bias: Vector2 in [toward * 32.0 + inward * 24.0, -toward * 32.0 + inward * 24.0]:
		var end := at + bias
		var plan := _pursuit_from(footing, end, from, target)
		if plan.is_empty():
			continue
		var path := await _turn_step_path(footing.pose, at, [end], step_budget)
		if not path.is_empty():
			plan.reposition = path
			return plan
	# A short reposition is enough when only a toe is too close to the rim.
	for length: float in [18.0, 29.0]:
		for turn: float in [0.0, -PI / 4.0, PI / 4.0, -PI / 2.0, PI / 2.0, -PI * 0.75, PI * 0.75, PI]:
			if not await enough_time.call():
				break
			var end := at + inward.rotated(turn) * length
			var world := _world(end, 0.0)
			if not stance_fits(footing.pose, world) or not terrain.first_body_wall(from_body, world * body).is_empty():
				continue
			var shifted := footing.duplicate()
			shifted.world = world
			var head := world * ART.socket(footing.pose.head_ground)
			var desired := _desired_heading(target - head, to)
			var next := await _plan_turn_from_support(enough_time, shifted, end, from, desired, false)
			if next.is_empty():
				continue
			step_budget.until = Time.get_ticks_usec() + ROUTE_BUDGET_USEC
			var cells := await flank_step._step(footing.pose, at, end, 0, step_budget)
			if not cells.is_empty():
				next.reposition = {"cells": cells, "at": end, "chase": true, "side": -1,
					"end": Vector4i(roundi(end.x / 5.0), roundi(end.y / 5.0), from, 0)}
				return next
	return await _turn_lane(budget, footing, at, from, to, target, inward, step_budget)


func _pursuit_from(footing: Dictionary, end: Vector2, heading: int, target: Vector2) -> Dictionary:
	var world := _world(end, 0.0)
	var head := world * ART.socket(footing.pose.head_ground)
	if _sector(target - head) != heading or not stance_fits(footing.pose, world):
		return {}
	if room.skills.melee_after_step(world, heading, footing.pose, 0.60):
		return {"resume_phase": -1}
	var walk := ART.motion_key("walk", heading)
	for phase: int in [0, WALK_HALF]:
		if not _joins_motion(footing.pose, world, walk, phase, end):
			continue
		var next := _end_of_half(walk, phase, end)
		var next_head := next + ART.socket(ART.motion_pose(walk, WALK_HALF - phase).head_ground) * pixel_scale
		if head.distance_to(target) - next_head.distance_to(target) >= 6.0 and _preflight(walk, phase, WALK_HALF, end):
			return {"resume_phase": phase}
	return {}


func _turn_lane(budget: Callable, footing: Dictionary, at: Vector2, from: int, to: int,
		target: Vector2, inward: Vector2, step_budget: Dictionary, opening := false) -> Dictionary:
	var forward: Vector2 = room.second.global_transform.x.normalized()
	if forward.dot(target - at) < 0.0:
		forward = -forward
	var body := ART.sections_from_pose(footing.pose)
	var from_body: PackedVector2Array = footing.world * body
	# Clear the valve along the deck before making space for the tail swing.
	# Both legs use the same rigid-arm stepping solver as other valve detours.
	for axis: Vector2 in [forward, -forward]:
		for along: float in ([108.0] if opening else [108.0, 72.0, 144.0]):
			if not await budget.call():
				return {}
			var corner := at + along * axis
			var corner_world := _world(corner, 0.0)
			var corner_body := corner_world * body
			if not stance_fits(footing.pose, corner_world) or not terrain.first_body_wall(from_body, corner_body).is_empty():
				continue
			for across: float in ([48.0] if opening else [48.0, 36.0, 24.0]):
				if not await budget.call():
					return {}
				var end := corner + (axis + inward) * across
				var world := _world(end, 0.0)
				if not stance_fits(footing.pose, world) or not terrain.first_body_wall(corner_body, world * body).is_empty():
					continue
				var shifted := footing.duplicate()
				shifted.world = world
				var desired := _desired_heading(target - world * ART.socket(footing.pose.head_ground), to)
				if opening:
					if (world * ART.socket(footing.pose.head_ground)).distance_squared_to(target) >= (footing.world * ART.socket(footing.pose.head_ground)).distance_squared_to(target):
						continue
					var checked := await _turn_step_path(footing.pose, at, [corner, end], step_budget, true)
					if not checked.is_empty():
						checked.plans_turn = true
						return {"reposition": checked}
					continue
				var turn := await _plan_turn_from_support(budget, shifted, end, from, desired, false)
				if turn.is_empty():
					continue
				step_budget.until = Time.get_ticks_usec() + ROUTE_BUDGET_USEC
				var path := await _turn_step_path(footing.pose, at, [corner, end], step_budget)
				if path.is_empty():
					continue
				turn.reposition = path
				return turn
	return {}


func _turn_step_path(pose_at: Dictionary, at: Vector2, waypoints: Array[Vector2], budget: Dictionary,
		opening_half := false, ready_steps := 2, lift_scale := 1.0) -> Dictionary:
	var landings := PackedVector2Array()
	var previous := at
	var shape := ART.sections_from_pose(pose_at)
	for point in waypoints:
		var start := previous
		var steps := maxi(1, ceili(start.distance_to(point) / 18.0))
		for i in range(1, steps + 1):
			if not await flank_step._budget_ready(budget):
				return {}
			var end := start.lerp(point, float(i) / steps)
			var world := _world(end, 0.0)
			if not stance_fits(pose_at, world) or not terrain.first_body_wall(
					_world(previous, 0.0) * shape, world * shape).is_empty():
				return {}
			landings.append(end)
			previous = end
	# Keep two checked steps ready while the existing flank solver checks
	# the rest. Every presented cell is swept again against the live terrain.
	var cells: Array[Dictionary] = []
	var leading := 0
	var cursor := at
	var buffered := mini(1 if opening_half else ready_steps, landings.size())
	for i in buffered:
		var piece := await flank_step._step(pose_at, cursor, landings[i], leading, budget, -1, opening_half, lift_scale)
		if piece.is_empty():
			return {}
		cells.append_array(piece)
		leading = int(piece[0].lift[1] > 0.0)
		cursor = landings[i]
	var goal := landings[-1]
	return {"cells": cells, "landings": landings.slice(buffered - 1), "leading": leading,
		"at": goal, "chase": true, "side": -1, "opening_half": opening_half, "lift_scale": lift_scale,
		"end": Vector4i(roundi(goal.x / 5.0), roundi(goal.y / 5.0), direction, 0)}


func _plan_footed_turn(budget: Callable, footing: Dictionary, at: Vector2, from: int, to: int,
		remember := true) -> Dictionary:
	var direct := await _aligned_turn(budget, footing.pose, footing.world, at, from, to, remember)
	if not direct.is_empty() or not await budget.call():
		return direct
	var walk := ART.motion_key("walk", from)
	var lead_in := ""
	if not _joins_motion(footing.pose, footing.world, walk, WALK_HALF, at):
		lead_in = ART.motion_key("start", from, "_17")
		if not _joins_motion(footing.pose, footing.world, lead_in, 0, at):
			return {}
		var blocked := await _turn_path_blockage(budget, lead_in, at)
		if not blocked.is_empty():
			return {}
		var last := ART.motion_count(lead_in) - 1
		at = _motion_end(lead_in, at, last)
		footing = {"pose": ART.motion_pose(lead_in, last), "world": _world(at, 0.0)}
		if not _joins_motion(footing.pose, footing.world, walk, WALK_HALF, at):
			return {}
	var best := {}
	var order := ["_R", "_L"] if posmod(to - from, 8) > 4 else ["_L", "_R"]
	for claw: String in order:
		if not await budget.call():
			return {}
		var key := ART.motion_key("shuffle", from, claw)
		if _known_turn_blocked(key, at) or not _joins_motion(footing.pose, footing.world, key, 0, at):
			continue
		var blocked := await _turn_path_blockage(budget, key, at)
		if not blocked.is_empty():
			if remember and blocked.has("frame"):
				_remember_turn(key, blocked.frame, at, blocked, false)
			continue
		var last := ART.motion_count(key) - 1
		var end := _motion_end(key, at, last)
		var turn := await _aligned_turn(budget, ART.motion_pose(key, last), _world(end, 0.0), end, from, to, remember)
		if not turn.is_empty() and (best.is_empty() or turn.remaining < best.remaining):
			best = turn
			best.shuffle = key
			best.shuffle_origin = at
			if best.remaining == 0:
				break
	if not best.is_empty() and not lead_in.is_empty():
		best.lead_in = lead_in
	return best


func _turn_candidates(at: Vector2, from: int, to: int) -> Array[Dictionary]:
	var clockwise := posmod(to - from, 8)
	var steps := mini(clockwise, 8 - clockwise)
	var preferred := 1 if clockwise <= 4 else -1
	var candidates: Array[Dictionary] = []
	for side: int in [preferred, -preferred]:
		for size in range(4, 0, -1):
			var heading := posmod(from + side * size, 8)
			var remaining := _heading_distance(heading, to)
			if remaining >= steps:
				continue
			var keys := ART.compact_choices(from, heading)
			if size == 1:
				keys.append(ART.motion_key("turn", from, "_" + ART.DIRECTIONS[heading]))
			for key: String in keys:
				if size != 4 or key.contains("_CCW") == (side < 0):
					candidates.append({"clip": key, "dir": heading, "side": side, "at": at,
						"remaining": remaining, "wanted": to})
	candidates.sort_custom(func(a, b): return a.remaining * 2 + int(a.side != preferred) < b.remaining * 2 + int(b.side != preferred))
	return candidates


func _aligned_turn(budget: Callable, pose_at: Dictionary, world: Transform2D, at: Vector2,
		from: int, to: int, remember: bool) -> Dictionary:
	var target: Vector2 = room.runner.feet.global_position
	var obstacles := footing_recovery.obstacle_layout()
	for candidate in _turn_candidates(at, from, to):
		if not await budget.call():
			return {}
		var key: String = candidate.clip
		if _known_turn_blocked(key, at) or not _joins_motion(pose_at, world, key, 0, at):
			continue
		var blocked := await _turn_path_blockage(budget, key, at)
		if not blocked.is_empty():
			if remember and blocked.has("frame"):
				_remember_turn(key, blocked.frame, at, blocked, false)
			continue
		var last := ART.motion_count(key) - 1
		if key.begins_with("compact/") and ART.compact_handoff(key, last) != candidate.dir:
			continue
		var end := _motion_end(key, at, last)
		if stance_fits(ART.motion_pose(key, last), _world(end, 0.0)):
			candidate.checked_target = target
			candidate.checked_obstacles = obstacles
			return candidate
	return {}


func _motion_end(key: String, at: Vector2, last: int) -> Vector2:
	if key.begins_with("shuffle/"):
		return at + ART.motion_offset(key, last) * pixel_scale
	for i in last:
		at = _motion_root(key, i, i + 1, at)
	return at


func _turn_path_blockage(budget: Callable, key: String, at: Vector2) -> Dictionary:
	var initial := at
	var roots := PackedVector2Array([at])
	for before in ART.motion_count(key) - 1:
		if not await budget.call():
			return {"cancelled": true}
		var next := before + 1
		var end := _motion_root(key, before, next, at, false, initial)
		var blocked := _body_edge_blockage(key, before, next, at, end)
		if not blocked.is_empty():
			blocked["frame"] = next
			return blocked
		roots.append(end)
		at = end
	for before in roots.size() - 1:
		if not await budget.call():
			return {"cancelled": true}
		var next := before + 1
		var blocked := _claw_edge_blockage(key, before, next, roots[before], roots[next])
		if not blocked.is_empty():
			blocked["frame"] = next
			return blocked
	return {}


func _motion_root(key: String, before: int, next: int, at: Vector2, live := false, initial := Vector2.INF) -> Vector2:
	if key.begins_with("shuffle/"):
		if live:
			initial = transfer.start_origin
		elif not initial.is_finite():
			initial = at - ART.motion_offset(key, before) * pixel_scale
		return initial + ART.motion_offset(key, next) * pixel_scale
	if key.begins_with("turn/") or key.begins_with("compact/"):
		return _anchored_shuffle_root(key, before, next, at, live)
	return at + ART.motion_delta(key, before) * pixel_scale


func _anchored_shuffle_root(key: String, before: int, next: int, at: Vector2, live: bool) -> Vector2:
	var from_pose := ART.motion_pose(key, before)
	var to_pose := ART.motion_pose(key, next)
	for side in 2:
		var name: String = ART.SIDES[side]
		if not from_pose[name].planted or not to_pose[name].planted:
			continue
		var contacts := pins[side] if live and pins[side].size() == 3 else _world(at, 0.0) * ART.tips(from_pose, side)
		var tips := ART.tips(to_pose, side)
		var correction := Vector2.ZERO
		# The three sockets differ slightly after rounding. Use their mean
		# translation to preserve the authored claw as a rigid piece.
		for toe in contacts.size():
			correction += (contacts[toe] - at) - tips[toe] * pixel_scale
		return at + correction / contacts.size()
	return at + ART.motion_delta(key, before) * pixel_scale


func _begin_shuffle(plan: Dictionary) -> void:
	_begin_motion(State.SHUFFLE, plan.shuffle, 0, {"turn_setup": plan, "start_origin": origin})


func _begin_selected_turn(plan: Dictionary) -> void:
	turn_destination = plan.wanted
	turn_side = plan.side
	_begin_motion(State.TURN, plan.clip, 0, plan.duplicate())


func _try_turn_inset(phase: int) -> bool:
	if not _player_needs_turn() or not _both_planted() or phase not in [0, WALK_HALF]:
		return false
	var local: Vector2 = room.second.to_local(origin)
	if absf(local.y) <= 36.0 or not _footing_joins(_walk_key(), phase):
		return false
	# A half-step is only useful here if it creates more room to turn on the deck.
	for move: String in ["forward", "back"]:
		var step := escape_planner.next_move(origin, direction, phase, move)
		if step.is_empty() or absf(room.second.to_local(step.at).y) >= absf(local.y) - 6.0:
			continue
		_begin_motion(State.WALK, step.clip, phase, {"back": move == "back"})
		return true
	return false


func _plan_turn_approach(at: Vector2, phase: int) -> bool:
	var target: Vector2 = room.runner.feet.global_position
	var key := Vector3i(direction, wanted, phase)
	var prior: Dictionary = turn_approach_attempts.get(key, {})
	var layout := footing_recovery.obstacle_layout()
	if (prior.is_empty() or at.distance_squared_to(prior.at) >= 16.0
			or target.distance_squared_to(prior.target) >= RETRY_TARGET_DRIFT * RETRY_TARGET_DRIFT or prior.layout != layout):
		prior = {"at": at, "target": target, "layout": layout, "ends": [], "exhausted": false}
		turn_approach_attempts[key] = prior
	if prior.exhausted:
		return false
	var result: Variant = _route_query(["turn", at, direction, wanted, phase],
		escape_planner.turn_approach.bind(at, direction, phase, target, prior.ends.duplicate()))
	if result == null:
		return false
	var plan: Dictionary = result
	if plan.is_empty():
		prior.exhausted = true
		return false
	prior.ends.append(plan.end)
	escape_moves.assign(plan.moves)
	escape_target = target
	return true


func _recover_to_turn(phase: int) -> bool:
	if not _large_turn_pending() or footing_recovery.attempted("turn_footing", false):
		return false
	var walk := _walk_key()
	var joined := _idle_joins(art.footing_snapshot()) if phase < 0 else _footing_joins(walk, phase)
	if not _both_planted() or not joined:
		return false
	var target: Vector2 = room.runner.feet.global_position
	var goal := func(world: Transform2D, pose_at: Dictionary) -> bool:
		if room.skills.melee_after_step(world, direction, pose_at, 1.0):
			return true
		var desired := _sector(target - world * ART.socket(pose_at.head_ground))
		if phase < 0:
			var start := ART.motion_key("start", direction, "_01")
			var last := ART.motion_count(start) - 1
			if not _preflight(start, 0, last, world.origin):
				return false
			world.origin += ART.socket(ART.motion_pose(start, last).root_offset) * pixel_scale
		elif phase != 0:
			var settle := escape_planner.next_move(world.origin, direction, phase, "settle")
			if settle.is_empty():
				return false
			world.origin = settle.at
		var turn := compact_turn_at(world.origin, direction, desired, false)
		return not turn.is_empty() and _compact_exit_ready(turn, world, target)
	retreat_from = art.footing_snapshot()
	var turn: Variant = _route_query(["turn_footing", origin, direction, wanted, phase, frame],
		footing_recovery.extract.bind(retreat_from, true, goal))
	if turn == null:
		return route_pending
	retreat_cells.assign(turn)
	if retreat_cells.is_empty():
		footing_recovery.failed("turn_footing", -1, {}, false)
		return false
	if phase != 0:
		escape_target = target
		escape_moves.assign([{"move": "turn_start" if phase < 0 else "settle", "phase": phase, "dir": direction},
			{"move": "turn_ready", "phase": 0, "dir": direction}])
	state = State.RETREAT
	held_footing = true
	turn_reseat = true
	age = 0.0
	return true


func _compact_exit_ready(turn: Dictionary, world: Transform2D, target: Vector2) -> bool:
	var pose_at := ART.motion_pose(turn.clip, ART.motion_count(turn.clip) - 1)
	if room.skills.melee_after_step(world, turn.dir, pose_at, 2.6):
		return true
	var offset := target - world * ART.socket(pose_at.head_ground)
	if absf(Vector2.from_angle(turn.dir * STEP).angle_to(offset)) <= STEP * 0.5 + HEADING_MARGIN:
		return true
	var aimed := _sector(offset)
	if _heading_distance(turn.dir, aimed) >= 2:
		return not compact_turn_at(world.origin, turn.dir, aimed, false).is_empty()
	var turn45 := ART.motion_key("turn", turn.dir, "_" + ART.DIRECTIONS[aimed])
	var last := ART.motion_count(turn45) - 1
	var end := world.origin + ART.socket(ART.motion_pose(turn45, last).root_offset) * pixel_scale
	return _turn_clear(turn45, world.origin, last, false) and _has_room_to_stop(aimed, 0, end)


func _walk_boundary(phase: int) -> void:
	if opening_active:
		_enter_idle(0.0, art.footing_snapshot())
		_tick_opening(_combat_target(pursue_player))
		return
	if not pursue_player:
		_stop(phase)
		return
	if not room.preview_movement_only:
		if _both_planted():
			_update_wanted()
		_combat_boundary(phase)
		return
	if _next_escape():
		return
	var walk := _walk_key()
	var needs_turn := _player_needs_turn()
	var continuing_turn := state == State.TURN and needs_turn
	if _try_cover_pivot(phase):
		return
	var stop_distance: float = room.crawl_stop_distance if room.preview_movement_only else PRESSURE_STOP_DISTANCE
	if (not continuing_turn and _offer_attack(true)) or (_player_distance() <= stop_distance and not needs_turn):
		_stop(phase)
		return
	var can_walk := _can_walk_half(walk, phase)
	if phase == 0 and (needs_turn or not can_walk):
		var turn := _pick_turn(origin)
		if not turn.is_empty():
			turn_destination = wanted
			turn_side = turn.side
			_begin_motion(State.TURN, turn.clip, 0, turn)
			return
	var recenter := not can_walk and _roomier_backstep(phase)
	var retreating: bool = needs_turn and not can_walk and transfer.get("back", false)
	if (needs_turn and can_walk and _backstep_opens_turn(walk, phase)) or (
			((needs_turn and _heading_distance(direction, wanted) >= 2) or recenter or retreating)
			and _can_backtrack(phase)):
		_backstep(phase)
		return
	if can_walk:
		_begin_motion(State.WALK, walk, phase)
		return
	_stop(phase, true)


func _combat_boundary(phase: int) -> void:
	_choose_combat_move(phase)
	if route_pending and not route_resume.is_valid():
		route_resume = _walk_boundary.bind(phase)


func _choose_combat_move(phase: int) -> void:
	if _offer_landed_attack():
		return
	# Keep the existing short replacement step beside the rim when its
	# support just touched down and only one direction sector is missing.
	var rim_touchdown: bool = (phase == WALK_HALF and _heading_distance(direction, wanted) == 1
		and absf(room.second.to_local(origin).y) >= RIM_STEP_BAND)
	if _next_escape() or (not rim_touchdown and (_try_footed_turn() or _try_turn_inset(phase))) or _start_flank_step():
		return
	var feet: Vector2 = room.runner.feet.global_position
	var midrange: bool = _player_distance() <= 205.0 and room.combat.cast_wall(_head(), feet).is_empty()
	if midrange and _take_direct_chase(phase):
		return
	if approach_gain >= 28.0 and _offer_attack():
		return
	if not midrange and _take_direct_chase(phase):
		return
	var target := feet
	if has_cover_flank(target) and room.combat.cast_wall(_head(), target).is_empty() and _offer_attack():
		return
	if _start_flank_step(true):
		return
	if _large_turn_pending() and _footing_joins(_walk_key(), phase) and _plan_turn_approach(origin, phase) and _next_escape():
		return
	if route_pending:
		return
	if _recover_to_turn(phase):
		return
	if (_plan_cover_flank(origin, phase) and _next_escape()) or route_pending or _try_cover_pivot(phase):
		return
	if state == State.START and transfer.has("withdrawing") and _recover_half_step(phase):
		return
	if state == State.START and transfer.get("opening", false):
		var opening := _opening_step(phase, transfer.get("close_step", false))
		if not opening.is_empty():
			_take_opening_step(phase, opening)
			return
	var needs_turn := _player_needs_turn()
	if not needs_turn or (state != State.TURN and not _turn_after_step()):
		if _offer_attack():
			return
		if attack_window != room.skills.try_start and _offer_attack(true):
			_stop(phase)
			return
	var close: bool = not needs_turn and (_player_distance() <= PRESSURE_STOP_DISTANCE or transfer.get("close_step", false))
	if close:
		var step := _opening_step(phase, true)
		if not step.is_empty():
			_take_opening_step(phase, step)
		elif _footing_joins(_walk_key(), phase) and _plan_escape(origin, phase) and _next_escape():
			return
		elif not route_pending:
			_stop(phase)
		return
	var walk := _walk_key()
	var can_walk := _can_walk_half(walk, phase)
	if not needs_turn and can_walk:
		_begin_motion(State.WALK, walk, phase)
		return
	var turn := _pick_turn(origin)
	if not turn.is_empty():
		if phase == 0 and _footing_joins(turn.clip, 0):
			turn_destination = wanted
			turn_side = turn.side
			_begin_motion(State.TURN, turn.clip, 0, turn)
			return
		if _stop_fits(direction, phase, origin):
			_stop(phase)
			return
	var step := _opening_step(phase, _large_turn_pending())
	if not step.is_empty():
		_take_opening_step(phase, step)
		return
	if _footing_joins(walk, phase) and _plan_escape(origin, phase) and _next_escape():
		return
	if not route_pending:
		_stop(phase, true)


func _take_opening_step(phase: int, step: Dictionary) -> void:
	backtrack_from = origin
	backtrack_target = room.runner.feet.global_position
	_begin_motion(State.WALK, _walk_key(), phase, step)


func _opening_step(phase: int, melee_only := false) -> Dictionary:
	var walk := _walk_key()
	var end_phase := WALK_HALF - phase
	var best := {}
	var best_inset := INF
	for back in [true, false]:
		var end := 2.0 * origin - _end_of_half(walk, end_phase, origin) if back else _end_of_half(walk, phase, origin)
		if end.distance_squared_to(backtrack_from) <= RETRY_ROOT_DRIFT * RETRY_ROOT_DRIFT:
			continue
		if not (_can_backtrack(phase) if back else _can_walk_half(walk, phase)):
			continue
		var world := _world(end, 0.0)
		var end_pose := ART.motion_pose(walk, end_phase)
		var hull := world * ART.sections_from_pose(end_pose)
		var target: Vector2 = room.runner.feet.global_position
		var melee: bool = attack_window == room.skills.try_start and room.skills.melee_after_step(
			world, direction, end_pose, WALK_HALF / ART.motion_fps(walk) / PRESSURE_MOVE_RATE)
		var inset := absf(room.second.to_local(end).y)
		var away_from_rail: bool = back and absf(room.second.to_local(origin).y) >= 92.0 and (
			absf(room.second.to_local(origin).y) - inset >= 16.0)
		var closing: bool = not back and _player_distance() - hull[0].distance_to(target) >= 16.0
		if not melee and (melee_only or (not away_from_rail and not closing and not _step_opens_turn(end, end_phase))):
			continue
		if inset < best_inset:
			best_inset = inset
			best = {"back": back}
	return best


func _step_opens_turn(at: Vector2, phase: int) -> bool:
	if phase != 0:
		var start := ART.motion_key("start", direction, "_01")
		if not _stop_fits(direction, phase, at) or not _preflight(start, 0, ART.motion_count(start) - 1, at):
			return false
	return not _pick_turn(at).is_empty()


func _try_cover_pivot(phase: int) -> bool:
	if not pursue_player or not cover_pivot.ready_to_try() or not _both_planted():
		return false
	if phase != 0 and not _stop_fits(direction, phase, origin):
		return false
	var pivot := cover_pivot.pick()
	if pivot.is_empty():
		return false
	if phase == 0:
		cover_pivot.begin()
		_begin_motion(State.PIVOT, pivot.clip, 0, pivot)
	else:
		_stop(phase)
	return true


func _stop(phase: int, blocked := false) -> void:
	if blocked and state == State.START and not room.preview_movement_only:
		footing_recovery.failed("route/" + clip, -1, {"part": "route", "reason": "start_without_departure"}, false)
	stopped_for_route = blocked
	if blocked:
		blocked_target = room.runner.feet.global_position
	var key := ART.motion_key("stop", direction, _phase_suffix(phase))
	var can_idle: bool = room.preview_movement_only or _idle_fits(0)
	if not can_idle or not _stop_fits(direction, phase, origin):
		if room.preview_movement_only:
			if not transfer.get("back", false) and _can_backtrack(phase):
				_backstep(phase)
				return
			clip = _walk_key()
			frame = phase
			_hold()
			return
		if pursue_player and _footing_joins(_walk_key(), phase) and (
				blocked or not can_idle):
			if _plan_escape(origin, phase) and _next_escape():
				return
			if route_pending:
				route_resume = _stop.bind(phase, blocked)
				return
		if pursue_player and _nearby_low_valve() != null:
			if _recover_half_step(phase) or _begin_footing_retreat(true):
				return
		if transfer.has("withdrawing") and _begin_footing_retreat():
			return
		# Keep the actual cell. The nominal walk/stop handoff can already
		# be outside the legal floor when a turn ends beside a valve.
		transfer["phase"] = phase
		_hold()
		return
	stop_count += 1
	_begin_motion(State.STOP, key, 0, {"phase": phase})


func _end_of_half(key: String, phase: int, at: Vector2) -> Vector2:
	for i in range(phase, phase + WALK_HALF):
		at += ART.motion_delta(key, i) * pixel_scale
	return at


func _can_walk_half(key: String, phase: int) -> bool:
	var at := _end_of_half(key, phase, origin)
	return (at.distance_squared_to(backtrack_from) > 0.25 and _has_room_to_stop(direction, WALK_HALF - phase, at)
		and _preflight(key, phase, WALK_HALF, origin))


func _has_room_to_stop(heading: int, phase: int, at: Vector2) -> bool:
	var local: Vector2 = room.second.to_local(at)
	if absf(local.y) <= 110.0 and local.x > room.combat.near_line.position.x + 140.0 and local.x < room.combat.far_line.position.x - 140.0:
		return true
	return _stop_fits(heading, phase, at)


func _stop_fits(heading: int, phase: int, at: Vector2) -> bool:
	var stop := ART.motion_key("stop", heading, _phase_suffix(phase))
	return _preflight(stop, 0, ART.motion_count(stop) - 1, at)


func _backstep_opens_turn(walk: String, phase: int) -> bool:
	var next_phase := WALK_HALF - phase
	var forward := _end_of_half(walk, phase, origin)
	# Compare a short escape with the forward cul-de-sac, not just with
	# the first half-step that happens to fit.
	if _preflight(walk, next_phase, WALK_HALF, forward) or not _pick_turn(forward).is_empty():
		return false
	var retreat := origin * 2.0 - _end_of_half(walk, next_phase, origin)
	return not _pick_turn(retreat).is_empty() and _can_backtrack(phase)


func _backstep(phase: int) -> void:
	backtrack_from = origin
	backtrack_target = room.runner.feet.global_position
	_begin_motion(State.WALK, _walk_key(), phase, {"back": true})


func _roomier_backstep(phase: int) -> bool:
	var deck_y := absf(room.second.to_local(origin).y)
	if deck_y < 92.0:
		return false
	var walk := _walk_key()
	var retreat := origin - (_end_of_half(walk, WALK_HALF - phase, origin) - origin)
	return absf(room.second.to_local(retreat).y) < deck_y - 8.0


func _can_backtrack(phase: int) -> bool:
	var walk := _walk_key()
	var at := origin
	for i in range(phase, phase - WALK_HALF, -1):
		var before := posmod(i, 32)
		var next := posmod(i - 1, 32)
		var goal := at - ART.motion_delta(walk, next) * pixel_scale
		if not _edge_clear(walk, before, next, at, goal):
			return false
		at = goal
	return _stop_fits(direction, WALK_HALF - phase, at)


func _begin_motion(next: State, key: String, index: int, info := {}) -> void:
	_clear_route_queries()
	var enter_walk := state == State.IDLE and next == State.WALK and index == 0 and info.is_empty()
	var continuous := state == State.WALK and next == State.WALK and clip == key and frame == index and not recovering
	var remainder := age if continuous and transfer.get("back", false) == info.get("back", false) else 0.0
	held_footing = false
	state = next
	clip = key
	frame = index
	age = remainder
	transfer = info
	if enter_walk:
		transfer["check_entry"] = true
	if next == State.TURN:
		transfer["start_origin"] = origin
		if opening_active:
			opening_turn_segment = key
			opening_turn_from = direction
			opening_turn_target = room.runner.feet.global_position
			_set_opening_stage(OpeningStage.TURN)
	recovering = false
	trail.clear()
	_present()
	_update_pins()
	footing_recovery.remember(art.footing_snapshot(), direction)


func _tick_motion(dt: float) -> void:
	if transfer.erase("check_entry") and _large_turn_pending() and escape_moves.is_empty():
		if _offer_melee():
			return
		if _try_footed_turn():
			if route_pending:
				transfer["check_entry"] = true
			return
		if _plan_turn_approach(origin, frame) and _next_escape():
			return
		if route_pending:
			transfer["check_entry"] = true
			return
		if _recover_to_turn(frame):
			if route_pending:
				transfer["check_entry"] = true
			return
	age += dt
	var duration := 1.0 / ART.motion_fps(clip)
	while age + 0.000001 >= duration:
		age -= duration
		if recovering:
			_unwind()
			if state == State.HOLD or not recovering:
				return
			continue
		var back: bool = transfer.get("back", false)
		var next := posmod(frame - 1, 32) if back else (frame + 1) % ART.motion_count(clip)
		if next == 0 and state != State.WALK:
			_finish_clip()
			return
		var proposed := (origin - ART.motion_delta(clip, next) * pixel_scale if back else
			_motion_root(clip, frame, next, origin, true))
		if state == State.PIVOT:
			proposed = Vector2(transfer.pivot_start) + ART.pivot_offset(clip, next) * pixel_scale
		var obstruction := _edge_blockage(clip, frame, next, origin, proposed,
			transfer.get("withdrawing", -1), _claw_offset(frame), _claw_offset(next))
		var chain_plan := {}
		if obstruction.is_empty() and state == State.WALK and room.follow_body_trail():
			var authored := _hull(clip, direction, next, _world(proposed, 0.0))
			var before := _section_positions()
			# Authored reversal poses still cover steel-edge recovery. In open
			# walking, use the retained trail when it reaches the same step.
			chain_plan = body_chain.preview(before, authored[0], back, _chain_clear)
			if chain_plan.is_empty() and not back:
				obstruction = {"part": "body_trail", "kind": "edge", "point": authored[0]}
		if not obstruction.is_empty():
			escape_moves.clear()
			if transfer.has("claw_offsets"):
				# Reversing a retreat into the original overlap would put
				# the claw back inside the valve. Hold the last checked cell.
				obstruction["frame"] = next + 1
				footing_recovery.failed(clip, transfer.withdrawing, obstruction)
				_enter_idle(0.22, art.footing_snapshot())
				return
			if state == State.PIVOT:
				cover_pivot.leave(clip, frame, art.global_transform, false)
			elif state in [State.TURN, State.SHUFFLE] and not room.preview_movement_only:
				_remember_turn(clip, next, transfer.start_origin, obstruction, true)
			blocked_count += 1
			recovering = true
			age = 0.0
			return
		trail.append({"frame": frame, "origin": origin})
		var was_planted := _both_planted()
		_commit(next, proposed, chain_plan)
		if state == State.WALK and frame % WALK_HALF != 0 and pursue_player and not was_planted and _both_planted():
			_update_wanted()
			if _offer_melee() or (approach_gain >= 28.0 and _offer_attack()):
				return
		if state == State.WALK and frame % WALK_HALF == 0:
			if not back:
				half_count += 1
				if frame == 0:
					cycle_count += 1
			_walk_boundary(frame)
			return


func _finish_clip() -> void:
	match state:
		State.START:
			if transfer.has("turn_setup"):
				var plan: Dictionary = transfer.turn_setup
				if origin.distance_to(plan.shuffle_origin) <= pixel_scale and _footing_joins(plan.shuffle, 0):
					_begin_shuffle(plan)
					return
			var phase: int = transfer.phase
			if transfer.get("retreat", false) and _can_backtrack(phase):
				_backstep(phase)
			else:
				_walk_boundary(phase)
		State.SHUFFLE:
			_finish_shuffle()
		State.TURN:
			if clip.begins_with("compact/"):
				_finish_compact_turn(transfer.dir)
				return
			turns += 1
			previous_heading = direction
			direction = transfer.dir
			turn_history.append(clip.get_slice("/", 1))
			if direction == wanted:
				turn_side = 0
			backtrack_from = Vector2.INF
			_walk_boundary(0)
		State.STOP:
			if transfer.get("cover_brace", false) and _offer_melee():
				return
			if not room.preview_movement_only and not _idle_fits(0):
				recovering = true
				return
			if transfer.has("route_start") and not escape_moves.is_empty():
				if not room.preview_movement_only:
					_offer_melee()
					if state == State.ACTION:
						return
				_begin_motion(State.START, transfer.route_start, 0, {"phase": 0})
				return
			var replan_delay := 0.45 if room.preview_movement_only else 0.22
			_enter_idle(replan_delay if stopped_for_route else 0.0, art.footing_snapshot())
			if pursue_player:
				_offer_melee()
		State.PIVOT:
			cover_pivot.leave(clip, frame, art.global_transform, true)
			previous_heading = direction
			direction = transfer.dir
			var target: Vector2 = room.runner.feet.global_position
			if has_cover_flank(target) and room.combat.cast_wall(_head(), target).is_empty():
				# The pivot has already opened this lane. Decide from the new
				# footing before a cover search can send us behind the valve again.
				if _offer_melee() or _start_flank_step():
					return
				pressure_cover = null
				escape_moves.clear()
				if _offer_attack():
					return
			_walk_boundary(0)


func _finish_shuffle() -> void:
	var target := _combat_target(pursue_player)
	if target.is_finite() and _safe_support():
		_update_wanted()
		var plan: Dictionary = transfer.get("turn_setup", {})
		# A combat shuffle and its checked turn are one committed step. A
		# change of bearing queues the next move, while new obstructions still
		# invalidate this step. Opening restoration has its own facing contract.
		if (not opening_active or wanted == plan.get("wanted", -1)) and next_turn_segment_clear(plan, target):
			_begin_selected_turn(plan)
			return
	# Hold the real F12 stance. A stale endpoint must not snap into F1.
	_clear_route_queries()
	_enter_idle(0.0, art.footing_snapshot())
	if target.is_finite() and _safe_support():
		if opening_active:
			_tick_opening(target)
		else:
			_try_footed_turn()


func _turn_setup_current(plan: Dictionary, target: Vector2) -> bool:
	if not _safe_support():
		return false
	if plan.has("resume_phase"):
		return true
	if not plan.has("clip") or footing_recovery.obstacle_layout() != plan.get("checked_obstacles", []):
		return false
	var first: String = plan.get("lead_in", plan.get("shuffle", plan.clip))
	if first.begins_with("turn/") or first.begins_with("compact/"):
		return next_turn_segment_clear(plan, target)
	return _footing_joins(first, 0)


func next_turn_segment_clear(plan: Dictionary, target: Vector2) -> bool:
	if not target.is_finite() or not _safe_support() or not plan.has("clip"):
		return false
	var next_clip: String = plan.clip
	if not (next_clip.begins_with("turn/") or next_clip.begins_with("compact/")):
		return false
	if origin.distance_to(plan.get("at", Vector2.INF)) > pixel_scale or not _footing_joins(next_clip, 0):
		return false
	var next_root := _motion_root(next_clip, 0, 1, origin, true)
	if not _edge_clear(next_clip, 0, 1, origin, next_root):
		return false
	# Reuse the full preview only when the live foot contacts still match its root.
	var unchanged: bool = (origin.distance_to(plan.at) <= pixel_scale * ROUTE_FOOTING_TOLERANCE_PX
		and target.is_equal_approx(plan.get("checked_target", Vector2.INF))
		and footing_recovery.obstacle_layout() == plan.get("checked_obstacles", []))
	if unchanged:
		return true
	var last := ART.motion_count(next_clip) - 1
	if next_clip.begins_with("compact/"):
		for index in range(1, last + 1):
			if ART.compact_handoff(next_clip, index) >= 0:
				last = index
				break
	return _path_blockage(next_clip, 0, last, origin).is_empty()


func _finish_compact_turn(heading: int) -> void:
	if heading != direction:
		turns += 1
		previous_heading = direction
		turn_history.append(clip.get_slice("/", 1))
	direction = heading
	turn_side = 0
	backtrack_from = Vector2.INF
	recovering = false
	_replant_visible()
	if opening_active:
		_walk_boundary(0)
		return
	if pursue_player and _both_planted():
		_update_wanted()
	if pursue_player and (_offer_landed_attack() or (not _player_needs_turn() and _take_direct_chase(0))):
		return
	_walk_boundary(0)


func _unwind() -> void:
	if state == State.TURN and clip.begins_with("compact/"):
		var handoff := ART.compact_handoff(clip, frame)
		if handoff >= 0 and stance_fits(art.presented_pose, art.global_transform):
			_finish_compact_turn(handoff)
			return
	if not trail.is_empty():
		var prior := trail[-1]
		if _edge_clear(clip, frame, prior.frame, origin, prior.origin):
			trail.pop_back()
			_commit(prior.frame, prior.origin)
			return
		if not room.preview_movement_only and state in [State.TURN, State.SHUFFLE]:
			# A player can walk into the return path after the original block.
			# Retain this visible pose and find a legal way out from it instead
			# of retrying the same blocked reverse cell indefinitely.
			_enter_idle(0.0, art.footing_snapshot())
			return
		_hold()
		return
	recovering = false
	match state:
		State.START:
			_enter_idle()
			retry_left = 0.22
		State.WALK:
			_stop(frame, true)
		State.TURN:
			if room.preview_movement_only:
				_stop(0, true)
			else:
				_walk_boundary(0)
		State.SHUFFLE:
			_enter_idle(0.0, art.footing_snapshot())
		State.PIVOT:
			_stop(0, true)
		State.STOP:
			if room.preview_movement_only:
				frame = transfer.phase
				clip = _walk_key()
			_hold()


func _hold() -> void:
	if state != State.HOLD:
		transfer["held_state"] = state
	state = State.HOLD
	age = 0.0
	retry_left = 0.22
	_present()


func _tick_hold(dt: float) -> void:
	retry_left -= dt
	if retry_left > 0.0:
		return
	if recovering:
		state = int(transfer.get("held_state", State.WALK)) as State
		_unwind()
		return
	if not room.preview_movement_only:
		var phase: int = transfer.get("phase", frame)
		if _footing_joins(_walk_key(), phase):
			if _offer_melee() or (transfer.has("withdrawing") and _recover_half_step(phase)):
				return
			_walk_boundary(phase)
		elif _offer_melee():
			return
		elif _begin_footing_retreat():
			return
		else:
			_enter_idle(0.22)
		return
	if _try_cover_pivot(frame):
		return
	# Both claws can already be planted even if the remaining stop clip
	# would sweep into the valve. Check attacks from this actual pose.
	if _offer_attack():
		return
	_walk_boundary(frame)


func _commit(index: int, at: Vector2, chain_plan := {}) -> void:
	if state == State.WALK and not recovering and not room.preview_movement_only:
		var target: Vector2 = room.runner.feet.global_position
		approach_gain += maxf(0.0, origin.distance_to(target) - at.distance_to(target))
	origin = at
	frame = index
	if not chain_plan.is_empty():
		body_chain.commit(chain_plan)
	_present(not chain_plan.is_empty())
	if state == State.PIVOT and not recovering:
		cover_pivot.remember_contacts(clip, frame, art)
		if index == 8:
			var anchor := ART.SIDES.find(art.presented_pose.anchor_side)
			_plant(anchor, cover_pivot.last_support)
	_update_pins()
	var displayed_heading := direction
	var support_checkpoint := true
	if state == State.TURN and clip.begins_with("compact/"):
		var joined := ART.compact_handoff(clip, frame)
		support_checkpoint = joined >= 0
		if support_checkpoint:
			displayed_heading = joined
	elif state in [State.TURN, State.PIVOT] and frame == ART.motion_count(clip) - 1:
		displayed_heading = int(transfer.dir)
	footing_recovery.remember(art.footing_snapshot(), displayed_heading, support_checkpoint)


func _preflight(key: String, initial: int, count: int, at: Vector2) -> bool:
	return _path_blockage(key, initial, count, at).is_empty()


func _path_blockage(key: String, initial: int, count: int, at: Vector2, withdrawing := -1) -> Dictionary:
	var length := ART.motion_count(key)
	for index in count:
		var before := (initial + index) % length
		var next := (before + 1) % length
		var goal := _motion_root(key, before, next, at)
		var blocked := _edge_blockage(key, before, next, at, goal, withdrawing)
		if not blocked.is_empty():
			blocked["frame"] = next
			return blocked
		at = goal
	return {}


func _turn_clear(key: String, at: Vector2, count: int, remember := true) -> bool:
	if room.preview_movement_only:
		return _preflight(key, 0, count, at)
	if _known_turn_blocked(key, at):
		return false
	var blocked := _path_blockage(key, 0, count, at)
	if blocked.is_empty():
		return true
	if remember:
		_remember_turn(key, blocked.frame, at, blocked, false)
	return false


func _known_turn_blocked(key: String, at: Vector2) -> bool:
	if room.preview_movement_only:
		return false
	var target: Vector2 = room.runner.feet.global_position
	var root_tolerance := 2.0 if key.begins_with("compact/") or key.begins_with("shuffle/") else RETRY_ROOT_DRIFT
	for prior in blocked_turns:
		if (prior.clip == key and at.distance_to(prior.root) <= root_tolerance
				and target.distance_to(prior.target) <= RETRY_TARGET_DRIFT and _same_blocker(prior)):
			return true
	return false


func _same_blocker(prior: Dictionary) -> bool:
	if prior.collider_id == 0:
		return true
	var collider := instance_from_id(prior.collider_id) as CollisionObject2D
	return (is_instance_valid(collider) and (collider.collision_layer & 1) != 0
		and collider.global_transform.is_equal_approx(prior.obstacle_transform))


func _remember_turn(key: String, next: int, at: Vector2, detail: Dictionary, committed: bool) -> void:
	var name := key.get_slice("/", 1)
	var from := ART.DIRECTIONS.find(name.get_slice("_", 0))
	var to := ART.DIRECTIONS.find(name.get_slice("_", 1))
	var target: Vector2 = room.runner.feet.global_position
	var side := -1 if name.contains("_CCW") else 1 if name.contains("_CW") else (1 if posmod(to - from, 8) == 1 else -1)
	detail.merge({"clip": key, "frame": next + 1, "root": at, "target": target,
		"side": side, "committed": committed}, true)
	if key.begins_with("shuffle/"):
		detail["moving_claw"] = name.get_slice("_", 1)
	blocked_turns.append(detail)
	if blocked_turns.size() > 32:
		blocked_turns.pop_front()
	turn_blocked.emit(detail)


func _edge_clear(key: String, before: int, next: int, at: Vector2, goal: Vector2) -> bool:
	return _edge_blockage(key, before, next, at, goal).is_empty()


func _edge_blockage(key: String, before: int, next: int, at: Vector2, goal: Vector2,
		withdrawing := -1, old_offset := Vector2.ZERO, new_offset := Vector2.ZERO) -> Dictionary:
	var blocked := _body_edge_blockage(key, before, next, at, goal)
	if not blocked.is_empty():
		return blocked
	return _claw_edge_blockage(key, before, next, at, goal, withdrawing, old_offset, new_offset)


func _body_edge_blockage(key: String, before: int, next: int, at: Vector2, goal: Vector2) -> Dictionary:
	var start := _world(at, 0.0)
	var finish := _world(goal, 0.0)
	var detailed := key.begins_with("compact/") or key.begins_with("shuffle/")
	var a := _hull(key, direction, before, start)
	if body_chain.following() and key == clip and before == frame and at.is_equal_approx(origin):
		a = _section_positions()
	var b := _hull(key, direction, next, finish)
	var wall := terrain.first_body_wall(a, b)
	if not wall.is_empty():
		var section: int = wall.get("section", -1)
		var part: String = BODY_SECTIONS[section] if detailed and section >= 0 else "body"
		return _obstacle(wall, part, b[section] if detailed and section >= 0 else b[0])
	if not _hull_fits(b, true):
		for i in b.size():
			var radius: float = room.boss.parts[i].radius
			if not room.combat.body_fits(b[i], radius):
				return _obstacle(terrain.wall_sweep(b[i], b[i], radius), BODY_SECTIONS[i] if detailed else "body", b[i])
			if i > 0:
				var joint := b[i].lerp(b[i - 1], 0.5)
				if not room.combat.body_fits(joint, 9.0 * room.boss_size_ratio):
					return _obstacle(terrain.wall_sweep(joint, joint, 9.0 * room.boss_size_ratio), "coupling", joint)
		return {"part": "body", "kind": "player", "collider_id": 0, "point": room.runner.feet.global_position}
	return {}


func _claw_edge_blockage(key: String, before: int, next: int, at: Vector2, goal: Vector2,
		withdrawing := -1, old_offset := Vector2.ZERO, new_offset := Vector2.ZERO) -> Dictionary:
	var finish := _world(goal, 0.0)
	var detailed := key.begins_with("compact/") or key.begins_with("shuffle/")
	var old_pose := ART.motion_pose(key, before)
	var new_pose := ART.motion_pose(key, next)
	var old := ART.claw_probes(key, before)
	var proposed := ART.claw_probes(key, next)
	for side in 2:
		var hand: String = ART.SIDES[side]
		var correcting := side == withdrawing
		if new_pose[hand].planted and (detailed or not old_pose[hand].planted):
			var toes := finish * ART.tips(new_pose, side)
			if correcting:
				for i in toes.size():
					toes[i] += new_offset
			var blocked := _blocked_foot(toes, goal)
			if not blocked.is_empty():
				var wall := terrain.wall_sweep(blocked.point, blocked.point, blocked.radius)
				return _obstacle(wall, hand + "_plant", blocked.point)
		for i in old[side].size():
			var from := _probe_point(old[side][i], at)
			var to := _probe_point(proposed[side][i], goal)
			if correcting:
				var weight := 1.0 - clampf((i - 9) / 6.0, 0.0, 1.0)
				from += Vector3(old_offset.x, old_offset.y, 0.0) * weight
				to += Vector3(new_offset.x, new_offset.y, 0.0) * weight
			if from.distance_squared_to(to) < 0.0001:
				continue
			var radius := (1.55 if i < 3 else 2.15 if i < 10 else 2.55) * pixel_scale
			var thickness := (1.25 if i < 3 else 2.5) * pixel_scale
			var wall := terrain.claw_wall(from, to, radius, thickness, side == withdrawing, null, false, detailed)
			if not wall.is_empty():
				var detail := _obstacle(wall, hand + "_claw", Vector2(to.x, to.y))
				if detailed:
					detail.part = hand + ("_tooth" if i < 3 else "_palm" if i < 10 else "_forearm" if i < 16 else "_upper_arm")
					detail.height = lerpf(from.z, to.z, wall.fraction)
				return detail
	return {}


func _claw_offset(index: int) -> Vector2:
	var offsets: PackedVector2Array = transfer.get("claw_offsets", PackedVector2Array())
	return offsets[index] if index < offsets.size() else Vector2.ZERO


func _obstacle(hit: Dictionary, part: String, at: Vector2) -> Dictionary:
	var collider := hit.get("collider") as CollisionObject2D
	if collider == null and hit.has("collider_id"):
		collider = instance_from_id(hit.collider_id) as CollisionObject2D
	var kind := "edge"
	var node := ""
	var collider_id := 0
	var transform := Transform2D.IDENTITY
	if is_instance_valid(collider):
		node = String(collider.get_parent().name)
		collider_id = collider.get_instance_id()
		transform = collider.global_transform
		if room.covers.any(func(cover): return cover.get_parent() == collider):
			kind = "valve"
	return {"part": part, "kind": kind, "collider_id": collider_id, "obstacle": node,
		"obstacle_transform": transform, "point": hit.get("point", at)}


func _probe_point(p: Vector3, at: Vector2) -> Vector3:
	return Vector3(at.x, at.y, 0.0) + p * pixel_scale


func _plant(side: int, points: PackedVector2Array) -> void:
	pins[side] = points.duplicate()


func _update_pins() -> void:
	var pose := ART.data(clip, direction, frame)
	for side in 2:
		if not pose[ART.SIDES[side]].get("planted", true):
			pins[side].clear()
		elif pins[side].is_empty() and _feet_fit(art.visible_tips[side]):
			_plant(side, art.visible_tips[side])


func _world(at: Vector2, yaw: float) -> Transform2D:
	return Transform2D(yaw, Vector2.ONE * pixel_scale, 0.0, at)


func _hull(name: String, sector: int, index: int, world: Transform2D) -> PackedVector2Array:
	return world * ART.ground_sections(name, sector, index)


func _section_positions() -> PackedVector2Array:
	var result := PackedVector2Array()
	for part in room.boss.parts:
		result.append(part.global_position)
	return result


func _blend_hull(from: PackedVector2Array, to: PackedVector2Array, progress: float) -> PackedVector2Array:
	var sections := PackedVector2Array()
	for i in from.size():
		sections.append(from[i].lerp(to[i], progress))
	return sections


func _hull_fits(geometry: PackedVector2Array, avoid_player: bool) -> bool:
	var player: Vector2 = room.runner.feet.global_position
	for i in room.boss.parts.size():
		var part = room.boss.parts[i]
		var radius: float = part.radius
		if not room.combat.body_fits(geometry[i], radius):
			return false
		if i > 0 and not room.combat.body_fits(geometry[i].lerp(geometry[i - 1], 0.5), 9.0 * room.boss_size_ratio):
			return false
		if avoid_player and not opening_active and geometry[i].distance_to(player) < radius + room.combat.player_radius:
			# Permit a move out of an existing overlap, such as standing
			# underneath the lifted bow during the original landing.
			if geometry[i].distance_to(player) < part.global_position.distance_to(player) - 0.05:
				return false
	return true


func _feet_fit(points: PackedVector2Array, at := Vector2.INF) -> bool:
	if points.size() != 3:
		return false
	return _blocked_foot(points, at if at.is_finite() else origin).is_empty()


func _blocked_foot(points: PackedVector2Array, at: Vector2) -> Dictionary:
	for point in points:
		if not room.combat.body_fits(point, tip_radius):
			return {"point": point, "radius": tip_radius}
	# The heel is behind the toe row, toward the chassis. Probe the palm,
	# both edges and the gaps between toes across the same deck surface.
	var inward := points[1].direction_to(at)
	var heel := inward * (9.0 * pixel_scale)
	for across: float in [0.12, 0.5, 0.88]:
		var near := points[0].lerp(points[2], across)
		for depth: float in [0.22, 0.65, 1.0]:
			var point := near + heel * depth
			if not room.combat.body_fits(point, palm_radius):
				return {"point": point, "radius": palm_radius}
	return {}


func _head() -> Vector2:
	return room.boss.parts[0].global_position


func _player_distance() -> float:
	return _head().distance_to(room.runner.feet.global_position)


func _sector(toward: Vector2) -> int:
	return posmod(roundi(toward.angle() / STEP), 8)


func _chain_clear(before: PackedVector2Array, after: PackedVector2Array) -> bool:
	if not _hull_fits(after, true) or not terrain.first_body_wall(before, after).is_empty():
		return false
	# Intermediate connector samples cover the whole rolling joint. The old
	# single center probe can miss a corner on a long link.
	for i in range(1, before.size()):
		var radius := 9.0 * float(room.boss_size_ratio)
		var span := maxf(before[i - 1].distance_to(before[i]), after[i - 1].distance_to(after[i]))
		var count := maxi(1, ceili(span / radius))
		for j in range(1, count):
			var weight := float(j) / count
			var from := before[i - 1].lerp(before[i], weight)
			var to := after[i - 1].lerp(after[i], weight)
			if not room.combat.body_fits(to, radius) or not terrain.wall_sweep(from, to, radius).is_empty():
				return false
	return true


func _present(use_body_trail := false) -> void:
	shown_clip = clip
	shown_direction = direction
	shown_frame = frame
	var world := _world(origin, 0.0)
	art.present(clip, direction, frame, world)
	if transfer.has("claw_offsets"):
		art.reseat_claw(transfer.withdrawing, _claw_offset(frame))
	var hull := body_chain.ground if use_body_trail else _hull(clip, direction, frame, world)
	sync_ground_shells(hull, use_body_trail)
	if state == State.PIVOT:
		cover_pivot.present(clip, frame, world, recovering)
	else:
		cover_pivot.hide_live_layers()


func sync_ground_shells(geometry: PackedVector2Array, use_body_trail := false, source: ART = null) -> void:
	if not use_body_trail:
		body_chain.observe_authored(geometry)
	for i in room.boss.parts.size():
		var part = room.boss.parts[i]
		part.global_position = geometry[i]
		part.set_solid(room.combat.body_fits(geometry[i], part.radius))
		var parent = room.boss.parts[i - 1] if i > 0 else null
		part.update_bridge(parent, _bridge_width(part))
	room.present_boss_layers(source if source != null else art)


func debug_line() -> String:
	var name: String = clip.get_slice("/", 1) if clip.contains("/") else ART.DIRECTIONS[shown_direction]
	return "%s %s →%s F%02d   L:%s R:%s" % [State.keys()[state], name, ART.DIRECTIONS[wanted], shown_frame + 1,
		"●" if not pins[0].is_empty() else "·", "●" if not pins[1].is_empty() else "·"]


func _draw() -> void:
	if not debug or state == State.OFF:
		return
	for side in 2:
		var tint := Color("#e9a667") if side == 0 else Color("#83dacb")
		if state == State.SHUFFLE:
			_draw_shuffle_claw(side, tint)
		for toe in pins[side]:
			draw_circle(to_local(toe), 3.2, Color(0.04, 0.05, 0.05))
			draw_circle(to_local(toe), 1.7, tint)


func _draw_shuffle_claw(side: int, tint: Color) -> void:
	var hand: Dictionary = art.presented_pose[ART.SIDES[side]]
	var world := art.global_transform
	var shoulder := to_local(world * ART.socket(hand.shoulder))
	var elbow := to_local(world * ART.socket(hand.elbow))
	var wrist := to_local(world * ART.socket(hand.wrist))
	draw_polyline(PackedVector2Array([shoulder, elbow, wrist]), Color(tint, 0.8), 1.3, true)
	for joint in [elbow, wrist]:
		draw_circle(joint, 2.3, tint)
	for toe in 3:
		var tip := to_local(art.visible_tips[side][toe])
		var ground := to_local(world * ART.socket(hand.ground_tips[toe]))
		draw_line(tip, ground, Color(tint, 0.5), 1.0, true)
		draw_circle(ground, 2.6, Color(tint, 0.65), false, 1.0, true)
		draw_circle(tip, 1.6, tint)
