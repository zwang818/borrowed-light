extends Node2D
## An animated actor whose foot position and story cues are owned by the caller.

signal action_finished(action: StringName)
signal breaker_pulled
signal chest_light_extinguished

const IDLE_POSE := &"stand_up"
const IDLE_FRAME := 3
const WALK := &"escort_walk"
const BREAKER := &"pull_breaker"
const CHEST_LIGHT_OFF := &"chest_light_off"
const CUE_FRAME := 2

@export_range(30.0, 240.0, 1.0) var walk_speed := 108.0

@onready var _sprite: AnimatedSprite2D = $AnimatedSprite2D

var _active_action: StringName = &""
var _cue_sent := false
var _chest_is_dark := false


func _ready() -> void:
	_sprite.frame_changed.connect(_on_frame_changed)
	_sprite.animation_finished.connect(_on_animation_finished)
	hide()


func reset_actor(foot_global: Vector2) -> void:
	_active_action = &""
	_cue_sent = false
	_chest_is_dark = false
	global_position = foot_global
	hide()
	if is_node_ready():
		reset_physics_interpolation()
		_sprite.flip_h = false
		_sprite.rotation = 0.0
		_set_pose(IDLE_POSE, IDLE_FRAME)


func play_action(action: StringName) -> void:
	if _chest_is_dark or not _sprite.sprite_frames.has_animation(action):
		return
	_set_pose(action, 0)
	_cue_sent = false
	_active_action = action
	show()
	_sprite.play()


func show_pose(action: StringName, frame: int = 0) -> void:
	if _chest_is_dark or not _sprite.sprite_frames.has_animation(action):
		return
	_set_pose(action, frame)
	show()


func show_idle() -> void:
	show_pose(IDLE_POSE, IDLE_FRAME)


func show_last_pose(action: StringName) -> void:
	if _sprite.sprite_frames.has_animation(action):
		show_pose(action, _sprite.sprite_frames.get_frame_count(action) - 1)


func restore_dark_pose() -> void:
	show_last_pose(CHEST_LIGHT_OFF)
	_chest_is_dark = true


func move_toward_point(target_global: Vector2, delta: float) -> bool:
	if not global_position.is_equal_approx(target_global):
		if _chest_is_dark or delta <= 0.0:
			return false
		face_toward(target_global)
		if _active_action != WALK or not _sprite.is_playing():
			play_action(WALK)
		global_position = global_position.move_toward(target_global, walk_speed * delta)
	if not global_position.is_equal_approx(target_global):
		return false
	if _active_action == WALK:
		show_idle()
	return true


func face_toward(target_global: Vector2) -> void:
	# One asymmetric pose: turn slightly toward the target without swapping shoulders.
	var horizontal := target_global.x - global_position.x
	if not is_zero_approx(horizontal):
		_sprite.rotation = deg_to_rad(-4.0) if horizontal < 0.0 else 0.0


func _set_pose(action: StringName, frame: int) -> void:
	_active_action = &""
	_sprite.stop()
	_sprite.animation = action
	var last := _sprite.sprite_frames.get_frame_count(action) - 1
	_sprite.set_frame_and_progress(clampi(frame, 0, last), 0.0)


func _on_frame_changed() -> void:
	if _cue_sent or _sprite.frame < CUE_FRAME:
		return
	match _active_action:
		BREAKER:
			_cue_sent = true
			breaker_pulled.emit()
		CHEST_LIGHT_OFF:
			_cue_sent = true
			_chest_is_dark = true
			chest_light_extinguished.emit()


func _on_animation_finished() -> void:
	if _active_action == &"":
		return
	var completed := _active_action
	_active_action = &""
	action_finished.emit(completed)
