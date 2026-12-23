extends Node2D
## The full Boss fight and all four practice starts use this same arena.

signal encounter_started
signal player_failed
signal encounter_reset
signal passage_opened
signal encounter_completed

const ACTOR := preload("res://scenes/weapons/thermal_module/thermal_actor_visual.gd")
const THERMAL_PLAYER := preload("res://scenes/gameplay/thorax_thermal_player.gd")
const SEAT := preload("four_phase/seat.gd")
const INPUT := preload("res://scenes/gameplay/input_bindings.gd")
const PAUSE := preload("res://scenes/gameplay/pause_input.gd")
const SERVICE := preload("res://scenes/levels/thorax/thorax_core_service.gd")
const STARTS := preload("graybox/start_points.gd")
const SELECTOR := preload("graybox/selector.gd")
const CONTACTS := preload("graybox/contact_overlay.gd")
const METER := preload("graybox/mainframe_health_hud.gd")
const CONDUCTOR := preload("score/conductor.gd")
const FENCE_BIT := 20
const FENCE_THICKNESS := 4.0
const STARTING_PRESSURE := 8
const INTERACT_REACH := 78.0
const EXIT_REACH := 16.0
const ARENA := Rect2(550, 560, 1750, 700)

@export_enum("完整 Boss 战", "Ⅰ 双掌镇压", "Ⅱ 黑暗逮捕", "Ⅲ 紧急维护协议", "Ⅳ 最后的维护指令")
var start_point: int = STARTS.Start.BOSS
@onready var map: Node2D = $Map
@onready var player: THERMAL_PLAYER = $Player
@onready var boss = $Boss
@onready var camera: Camera2D = $Camera
@onready var left_seat: SEAT = $LeftSeat
@onready var right_seat: SEAT = $RightSeat
@onready var core_marker: Marker2D = $CoreAnchor
@onready var _fence: StaticBody2D = $DeckLimit
@onready var _console: Marker2D = $Map/Markers/CoreMaintenanceConsole
@onready var _map_rest_z: int = map.z_index
@onready var _gate: Sprite2D = $Map/Art/CoreGate
@onready var _gate_beacon: Sprite2D = $Map/Art/CoreBeacon
@onready var _gate_shape: CollisionShape2D = $Map/CoreGateBlocker/Collision
@onready var _gate_occluder: LightOccluder2D = $Map/CoreGateBlocker/Occluder
@onready var _exit: Marker2D = $Map/Markers/CoreExit
@onready var _bench: Node2D = $Map/Art/CoreService
@onready var _boss_health: METER = %BossHealth
@onready var controls := preload("graybox/mainframe_guidance.gd").new()
var ammo
@onready var _title: Label = %StageTitle
@onready var _stage: Label = %Stage
@onready var _parts: Label = %Parts
@onready var _stats: Label = %Stats
@onready var _threat: Label = %Threat
@onready var _caption: Label = %IntroLine
@onready var _paused_panel: Control = %PausedPanel
@onready var music := CONDUCTOR.new()

var arena_bounds := ARENA
var entry_ready := false
var intro_seen := false
var passage_open := false
var completed := false
var left_bridge_ready := true
var right_bridge_ready := true
var selector: SELECTOR
var contacts: CONTACTS

var _encounter_started := false
var _intro_line_left := 0.0
var _shake_left := 0.0
var _shake_time := 0.0
var _shake_strength := 0.0
var _shake_axes := Vector2.ONE


func _ready() -> void:
	player.controls_enabled = false
	_configure_fence()
	for marker in map.get_node("Markers").get_children():
		marker.show_guide = false
	_configure_seat(left_seat, "LeftInnerIsland")
	_configure_seat(right_seat, "RightInnerIsland")
	_sync_bridges()
	_update_camera(0.0, true)
	get_viewport().size_changed.connect(_on_viewport_resized)
	_install_pause_input()
	_setup_practice_tools()
	player.set_collision_mask_value(FENCE_BIT, true)
	player.pressure_limited = true
	player.scatter_unlocked = true
	player.equip_revised_weapons(self)
	player.pulse_gun.configure_space(map.get_meta("map_bounds"), Callable())
	player.facing.get_node("Body").hide()
	player.facing.get_node("DirectionIndicator").hide()
	var rig := ACTOR.new()
	rig.name = "XiaoyiCombatVisual"
	rig.display_height = 60.0
	rig.enhanced_gait = true
	rig.relaxed_walk_arms = true
	rig.dynamic_walk_preview = true
	player.setup_movement_feedback(rig, true)
	player.facing.add_child(rig)
	while not rig.preparation_complete:
		await get_tree().process_frame
	player.equip_thermal_module(false)
	ammo = preload("res://scenes/gameplay/thorax_player_hud.gd").install($HUD,player)
	$HUD.add_child(controls)
	boss.configure_room(self)
	_boss_health.bind(boss)
	add_child(music)
	music.bind_boss(self)
	intro_seen = STARTS.is_practice(start_point)
	boss.health_changed.connect(_on_health_changed)
	boss.phase_changed.connect(_on_phase_changed)
	boss.form_changed.connect(_on_phase_changed)
	boss.part_progress_changed.connect(_refresh_hud)
	boss.stopped.connect(_on_stopped)
	player.pressure_changed.connect(_on_pressure_changed)
	player.died.connect(_on_player_died)
	reset_playtest()
	entry_ready = true
	_refresh_hud()


func _setup_practice_tools() -> void:
	music.use_practice_score()
	contacts = CONTACTS.new()
	selector = SELECTOR.new()
	add_child(contacts)
	contacts.setup(self)
	add_child(selector)
	selector.setup(self)


func select_start(id: int) -> void:
	if not entry_ready or id < 0 or id >= STARTS.TITLES.size():
		return
	start_point = id
	intro_seen = STARTS.is_practice(id)
	reset_playtest()


func _exit_tree() -> void:
	if (is_instance_valid(_paused_panel) and _paused_panel.visible) or (is_instance_valid(selector) and selector.screen.visible):
		get_tree().paused = false


func _configure_seat(seat: SEAT, facility: String) -> void:
	var equipment := map.get_node("Art/" + facility) as Sprite2D
	var shape := map.get_node("Facilities/%s/Body/Collision" % facility) as CollisionPolygon2D
	var shadow := map.get_node("Facilities/%s/Occluder" % facility) as LightOccluder2D
	seat.configure(equipment, shape, shadow)


func _configure_fence() -> void:
	_fence.global_position = arena_bounds.get_center()
	var half := arena_bounds.size * 0.5
	var horizontal := RectangleShape2D.new()
	horizontal.size = Vector2(arena_bounds.size.x + FENCE_THICKNESS, FENCE_THICKNESS)
	var vertical := RectangleShape2D.new()
	vertical.size = Vector2(FENCE_THICKNESS, arena_bounds.size.y + FENCE_THICKNESS)
	for border: Vector2 in [Vector2(0, -half.y), Vector2(0, half.y)]:
		var edge: CollisionShape2D = _fence.get_node("North" if border.y < 0.0 else "South")
		edge.position = border
		edge.shape = horizontal
	for border: Vector2 in [Vector2(-half.x, 0), Vector2(half.x, 0)]:
		var edge: CollisionShape2D = _fence.get_node("West" if border.x < 0.0 else "East")
		edge.position = border
		edge.shape = vertical
	var rim: Line2D = _fence.get_node("Rim")
	var inside := half - Vector2.ONE * FENCE_THICKNESS * 0.5
	var north_gap := -half.y + 40.0
	rim.points = PackedVector2Array([Vector2(-inside.x, north_gap), Vector2(-inside.x, inside.y),
		inside, Vector2(inside.x, north_gap)])


func _install_pause_input() -> void:
	var pause_input := PAUSE.new()
	pause_input.name = "PauseInput"
	pause_input.process_mode = Node.PROCESS_MODE_ALWAYS
	pause_input.target = self
	add_child(pause_input)


func _toggle_pause() -> void:
	if not entry_ready:
		return
	if is_instance_valid(selector) and selector.screen.visible:
		selector.close()
		return
	get_tree().paused = not get_tree().paused
	_paused_panel.visible = get_tree().paused


func reset_playtest() -> void:
	if is_instance_valid(selector):
		selector.close()
		if get_tree().paused:
			get_tree().paused = false
	_paused_panel.hide()
	_encounter_started = false
	_boss_health.reset()
	controls.reset()
	completed = false
	_set_passage_open(false)
	show_original_gate(true)
	show_intro_line("")
	left_seat.reset()
	right_seat.reset()
	boss.reset_encounter()
	player.restore_player(_console.global_position, player.max_health, [&"pulse_gun"])
	player.reset_physics_interpolation()
	player.scatter_unlocked = true
	player.equip_thermal_module(false)
	player.pressure = STARTING_PRESSURE
	player.pressure_changed.emit(player.pressure)
	player.set_attack_mode(player.AttackMode.LASER)
	_shake_left = 0.0
	camera.offset = Vector2.ZERO
	_update_camera(0.0, true)
	_refresh_hud()
	encounter_reset.emit()


func has_required_bridges() -> bool:
	return left_bridge_ready and right_bridge_ready


func set_bridges_ready(left: bool, right: bool) -> void:
	left_bridge_ready = left
	right_bridge_ready = right
	if is_node_ready():
		_sync_bridges()
		if entry_ready:
			_refresh_hud()


func _sync_bridges() -> void:
	_bench.set_bridge_state(left_bridge_ready, right_bridge_ready)


func show_original_gate(shown: bool) -> void:
	_gate.visible = shown
	_gate_beacon.visible = shown
	# In exploration the canopy and gantry frame the player at z=11. During
	# combat the giant passes in front of both. Keep the map's internal order
	# intact and leave the existing player, warnings and hit effects above it.
	var top := maxi($Map/Art/LeftIsolationChamber/CanopyLayer.z_index, $Map/Art/RightGantry/BoomLayer.z_index)
	map.z_index = _map_rest_z if shown else mini(_map_rest_z, -1 - top)


func mark_intro_seen() -> void:
	intro_seen = true


func play_system_voice(voice: AudioStreamPlayer) -> void:
	if DisplayServer.get_name() != "headless":
		voice.play()


func show_intro_line(message: String, seconds := 2.4) -> void:
	_caption.text = message
	_caption.get_parent().visible = not message.is_empty()
	_place_overhead_caption()
	_intro_line_left = seconds if not message.is_empty() else 0.0


func _place_overhead_caption() -> void:
	var banner := _caption.get_parent() as Control
	if banner.visible and banner.anchor_top == 0.0:
		banner.offset_top = _boss_health.caption_top()
		banner.offset_bottom = banner.offset_top + 34.0


func request_shake(strength: float, duration := 0.18, axes := Vector2.ONE) -> void:
	if strength < _shake_strength and _shake_left > 0.0:
		return
	_shake_axes = axes
	_shake_strength = clampf(strength, 0.0, 12.0)
	_shake_time = maxf(0.01, duration)
	_shake_left = _shake_time


func _physics_process(delta: float) -> void:
	if not entry_ready:
		return
	_update_camera(delta)
	_update_shake(delta)
	if _intro_line_left > 0.0:
		_intro_line_left = maxf(0.0, _intro_line_left - delta)
		if is_zero_approx(_intro_line_left):
			show_intro_line("")
	if passage_open and not completed and not player.is_dead and player.global_position.distance_to(_exit.global_position) <= EXIT_REACH:
		completed = true
		_refresh_hud()
		encounter_completed.emit()
	_refresh_player_hud()


func _on_viewport_resized() -> void:
	_update_camera(0.0, true)
	_place_overhead_caption()


func camera_frame_for_size(viewport: Vector2) -> Dictionary:
	var picture := Rect2(Vector2(542, -146), Vector2(1766, 1198))
	if _encounter_started:
		picture = _include_boss(picture)
	var foot := player.global_position if entry_ready else _console.global_position
	var retreat := minf(foot.y + 106.0, arena_bounds.end.y + 45.0)
	picture = picture.merge(Rect2(foot - Vector2(124, 86), Vector2(248, retreat - foot.y + 86.0)))
	var hud_space := minf(51.0, viewport.y * 0.08)
	var floor_space := minf(50.0, viewport.y * 0.085)
	var usable := (viewport - Vector2(60, hud_space + floor_space)).max(Vector2(1, 1))
	var zoom := minf(0.8, minf(usable.x / picture.size.x, usable.y / picture.size.y))
	var side_space := maxf(0.0, usable.x - picture.size.x * zoom) * 0.5
	var narrow_view := clampf((1.58 - viewport.x / maxf(1.0, viewport.y)) / 0.25, 0.0, 1.0)
	var safe_inset := Vector2(minf(side_space, 54.0) * narrow_view, (hud_space - floor_space) * 0.5)
	var center := picture.get_center() - safe_inset / zoom
	return {"position": center, "zoom": zoom, "subjects": picture}


func _include_boss(picture: Rect2) -> Rect2:
	var rig := boss.get_node_or_null("Rig") as Node2D
	if is_instance_valid(rig) and rig.visible:
		picture = _include_boss_anchor(picture, rig, &"head_muzzle", Vector2(166, 118))
		for joint: StringName in [&"left_wrist", &"right_wrist", &"left_palm", &"right_palm"]:
			picture = _include_boss_anchor(picture, rig, joint, Vector2(155, 108))
	var attacks := boss.get_node_or_null("Attacks") as Node2D
	if is_instance_valid(attacks):
		for polygon: PackedVector2Array in attacks.call("warning_regions"):
			for point in polygon:
				picture = picture.expand(attacks.to_global(point))
	return picture


func _include_boss_anchor(picture: Rect2, rig: Node2D, anchor: StringName, margin: Vector2) -> Rect2:
	var at: Vector2 = rig.call("anchor", anchor)
	return picture.merge(Rect2(at - margin, margin * 2.0)) if at.is_finite() else picture


func _update_camera(delta: float, immediate := false) -> void:
	var frame := camera_frame_for_size(get_viewport_rect().size)
	var next_zoom := Vector2.ONE * float(frame.zoom)
	var response: float = frame.get("response", 5.8)
	var weight := 1.0 if immediate else 1.0 - exp(-delta * response)
	camera.global_position = camera.global_position.lerp(frame.position, weight)
	camera.zoom = camera.zoom.lerp(next_zoom, weight)


func _update_shake(delta: float) -> void:
	if _shake_left <= 0.0:
		return
	_shake_left = maxf(0.0, _shake_left - delta)
	var remaining := _shake_left / _shake_time
	var progress := (1.0 - remaining) * TAU
	var jitter := Vector2(sin(progress * 2.8), cos(progress * 2.2))
	camera.offset = jitter * _shake_axes * (_shake_strength * remaining * remaining / camera.zoom.x)


func _unhandled_input(event: InputEvent) -> void:
	if not entry_ready or not event.is_action_pressed(&"interact") or event.is_echo():
		return
	if _encounter_started or not player.controls_enabled or player.is_dead:
		return
	if not _near_console():
		return
	if has_required_bridges() and boss.start_encounter(player):
		_encounter_started = true
		if STARTS.is_practice(start_point):
			STARTS.prepare(self, start_point)
		_refresh_hud()
		encounter_started.emit()
	get_viewport().set_input_as_handled()


func _near_console() -> bool:
	# The map marker is beside the right edge of the large console. Accept
	# an approach along its front face too, without adding a second object.
	var end := _console.global_position
	var front := _bench.to_global(SERVICE.CONSOLE_BOX.get_center())
	var start := Vector2(front.x, end.y)
	var point := Geometry2D.get_closest_point_to_segment(player.global_position, start, end)
	return player.global_position.distance_squared_to(point) <= INTERACT_REACH * INTERACT_REACH


func _unhandled_key_input(event: InputEvent) -> void:
	if not entry_ready or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_P: reset_playtest()
		KEY_1, KEY_KP_1: player.set_attack_mode(player.AttackMode.LASER)
		KEY_2, KEY_KP_2: player.set_attack_mode(player.AttackMode.SCATTER)
		KEY_3, KEY_KP_3: player.select_thermal_mode()
		_: return
	_refresh_player_hud()
	get_viewport().set_input_as_handled()


func _set_passage_open(opened: bool) -> void:
	passage_open = opened
	_fence.set_deferred("collision_layer", 0 if opened else (1 << (FENCE_BIT - 1)))
	_fence.get_node("Rim").visible = not opened
	_gate_shape.set_deferred("disabled", opened)
	_gate_occluder.visible = not opened
	$ExitGuide.visible = opened


func _on_stopped() -> void:
	if player.is_dead or passage_open:
		return
	player.reset_thermal_combat()
	_set_passage_open(true)
	_refresh_hud()
	passage_opened.emit()


func _on_player_died() -> void:
	boss.stop_for_player_death()
	player.reset_thermal_combat()
	right_seat.clear_return()
	show_intro_line("")
	_on_pressure_changed(player.pressure)
	_refresh_hud()
	player_failed.emit()


func _on_phase_changed(_phase: int) -> void:
	_refresh_hud()


func _on_health_changed(_remaining: int, _maximum: int) -> void:
	_refresh_hud()


func _pressure_capacity() -> int:
	return STARTING_PRESSURE


func _on_pressure_changed(remaining: int) -> void:
	ammo.set_ammo(remaining, _pressure_capacity(), player.scatter_unlocked and not player.is_dead)


func _refresh_player_hud() -> void:
	controls.sync(self)
	# Do not change the camera or the panel geometry near the lower-left
	# corner. Let the live actor and nearby strike marks show through instead.
	var hearts: Control = ammo.get_parent()
	var instruments := hearts.get_global_rect().merge(ammo.get_global_rect())
	var foot := player.get_global_transform_with_canvas().origin
	var covered := _encounter_started and not player.is_dead and instruments.grow(56).has_point(foot)
	hearts.modulate.a = 0.24 if covered else 1.0
	if not is_instance_valid(contacts) or not contacts.visible: return
	var weapon := "脉冲"
	if player.is_thermal_selected():
		weapon = "热工"
	elif player.selected_mode == player.AttackMode.SCATTER:
		weapon = "散射"
	_stats.text = "小一 %d/%d    %s    弹压 %d" % [player.health, player.max_health, weapon, player.pressure]
	if not _encounter_started and has_required_bridges():
		_stage.text = _start_prompt()
	# This readout uses the actual combat cursor, so the clock freezes on pause.
	if boss.phase == boss.Phase.FOCUS:
		_threat.text = "焦点亮起  %.1f 秒" % (ceilf(maxf(0.0, boss.duration - boss.elapsed) * 10.0) / 10.0)
	elif boss.phase in [boss.Phase.WRIST_LOCK, boss.Phase.PALM_LOCK, boss.Phase.EXPOSED]:
		_threat.text = "反击窗口  %.1f 秒" % (ceilf(maxf(0.0, boss.duration - boss.elapsed) * 10.0) / 10.0)


func _start_prompt() -> String:
	if not _near_console():
		return "靠近大门左侧的启动器"
	if STARTS.is_practice(start_point):
		return "[%s] 从%s开始" % [INPUT.action_label(&"interact"), STARTS.TITLES[start_point]]
	return "[%s] 操作门左启动器，唤醒总机" % INPUT.action_label(&"interact")


func _refresh_hud() -> void:
	_refresh_player_hud()
	var debugging := is_instance_valid(contacts) and contacts.visible
	$HUD/Panel.visible = debugging
	$HUD/Help.visible = debugging
	if is_instance_valid(selector):
		selector.launcher.visible = (not _encounter_started or debugging) and not selector.screen.visible
	if player.is_dead:
		_boss_health.reset()
	elif _encounter_started and boss.phase != boss.Phase.INTRO and not passage_open:
		_boss_health.show_battle_hp(boss.battle_health())
	if not debugging:
		return
	if completed:
		_set_hud("核心通道", "已通过核心门")
	elif player.is_dead:
		_set_hud("小一停机", "按 P 回到门左启动器重试")
	elif passage_open:
		_set_hud("总机停机", "沿暖光走进核心通道")
	elif not _encounter_started:
		var ready := has_required_bridges()
		var status := "双桥片就位" if ready else "需接通左右两枚供电桥片"
		var prompt := _start_prompt() if ready else "缺少供电桥片，无法启动"
		_set_hud("胸腔维护总机", prompt, status)
	else:
		var meter: Dictionary = boss.hud_status()
		_set_hud(meter.get("form", ""), meter.get("objective", ""), meter.get("parts", ""), meter.get("threat", ""))


func _set_hud(title: String, objective: String, parts := "", threat := "") -> void:
	_title.text = title
	_stage.text = objective
	_parts.text = parts
	_parts.visible = not parts.is_empty()
	var counter: bool = boss.phase in [boss.Phase.WRIST_LOCK, boss.Phase.PALM_LOCK, boss.Phase.EXPOSED, boss.Phase.FOCUS]
	_threat.visible = counter or not threat.is_empty()
	if not counter:
		_threat.text = threat
	_threat.add_theme_color_override("font_color", Color("ffcd72") if counter else Color("ff7d5c"))
