extends "heavy_claw_attack.gd"
## Track the feet until lock while the inherited attack owns contact and recoil.

const BRACE_FRAME := 24
const BRACE_SPEED := 235.0
const SECTOR_HYSTERESIS := 0.08
const AIM_REACH := 6.0
const AIM_SNAP_RANGE := 22.0
const MAX_REBOUND_CORRECTION := 11.0
const TIP_SHADER := preload("claw_tip.gdshader")
const REBOUND_ART := "res://tests/manual/b_combat/spine_hauler/art/second_encounter/rebound/"
const REBOUND := preload("art/second_encounter/rebound/frames.json")
const TURN_SECONDS := 0.10
# Planted hook of the passive claw, in sprite pixels relative to the pivot.
const SUPPORT_HOOKS := {
	"E": Vector2(71, 9), "SE": Vector2(37, 42), "S": Vector2(-24, 49),
	"SW": Vector2(-43, 49), "W": Vector2(-44, -58), "NW": Vector2(12, -59),
	"N": Vector2(42, -67), "NE": Vector2(63, -42),
}

var brace_offset := Vector2.ZERO
var planned_feet := Vector2.INF
var aim_offset := Vector2.ZERO
var aimed_body := Sprite2D.new()
var tip_material := ShaderMaterial.new()
var wall_sparks := Sprite2D.new()
var rebound_branch := 0
var rebound_frame := 0
var rebound_shift := Vector2.ZERO
var rebound_origin := Vector2.ZERO
var rebound_palm := -1.0
var impact_probe := 0
var impact_center := Vector2.ZERO
var impact_normal := Vector2.ZERO
var impact_pose := 0
var impact_texture: Texture2D
var turn_layers: Dictionary = {}
var turn_from: Dictionary = {}
var turn_start := 0.0
var turn_end := 0.0


func _ready() -> void:
	super._ready()
	aimed_body.centered = false
	aimed_body.region_enabled = true
	aimed_body.region_filter_clip_enabled = true
	aimed_body.position = cell_origin
	tip_material.shader = TIP_SHADER
	tip_material.set_shader_parameter("cell_origin", cell_origin)
	aimed_body.material = tip_material
	aimed_body.z_as_relative = false
	aimed_body.z_index = body.z_index
	aimed_body.hide()
	add_child(aimed_body)
	wall_sparks.z_as_relative = false
	wall_sparks.z_index = 11
	wall_sparks.top_level = true
	wall_sparks.centered = false
	wall_sparks.region_enabled = true
	wall_sparks.region_filter_clip_enabled = true
	wall_sparks.offset = -Vector2(96, 80)
	wall_sparks.hide()
	add_child(wall_sparks)


func reset() -> void:
	super.reset()
	brace_offset = Vector2.ZERO
	planned_feet = Vector2.INF
	aim_offset = Vector2.ZERO
	rebound_branch = 0
	rebound_frame = 0
	rebound_palm = -1.0
	impact_pose = 0
	impact_texture = null
	wall_sparks.hide()
	_clear_turn()
	aimed_body.hide()


func play_toward(player_feet_global_position: Vector2) -> void:
	super.play_toward(player_feet_global_position)
	planned_feet = player_feet_global_position


func _pose_position(_number: int) -> Vector2:
	return world_origin + brace_offset


func _advance_frame(number: int, hero_from: Vector2, hero_to: Vector2) -> void:
	if number < BRACE_FRAME:
		_aim_brace(number, hero_to)
	elif number == lock_frame:
		var nominal := _pose_position(number) + global_transform.basis_xform(_middle_hook(_local_teeth(contact_frame)))
		var correction := hero_to - nominal
		if correction.length() <= AIM_SNAP_RANGE:
			aim_offset = correction.limit_length(AIM_REACH)
	if number <= lock_frame:
		landing = _forecast_landing()
	super._advance_frame(number, hero_from, hero_to)


func _aim_brace(number: int, target: Vector2) -> void:
	var bearing := target - world_origin
	var previous := clip
	if bearing.length_squared() > 1.0 and absf(sector_axis.angle_to(bearing)) > PI / 8.0 + SECTOR_HYSTERESIS:
		var old_texture := body.texture
		_select_clip(bearing)
		if clip != previous:
			_begin_turn(previous, old_texture, (number - 1) * tick)
	if clip != previous or planned_feet.distance_squared_to(target) >= 16.0:
		var nominal := world_origin + global_transform.basis_xform(_middle_hook(_local_teeth(contact_frame)))
		brace_target = _plan_brace(target - nominal)
		planned_feet = target
	var progress := smoothstep(1.0, float(BRACE_FRAME - 1), float(number))
	brace_offset = brace_offset.move_toward(brace_target * progress, BRACE_SPEED * tick)


func tooth_world_points(number: int) -> PackedVector2Array:
	var points := super.tooth_world_points(number)
	var shift := _pose_aim(number)
	for i in points.size():
		points[i] += shift
	return points


func _local_teeth(number: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for point: Array in DIRECTIONS.data.tracks[clip][number - 1].teeth:
		points.append(Vector2(point[0], point[1]))
	return points


func _pose_aim(number: int) -> Vector2:
	if aim_offset.is_zero_approx() or number < lock_frame or number >= end_frame:
		return Vector2.ZERO
	var area := _tooth_bounds(number).grow(8.0)
	var snout: Vector2 = RECOVERED_HULL[clip][2] - anchor + Vector2(0.0, -8.0)
	# Keep the raw composite pose wherever the two claws or the nose overlap
	# in projection. The player can step beyond the authored reach.
	if area.has_point(SUPPORT_HOOKS[clip]) or area.grow(20.0).has_point(snout):
		return Vector2.ZERO
	return aim_offset * (1.0 - smoothstep(float(drag_end_frame), float(end_frame), float(number)))


func _present(number: int) -> void:
	super._present(number)
	var shift := _pose_aim(number)
	_present_tip_correction(_tooth_bounds(number), global_transform.basis_xform_inv(shift))
	if not blocked and number == contact_frame:
		scars.global_position += shift
		sparks.global_position += shift


func advance(delta: float) -> bool:
	var finished := super.advance(delta)
	if not turn_from.is_empty():
		_draw_turn()
	return finished


func _begin_turn(previous: String, texture: Texture2D, at: float) -> void:
	if turn_from.is_empty():
		turn_from = {previous: 1.0}
	else:
		# Preserve the pose already on screen when another sector is picked mid-turn.
		turn_from = _turn_weights(at, previous)
	_turn_layer(previous, texture)
	_turn_layer(clip, body.texture)
	turn_start = at
	turn_end = minf(at + TURN_SECONDS, (BRACE_FRAME - 1) * tick)


func _turn_layer(key: String, texture: Texture2D) -> void:
	if turn_layers.has(key):
		return
	var layer := Sprite2D.new()
	layer.texture = texture
	layer.centered = false
	layer.region_enabled = true
	layer.region_filter_clip_enabled = true
	layer.z_as_relative = false
	layer.z_index = body.z_index
	layer.hide()
	add_child(layer)
	turn_layers[key] = layer


func _turn_weights(at: float, target: String) -> Dictionary:
	var u := smoothstep(turn_start, turn_end, at)
	var weights := {}
	for key in turn_from:
		weights[key] = float(turn_from[key]) * (1.0 - u)
	weights[target] = float(weights.get(target, 0.0)) + u
	return weights


func _draw_turn() -> void:
	if blocked or frame >= BRACE_FRAME or elapsed >= turn_end - 0.00001:
		if frame > 1 and not aimed_body.visible:
			body.show()
		_clear_turn()
		return
	body.hide()
	var weights := _turn_weights(elapsed, clip)
	var goal_heading := sector_axis.angle()
	var heading := goal_heading
	for key in weights:
		var index: int = DIRECTIONS.data.directions_clockwise.find(key)
		heading += angle_difference(goal_heading, index * PI / 4.0) * float(weights[key])
	for key in turn_layers:
		var layer: Sprite2D = turn_layers[key]
		var weight := float(weights.get(key, 0.0))
		var index: int = DIRECTIONS.data.directions_clockwise.find(key)
		var lean := clampf(angle_difference(index * PI / 4.0, heading) * 0.24, -0.20, 0.20)
		layer.visible = weight > 0.001
		layer.region_rect = body.region_rect
		layer.transform = Transform2D(lean, cell_origin.rotated(lean))
		layer.modulate.a = weight


func _clear_turn() -> void:
	turn_from.clear()
	for layer in turn_layers.values():
		layer.hide()


func _start_recoil(wall: Dictionary) -> void:
	rebound_branch = clampi(int(wall.action_frame), 34, 36)
	rebound_origin = global_position
	recovery_shift = _plan_recovery_shift(rebound_origin)
	impact_probe = int(wall.probe_index)
	rebound_palm = float(wall.get("across", -1.0))
	impact_center = Vector2(wall.sweep_from).lerp(wall.sweep_to, float(wall.fraction))
	impact_normal = wall.normal
	var at := to_local(impact_center)
	rebound_shift = at - _contact_mount(_rebound_teeth(1))
	# An early subframe contact can be closer to the previous authored pose.
	# Start from that pose when it needs less correction, then play the
	# rebound selected by the actual frame that crossed the valve.
	for candidate in [int(wall.action_frame) - 1, int(wall.action_frame)]:
		var shift := at - _contact_mount(_local_teeth(candidate))
		if shift.length_squared() + 0.01 < rebound_shift.length_squared():
			impact_pose = candidate
			impact_texture = body.texture
			rebound_shift = shift
	body.texture = load(REBOUND_ART + "F%d/body/%s.png" % [rebound_branch, clip]) as Texture2D
	frame = int(wall.action_frame)
	_show_rebound(1)
	super._start_recoil(wall)


func _rebound_teeth(number: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for point: Array in REBOUND.data.branches[str(rebound_branch)].tracks[clip][number - 1].teeth_local:
		points.append(Vector2(point[0], point[1]))
	return points


func _rebound_palm_point(teeth: PackedVector2Array) -> Vector2:
	return teeth[0].lerp(teeth[2], rebound_palm) - global_transform.basis_xform_inv(sector_axis * PALM_RECESS)


func _contact_mount(teeth: PackedVector2Array) -> Vector2:
	return teeth[impact_probe] if impact_probe < 3 else _rebound_palm_point(teeth)


func _show_rebound(number: int) -> void:
	rebound_frame = number
	var atlas: Dictionary = REBOUND.data
	var cell := Vector2(atlas.cell[0], atlas.cell[1])
	var index := number - 1
	body.region_rect = Rect2(Vector2(index % int(atlas.columns), floori(float(index) / float(atlas.columns))) * cell, cell)
	global_position = rebound_origin + recovery_shift * smoothstep(14.0, float(atlas.frames), float(number))
	var teeth := _rebound_teeth(number)
	var shift := Vector2.ZERO
	var source: Texture2D
	var source_cell := body.region_rect
	if number == 1:
		shift = rebound_shift
	elif number < 7:
		var inward := (impact_center - to_global(_contact_mount(teeth))).dot(impact_normal)
		shift = global_transform.basis_xform_inv(impact_normal * maxf(0.0, inward))
	if impact_pose > 0 and (number == 1 or shift.length() > MAX_REBOUND_CORRECTION):
		teeth = _local_teeth(impact_pose)
		shift = rebound_shift
		source = impact_texture
		var pose_index := impact_pose - 1
		source_cell = Rect2(Vector2(pose_index % columns, floori(float(pose_index) / columns)) * cell_size, cell_size)
	var bounds := Rect2(teeth[0], Vector2.ZERO).expand(teeth[1]).expand(teeth[2])
	if rebound_palm >= 0.0:
		bounds = bounds.expand(_rebound_palm_point(teeth))
	bounds = bounds.grow(2.0)
	visual_tip = to_global(teeth[1] + shift)
	_present_tip_correction(bounds, shift, source, source_cell)
	marks.queue_redraw()


func _play_wall_copper(normal: Vector2) -> void:
	var index := posmod(roundi(normal.angle() / (PI / 4.0)), 8)
	var direction: String = DIRECTIONS.data.directions_clockwise[index]
	wall_sparks.texture = load(REBOUND_ART + "copper/" + direction + ".png") as Texture2D
	wall_sparks.global_position = block_point
	wall_sparks.region_rect = Rect2(0, 0, 192, 160)
	wall_sparks.show()


func _advance_recoil(delta: float) -> bool:
	recoil_time += delta
	var atlas: Dictionary = REBOUND.data
	var number := 1 + floori(recoil_time * float(atlas.fps) + 0.0001)
	if number != rebound_frame:
		_show_rebound(mini(number, int(atlas.frames)))
	var spark: Dictionary = atlas.spark
	var i := floori(recoil_time * float(spark.fps) + 0.0001)
	wall_sparks.visible = i < int(spark.frames)
	if wall_sparks.visible:
		var cell := Vector2(spark.cell[0], spark.cell[1])
		wall_sparks.region_rect = Rect2(Vector2(i % int(spark.columns), floori(float(i) / float(spark.columns))) * cell, cell)
	if number > int(atlas.frames):
		hurtbox.collision_layer = 0
		return true
	return false


func _tooth_bounds(number: int) -> Rect2:
	var teeth := _local_teeth(number)
	return Rect2(teeth[0], Vector2.ZERO).expand(teeth[1]).expand(teeth[2]).grow(2.0)


func _present_tip_correction(bounds: Rect2, shift: Vector2, source: Texture2D = null, source_cell := Rect2()) -> void:
	aimed_body.visible = frame > 1 and (source != null or not shift.is_zero_approx())
	body.visible = frame > 1 and not aimed_body.visible
	if not aimed_body.visible:
		return
	var cell := body.region_rect if source == null else source_cell
	aimed_body.texture = body.texture if source == null else source
	aimed_body.region_rect = cell
	tip_material.set_shader_parameter("atlas_cell", Vector4(cell.position.x, cell.position.y, cell.size.x, cell.size.y))
	tip_material.set_shader_parameter("tooth_bounds", Vector4(bounds.position.x, bounds.position.y, bounds.size.x, bounds.size.y))
	tip_material.set_shader_parameter("correction", shift)
