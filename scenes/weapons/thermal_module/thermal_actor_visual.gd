extends "res://tests/manual/b_combat/xiaoyi_scatter_pose_visual.gd"

const THERMAL_DATA: JSON = preload("art/thermal_actor.json")
const THERMAL_SHEET: Texture2D = preload("art/xiaoyi_thermal_arm.png")
const THERMAL_IDLE := &"thermal_idle"
const RIGHT_ARM := 1

var _thermal_frame := -1
var _thermal_art: Sprite2D
var _thermal_muzzle := Vector2.INF
var _thermal_target := Vector2.INF
var _thermal_gait_tick := -1


func set_thermal_pose(action: StringName, elapsed: float, target: Vector2 = Vector2.INF) -> void:
	var next_frame := _frame_at_time(action, elapsed)
	if next_frame < 0 and _thermal_frame < 0:
		return
	_thermal_frame = next_frame
	_thermal_target = target
	if arm_nodes.is_empty():
		return
	global_rotation = 0.0
	if _thermal_frame >= 0 and player.attack_mode == 3 and _sync_thermal_facing():
		_show_frame()
		return
	_refresh_arms()


func thermal_frame_index() -> int:
	return _thermal_frame


func thermal_muzzle_world_position() -> Vector2:
	if _thermal_art == null or _thermal_muzzle == Vector2.INF:
		return Vector2.INF
	return _thermal_art.to_global(_thermal_muzzle)


func thermal_aim_world_direction() -> Vector2:
	if player == null:
		return Vector2.RIGHT
	if _thermal_art == null or _thermal_frame < 0:
		return aim_vector(3)
	return _thermal_art.global_transform.x.normalized()


func sync_thermal_gait(delta: float) -> void:
	# The owning player moves before this visual. Advance the gait before it traces
	# from the nozzle, then skip the visual's later callback for the same tick.
	var tick := Engine.get_physics_frames()
	if _thermal_gait_tick == tick:
		return
	_thermal_gait_tick = tick
	super._physics_process(delta)


func _physics_process(delta: float) -> void:
	if _thermal_gait_tick != Engine.get_physics_frames():
		super._physics_process(delta)


func aim_vector(mode: int) -> Vector2:
	if mode == 3 and _thermal_frame >= 0 and not player.aim_direction.is_zero_approx():
		return player.aim_direction.normalized()
	return super.aim_vector(mode)


func _sync_thermal_facing() -> bool:
	# Update the shoulder row before the caller reads the muzzle for this tick.
	var angle := aim_vector(3).angle()
	var nearest := posmod(roundi((angle - PI / 2.0) / (PI / 4.0)), 8)
	var row_angle := PI / 2.0 + scatter_body_row * PI / 4.0
	if scatter_body_row < 0 or absf(angle_difference(row_angle, angle)) > PI / 8.0 + TURN_MARGIN:
		scatter_body_row = nearest
	if facing_row == scatter_body_row:
		return false
	facing_row = scatter_body_row
	target_row = facing_row
	turn_elapsed = 0.0
	return true


static func thermal_action_seconds(action: StringName) -> float:
	return float(_clip(action).get("duration_ms", 0)) / 1000.0


static func thermal_cue_seconds(action: StringName, cue: StringName) -> float:
	if cue == &"":
		return INF
	var elapsed_ms := 0
	for frame_id in _clip(action).get("frames", []):
		var frame: Dictionary = THERMAL_DATA.data.frames[int(frame_id)]
		if StringName(frame.get("event", "")) == cue:
			return elapsed_ms / 1000.0
		elapsed_ms += int(frame.duration_ms)
	return INF


static func _clip(action: StringName) -> Dictionary:
	var key := "ready" if action == THERMAL_IDLE else String(action)
	return THERMAL_DATA.data.animations.get(key, {})


static func _frame_at_time(action: StringName, elapsed: float) -> int:
	var clip := _clip(action)
	if clip.is_empty():
		return -1
	var elapsed_ms := floori(maxf(elapsed, 0.0) * 1000.0 + 0.000001)
	if clip.loop:
		elapsed_ms = posmod(elapsed_ms, int(clip.duration_ms))
	var frame_id := -1
	for id in clip.frames:
		frame_id = int(id)
		var frame: Dictionary = THERMAL_DATA.data.frames[frame_id]
		elapsed_ms -= int(frame.duration_ms)
		if elapsed_ms < 0:
			return frame_id
	return frame_id


func _refresh_arms() -> void:
	super._refresh_arms()
	if arm_nodes.is_empty():
		return
	if _thermal_frame < 0 and (_thermal_art == null or not _thermal_art.visible):
		return
	var pivot := arm_nodes[RIGHT_ARM]
	var stock_art := pivot.get_node("Art") as Sprite2D
	if _thermal_frame < 0:
		_thermal_art.hide()
		stock_art.show()
		_thermal_muzzle = Vector2.INF
		return

	if _thermal_art == null:
		_thermal_art = Sprite2D.new()
		_thermal_art.name = "ThermalArt"
		_thermal_art.centered = false
		_thermal_art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_thermal_art.texture = THERMAL_SHEET
		_thermal_art.region_enabled = true
		_thermal_art.region_filter_clip_enabled = true
		var shoulder_anchor: Array = THERMAL_DATA.data.arm.shoulder
		_thermal_art.offset = -Vector2(shoulder_anchor[0], shoulder_anchor[1])
		pivot.add_child(_thermal_art)

	var frame: Dictionary = THERMAL_DATA.data.frames[_thermal_frame]
	var rect: Array = frame.arm_rect
	_thermal_art.region_rect = Rect2(rect[0], rect[1], rect[2], rect[3])
	# The existing right arm supplies the shoulder, aim and head stacking. Mirror
	# the art about that shoulder so the nozzle point follows the same transform.
	var width := stock_art.scale.x * stock_art.texture.get_width()
	var flip := stock_art.flip_v
	if _thermal_target.is_finite():
		var direction := pivot.global_position.direction_to(_thermal_target)
		if not direction.is_zero_approx():
			pivot.global_rotation = direction.angle()
			if absf(direction.x) > 0.12:
				flip = direction.x < 0.0
	_thermal_art.scale = Vector2(width / ARM_LENGTH, -1.0 if flip else 1.0)
	var muzzle = frame.arm_muzzle
	_thermal_muzzle = Vector2.INF if muzzle == null else Vector2(muzzle[0], muzzle[1]) + _thermal_art.offset
	stock_art.hide()
	_thermal_art.show()
