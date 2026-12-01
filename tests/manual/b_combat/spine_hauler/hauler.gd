extends Node2D

signal encounter_finished

enum Phase { WAIT, ENTER, WATCH, WINDUP, DASH, TAIL, RECOVER, RETURN, SHIFT, OPEN, WITHDRAW, DONE, RAIL_TRANSIT, STOPPING,
	TAIL_HOLD, TAIL_RETRACT }

const SHELL := preload("res://tests/manual/b_combat/spine_hauler/shell.gd")
const LATCH := preload("res://tests/manual/b_combat/spine_hauler/latch.gd")
const VISUAL := preload("res://tests/manual/b_combat/spine_hauler/hauler_visual.gd")
const RADII := [38.0, 29.0, 25.0, 26.0, 22.0, 19.0, 20.0]
const INK := Color("#232024")
const GOLD := Color("#e3a151")
const COLD := Color("#91d3d4")

@export_category("行动")
@export_range(18.0, 52.0, 1.0) var section_spacing := 37.0
@export_range(60.0, 350.0, 5.0) var crawl_speed := 215.0
@export_range(120.0, 600.0, 5.0) var rail_speed := 335.0
@export_range(140.0, 650.0, 5.0) var dash_speed := 395.0
@export_range(180.0, 460.0, 5.0) var dash_reach := 325.0
@export_range(30.0, 100.0, 1.0) var dash_turn_degrees := 67.0
@export_range(0.3, 2.0, 0.05) var warning_seconds := 0.88
@export_range(0.15, 2.0, 0.05) var between_attacks := 0.58
@export_category("弱点与尾刷")
@export_range(0.5, 6.0, 0.05) var first_open_seconds := 2.4
@export_range(0.5, 8.0, 0.05) var gate_open_seconds := 3.0
@export_range(1, 8) var first_latch_health := 1
@export_range(1, 8) var gate_latch_health := 1
@export_range(0.1, 2.0, 0.05) var tail_seconds := 0.36
@export_range(0.0, 9.0, 0.1) var scrap_seconds := 3.4

var phase := Phase.WAIT
var player: CharacterBody2D
var terrain: Node2D
var arena: Node2D
var valve_body: StaticBody2D
var at_gate := false
var home_side := false
var requested_side := false
var used_side_dock := false
var first_valve_hit := false
var hp := 0
var last_bursts: Array[int] = [0, 0]
var phase_time := 0.0
var dock_entry := 0.0
var cycle := 0

var latches: Array[LATCH] = []
var parts: Array[SHELL] = []
var axes: Array[Vector2] = []
var route_points := PackedVector2Array()
var route := Curve2D.new()
var progress := 0.0
var home := 0.0
var dash_start := Vector2.ZERO
var dash_end := Vector2.ZERO
var tail_side := 1.0
var tail_joint := Vector2.ZERO
var tail_angle := 0.0
var tail_rest := PackedVector2Array()
var tail_axes := PackedVector2Array()
var attack_is_tail := false
var attack_spent := false
var reenter_for_dock := false
var _head_query := PhysicsShapeQueryParameters2D.new()
var _scrap := StaticBody2D.new()
var _scrap_shape := CollisionShape2D.new()
var _scrap_left := 0.0
var _scrap_size := Vector2(104, 38)
var visual := VISUAL.new()


func _ready() -> void:
	z_index = 8
	route.bake_interval = 4.0
	var head_shape := CircleShape2D.new()
	head_shape.radius = RADII[0]
	_head_query.shape = head_shape
	_head_query.collision_mask = 1
	_head_query.margin = 0.4
	for radius in RADII:
		var part := SHELL.new()
		part.radius = radius
		add_child(part)
		parts.append(part)
		axes.append(Vector2.LEFT)
	parts[0].add_to_group("combat_enemies")
	for i in range(2):
		var target := LATCH.new()
		add_child(target)
		target.struck.connect(_hit_latch)
		latches.append(target)
	var stencil := RectangleShape2D.new()
	stencil.size = _scrap_size
	_scrap_shape.shape = stencil
	_scrap_shape.disabled = true
	_scrap.collision_layer = 1
	_scrap.collision_mask = 0
	_scrap.add_child(_scrap_shape)
	add_child(_scrap)
	add_child(visual)
	visual.build(self)


func setup(active_arena: Node2D, map: Node2D, hero: CharacterBody2D,
		first_valve: StaticBody2D, gate: bool) -> void:
	arena = active_arena
	terrain = map
	player = hero
	valve_body = first_valve
	at_gate = gate
	home_side = false
	requested_side = false
	used_side_dock = false
	first_valve_hit = false
	last_bursts = [0, 0]
	cycle = 0
	reenter_for_dock = false
	attack_spent = false
	hp = 2 if gate else 1
	for index in latches.size():
		latches[index].arm(index, gate_latch_health if gate else first_latch_health)
	_clear_scrap()
	_set_route()
	_place_sections(false)
	_enter_phase(Phase.WAIT)
	visual.reset()
	hide()


func begin() -> void:
	if phase != Phase.WAIT:
		return
	show()
	_enter_phase(Phase.ENTER)


func select_side_dock() -> void:
	if at_gate and hp > 0:
		requested_side = not requested_side


func _dock_route(for_side: bool) -> PackedVector2Array:
	var name := "SideDock" if for_side else "DefaultDock"
	var line: Line2D = arena.get_node(name if at_gate else "HeadRoute")
	return _world_points(line)


func _world_points(line: Line2D) -> PackedVector2Array:
	var points := PackedVector2Array()
	for point in line.points:
		points.append(line.to_global(point))
	return points


func _set_route() -> void:
	route_points = _dock_route(home_side)
	_rebuild_route()
	dock_entry = 0.0
	home = route.get_baked_length()
	progress = minf(home, 27.0)


func _start_rail_transit(link: Line2D) -> void:
	var rail := _world_points(link)
	if home_side:
		rail.reverse()
	var departure := route.sample_baked(dock_entry)
	home_side = requested_side
	var dock := _dock_route(home_side)

	# Keep the junctions exact if an approach point is moved in the editor.
	rail[0] = departure
	rail[rail.size() - 1] = dock[0]
	route_points = rail
	for i in range(1, dock.size()):
		route_points.append(dock[i])
	_rebuild_route()
	dock_entry = route.get_closest_offset(dock[0])
	home = route.get_baked_length()
	progress = 0.0
	_place_sections(false)
	_enter_phase(Phase.RAIL_TRANSIT)


func _rebuild_route() -> void:
	route.clear_points()
	for point in route_points:
		route.add_point(point)


func _enter_phase(next: Phase, timer := 0.0) -> void:
	var previous := phase
	phase = next
	phase_time = timer
	visual.phase_changed(previous)


func _physics_process(dt: float) -> void:
	if not is_instance_valid(player) or player.is_dead:
		visual.brush_sparks.emitting = false
		return
	phase_time -= dt
	for shell in parts:
		shell.flash = maxf(0.0, shell.flash - dt)
	if _scrap_left > 0.0:
		_scrap_left -= dt
		if _scrap_left <= 0:
			_clear_scrap()
	_advance_phase(dt)
	visual.update_pose()
	queue_redraw()


func _advance_phase(dt: float) -> void:
	match phase:
		Phase.ENTER:
			if _move(home, crawl_speed, dt):
				if reenter_for_dock:
					reenter_for_dock = false
					_open_latches()
				else:
					_enter_phase(Phase.WATCH, between_attacks)
		Phase.WATCH:
			if phase_time <= 0.0:
				_plan_attack()
		Phase.WINDUP:
			if phase_time <= 0.0:
				_enter_phase(Phase.TAIL if attack_is_tail else Phase.DASH, tail_seconds)
		Phase.DASH:
			var before := parts[0].global_position
			var arrived := _move(route.get_baked_length(), dash_speed, dt)
			_hit_in_dash(before, parts[0].global_position)
			if arrived:
				if first_valve_hit and not at_gate:
					_open_latches()
				else:
					_enter_phase(Phase.RECOVER, 0.32)
		Phase.TAIL:
			_hit_in_tail()
			if phase_time <= 0.0:
				_add_scrap()
				_place_sections(true)
				_next_dock()
		Phase.RECOVER:
			if phase_time <= 0.0:
				_enter_phase(Phase.RETURN)
		Phase.RETURN:
			if _move(home, crawl_speed, dt):
				if route.get_point_count() > route_points.size():
					route.remove_point(route.get_point_count() - 1)
				_next_dock()
		Phase.SHIFT:
			if _move(dock_entry, crawl_speed, dt, true):
				var link := arena.get_node_or_null("RailLink") as Line2D
				if link != null and link.points.size() >= 2 and home_side != requested_side:
					_start_rail_transit(link)
				elif home_side != requested_side:
					home_side = requested_side
					_set_route()
					_place_sections(false)
					reenter_for_dock = true
					_enter_phase(Phase.ENTER)
				else:
					reenter_for_dock = true
					_enter_phase(Phase.ENTER)
		Phase.RAIL_TRANSIT:
			progress = move_toward(progress, dock_entry, rail_speed * dt)
			_place_sections(false)
			if is_equal_approx(progress, dock_entry):
				reenter_for_dock = true
				_enter_phase(Phase.ENTER)
		Phase.OPEN:
			if phase_time <= 0.0:
				_close_latches()
				cycle += 1
				if at_gate:
					_enter_phase(Phase.WATCH, between_attacks)
				else:
					_enter_phase(Phase.RETURN)
		Phase.STOPPING:
			if phase_time <= 0.0:
				_enter_phase(Phase.WITHDRAW)
		Phase.WITHDRAW:
			if _move(dock_entry, crawl_speed, dt, true):
				hide()
				_enter_phase(Phase.DONE)
				encounter_finished.emit()


func _move(goal: float, speed: float, dt: float, departing := false) -> bool:
	progress = move_toward(progress, goal, speed * dt)
	_place_sections(not departing or progress > section_spacing)
	return is_equal_approx(progress, goal)


func _place_sections(enable: bool) -> void:
	for i in parts.size():
		var station := progress - section_spacing * i
		var point := route.sample_baked(maxf(0.0, station))
		var ahead := route.sample_baked(maxf(0.0, station) + 3.0)
		var behind := route.sample_baked(maxf(0.0, station - 3.0))
		var toward := behind.direction_to(ahead)
		if not toward.is_zero_approx():
			axes[i] = toward
		var part := parts[i]
		part.global_position = point
		part.visible = station >= 0.0
		part.set_solid(enable and part.visible and _has_floor(point, part.radius))


func _has_floor(point: Vector2, radius: float) -> bool:
	return terrain.is_walkable_point(point + Vector2.UP * radius) 		and terrain.is_walkable_point(point + Vector2.DOWN * radius) 		and terrain.is_walkable_point(point + Vector2.LEFT * radius) 		and terrain.is_walkable_point(point + Vector2.RIGHT * radius)


func _plan_attack() -> void:
	attack_spent = false
	attack_is_tail = at_gate and cycle % 2 == 0
	first_valve_hit = false
	dash_start = parts[0].global_position
	var player_at := arena.to_local(player.global_position)
	if attack_is_tail:
		_plan_tail()
	else:
		var target := arena.to_global(Vector2(clampf(player_at.x, -305.0, 285.0),
			clampf(player_at.y, -66.0 if not at_gate else -115.0, 173.0 if not at_gate else 115.0)))
		var axis := dash_start.direction_to(target)
		var turn_limit := deg_to_rad(dash_turn_degrees)
		axis = axes[0] if axis.is_zero_approx() else axes[0].rotated(
			clampf(axes[0].angle_to(axis), -turn_limit, turn_limit))
		# A dash stops at its first wall. The forecast and the motion use the same endpoint.
		var motion := axis * minf(dash_reach, dash_start.distance_to(target) + 30.0)
		var space := get_world_2d().direct_space_state
		_head_query.transform = Transform2D(0.0, dash_start)
		_head_query.motion = motion
		var fractions := space.cast_motion(_head_query)
		var end := dash_start + motion * fractions[0]
		if fractions[0] < 1.0:
			_head_query.motion = Vector2.ZERO
			_head_query.transform = Transform2D(0.0, dash_start + motion * fractions[1] + axis * 1.6)
			var resting := space.get_rest_info(_head_query)
			first_valve_hit = resting.get("collider_id", 0) == valve_body.get_instance_id()
		dash_end = end
		route.add_point(end)
	_enter_phase(Phase.WINDUP, warning_seconds)


func _hit_in_dash(from: Vector2, to: Vector2) -> void:
	if attack_spent:
		return
	var nearest := Geometry2D.get_closest_point_to_segment(player.global_position, from, to)
	if player.global_position.distance_to(nearest) <= parts[0].radius + 9.0:
		attack_spent = true
		player.apply_damage(1)


func _plan_tail() -> void:
	tail_joint = parts[3].global_position
	tail_rest.clear()
	tail_axes.clear()
	for i in range(4, parts.size()):
		tail_rest.append(parts[i].global_position - tail_joint)
		tail_axes.append(axes[i])
	var rest_direction := tail_rest[-1].normalized()
	var toward_player := tail_joint.direction_to(player.global_position)
	var preferred := signf(rest_direction.angle_to(toward_player))
	if is_zero_approx(preferred):
		preferred = 1.0
	# Both docks have a rail at different angles. Prefer the player's side and
	# limit the arc to space the actual body can occupy.
	tail_angle = 0.0
	for side in [preferred, -preferred]:
		for step in range(1, 9):
			var test := float(side) * step * 0.10
			if not _tail_fits(test):
				break
			if absf(test) > absf(tail_angle):
				tail_angle = test
		if absf(tail_angle) > 0.39:
			break
	var end := arena.to_local(tail_joint + tail_rest[-1].rotated(tail_angle))
	tail_side = 1.0 if end.y >= 0.0 else -1.0


func _tail_fits(angle: float) -> bool:
	for i in tail_rest.size():
		if not _has_floor(tail_joint + tail_rest[i].rotated(angle), parts[4 + i].radius):
			return false
	return true


func _hit_in_tail() -> void:
	var u := clampf(1.0 - phase_time / tail_seconds, 0.0, 1.0)
	var factor := sin(u * PI * 0.5 / 0.65) if u < 0.65 else (1.0 - u) / 0.35
	var angle := tail_angle * factor
	var previous := parts[-1].global_position
	for i in tail_rest.size():
		parts[4 + i].global_position = tail_joint + tail_rest[i].rotated(angle)
		axes[4 + i] = tail_axes[i].rotated(angle)
	var brush := parts[-1].global_position
	var nearest := Geometry2D.get_closest_point_to_segment(player.global_position, previous, brush)
	if not attack_spent and u < 0.70 and absf(tail_angle) > 0.09 and _can_hit_from(brush) \
			and player.global_position.distance_to(nearest) <= RADII[-1] + 10.0:
		attack_spent = true
		player.apply_damage(1)

func _can_hit_from(_at: Vector2) -> bool:
	return true


func _add_scrap() -> void:
	var end := arena.to_local(tail_joint + tail_rest[-1].rotated(tail_angle))
	var point := Vector2(clampf(end.x, -145.0, 235.0), tail_side * 130.0)
	if scrap_seconds <= 0.0 or absf(tail_angle) < 0.09:
		return
	if Rect2(point - _scrap_size * .5, _scrap_size).grow(12).has_point(arena.to_local(player.global_position)):
		return
	var world_point := arena.to_global(point)
	for part in parts:
		if part.global_position.distance_to(world_point) < part.radius + _scrap_size.y * .6:
			return
	_scrap.global_position = world_point
	_scrap.global_rotation = arena.global_rotation
	_scrap_left = scrap_seconds
	_scrap_shape.set_deferred("disabled", false)


func _clear_scrap() -> void:
	_scrap_left = 0.0
	_scrap_shape.set_deferred("disabled", true)


func _next_dock() -> void:
	if not at_gate:
		_enter_phase(Phase.WATCH, between_attacks)
	elif requested_side != home_side:
		_enter_phase(Phase.SHIFT)
	else:
		_open_latches()


func _open_latches() -> void:
	if at_gate:
		used_side_dock = home_side
		for i in latches.size():
			var segment_index := 1 if i == 0 else 3
			var segment := parts[segment_index]
			latches[i].global_position = segment.global_position + axes[segment_index].orthogonal() * (segment.radius + 14.0)
		var single := 0 if latches[0].health > 0 else 1
		for i in latches.size():
			latches[i].set_exposed(home_side or i == single)
	else:
		var side := arena.global_transform.y.normalized()
		latches[0].global_position = parts[0].global_position + side * (parts[0].radius + 13.0)
		latches[0].set_exposed(true)
	_enter_phase(Phase.OPEN, gate_open_seconds if at_gate else first_open_seconds)


func _close_latches() -> void:
	for latch in latches:
		latch.set_exposed(false)


func _hit_latch(index: int, burst: int) -> void:
	last_bursts[index] = burst
	hp -= 1
	visual.latch_broken(index)
	if hp <= 0:
		_clear_scrap()
		_close_latches()
		if at_gate:
			_enter_phase(Phase.STOPPING, 0.46)
		else:
			_enter_phase(Phase.WITHDRAW)
	elif at_gate and not home_side:
		_close_latches()
		cycle += 1
		# On the next pass the machine crosses to the opposite loading route.
		requested_side = true
		_enter_phase(Phase.WATCH, between_attacks)
	elif at_gate:
		# Keep the other latch exposed for fragments already in the same volley.
		requested_side = false


func _draw() -> void:
	if not is_instance_valid(arena) or phase == Phase.WAIT or phase == Phase.DONE:
		return
	if phase == Phase.WINDUP and not attack_is_tail:
		_draw_charge_warning()
	if phase == Phase.WINDUP and attack_is_tail and absf(tail_angle) > 0.09:
		_draw_tail_warning()
	if _scrap_left > 0.0:
		_draw_scrap()
	for latch in latches:
		if latch.exposed:
			var at := to_local(latch.global_position)
			var segment := 0 if not at_gate else (1 if latch.slot == 0 else 3)
			var mount := to_local(parts[segment].global_position).lerp(at, 0.53)
			var glow := 0.85 + sin(phase_time * 13.0) * 0.15
			draw_line(mount, at, INK, 10.0)
			draw_line(mount, at, Color("#86543b"), 5.0)
			draw_circle(at, latch.radius, INK)
			draw_arc(at, latch.radius - 3.0, 0.0, TAU, 6, GOLD * glow, 3.0)
			draw_rect(Rect2(at - Vector2(3, 3), Vector2(6, 6)), Color("#fff0c6") * glow)

func _draw_tail_warning() -> void:
	var edge := PackedVector2Array()
	var brush_length := tail_rest[-1].length() + RADII[-1] + 10.0
	for i in range(10):
		var radius := tail_rest[-1].normalized().rotated(tail_angle * i / 9.0) * brush_length
		edge.append(to_local(tail_joint + radius))
	draw_polyline(edge, GOLD, 2.0)
	edge.append(to_local(tail_joint))
	draw_colored_polygon(edge, Color(0.83, 0.39, 0.21, 0.18))


func _draw_scrap() -> void:
	var corner := arena.to_local(_scrap.global_position) - _scrap_size * .5
	_draw_arena_shape(Rect2(corner, _scrap_size), Color("#50413e"), Color("#948070"))
	for i in range(1, 5):
		var p := to_local(arena.to_global(corner + Vector2(i * 19, 18)))
		draw_line(p + Vector2(-6, 4), p + Vector2(4, -5), Color("#a58a6e"), 3.0)


func brush_extended() -> bool:
	return phase == Phase.TAIL and absf(tail_angle) > 0.09


func brush_contact() -> Vector2:
	return parts[-1].global_position


func brush_scraping() -> bool:
	return brush_extended() and phase_time > tail_seconds * 0.30

func _draw_charge_warning() -> void:
	draw_line(to_local(dash_start), to_local(dash_end), Color(0.83, 0.39, 0.21, 0.20), 2.0 * parts[0].radius)
	draw_dashed_line(to_local(dash_start), to_local(dash_end), GOLD, 2.0, 10.0)


func _draw_arena_shape(rect: Rect2, color: Color, outline: Color) -> void:
	var points := PackedVector2Array()
	for point in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		points.append(to_local(arena.to_global(point)))
	draw_colored_polygon(points, color)
	points.append(points[0])
	draw_polyline(points, outline, 1.5)
