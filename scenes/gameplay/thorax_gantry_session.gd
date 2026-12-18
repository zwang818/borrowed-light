extends Node
## Owns only the exploration-to-crane transition. All hoist/landing events come
## from the live controller. The room owns persistence and the cabinet interlock.

const CLOCK := preload("res://scenes/gameplay/interaction_time_controller.gd")
const FOCUS := Vector2(2160, 424)
const FRAME := Vector2(1000, 798)
const LEVER := Vector2(2475, 621)
const PAN := 0.55

var active := false
var committing := false
var clock := CLOCK.new()
var _room
var _controller
var _shortcuts: Node
var _camera: Camera2D
var _camera_mode: ProcessMode
var _art_mode: ProcessMode
var _smooth: bool
var _home: Vector2
var _zoom: Vector2
var _ambient: PointLight2D
var _transition: Tween
var _arm: Node2D
var _arm_rotation := 0.0
var _closing := false
var _hud_visible: bool
var _input_enabled: bool


func configure(room, shortcuts: Node) -> void:
	_room = room
	_camera = room.camera
	_shortcuts = shortcuts
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_physics_process(false)
	add_child(clock)
	room.gantry.setup_puzzle()
	_controller = room.gantry.puzzle
	_controller.exit_requested.connect(_leave)
	_controller.layout_changed.connect(_checkpoint)
	_controller.completed.connect(_complete)
	get_viewport().size_changed.connect(_resize)
	# A local work light never activates a breaker or cancels a cleaner attack.
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0, 0.42, 0.70, 1])
	gradient.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1,1,1,0.5), Color.TRANSPARENT])
	var falloff := GradientTexture2D.new()
	falloff.fill = GradientTexture2D.FILL_RADIAL
	falloff.fill_from = Vector2(0.5, 0.5)
	falloff.fill_to = Vector2(1.0, 0.5)
	falloff.width = 512
	falloff.height = 512
	falloff.gradient = gradient
	_ambient = PointLight2D.new()
	_ambient.name = "GantryWorkLamp"
	_ambient.texture = falloff
	_ambient.texture_scale = 2.5
	_ambient.energy = 0
	_ambient.color = Color("fff0d8")
	room.map.add_child(_ambient)
	_ambient.position = FOCUS


func begin() -> bool:
	var player = _room.player
	if active or get_tree().paused or player.is_dead or not player.controls_enabled or not clock.begin_pause(self):
		return false
	active = true
	_closing = false
	player.pulse_gun.cancel()
	player.controls_enabled = false
	player._cancel_active()
	player.velocity = Vector2.ZERO
	player.aim_at(_room.map.to_global(LEVER))
	var rig = player.get_node("Facing/XiaoyiCombatVisual")
	# Aiming rotates the Facing parent. The paused eight-way rig still needs
	# the same upright correction that its normal physics tick would perform.
	rig.global_rotation = 0.0
	rig.facing_row = 4
	rig.target_row = 4
	rig.update_animation(0.0, Vector2.ZERO, true)
	_arm = rig.arm_nodes[1]
	_arm_rotation = _arm.rotation
	_hud_visible = _room.get_node("HUD").visible
	_room.get_node("HUD").hide()
	_room.objective.hide()
	_room.baffle.hide()
	# PauseInput also runs while paused. The gantry owns Tab and Esc exclusively
	# until the return pan ends, including when the action bindings are remapped.
	_input_enabled = _shortcuts.is_processing_input()
	_shortcuts.set_process_input(false)
	_camera_mode = _camera.process_mode
	_art_mode = _room.map.get_node("Art").process_mode
	_room.map.get_node("Art").process_mode = Node.PROCESS_MODE_ALWAYS
	_smooth = _camera.position_smoothing_enabled
	_home = _camera.global_position
	_zoom = _camera.zoom
	var center := _camera.get_screen_center_position()
	_camera.process_mode = Node.PROCESS_MODE_ALWAYS
	_camera.position_smoothing_enabled = false
	_camera.global_position = center
	_transition = _pan(_room.map.to_global(FOCUS), _fit_zoom(), PAN)
	_transition.parallel().tween_property(_ambient, "energy", 0.68, PAN)
	set_physics_process(true)
	_controller.begin_operation()
	return true


func _fit_zoom() -> Vector2:
	var ratio := get_viewport().get_visible_rect().size / FRAME
	return Vector2.ONE * minf(ratio.x, ratio.y)


func _resize() -> void:
	if active and not _closing:
		_transition = _pan(_room.map.to_global(FOCUS), _fit_zoom(), 0.2)
		_ambient.energy = 0.68


func _physics_process(delta: float) -> void:
	if _controller.manual.visible: return
	var target: Vector2 = _room.map.to_global(LEVER)
	target.x += Input.get_axis(&"move_left", &"move_right") * 9.0
	_arm.global_rotation = lerp_angle(_arm.global_rotation, _arm.global_position.angle_to_point(target), minf(1, delta * 14.0))


func _checkpoint() -> void:
	if active and not _closing and not _controller.snapshot().get("done", false):
		if not _room._save_journey():
			_leave(false, true)


func _complete() -> void:
	if not active or _closing or not _controller.snapshot().get("done", false):
		return
	committing = true
	var ok: bool = _room._advance_right(_room.SALVAGE.MOVED)
	committing = false
	_leave(ok, not ok)


func _pan(center: Vector2, zoom: Vector2, seconds: float) -> Tween:
	if _transition and _transition.is_valid():
		_transition.kill()
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_camera, "global_position", center, seconds)
	tween.parallel().tween_property(_camera, "zoom", zoom, seconds)
	return tween


func _leave(success := false, failed := false) -> void:
	if _closing or not active:
		return
	_closing = true
	_controller.end_operation()
	if failed:
		# A disk error must not leave a solved crane bound to RUNNING.
		_room._restore_gantry()
	elif not success:
		_room._save_journey()
	_room._refresh_salvage_points()
	_room.objective.hide()
	_room.baffle.hide()
	if success:
		var focus: Vector2 = _room.map.get_node("RightBaffleOriginBlocker").global_position
		_transition = _pan(focus, _fit_zoom() * 1.5, 0.48)
		_transition.tween_interval(0.32)
		_transition.tween_property(_camera, "global_position", _home, PAN)
		_transition.parallel().tween_property(_camera, "zoom", _zoom, PAN)
	else:
		_transition = _pan(_home, _zoom, PAN)
	_transition.parallel().tween_property(_ambient, "energy", 0.0, PAN)
	_transition.tween_callback(_restore)


func abort() -> void:
	if not active:
		return
	if _transition:
		_transition.kill()
	if not _closing:
		_controller.end_operation()
	_restore()


func _restore() -> void:
	active = false
	_closing = false
	set_physics_process(false)
	_arm.rotation = _arm_rotation
	_ambient.energy = 0
	_camera.global_position = _home
	_camera.zoom = _zoom
	_camera.position_smoothing_enabled = _smooth
	_camera.reset_smoothing()
	_camera.force_update_scroll()
	_camera.process_mode = _camera_mode
	_room.map.get_node("Art").process_mode = _art_mode
	_room.player.controls_enabled = not _room.player.is_dead and not _room.transfer_pending
	_room.get_node("HUD").visible = _hud_visible
	_room._refresh_salvage_points()
	_shortcuts.set_process_input(_input_enabled)
	clock.release()
