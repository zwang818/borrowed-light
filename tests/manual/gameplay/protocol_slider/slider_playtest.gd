extends "res://scenes/gameplay/spine_story_level.gd"

const FIXTURE := preload("slider_fixture.gd")
const SOCKET_INTERACTION := "SliderSocket"
const RELEASE_INTERACTION := "SliderRelease"

var slider_fixture: FIXTURE
var hookup: Tween
var push_camera_weight := 0.0

func _ready() -> void:
	await super._ready()
	protocol_rail.hide()
	protocol_rail.set_process(false)
	protocol_rail.demo_reader.set_active(false)
	protocol_rail.console.hide()
	var old_console := protocol_rail.console.get_node_or_null("Body") as StaticBody2D
	if old_console != null:
		old_console.collision_layer = 0

	slider_fixture = FIXTURE.new()
	slider_fixture.name = "MaintenanceSlider"
	add_child(slider_fixture)
	slider_fixture.configure(demo_cleaner, hero(), F)
	slider_fixture.reset(state.receipt_learned)
	slider_fixture.docked.connect(_update_interaction_prompts)
	slider_fixture.rail_finished.connect(_update_interaction_prompts)

	var socket_point := INTERACTION_POINT.new()
	socket_point.name = SOCKET_INTERACTION
	socket_point.interaction_id = &"SliderSocket"
	interaction_points["ProtocolTerminalUse"].get_parent().add_child(socket_point)
	socket_point.global_position = slider_fixture.to_global(FIXTURE.SOCKET_CENTER + Vector2(-48, 0))
	socket_point.global_rotation = F.angle()
	socket_point.z_index = 8
	interaction_points[SOCKET_INTERACTION] = socket_point
	var release_point := INTERACTION_POINT.new()
	release_point.name = RELEASE_INTERACTION
	release_point.interaction_id = &"SliderRelease"
	socket_point.get_parent().add_child(release_point)
	release_point.global_position = slider_fixture.to_global(Vector2(-29, 0))
	release_point.global_rotation = F.angle()
	release_point.target_body = slider_fixture.block.get_rid()
	interaction_points[RELEASE_INTERACTION] = release_point
	release_point.global_position = slider_fixture.to_global(Vector2(0, 32))
	var font := FontVariation.new()
	font.base_font = preload("res://assets/fonts/noto_sans_sc_gameplay_ui.ttf")
	font.fallbacks = [preload("res://scenes/gameplay/spine_flow_theme.tres").default_font]
	interaction_label.add_theme_font_override("font", font)
	status_label.add_theme_font_override("font", font)
	var guide_label := patrol_guide.get_child(0) as Label
	guide_label.add_theme_font_override("font", font)
	guide_label.text = "击毁回位的清扫者，从后方推动方块。"
	if playtest_start == 1:
		state.hauler_first_cleared = true
		patrol_intro_seen = true
		_place_at_slider()

func _place_at_slider() -> void:
	hero().global_position = slider_fixture.to_global(Vector2(-78, 14))
	$Camera2D.reset_smoothing()

func _interaction_candidates() -> Dictionary:
	var candidates := super._interaction_candidates()
	candidates.erase("ProtocolObservation")
	candidates.erase("ProtocolTerminalUse")
	if is_instance_valid(slider_fixture) and slider_fixture.stage == FIXTURE.Stage.DOCKED:
		if not state.receipt_learned or protocol_suspended:
			candidates[SOCKET_INTERACTION] = "接入维护协议"
	if is_instance_valid(slider_fixture) and slider_fixture.stage == FIXTURE.Stage.RELEASE:
		candidates[RELEASE_INTERACTION] = "松开轨道锁扣"
	return candidates

func _interact(key: String) -> void:
	if key == RELEASE_INTERACTION:
		slider_fixture.release_cube()
		_update_interaction_prompts()
		return
	if key != SOCKET_INTERACTION:
		super._interact(key)
		return
	if slider_fixture.stage != FIXTURE.Stage.DOCKED:
		return
	if state.receipt_learned:
		protocol_suspended = false
		_sync_protocol()
		return
	if hookup != null:
		return
	hero().controls_enabled = false
	hero().velocity = Vector2.ZERO
	slider_fixture.power_on()
	_show_status_message("正在接入维护协议…", 0.65)
	hookup = create_tween()
	hookup.tween_interval(0.65)
	hookup.tween_callback(_finish_hookup)

func _finish_hookup() -> void:
	hookup = null
	if hero().is_dead:
		return
	hero().controls_enabled = true
	state.receipt_learned = true
	protocol_suspended = false
	if not _save_progress(false):
		state.receipt_learned = false
		return
	menus.unlock_achievement("spine_receipt")
	_sync_protocol()
	_update_interaction_prompts()
	_show_status_message("已获得隐身 · 检修区内可隐身移动", 5.0)

func _after_player_move() -> void:
	super._after_player_move()
	if not is_instance_valid(slider_fixture) or not _can_interact():
		return
	var player = hero()
	var motion := Input.get_vector(player.move_left_action, player.move_right_action,
		player.move_up_action, player.move_down_action)
	slider_fixture.push_from(player.map_movement_direction(motion), get_physics_process_delta_time())

func _update_camera() -> void:
	super._update_camera()
	if not is_instance_valid(slider_fixture):
		return
	var holding_frame: bool = slider_fixture.stage >= FIXTURE.Stage.RAIL and slider_fixture.stage <= FIXTURE.Stage.SEATING and hero().global_position.distance_to(slider_fixture.global_position) < 280
	push_camera_weight = move_toward(push_camera_weight, 1.0 if holding_frame else 0.0, get_process_delta_time() * 1.9)
	if push_camera_weight > 0.0:
		var center := slider_fixture.to_global(Vector2(81, 29))
		var bounds := Rect2(center, Vector2.ZERO).grow_individual(213, 118, 213, 118)
		_frame_camera(bounds, smoothstep(0.0, 1.0, push_camera_weight), $Camera2D.zoom.x)

func _update_interaction_prompts() -> void:
	super._update_interaction_prompts()
	if not is_instance_valid(slider_fixture) or not interaction_panel.visible:
		return
	var nearest := _nearest_interaction(hero().global_position, _interaction_candidates())
	if nearest in [RELEASE_INTERACTION, SOCKET_INTERACTION]:
		interaction_label.text = _interaction_candidates()[nearest]

func _update_status(delta: float) -> void:
	super._update_status(delta)
	if not is_instance_valid(slider_fixture) or state.receipt_learned or not _can_interact():
		return
	if hero().global_position.distance_to(slider_fixture.global_position) > 260:
		return
	match slider_fixture.stage:
		FIXTURE.Stage.PATROL:
			status_label.text = "等清扫者回到检修位"
		FIXTURE.Stage.EXPOSED:
			status_label.text = "模块已露出 · 击毁清扫者"
		FIXTURE.Stage.DROPPING, FIXTURE.Stage.RAIL:
			status_notice.hide()
			return
		FIXTURE.Stage.RELEASE:
			status_label.text = "导轨已走完一圈 · 松开锁扣"
		FIXTURE.Stage.FLOOR:
			status_notice.hide()
			return
		FIXTURE.Stage.SEATING:
			status_label.text = "方块正在归位"
		FIXTURE.Stage.DOCKED:
			status_label.text = "模块已就位 · 接入维护协议"
	status_notice.show()

func _retry() -> void:
	if hookup != null:
		hookup.kill()
		hookup = null
	push_camera_weight = 0.0
	var encounter_retry := hauler_second.story_active
	super._retry()
	if not encounter_retry and is_instance_valid(slider_fixture):
		slider_fixture.reset(state.receipt_learned)
		if playtest_start == 1:
			_place_at_slider()
