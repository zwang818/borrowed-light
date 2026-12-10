extends Node2D
## The stationary chassis is drawn in the encounter's deck coordinates.

# Walking and docked parts share a camera, pixel scale and floor pivot.
signal claw_planted(at: Vector2)
signal advance_contact(at: Vector2, claw: int)

const CRAWL := preload("second_barrage_crawl.gd")
const REAR_DOCK_OFFSET := 60.0
const LANDING_EXTENSION := preload("art/long_claw_turret/landing_extension.png")
const LANDING_CELL := Vector2(512, 320)
const LANDING_COLUMNS := 6
const LANDING_FRAMES := 18
# Head floor anchor in the cropped, world-scale capture of the settled chassis.
const LANDING_PIVOT := Vector2(384.23, 132.42)
const SKULL_CRAWL := preload("art/long_claw_turret/skull_crawl.png")
const CLAW_LEFT := preload("art/long_claw_turret/claw_left_crawl.png")
const CLAW_RIGHT := preload("art/long_claw_turret/claw_right_crawl.png")
const BAY_CRAWL := preload("art/long_claw_turret/bank_crawl.png")
const TAIL_CRAWL := preload("art/long_claw_turret/tail_crawl.png")
const JOINT_CRAWL := preload("art/long_claw_turret/coupler_crawl.png")
const HEAD_DOCK := preload("art/long_claw_turret/head_dock.png")
const ADVANCE_HEAD := preload("art/long_claw_turret/advance_head.png")
const ADVANCE_LONG_HEAD := preload("art/long_claw_turret/advance_head_256.png")
const ADVANCE_EXTENDED_HEAD := preload("art/long_claw_turret/advance_head_512.png")
const ADVANCE_CANNONS := preload("art/long_claw_turret/advance_cannons.png")
const ADVANCE_MOTION := preload("art/long_claw_turret/advance_motion.json")
const ADVANCE_LONG_MOTION := preload("art/long_claw_turret/advance_motion_256.json")
const ADVANCE_EXTENDED_MOTION := preload("art/long_claw_turret/advance_motion_512.json")
const ADVANCE_HEAD_CELL := Vector2(384, 320)
const ADVANCE_HEAD_COLUMNS := 10
const ADVANCE_NATIVE_DISTANCE := 168.0
const ADVANCE_LONG_DISTANCE := 256.0
const ADVANCE_EXTENDED_DISTANCE := 512.0
const BAY_DOCK := preload("art/long_claw_turret/bank_dock.png")
const TAIL_POSES := preload("art/long_claw_turret/tail_assembly.png")
const COUPLER_POSES := preload("art/long_claw_turret/coupler_assembly.png")
const BAY_STATES := preload("art/long_claw_turret/bank_states.png")
const BAY_RECOIL := preload("art/long_claw_turret/bank_recoil.png")
const BREACH_BANK := preload("art/long_claw_turret/breach_bank_forms.png")
const WEAPON_CHANGE := preload("art/long_claw_turret/weapon_change.png")
const SIEGE_READY := preload("art/long_claw_turret/siege_rails.png")
const SIEGE_OPEN := preload("art/long_claw_turret/siege_open.png")
const SIEGE_RECOIL := preload("art/long_claw_turret/siege_recoil.png")
const SIEGE_HATCH := preload("art/long_claw_turret/siege_service_faces.png")
const BANK_CELL := Vector2(128, 128)
const WEAPON_CELL := Vector2(140, 140)
const WEAPON_CHANGE_BANK_ROWS := 4
# The skull's rear swivel (-1.24, 0, 2.13) and the cargo flange (1.35, 0, 0.60)
# projected into the same cells as their Blender renders, relative to the floor pivots.
const HEAD_NECK_CRAWL := [
	Vector2(-26.243, -59.413), Vector2(-32.330, -52.805), Vector2(-35.716, -44.163),
	Vector2(-34.999, -34.866), Vector2(-30.509, -26.811), Vector2(-23.918, -20.968),
	Vector2(-16.674, -17.225), Vector2(-9.439, -15.103), Vector2(3.920, -14.321),
	Vector2(16.609, -17.199), Vector2(27.228, -23.481),
]
const BANK_NECK_CRAWL := [
	Vector2(28.571, 8.445), Vector2(35.198, 1.251), Vector2(38.885, -8.158),
	Vector2(38.104, -18.279), Vector2(33.216, -27.049), Vector2(26.040, -33.410),
	Vector2(18.153, -37.485), Vector2(10.277, -39.795), Vector2(2.555, -40.759),
	Vector2(-5.115, -40.570), Vector2(-12.885, -39.191),
]
const HEAD_NECK_DOCK := [
	Vector2(27.228, -23.481), Vector2(27.897, -25.256), Vector2(28.551, -30.355),
	Vector2(26.667, -38.131), Vector2(20.720, -46.829), Vector2(11.782, -54.170),
	Vector2(3.371, -58.711), Vector2(-0.257, -60.221),
]
const COUPLER_CENTER := Vector2(0.0, -16.954)
const COUPLER_HALF_LENGTH := 14.21
const PROJECTION_SLOPE := 0.7474093187 # sin(atan2(18, 16))
# The head flange sits 1.53 Blender units higher than the cargo flange.
const NECK_FLANGE_RISE := 29.48
const NECK_LATERAL_TRAVEL := 20.0
const NECK_TRACK_SPEED := 138.0
# Projected barrel-tip coordinates relative to the Blender bank floor pivot.
const MUZZLES := [Vector2(-41.41, 10.02), Vector2(-45.90, 0.40), Vector2(-50.38, -9.22)]
const BREACH_MUZZLE := Vector2(-35.71, -18.25)
const SIEGE_MUZZLE := Vector2(-32.15, -23.03)
const HEAD_MUZZLE := Vector2(-44.89, -22.50)
const COIL := Vector2(-27.19, 12.68)
const LATCH_OFFSETS := [Vector2(-43.0, -15.5), Vector2(-43.0, 15.5)]
const FINISH_LOCK_OFFSET := Vector2(-48, 7)
const FINISH_STOMP := 1.03
const FINISH_FIRST_DROP := 1.34
const FINISH_DROP_GAP := 0.19
const FINISH_TAIL := 2.15
enum BayPose { CLOSED, VENT, OPEN }

# Walking claws have independent pivots; the dock sheet contains the closed head assembly.
var _head_cell := SKULL_CRAWL.get_size() / Vector2(CRAWL.MOTION.data.headings.size(), 1)
var _banks := PackedVector2Array()
var _rest_axis := PackedVector2Array()
var _exposed := -1
var _chase_core_health := -1
var _warning := PackedInt32Array()
var _firing := PackedInt32Array()
var _gun_bearings := PackedVector2Array()
var _weapon_form: StringName = &"sweep"
var _latch_bank := -1
var _latch_mask := 0
var _head := Vector2.ZERO
var _tail := Vector2.ZERO
var _state: StringName
var _mode: StringName
var _age := 0.0
var _draw_tick := 0
var assembly_progress := 1.0
var breach_progress := 1.0
var siege_progress := 0.0
var crawl_progress := 1.0
var landing_extension_progress := 1.0
var _crawling := false
var _stride := CRAWL.new()
var _bank_neck_shift := Vector2.ZERO
var _min_y := 0.0
var _max_y := 0.0
var _head_aim := Vector2.ZERO
var _head_aim_locked := false
var _advance_frame := -1
var _advance_retraction := 0
var _advance_atlas: Texture2D = ADVANCE_HEAD
var _advance_cell := ADVANCE_HEAD_CELL
var _advance_columns := ADVANCE_HEAD_COLUMNS
var _finisher_time := -1.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_process(false)


func configure(bank_centers: PackedVector2Array, min_y: float = -210.0, max_y: float = 200.0) -> void:
	assert(not bank_centers.is_empty())
	end_advance()
	_banks = bank_centers.duplicate()
	var first := _banks[0]
	var last := _banks[-1]
	_head = Vector2(first.x, maxf(min_y + 30.0, first.y - 53.0))
	_tail = Vector2(last.x, minf(max_y - 20.0, last.y + 50.0))
	_rest_axis = PackedVector2Array([_head])
	_rest_axis.append_array(_banks)
	_rest_axis.append(_tail)
	_exposed = -1
	_warning.clear()
	_firing.clear()
	_gun_bearings.clear()
	_weapon_form = &"sweep"
	_latch_bank = -1
	_latch_mask = 0
	_crawling = false
	_min_y = min_y
	_max_y = max_y
	crawl_progress = 1.0
	landing_extension_progress = 1.0
	assembly_progress = 1.0
	breach_progress = 1.0
	siege_progress = 0.0
	_head_aim = Vector2.ZERO
	_head_aim_locked = false
	set_barrage_state(&"rest", &"sweep", -1)


func begin_crawl(landing_points: PackedVector2Array) -> void:
	end_advance()
	var rear_axis := _rest_axis.duplicate()
	for i in rear_axis.size():
		rear_axis[i].x += REAR_DOCK_OFFSET
	# Leave room inside the far lip for the tips of the forward-facing walking claws.
	rear_axis[0].y += 27.0
	_stride.prepare(landing_points, rear_axis, global_rotation, _min_y, _max_y)
	_bank_neck_shift = Vector2.ZERO
	_crawling = true
	_exposed = -1
	_warning.clear()
	_firing.clear()
	_gun_bearings.clear()
	_weapon_form = &"sweep"
	_latch_bank = -1
	_latch_mask = 0
	crawl_progress = 0.0
	landing_extension_progress = 0.0
	assembly_progress = 0.0
	breach_progress = 1.0
	siege_progress = 0.0
	_head_aim = Vector2.ZERO
	_head_aim_locked = false
	queue_redraw()


func present_landing_extension(progress: float) -> void:
	landing_extension_progress = clampf(progress, 0.0, 1.0)
	queue_redraw()


func present_crawl(progress: float) -> void:
	var previous_step := _stride.half_step
	landing_extension_progress = 1.0
	crawl_progress = clampf(progress, 0.0, 1.0)
	_stride.advance(crawl_progress)
	_fit_first_bank()
	if _stride.half_step > previous_step and crawl_progress < 0.96:
		claw_planted.emit(_stride.planted)
	queue_redraw()


func begin_docked_assembly() -> void:
	_crawling = false
	present_assembly(0.0)


func present_assembly(progress: float) -> void:
	assembly_progress = clampf(progress, 0.0, 1.0)
	queue_redraw()


func begin_breach() -> void:
	set_weapon_form(&"breach")
	present_breach(0.0)


func present_breach(progress: float) -> void:
	breach_progress = clampf(progress, 0.0, 1.0)
	queue_redraw()


func begin_siege() -> void:
	set_weapon_form(&"overload")
	present_siege(0.0)


func present_siege(progress: float) -> void:
	siege_progress = clampf(progress, 0.0, 1.0)
	queue_redraw()


func present_finisher(seconds: float) -> void:
	_finisher_time = seconds
	queue_redraw()


func finisher_lock_world() -> Vector2:
	return finisher_bank_world(0) + FINISH_LOCK_OFFSET


func finisher_bank_world(index: int) -> Vector2:
	return to_global(_banks[index])


func finisher_landing_world(index: int) -> Vector2:
	return finisher_bank_world(index) + Vector2(-23.0 - 3.0 * index, 31.0)


static func _advance_clip(travel: float) -> Dictionary:
	if travel > (ADVANCE_LONG_DISTANCE + ADVANCE_EXTENDED_DISTANCE) * 0.5:
		return ADVANCE_EXTENDED_MOTION.data
	if travel > (ADVANCE_NATIVE_DISTANCE + ADVANCE_LONG_DISTANCE) * 0.5:
		return ADVANCE_LONG_MOTION.data
	return ADVANCE_MOTION.data


static func _advance_sample(seconds: float, clip: Dictionary) -> float:
	return clampf(seconds * float(clip.fps), 0.0, float(clip.samples.size() - 1))


static func advance_distance(seconds: float) -> float:
	return advance_motion_distance(seconds, ADVANCE_NATIVE_DISTANCE)


static func advance_motion_distance(seconds: float, travel: float) -> float:
	var clip := _advance_clip(travel)
	var samples: Array = clip.samples
	var sample := _advance_sample(seconds, clip)
	var current := floori(sample)
	var next := mini(current + 1, samples.size() - 1)
	var distance := lerpf(float(samples[current].advance), float(samples[next].advance), sample - current)
	return distance * (travel / float(clip.distance))


static func advance_brake_time(travel: float) -> float:
	var clip := _advance_clip(travel)
	return float(clip.contacts[-1].frame) / float(clip.fps)


static func advance_end_time(travel: float) -> float:
	var clip := _advance_clip(travel)
	return float(clip.samples.size() - 1) / float(clip.fps)


func present_advance(seconds: float, travel := ADVANCE_NATIVE_DISTANCE) -> void:
	var clip := _advance_clip(travel)
	var frame := roundi(_advance_sample(seconds, clip))
	var extra_time := advance_end_time(travel) - 3.0
	var park := smoothstep(0.04, 0.47, seconds) * (1.0 - smoothstep(2.43, 2.92, seconds - extra_time))
	var retraction := roundi(park * 5.0)
	if frame == _advance_frame and retraction == _advance_retraction:
		return
	var prior := _advance_frame
	_advance_frame = frame
	_advance_retraction = retraction
	match float(clip.distance):
		ADVANCE_EXTENDED_DISTANCE: _advance_atlas = ADVANCE_EXTENDED_HEAD
		ADVANCE_LONG_DISTANCE: _advance_atlas = ADVANCE_LONG_HEAD
		_: _advance_atlas = ADVANCE_HEAD
	_advance_cell = Vector2(float(clip.cell[0]), float(clip.cell[1]))
	_advance_columns = int(clip.columns)
	var distance := advance_motion_distance(seconds, travel)
	var distance_ratio := travel / float(clip.distance)
	for contact: Dictionary in clip.contacts:
		var contact_frame := int(contact.frame)
		if contact_frame <= prior or contact_frame > frame:
			continue
		var pose: Dictionary = clip.samples[contact_frame]
		var claw := int(contact.claw)
		var toe: Array = pose.toes[claw]
		# The caller has moved the row to the current sample. Recover the
		# contact root when a physics step passed over the marked frame.
		var root_delta := distance - float(pose.advance) * distance_ratio
		var contact_origin := to_global(_head + Vector2(root_delta, 0.0))
		advance_contact.emit(contact_origin + Vector2(float(toe[0]), float(toe[1])), claw)
	queue_redraw()


func end_advance() -> void:
	if _advance_frame < 0:
		return
	_advance_frame = -1
	_advance_retraction = 0
	queue_redraw()


func set_bank_state(index: int, open: bool) -> void:
	if index < 0 or index >= _banks.size():
		return
	if open:
		_exposed = index
	elif _exposed == index:
		_exposed = -1
	queue_redraw()


func set_chase_core_health(remaining: int) -> void:
	if _chase_core_health != remaining:
		_chase_core_health = remaining
		queue_redraw()


func set_barrage_state(kind: StringName, mode: StringName, opened: int) -> void:
	var visible_core := opened if kind in [&"aim", &"warning", &"vent", &"open"] else -1
	if kind == _state and mode == _mode and visible_core == _exposed:
		return
	_state = kind
	_mode = mode
	_exposed = visible_core
	_age = 0.0
	_draw_tick = 0
	set_process(kind in [&"vent", &"open", &"charge", &"warning", &"firing", &"aim",
		&"head_aim", &"head_warning", &"head_attack"])
	queue_redraw()


func set_weapon_form(form: StringName) -> void:
	if _weapon_form == form:
		return
	_weapon_form = form
	queue_redraw()


func bank_weapon_form(index: int) -> StringName:
	return _weapon_form if index >= 0 and index < _banks.size() else &""


func set_latches(bank: int, remaining_mask: int) -> void:
	if _latch_bank == bank and _latch_mask == remaining_mask:
		return
	_latch_bank = bank
	_latch_mask = remaining_mask
	queue_redraw()


func latch_global_position(bank: int, side: int) -> Vector2:
	return to_global(_banks[bank] + LATCH_OFFSETS[side])


func core_global_position(bank: int) -> Vector2:
	return to_global(_banks[bank] + COIL.round().rotated(-global_rotation))


func head_muzzle_global_position() -> Vector2:
	return to_global(current_axis()[0] + HEAD_MUZZLE.rotated(-global_rotation))


func set_head_aim(axis: Vector2, locked: bool) -> void:
	var bearing := axis.normalized()
	if bearing.is_equal_approx(_head_aim) and locked == _head_aim_locked:
		return
	_head_aim = bearing
	_head_aim_locked = locked
	queue_redraw()


func set_emissions(warning_banks: PackedInt32Array, firing_banks: PackedInt32Array,
		shot_lanes: Array[Dictionary] = []) -> void:
	var bearings := PackedVector2Array()
	bearings.resize(_banks.size())
	var powers := PackedFloat32Array()
	powers.resize(_banks.size())
	# The strongest lane is the physical pointing direction of a shared nozzle.
	for lane in shot_lanes:
		var bank: int = lane.bank
		var power: float = lane.get("power", 1.0)
		if bank >= 0 and bank < bearings.size() and power > powers[bank]:
			bearings[bank] = lane.direction
			powers[bank] = power
	if warning_banks == _warning and firing_banks == _firing and bearings == _gun_bearings:
		return
	_warning = warning_banks
	_firing = firing_banks
	_gun_bearings = bearings
	queue_redraw()


func _process(delta: float) -> void:
	_age += delta
	var tick := int(_age * 20.0)
	if tick != _draw_tick:
		_draw_tick = tick
		queue_redraw()


func _draw() -> void:
	if _banks.is_empty():
		return
	if _crawling and landing_extension_progress < 1.0:
		var frame := clampi(floori(landing_extension_progress * LANDING_FRAMES), 0, LANDING_FRAMES - 1)
		var row := floori(float(frame) / LANDING_COLUMNS)
		var cell := Rect2(Vector2(frame % LANDING_COLUMNS, row) * LANDING_CELL, LANDING_CELL)
		_project_at(_stride.axis[0])
		draw_texture_rect_region(LANDING_EXTENSION, Rect2(-LANDING_PIVOT, LANDING_CELL), cell)
		draw_set_transform(Vector2.ZERO)
		return
	var axis := current_axis()
	var draw_axis := axis.duplicate()
	draw_axis[1] += _bank_neck_shift * (1.0 - smoothstep(0.0, 0.6, assembly_progress))
	if not _crawling:
		_draw_mounting_rails()
	_draw_neck(axis, draw_axis[1])
	for i in range(2, axis.size()):
		var joint := draw_axis[i - 1].lerp(draw_axis[i], 0.5)
		_project_at(joint)
		if _crawling:
			_draw_cell(JOINT_CRAWL, BANK_CELL, _stride.heading_column(draw_axis[i] - draw_axis[i - 1]))
		else:
			_draw_pose(COUPLER_POSES, BANK_CELL, 1.0)

	var order := range(axis.size())
	if _crawling:
		order.sort_custom(func(a: int, b: int) -> bool:
			var depth := global_transform.basis_xform(draw_axis[a] - draw_axis[b]).y
			return a < b if is_zero_approx(depth) else depth < 0.0)
	for i: int in order:
		var tangent := axis[mini(i + 1, axis.size() - 1)] - axis[maxi(0, i - 1)]
		_project_at(draw_axis[i])
		if i == 0:
			if _crawling:
				_draw_walking_head()
			elif _advance_frame >= 0:
				_draw_cell(_advance_atlas, _advance_cell, _advance_frame % _advance_columns,
					floori(float(_advance_frame) / _advance_columns))
			else:
				_draw_pose(HEAD_DOCK, _head_cell, assembly_progress)
				if assembly_progress >= 1.0 and not _head_aim.is_zero_approx():
					_draw_head_nozzle()
		elif i == axis.size() - 1:
			if _crawling:
				_draw_cell(TAIL_CRAWL, BANK_CELL, _stride.heading_column(tangent))
			else:
				_draw_pose(TAIL_POSES, BANK_CELL, 1.0)
		elif _crawling:
			_draw_cell(BAY_CRAWL, BANK_CELL, _stride.heading_column(tangent), i - 1)
		else:
			_draw_bank(i - 1)
	if _finisher_time >= 0.0:
		_draw_finisher_lock()
	draw_set_transform(Vector2.ZERO)


func _draw_mounting_rails() -> void:
	var first := _banks[0]
	var top := first.y - 32.0
	var bottom := _banks[-1].y + 32.0
	var end := lerpf(top, bottom, smoothstep(0.56, 1.0, assembly_progress))
	if end - top < 3.0:
		return
	draw_set_transform(Vector2.ZERO)
	# A common transverse mount keeps the four individually armoured banks in one line.
	for offset: float in [-26.0, 26.0]:
		var x := first.x + offset
		draw_rect(Rect2(x - 4.0, top, 8.0, end - top), Color("#31292b"))
		draw_line(Vector2(x - 2.0, top + 1.0), Vector2(x - 2.0, end - 1.0), Color("#776458"), 2.0)
	for bank: Vector2 in _banks:
		var y := bank.y - 32.0
		if y + 5.0 <= end:
			draw_rect(Rect2(first.x - 31.0, y, 62.0, 5.0), Color("#423436"))
			for offset: float in [-26.0, 26.0]:
				draw_rect(Rect2(first.x + offset - 1.0, y + 1.0, 2.0, 2.0), Color("#b29575"))


func _sprite_forward(column: int) -> Vector2:
	return Vector2.from_angle(deg_to_rad(35.0 - 15.0 * column))


func _fit_first_bank() -> void:
	var axis: PackedVector2Array = _stride.axis
	var bank_col := _stride.heading_column(axis[2] - axis[0])
	var head_offset: Vector2 = HEAD_NECK_CRAWL[_stride.head_column]
	var bank_offset: Vector2 = BANK_NECK_CRAWL[bank_col]
	var flange_gap := (axis[0] - axis[1]).rotated(global_rotation) + head_offset - bank_offset
	# Measure the side error on a common plane so the different heights of the
	# flanges do not shift the cargo sideways even on straight track.
	var side := _sprite_forward(bank_col).orthogonal()
	var lateral := (flange_gap + Vector2(0.0, NECK_FLANGE_RISE)).dot(side)
	var travel := clampf(lateral, -NECK_LATERAL_TRAVEL, NECK_LATERAL_TRAVEL)
	var target := (side * travel * smoothstep(0.0, 0.05, crawl_progress)).rotated(-global_rotation)
	_bank_neck_shift = _bank_neck_shift.move_toward(target, NECK_TRACK_SPEED * get_physics_process_delta_time())


func _draw_neck(axis: PackedVector2Array, bank_origin: Vector2) -> void:
	var col := _stride.heading_column(axis[1] - axis[0]) if _crawling else BANK_NECK_CRAWL.size() - 1
	var forward := _sprite_forward(col)
	var half_length := COUPLER_HALF_LENGTH / Vector2(forward.x, forward.y / PROJECTION_SLOPE).length()
	var source_axis := forward * (half_length * 2.0)
	var source_back := COUPLER_CENTER - source_axis * 0.5
	var source_frame := Transform2D(source_axis, forward.orthogonal(), source_back)
	var bank_col := _stride.heading_column(axis[2] - axis[0]) if _crawling else BANK_NECK_CRAWL.size() - 1
	var dock_frame := roundi(assembly_progress * (HEAD_NECK_DOCK.size() - 1))
	var head_offset: Vector2 = HEAD_NECK_CRAWL[_stride.head_column] if _crawling else HEAD_NECK_DOCK[dock_frame]
	var bank_offset: Vector2 = BANK_NECK_CRAWL[bank_col]
	var back := bank_origin + bank_offset.rotated(-global_rotation)
	var front := axis[0] + head_offset.rotated(-global_rotation)
	if _crawling and crawl_progress < 0.05:
		# Match the baked landing pose as the coupler takes up the load.
		var grip := smoothstep(0.0, 0.05, crawl_progress)
		var midpoint := axis[0].lerp(axis[1], 0.5)
		back = (midpoint + source_back.rotated(-global_rotation)).lerp(back, grip)
		front = (midpoint + (source_back + source_axis).rotated(-global_rotation)).lerp(front, grip)
	var neck_axis := front - back
	if neck_axis.length_squared() < 0.01:
		return
	# Both ends stay embedded in the metal sockets. Extend only along the sleeve.
	var target_frame := Transform2D(neck_axis, neck_axis.normalized().orthogonal(), back)
	draw_set_transform_matrix(target_frame * source_frame.affine_inverse())
	_draw_cell(JOINT_CRAWL, BANK_CELL, col)


func docked_axis() -> PackedVector2Array:
	return _rest_axis


func current_axis() -> PackedVector2Array:
	if _crawling:
		return _stride.axis
	if assembly_progress >= 1.0 or _stride.dock.is_empty():
		return _rest_axis
	var axis := _rest_axis.duplicate()
	for i in axis.size():
		var fraction := float(i) / float(axis.size() - 1)
		var slide := smoothstep(0.06 + 0.14 * fraction, 0.55 + 0.20 * fraction, assembly_progress)
		axis[i] = _stride.dock[i].lerp(_rest_axis[i], slide)
	return axis


func _draw_walking_head() -> void:
	var left: Array = _stride.sockets("left").shoulder
	var right: Array = _stride.sockets("right").shoulder
	var far_side := "left" if left[1] < right[1] else "right"
	_draw_walking_claw(far_side)
	_project_at(_stride.axis[0])
	_draw_cell(SKULL_CRAWL, _head_cell, _stride.head_column)
	_draw_walking_claw("right" if far_side == "left" else "left")


func _draw_walking_claw(side: String) -> void:
	var bones := _stride.arm_sockets(side)
	var texture := CLAW_LEFT if side == "left" else CLAW_RIGHT
	var col := _stride.arm_column(side)
	var origin := _stride.arm_origin(side)
	_project_at(origin)
	var shift := (_stride.toe_target(side) - origin - _stride.socket_offset(bones.toe)).rotated(global_rotation)
	if shift.length_squared() < 0.01:
		_draw_cell(texture, _head_cell, col, _stride.gait_row)
		return
	var shoulder := Vector2(bones.shoulder[0], bones.shoulder[1])
	var wrist := Vector2(bones.wrist[0], bones.wrist[1])
	var axis := shoulder.direction_to(wrist)
	var along := shoulder.dot(axis)
	var at_palm := wrist.dot(axis)
	for tip: Array in bones.tips:
		at_palm = minf(at_palm, Vector2(tip[0], tip[1]).dot(axis))
	var normal := axis.orthogonal()
	var half := _head_cell * 0.5
	var rect := PackedVector2Array([-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)])
	var atlas_origin := Vector2(col, _stride.gait_row) * _head_cell + half
	# Three affine strips keep the shoulder socket fixed, transmit the pull along
	# the forearm, and move the entire palm and all three steel teeth rigidly.
	var cuts := PackedFloat32Array([-400.0, along + 1.0, at_palm - 2.0, 400.0])
	for i in 3:
		var edge1 := axis * cuts[i]
		var edge2 := axis * cuts[i + 1]
		var slab := PackedVector2Array([edge1 - normal * 400.0, edge2 - normal * 400.0,
				edge2 + normal * 400.0, edge1 + normal * 400.0])
		var regions := Geometry2D.intersect_polygons(rect, slab)
		if regions.is_empty():
			continue
		var vertices: PackedVector2Array = regions[0]
		var uv := PackedVector2Array()
		for j in vertices.size():
			var point := vertices[j]
			uv.append((atlas_origin + point) / texture.get_size())
			vertices[j] += shift * clampf(inverse_lerp(cuts[1], cuts[2], point.dot(axis)), 0.0, 1.0)
		draw_polygon(vertices, PackedColorArray([Color.WHITE]), uv, texture)


func visible_crawl_toes(side: String) -> PackedVector2Array:
	var result := PackedVector2Array()
	if _crawling:
		var bones := _stride.arm_sockets(side)
		var origin := _stride.toe_target(side) - _stride.socket_offset(bones.toe)
		for tip: Array in bones.tips:
			result.append(origin + _stride.socket_offset(tip))
	return result


func _project_at(at: Vector2) -> void:
	# Keep baked verticals aligned with camera up as sections slide across the deck.
	draw_set_transform(at, -global_rotation)


func _draw_pose(sheet: Texture2D, cell: Vector2, progress: float, row := 0) -> void:
	var last := roundi(float(sheet.get_width()) / cell.x) - 1
	_draw_cell(sheet, cell, roundi(progress * last), row)


func _draw_cell(sheet: Texture2D, cell: Vector2, frame: int, row := 0) -> void:
	var source := Rect2(Vector2(frame, row) * cell, cell)
	draw_texture_rect_region(sheet, Rect2(-cell * 0.5, cell), source)


func _draw_head_nozzle() -> void:
	# Only the throat gimbal steers. The skull, planted claws and neck stay on their docking pivots.
	var tip := HEAD_MUZZLE
	var hinge := tip - _head_aim * 10.0
	var across := _head_aim.orthogonal()
	var rim_a := (tip + across * 4.0).round()
	var rim_b := (tip - across * 4.0).round()
	draw_colored_polygon(PackedVector2Array([
		rim_a, (hinge + across * 3.0).round(), (hinge - across * 3.0).round(), rim_b,
	]), Color("#3b2f34"))
	draw_line((hinge + across * 2.0).round(), rim_a, Color("#8d7364"), 1.5)
	draw_line(rim_a, rim_b, Color("#a47958"), 3.0)
	var glow := Color("#ffd396") if _head_aim_locked else Color("#dc7d4a")
	draw_line((tip - across * 1.5).round(), (tip + across * 1.5).round(), glow, 2.0)


func _draw_bank(index: int) -> void:
	if _finisher_time >= 0.0:
		_draw_finisher_bank(index)
		return
	if assembly_progress < 1.0:
		var offset := 0.06 * index
		_draw_pose(BAY_DOCK, BANK_CELL, smoothstep(0.15 + offset, 0.81 + offset, assembly_progress), index)
		return
	if _advance_retraction > 0 and _weapon_form == &"sweep":
		_draw_cell(ADVANCE_CANNONS, BANK_CELL, _advance_retraction, index)
		return
	var exposed := _exposed == index
	var venting := exposed and _state == &"vent"
	var shooting := index in _firing
	if _weapon_form == &"overload" and siege_progress < 1.0:
		_draw_pose(WEAPON_CHANGE, WEAPON_CELL, siege_progress, WEAPON_CHANGE_BANK_ROWS + index)
		return
	elif _weapon_form == &"breach" and breach_progress < 1.0:
		_draw_pose(WEAPON_CHANGE, WEAPON_CELL, breach_progress, index)
		return
	elif _weapon_form == &"overload":
		var texture := SIEGE_READY
		if exposed:
			texture = SIEGE_OPEN
		elif shooting:
			texture = SIEGE_RECOIL
		_draw_cell(texture, BANK_CELL, 0, index)
		_draw_cell(SIEGE_HATCH, WEAPON_CELL, int(exposed and not venting))
	elif _weapon_form == &"breach":
		var frame := 0
		if exposed and not venting:
			frame = 1
		elif shooting:
			frame = 2
		_draw_cell(BREACH_BANK, WEAPON_CELL, frame, index)
	elif shooting:
		_draw_cell(BAY_RECOIL, BANK_CELL, 0, index)
	else:
		var pose := BayPose.CLOSED
		if exposed:
			pose = BayPose.VENT if venting else BayPose.OPEN
		_draw_cell(BAY_STATES, BANK_CELL, pose, index)

	if venting:
		_draw_vent()
	elif exposed:
		_draw_core_cue()
	if index == _latch_bank and (not exposed or venting):
		_draw_latches()
	if shooting or index in _warning:
		_draw_gun_cues(index, shooting)


func _draw_finisher_bank(index: int) -> void:
	var impact := FINISH_FIRST_DROP + FINISH_DROP_GAP * index
	var drop := clampf(inverse_lerp(impact - 0.20, impact, _finisher_time), 0.0, 1.0)
	var age := maxf(0.0, _finisher_time - impact)
	var bounce := sin(age * 34.0) * exp(-age * 12.0) * 4.5
	var shift := Vector2(-23.0 - index * 3.0, 29.0) * drop * drop + Vector2(0, -bounce)
	draw_set_transform(_banks[index] + shift.rotated(-global_rotation),
		-global_rotation + deg_to_rad(-13.0 + index * 3.0) * drop)
	var tint := Color.WHITE.lerp(Color("#ad837c"), 0.47 * drop)
	draw_texture_rect_region(SIEGE_READY, Rect2(-BANK_CELL * 0.5, BANK_CELL),
		Rect2(Vector2(0, index * BANK_CELL.y), BANK_CELL), tint)
	if drop < 1.0:
		_draw_cell(SIEGE_HATCH, WEAPON_CELL, 0)


func _draw_finisher_lock() -> void:
	_project_at(_banks[0])
	var at := FINISH_LOCK_OFFSET + Vector2(0, 9)
	var plate := PackedVector2Array([
		at + Vector2(-13, -1), at + Vector2(14, -3),
		at + Vector2(13, 5), at + Vector2(-13, 8),
	])
	draw_colored_polygon(plate, Color("#392a2b"))
	draw_line(plate[0], plate[1], Color("#76524a"), 2.0)
	draw_rect(Rect2(at + Vector2(-9, 3), Vector2(3, 2)), Color("#ac865c"))
	draw_rect(Rect2(at + Vector2(9, 0), Vector2(3, 2)), Color("#ac865c"))
	if _finisher_time < FINISH_STOMP:
		draw_rect(Rect2(at + Vector2(-5, -8), Vector2(12, 8)), Color("#58352c"))
		draw_line(at + Vector2(-5, -9), at + Vector2(7, -9), Color("#ab7351"), 2.0)
	else:
		var age := clampf(_finisher_time - FINISH_STOMP, 0.0, 0.30)
		var fragment := at + Vector2(58.0 * age, -27.0 * sin(age / 0.3 * PI) + 14.0 * age)
		draw_line(fragment, fragment + Vector2(10, -3).rotated(age * 15.0), Color("#bc805f"), 4.0)


func _draw_core_cue() -> void:
	var center := COIL.round()
	var hot := 0.78 + 0.22 * sin(_age * 17.0)
	var light := Color(1.0, 0.73, 0.41, hot)
	draw_rect(Rect2(center - Vector2(2, 2), Vector2(4, 4)), Color(1.0, 0.88, 0.65, hot))
	for side: float in [-1.0, 1.0]:
		var x := center.x + side * 7.0
		draw_line(Vector2(x, center.y - 4), Vector2(x, center.y + 4), light)
		draw_line(Vector2(x, center.y - 4), Vector2(x - side * 3.0, center.y - 4), light)
		draw_line(Vector2(x, center.y + 4), Vector2(x - side * 3.0, center.y + 4), light)
	if _chase_core_health >= 0:
		var origin := Vector2(-9, -42)
		draw_rect(Rect2(origin - Vector2.ONE, Vector2(20, 7)), Color("#302025"))
		for index in 2:
			var pip := Rect2(origin + Vector2(index * 10, 0), Vector2(8, 5))
			draw_rect(pip, Color("#ffad55") if index < _chase_core_health else Color("#624035"))


func _draw_vent() -> void:
	var fade := maxf(0.0, 1.0 - _age / 0.24)
	for i in 3:
		var steam := COIL + Vector2(3 * i, -9 - _draw_tick * 2 - 3 * i)
		draw_rect(Rect2(steam, Vector2(4 + i, 2 + i)), Color(0.69, 0.60, 0.52, fade * 0.80))


func muzzle_global_position(index: int, siege_cannon: bool) -> Vector2:
	var socket: Vector2 = MUZZLES[1]
	if siege_cannon:
		socket = SIEGE_MUZZLE
	elif _weapon_form == &"breach":
		socket = BREACH_MUZZLE
	return to_global(_banks[index] + socket.rotated(-global_rotation))


func _draw_latches() -> void:
	for side in LATCH_OFFSETS.size():
		var contact: Vector2 = Vector2(LATCH_OFFSETS[side]).rotated(global_rotation).round()
		var armed := (_latch_mask & (1 << side)) != 0
		if armed:
			var highlight := 0.77 + 0.23 * sin(_age * 19.0 + float(side))
			draw_rect(Rect2(contact - Vector2(4, 3), Vector2(9, 7)), Color("#5e3225"))
			draw_rect(Rect2(contact - Vector2(3, 3), Vector2(7, 2)), Color("#ae6842"))
			draw_rect(Rect2(contact - Vector2(3, 1), Vector2(7, 4)), Color("#f5aa5b"), true)
			draw_rect(Rect2(contact - Vector2(2, 1), Vector2(5, 2)), Color(1.0, 0.88, 0.66, highlight))
		else:
			draw_rect(Rect2(contact - Vector2(3, 2), Vector2(6, 4)), Color("#392d30"))
			draw_line(contact + Vector2(-3, 1), contact + Vector2(2, -2), Color("#6d5951"), 1.0)


func _draw_gun_cues(index: int, shooting: bool) -> void:
	var sockets := MUZZLES
	if _weapon_form == &"overload":
		sockets = [SIEGE_MUZZLE]
	elif _weapon_form == &"breach":
		sockets = [BREACH_MUZZLE]
	var direction := -global_transform.x.normalized()
	if index < _gun_bearings.size() and not _gun_bearings[index].is_zero_approx():
		direction = _gun_bearings[index]
	for tip: Vector2 in sockets:
		if shooting and _draw_tick % 3 != 2:
			draw_line(tip, tip + direction * 8.0, Color("#e76843"), 4.0)
			draw_line(tip, tip + direction * 4.0, Color("#ffd197"), 2.0)
		elif not shooting:
			var across := direction.orthogonal()
			var cuff := (tip - direction * 4.0).round()
			draw_line(cuff, tip.round(), Color("#402f32"), 4.0)
			draw_line((cuff + across).round(), (tip + across).round(), Color("#967a69"), 1.5)
			draw_line((tip - across * 2.0).round(), (tip + across * 2.0).round(), Color("#e99956"), 2.0)
