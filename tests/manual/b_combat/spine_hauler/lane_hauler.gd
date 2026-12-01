extends "res://tests/manual/b_combat/spine_hauler/heavy_hauler.gd"
## The complete fight always advances along one continuous track. Only the F7
## drill backs out after hitting the original practice valve.

@export_category("双车道路轨")
@export_range(0.1, 1.5, 0.05) var entry_warning := 0.60
@export_range(0.05, 0.40, 0.01) var curve_handle_ratio := 0.29
@export_range(230.0, 450.0, 1.0) var side_dock_x := 316.0


var mirror_sign := 1.0
var arrival := Vector2.ZERO
var rail_passes := 0
var cut_start := 0.0
var cut_end := 0.0
var cut_warning := PackedVector2Array()
var departure_goal := 0.0
var transit_goal := 0.0
var route_goal := 0.0
var is_first_entry := true
var tried_second_berth := false
var blocked_crossing := -1

func setup(active_arena: Node2D, map: Node2D, hero: CharacterBody2D,
		first_valve: StaticBody2D, gate: bool) -> void:
	mirror_sign = 1.0
	rail_passes = 0
	is_first_entry = true
	cut_warning.clear()
	blocked_crossing = -1
	super.setup(active_arena, map, hero, first_valve, gate)


func _set_route() -> void:
	if not at_gate:
		super._set_route()
		return
	route.clear_points()
	_append_track("UpperEntry")
	route_goal = route.get_baked_length()
	progress = 0.0
	arrival = arena.to_global(Vector2(595, -132))


func begin() -> void:
	if not at_gate:
		super.begin()
	elif phase == Phase.WAIT:
		show()
		_enter_phase(Phase.ENTER, entry_warning)


func _append_track(track_name: String) -> void:
	var track: Line2D = arena.get_node(track_name)
	var points := PackedVector2Array()
	for point in track.points:
		points.append(track.transform * point)
	_append_local(points)


func _append_local(points: PackedVector2Array) -> void:
	var local_points := PackedVector2Array()
	var count := route.get_point_count()
	if count > 0:
		local_points.append(route.get_point_position(count - 1))
	for point in points:
		var world := arena.to_global(Vector2(point.x * mirror_sign, point.y))
		if local_points.is_empty() or world.distance_to(local_points[-1]) > 0.1:
			local_points.append(world)
	for i in range(local_points.size()):
		var point := local_points[i]
		var before := local_points[i - 1] if i > 0 else point
		var after := local_points[i + 1] if i + 1 < local_points.size() else point
		var direction := before.direction_to(after)
		var in_handle := -direction * point.distance_to(before) * curve_handle_ratio
		var out_handle := direction * point.distance_to(after) * curve_handle_ratio
		if i == 0 and count > 0:
			# Preserve the incoming spline and match its tangent at each splice.
			var old_in := route.get_point_in(count - 1)
			if not old_in.is_zero_approx():
				out_handle = -old_in.normalized() * out_handle.length()
			route.set_point_out(count - 1, out_handle)
		else:
			route.add_point(point, in_handle, out_handle)


func _prune_history() -> void:
	var oldest := progress - section_spacing * (parts.size() + 2)
	var keep := 0
	for i in range(1, route.get_point_count() - 1):
		var station := route.get_closest_offset(route.get_point_position(i))
		if station >= oldest:
			break
		keep = i
	var removed := route.get_closest_offset(route.get_point_position(keep))
	for i in range(keep):
		route.remove_point(0)
	progress -= removed


func _advance_phase(dt: float) -> void:
	if not at_gate:
		super._advance_phase(dt)
		return
	if _advance_heavy_phase():
		return
	match phase:
		Phase.ENTER:
			if phase_time <= 0.0 and _move(route_goal, crawl_speed, dt):
				if is_first_entry:
					is_first_entry = false
					_enter_phase(Phase.WATCH, between_attacks)
				else:
					_open_latches()
		Phase.WATCH:
			if phase_time <= 0.0:
				_plan_center_cut()
		Phase.WINDUP:
			if phase_time <= 0.0:
				_enter_phase(Phase.DASH)
		Phase.DASH:
			var before := parts[0].global_position
			var reached := _move(cut_end, dash_speed, dt)
			if parts[0].solid:
				_hit_in_dash(before, parts[0].global_position)
			if reached:
				_enter_phase(Phase.RECOVER)
		Phase.RECOVER:
			if _move(route_goal, crawl_speed, dt):
				_plan_gap_sweep()
		Phase.SHIFT:
			if _move(departure_goal, crawl_speed, dt):
				_append_track("LeftOuterRail")
				transit_goal = route.get_baked_length()
				_enter_phase(Phase.RAIL_TRANSIT)
		Phase.RAIL_TRANSIT:
			if _move(transit_goal, rail_speed, dt):
				rail_passes += 1
				mirror_sign *= -1.0
				home_side = requested_side
				var berth := side_dock_x if home_side else 216.0
				_append_local(PackedVector2Array([Vector2(578, -132), Vector2(berth, -132)]))
				route_goal = route.get_baked_length()
				_enter_phase(Phase.ENTER)
		Phase.OPEN:
			if phase_time <= 0.0:
				_resume_patrol()
		Phase.STOPPING:
			if phase_time <= 0.0:
				_append_local(PackedVector2Array([Vector2(-578, -132), Vector2(-840, -132), Vector2(-920, -132)]))
				route_goal = route.get_baked_length()
				_enter_phase(Phase.WITHDRAW)
		Phase.WITHDRAW:
			if _move(route_goal, crawl_speed, dt):
				hide()
				_enter_phase(Phase.DONE)
				encounter_finished.emit()


func _plan_center_cut() -> void:
	_prune_history()
	attack_is_tail = false
	attack_spent = false
	cut_start = progress
	_append_track("CentralCut")
	cut_end = route.get_baked_length()
	_append_track("SweepBerth")
	route_goal = route.get_baked_length()
	tried_second_berth = false
	cut_warning.clear()
	for i in range(ceili((cut_end - cut_start) / 8.0) + 1):
		var station := minf(cut_start + i * 8.0, cut_end)
		cut_warning.append(to_local(route.sample_baked(station)))
	_enter_phase(Phase.WINDUP, warning_seconds)


func _plan_gap_sweep() -> void:
	var lane_axis := arena.global_transform.x.normalized() * mirror_sign
	if _prepare_heavy_sweep(lane_axis, -mirror_sign):
		return
	if tried_second_berth:
		_begin_departure()
	else:
		tried_second_berth = true
		var head := arena.to_local(parts[0].global_position)
		_append_local(PackedVector2Array([Vector2(absf(head.x) * -1.0 - 23.0, head.y - 14.0)]))
		route_goal = route.get_baked_length()


func _after_heavy_sweep() -> void:
	_begin_departure()


func _leaves_an_escape() -> bool:
	for opening in terrain.CROSSINGS:
		var open := true
		for y in range(-56, 65, 8):
			var at := arena.to_global(Vector2(opening.x, y))
			if not _sweep_body_fits(at, foot_radius):
				open = false
				break
			for polygon in heavy.outline:
				if heavy.contains(polygon, at, foot_radius):
					open = false
					break
			if not open:
				break
		if open:
			return true
	return false


func _begin_departure() -> void:
	_append_track("LowerDeparture")
	departure_goal = route.get_baked_length()
	arrival = arena.to_global(Vector2(-595 * mirror_sign, -132))
	_enter_phase(Phase.SHIFT)


func _has_floor(point: Vector2, radius: float) -> bool:
	return terrain.section_on_deck(point, radius)


func _hit_in_dash(from: Vector2, to: Vector2) -> void:
	if not at_gate or _can_hit_from(Geometry2D.get_closest_point_to_segment(player.global_position, from, to)):
		super._hit_in_dash(from, to)


func _add_scrap() -> void:
	if not sweep_tip.is_finite() or sweep_scrap_lifetime <= 0.0:
		return
	var contact := arena.to_local(sweep_tip)
	var nearest := 0
	for i in range(1, terrain.CROSSINGS.size()):
		if absf(contact.x - terrain.CROSSINGS[i].x) < absf(contact.x - terrain.CROSSINGS[nearest].x):
			nearest = i
	var opening: Vector2 = terrain.CROSSINGS[nearest]
	var span := Vector2(opening.y - 6.0, 23.0)
	for y in [22.0, 6.0, -14.0]:
		var target := Vector2(opening.x, y)
		if _scrap_fits(target, span):
			_place_scrap(target, span)
			blocked_crossing = nearest
			return
	# Keep debris in this lane if the full throat is occupied.
	for offset in [-30.0, 30.0, -65.0, 65.0]:
		var fallback := Vector2(clampf(contact.x + offset, -555.0, 555.0), 76.0)
		var small := Vector2(55.0, 24.0)
		if _scrap_fits(fallback, small):
			_place_scrap(fallback, small)
			return


func _clear_scrap() -> void:
	super._clear_scrap()
	blocked_crossing = -1


func escape_crossing() -> int:
	var best := -1
	if blocked_crossing < 0:
		return best
	var actor_x := arena.to_local(player.global_position).x
	for i in terrain.CROSSINGS.size():
		if i != blocked_crossing and (best < 0 or absf(terrain.CROSSINGS[i].x - actor_x) < absf(terrain.CROSSINGS[best].x - actor_x)):
			best = i
	return best


func _open_latches() -> void:
	if not at_gate:
		super._open_latches()
		return
	used_side_dock = home_side
	var side := Vector2.DOWN.rotated(arena.global_rotation)
	var single := 0 if latches[0].health > 0 else 1
	for i in latches.size():
		var part := parts[1 if i == 0 else 3]
		latches[i].global_position = part.global_position + side * (part.radius + 14.0)
		latches[i].set_exposed(home_side or i == single)
	_enter_phase(Phase.OPEN, gate_open_seconds)


func _hit_latch(index: int, burst: int) -> void:
	if not at_gate or home_side or hp <= 1:
		super._hit_latch(index, burst)
		return
	last_bursts[index] = burst
	hp -= 1
	visual.latch_broken(index)
	_resume_patrol()


func _resume_patrol() -> void:
	_close_latches()
	cycle += 1
	_enter_phase(Phase.WATCH, between_attacks)


func show_arrival_lamp() -> bool:
	return at_gate and phase in [Phase.ENTER, Phase.SHIFT, Phase.RAIL_TRANSIT]


func _draw_charge_warning() -> void:
	if not at_gate:
		super._draw_charge_warning()
		return
	draw_polyline(cut_warning, Color(0.83, 0.39, 0.21, 0.20), 2.0 * RADII[0], true)
	for i in range(1, cut_warning.size(), 2):
		draw_line(cut_warning[i - 1], cut_warning[i], GOLD, 2.0)
