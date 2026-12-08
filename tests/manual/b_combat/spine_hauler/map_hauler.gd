extends "res://tests/manual/b_combat/spine_hauler/heavy_hauler.gd"
## Use the original deck, valve and unloading points. Borrow clear space along
## the north edge for the sweep, then return to the original docking route.
const FIRST_CHARGE := preload("first_charge.gd")
const NOSE_VORTEX := preload("vfx/nose_vortex.tscn")
const ARMORED_ART := preload("armored_charge_art.gd")

signal armored_obstacle_contact(frontal: bool)

var first_charge: FIRST_CHARGE
var nose_vortex: Node2D
var armored_art: ARMORED_ART
var sweep_berth := 0.0
var on_sweep_route := false
var encounter: Node2D
var first_fight: Node2D
var normal_spacing := 37.0


func _ready() -> void:
	normal_spacing = section_spacing
	super._ready()


func setup(active_arena: Node2D, map: Node2D, hero: CharacterBody2D,
		first_valve: StaticBody2D, gate: bool) -> void:
	if is_instance_valid(nose_vortex):
		nose_vortex.reset()
	if is_instance_valid(armored_art):
		armored_art.reset()
	if is_instance_valid(encounter):
		encounter.reset()
	if is_instance_valid(first_fight):
		first_fight.reset()
	visual.first_fight = null
	visual.damage_anchor = Vector2.INF
	on_sweep_route = false
	encounter = active_arena.get_node_or_null("Encounter")
	first_fight = active_arena.get_node_or_null("Combat")
	var enlarged: bool = is_instance_valid(first_fight) and first_fight.use_large_body
	visual.configure_large(enlarged)
	section_spacing = float(visual.large.data.spacing_world_reference) if enlarged else normal_spacing
	var sizes: Array = visual.LARGE.PART_RADII if enlarged else RADII
	for i in parts.size():
		parts[i].resize_hull(sizes[i])
		parts[i].update_bridge(null, 0.0)
	(_head_query.shape as CircleShape2D).radius = parts[0].radius
	super.setup(active_arena, map, hero, first_valve, gate)
	first_charge = null
	if is_instance_valid(first_fight):
		first_fight.bind(self)
		visual.first_fight = first_fight
		first_charge = FIRST_CHARGE.new()
		first_charge.setup(self, first_fight)
		if enlarged and is_instance_valid(encounter) and not is_instance_valid(nose_vortex):
			nose_vortex = NOSE_VORTEX.instantiate()
			nose_vortex.z_index = VISUAL.DECK_Z + 1
			nose_vortex.dust_z_index = VISUAL.DECK_Z - 2
			add_child(nose_vortex)
		if enlarged and is_instance_valid(encounter) and not is_instance_valid(armored_art):
			armored_art = ARMORED_ART.new()
			armored_art.boss = self
			add_child(armored_art)


func begin() -> void:
	if phase == Phase.WAIT and is_instance_valid(encounter):
		encounter.begin_entry(self)
		if is_instance_valid(first_fight):
			first_fight.set_seals(true)
	super.begin()


func _physics_process(dt: float) -> void:
	var armored_first: bool = first_charge != null and first_fight.state == first_fight.Step.ARMORED
	var head_before := parts[0].global_position if armored_first else Vector2.ZERO
	if is_instance_valid(armored_art):
		armored_art.clear_recoil()
	super._physics_process(dt)
	if is_instance_valid(encounter):
		encounter.render_segments()
	if is_instance_valid(first_fight) and not player.is_dead:
		first_fight.draw_body()
	if first_charge != null and is_instance_valid(armored_art):
		armored_art.update_after_movement(dt)
	if is_instance_valid(first_fight):
		first_fight.update_health_bar()
	if armored_first and is_instance_valid(nose_vortex):
		var ground := parts[0].global_position
		var jaw := visual.head_point("mouth").lerp(visual.head_point("tip"), 0.5)
		var speed_ratio := ground.distance_to(head_before) / (dt * FIRST_CHARGE.DASH_TOP_SPEED)
		var dashing: bool = phase == Phase.DASH and first_charge.dash_age > 0.0 and not player.is_dead
		var winding_up: bool = phase == Phase.WINDUP and not player.is_dead
		nose_vortex.set_motion(jaw, ground, first_charge.axis, speed_ratio, dashing, winding_up)
	if first_charge != null and first_charge.impact_left > 0.0:
		first_charge.impact_left = maxf(0.0, first_charge.impact_left - dt)
		queue_redraw()
	if visual.large != null:
		for i in range(1, parts.size()):
			var width: float = visual.large.data.coupling_width[i - 1] * 0.85
			parts[i].update_bridge(parts[i - 1], width)
	if is_instance_valid(first_fight):
		first_fight.damage_on_contact()


func report_armored_contact(at: Vector2, bearing: Vector2, frontal: bool) -> void:
	armored_obstacle_contact.emit(frontal)
	visual.armored_obstacle_impact(at, frontal, first_fight.audio == null)
	if is_instance_valid(armored_art):
		armored_art.obstacle_contact(at, bearing, frontal)


func begin_first_retreat() -> void:
	hp = 0
	visual.damage_anchor = Vector2.INF
	heavy.clear()
	_enter_phase(Phase.WITHDRAW)
	encounter.begin_retreat(self, true)


func brush_extended() -> bool:
	return first_fight.sweeping() if is_instance_valid(first_fight) and first_fight.is_fighting() else super.brush_extended()


func brush_contact() -> Vector2:
	return sweep_tip if is_instance_valid(first_fight) and first_fight.sweeping() else super.brush_contact()


func brush_scraping() -> bool:
	if is_instance_valid(first_fight) and first_fight.is_fighting():
		return not first_fight.tail_scrape_atlas and first_fight.state == first_fight.Step.TAIL_SWEEP
	return super.brush_scraping()


func _plan_attack() -> void:
	if not at_gate or cycle % 2 != 0:
		super._plan_attack()
		return
	var branch := arena.get_node("SweepBerth") as Line2D
	for point in _world_points(branch):
		route.add_point(point)
	sweep_berth = route.get_baked_length()
	on_sweep_route = true
	_enter_phase(Phase.RECOVER)


func _advance_phase(dt: float) -> void:
	if is_instance_valid(encounter):
		if phase == Phase.ENTER:
			if encounter.advance_entry(dt):
				encounter.finish_entry()
				if first_charge != null:
					_enter_phase(Phase.WATCH, 0.12)
				else:
					_plan_attack()
			return
		if phase == Phase.WITHDRAW:
			if encounter.advance_retreat(dt):
				encounter.finish()
				hide()
				for part in parts:
					part.set_solid(false)
				_enter_phase(Phase.DONE)
				if is_instance_valid(first_fight):
					first_fight.set_seals(false)
					first_fight.state = first_fight.Step.DONE
					first_fight.play_audio(&"retreat/arena_release", encounter.exit_lip.global_position)
				encounter_finished.emit()
			return
	if is_instance_valid(first_fight) and first_fight.is_fighting():
		first_fight.advance(dt)
		return
	if first_charge != null and first_fight.state == first_fight.Step.ARMORED:
		first_charge.advance(dt)
		return
	if _advance_heavy_phase():
		return
	if on_sweep_route and phase == Phase.RECOVER:
		if _move(sweep_berth, crawl_speed, dt):
			if not _prepare_heavy_sweep(arena.global_transform.x.normalized(), 1.0):
				_after_heavy_sweep()
		return
	if on_sweep_route and phase == Phase.RETURN:
		if _move(home, crawl_speed, dt):
			while route.get_point_count() > route_points.size():
				route.remove_point(route.get_point_count() - 1)
			on_sweep_route = false
			_next_dock()
		return
	super._advance_phase(dt)


func _draw() -> void:
	super._draw()
	if first_charge == null or first_charge.impact_left <= 0.0:
		return
	var at := to_local(first_charge.impact_point)
	var fraction := first_charge.impact_left / FIRST_CHARGE.IMPACT_SECONDS
	var heavy := first_charge.heavy_impact
	var radius := lerpf(30.0 if heavy else 15.0, 5.0, fraction)
	var color := Color("#ffe0a2") if heavy else Color("#e29656")
	draw_arc(at, radius, 0.0, TAU, 18, Color(color, fraction * 0.78), 2.5 if heavy else 1.5, true)
	if heavy and fraction > 0.70:
		draw_circle(at, 8.0, Color(color, (fraction - 0.70) * 2.8))


func _draw_charge_warning() -> void:
	if first_charge == null or first_charge.warning_fill.size() < 3:
		super._draw_charge_warning()
		return
	var polygon := global_transform.affine_inverse() * first_charge.warning_fill
	var warning := GOLD if first_charge.locked else Color("#a97a57")
	draw_colored_polygon(polygon, Color(warning, 0.21 if first_charge.locked else 0.13))
	draw_dashed_line(to_local(dash_start), to_local(first_charge.finish_point), warning, 2.0, 9.0)
	if first_charge.locked:
		draw_polyline(polygon, Color(GOLD, 0.76), 1.4, true)
		var edge := first_charge.axis.orthogonal() * 8.0
		draw_line(to_local(first_charge.finish_point - edge), to_local(first_charge.finish_point + edge), GOLD, 2.0)
	if first_charge.face_flash_left > 0.0:
		var side := Vector2(first_charge.forecast_face.normal).orthogonal() * 1.6
		var strength := first_charge.face_flash_left / FIRST_CHARGE.FACE_FLASH_SECONDS
		for edge in first_charge.face_flash_points:
			draw_line(to_local(edge - side), to_local(edge + side), Color("eda84e", strength), 5.0)
			draw_line(to_local(edge - side), to_local(edge + side), Color("fff0b3", strength), 1.7)


func _after_heavy_sweep() -> void:
	_enter_phase(Phase.RETURN)


func _add_scrap() -> void:
	if not sweep_tip.is_finite() or sweep_scrap_lifetime <= 0.0:
		return
	var contact := arena.to_local(sweep_tip)
	var span := Vector2(74.0, 22.0)
	for offset in [Vector2(0, 18), Vector2(-40, 18), Vector2(40, 18)]:
		var point: Vector2 = contact + offset
		# Leave the approaching train and the rest of the wide original deck clear.
		if point.y > 36.0 and _scrap_fits(point, span):
			_place_scrap(point, span)
			return
