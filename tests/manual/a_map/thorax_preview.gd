extends Node2D
## F6 inspection for the map art and local lighting.
const LABEL_FONT = preload("res://assets/fonts/lxgw_wenkai.ttf")
const XIAOYI_VISUAL = preload("res://tests/manual/b_combat/xiaoyi_scatter_pose_visual.gd")
const FOLLOW_ZOOM := 1.25
const CAMERA_MARGIN := 64
const CORE_FRAMING_NEAR := 176.0
const CORE_FRAMING_FAR := 480.0
const CORE_LOOK_UP := 112.0
const CORE_SCREEN_SHIFT := 0.16
const ROUTE_LEFT := Color("8bbbd7")
const ROUTE_RIGHT := Color("b5a9db")
const ROUTE_CENTER := Color("e9c887")

@onready var map: Node2D = $Map
@onready var player: CharacterBody2D = $Player
@onready var personal_light: PointLight2D = $Player/PersonalLight
@onready var lighting: Node2D = $Map/Lighting
@onready var camera: Camera2D = $Camera
@onready var status: Label = %Status
@onready var spawn: Marker2D = $Map/Markers/PlayerSpawn
@onready var core_door: Marker2D = $Map/Markers/CoreDoor
@onready var core_service: Node2D = $Map/Art/CoreService
@onready var left_chamber: Node2D = $Map/Art/LeftIsolationChamber
@onready var left_cabinet: Node2D = $Map/Art/LeftBridgeCabinet
@onready var right_gantry: Node2D = $Map/Art/RightGantry
@onready var right_cabinet: Node2D = $Map/Art/RightBridgeCabinet

var _overview := false
var _inspection := false
var _left_bridge_seated := false
var _right_bridge_seated := false
var _chamber_state := 0
var _cabinet_state := 0
var _right_baffle_moved := false
var _right_cabinet_state := 0
var _nearby_switch: Marker2D
var _guide_labels: Array[Label] = []

func _ready() -> void:
	add_child(preload("res://scenes/gameplay/thorax_music.gd").new())
	DisplayServer.window_set_title("借光 · 胸腔场景")
	RenderingServer.set_default_clear_color(Color("090c19"))
	$Overlay/Panel/Margin/Rows/Controls.add_theme_font_override("font", LABEL_FONT)
	status.add_theme_font_override("font", LABEL_FONT)
	_build_guides()
	var bounds: Rect2 = map.get_meta("map_bounds")
	camera.limit_left = int(bounds.position.x) - CAMERA_MARGIN
	camera.limit_top = int(bounds.position.y) - CAMERA_MARGIN
	camera.limit_right = int(bounds.end.x) + CAMERA_MARGIN
	camera.limit_bottom = int(bounds.end.y) + CAMERA_MARGIN
	get_viewport().size_changed.connect(_update_camera)
	_reset()
	_add_xiaoyi_visual()

func _add_xiaoyi_visual() -> void:
	var facing: Node2D = player.get_node("Facing")
	facing.get_node("Body").hide()
	facing.get_node("DirectionIndicator").hide()
	var visual := XIAOYI_VISUAL.new()
	visual.name = "XiaoyiCombatVisual"
	visual.display_height = 60.0
	visual.enhanced_gait = true
	visual.relaxed_walk_arms = true
	visual.dynamic_walk_preview = true
	visual.dust_color = Color(0.48, 0.48, 0.48, 0.65)
	visual.sparks_enabled = false
	visual.hide()
	facing.add_child(visual)
	while not visual.preparation_complete:
		await get_tree().process_frame
	visual.show()

func _build_guides() -> void:
	for route in map.get_node("RouteWaypoints").get_children():
		var path := PackedVector2Array()
		for point in route.get_children():
			path.append(point.position)
		var route_name := String(route.name)
		var color := ROUTE_CENTER
		if route_name.begins_with("Left"):
			color = ROUTE_LEFT
		elif route_name.begins_with("Right"):
			color = ROUTE_RIGHT
		_add_guide_line(path, color, 4.0)
	var deck: Polygon2D = map.get_node("Floors/Deck")
	_add_collision_guide(deck)
	for body in map.get_node("Facilities").get_children():
		_add_collision_guide(body)
	for marker in map.get_node("Markers").get_children():
		match marker.get_meta("role", ""):
			"light_switch":
				_add_guide_label("电闸", marker.position + Vector2(14, 16))
			"core_maintenance_console":
				_add_guide_label("核心门检修台", marker.position + Vector2(14, 16))
			"bridge_socket":
				_add_guide_label("桥片槽", marker.position + Vector2(14, 16))
			"isolation_chamber":
				_add_guide_label("隔离舱", marker.position + Vector2(14, 16))
			"sealing_console":
				_add_guide_label("封舱台", marker.position + Vector2(14, 16))
			"left_bridge_cabinet":
				_add_guide_label("左桥片柜", marker.position + Vector2(14, 16))
			"baffle_drop_zone":
				_add_guide_label("挡板落位区", marker.position + Vector2(14, 16))
			"right_gantry_console":
				_add_guide_label("吊臂操作台", marker.position + Vector2(14, 16))
			"right_bridge_cabinet":
				_add_guide_label("右桥片柜", marker.position + Vector2(14, 16))
	_set_guides(false)

func _add_collision_guide(body: Polygon2D) -> void:
	var boundary := body.polygon.duplicate()
	boundary.append(boundary[0])
	_add_guide_line(boundary, Color(0.55, 0.7, 0.85, 0.65), 2.5)

func _add_guide_line(points: PackedVector2Array, color: Color, width: float) -> void:
	var line := Line2D.new()
	line.points = points
	line.width = width
	line.default_color = color
	$Guides.add_child(line)

func _add_guide_label(caption: String, position_in_map: Vector2) -> void:
	var label := Label.new()
	label.text = caption
	label.position = position_in_map
	label.add_theme_font_override("font", LABEL_FONT)
	label.add_theme_color_override("font_shadow_color", Color("141b30"))
	label.add_theme_constant_override("shadow_offset_y", 2)
	$Guides.add_child(label)
	_guide_labels.append(label)

func _set_guides(value: bool) -> void:
	$Guides.visible = value
	map.get_node("Reservations").visible = value
	for marker in map.get_node("Markers").get_children():
		marker.show_guide = value

func _update_camera() -> void:
	var focus: Vector2
	var target_zoom := FOLLOW_ZOOM
	if _overview:
		var bounds: Rect2 = map.get_meta("map_bounds")
		var view := (get_viewport_rect().size - Vector2(24, 84)).max(Vector2.ONE)
		target_zoom = minf(view.x / bounds.size.x, view.y / bounds.size.y)
		focus = map.to_global(bounds.get_center()) + Vector2(0, 32.0 / target_zoom)
	else:
		focus = _follow_focus()
	camera.limit_enabled = not _overview
	camera.position_smoothing_enabled = not _overview
	camera.zoom = Vector2.ONE * target_zoom
	camera.global_position = focus
	camera.reset_smoothing()
	for label in _guide_labels:
		label.scale = Vector2.ONE / camera.zoom.x

func _follow_focus() -> Vector2:
	var distance := player.global_position.distance_to(core_door.global_position)
	var weight := 1.0 - smoothstep(CORE_FRAMING_NEAR, CORE_FRAMING_FAR, distance)
	var rise := minf(CORE_LOOK_UP, get_viewport_rect().size.y * CORE_SCREEN_SHIFT / FOLLOW_ZOOM)
	return player.global_position + Vector2.UP * rise * weight

func _physics_process(_delta: float) -> void:
	if not _overview:
		camera.global_position = _follow_focus()
	var nearby: Marker2D = lighting.switch_near(player.global_position)
	if _nearby_switch != nearby:
		_nearby_switch = nearby
		_update_status()

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_TAB:
			_overview = not _overview
			_update_camera()
		KEY_L:
			_inspection = not _inspection
			personal_light.enabled = not _inspection
			lighting.set_inspection_mode(_inspection)
		KEY_E:
			lighting.pull_switch(player.global_position)
		KEY_1:
			_left_bridge_seated = not _left_bridge_seated
			core_service.set_bridge_state(_left_bridge_seated, _right_bridge_seated)
		KEY_2:
			_right_bridge_seated = not _right_bridge_seated
			core_service.set_bridge_state(_left_bridge_seated, _right_bridge_seated)
		KEY_3:
			_chamber_state = (_chamber_state + 1) % 3
			left_chamber.set_chamber_state(_chamber_state >= 1, _chamber_state == 2)
		KEY_4:
			_cabinet_state = (_cabinet_state + 1) % 3
			left_cabinet.set_cabinet_state(_cabinet_state >= 1, _cabinet_state == 2)
		KEY_5:
			_right_baffle_moved = not _right_baffle_moved
			right_gantry.set_gantry_state(_right_baffle_moved)
		KEY_6:
			_right_cabinet_state = (_right_cabinet_state + 1) % 3
			right_cabinet.set_cabinet_state(_right_cabinet_state >= 1, _right_cabinet_state == 2)
		KEY_G:
			_set_guides(not $Guides.visible)
		KEY_R:
			_reset()
		_:
			return
	_update_status()
	get_viewport().set_input_as_handled()

func _reset() -> void:
	player.global_position = spawn.global_position
	player.velocity = Vector2.ZERO
	_overview = false
	_nearby_switch = null
	lighting.reset_lighting()
	_left_bridge_seated = false
	_right_bridge_seated = false
	core_service.set_bridge_state(false, false)
	_chamber_state = 0
	left_chamber.set_chamber_state(false, false, true)
	_cabinet_state = 0
	left_cabinet.set_cabinet_state(false, false)
	left_cabinet.set_interlock_powered(false)
	_right_baffle_moved = false
	right_gantry.set_gantry_state(false, true)
	_right_cabinet_state = 0
	right_cabinet.set_cabinet_state(false, false)
	right_cabinet.set_interlock_powered(false)
	_update_camera()
	_update_status()

func _update_status() -> void:
	var view := "全图" if _overview else "跟随"
	var mode := "明亮检查" if _inspection else "玩家暗场"
	var message := mode + " · " + view
	if _left_bridge_seated or _right_bridge_seated:
		var installed := int(_left_bridge_seated) + int(_right_bridge_seated)
		message += "    桥片预览 %d/2" % installed
	if _chamber_state == 1:
		message += "    隔离舱: 入舱就绪"
	elif _chamber_state == 2:
		message += "    隔离舱: 封舱锁定"
	if _cabinet_state == 1:
		message += "    左片柜: 已解锁可取"
	elif _cabinet_state == 2:
		message += "    左片柜: 空槽已取出"
	if _right_baffle_moved:
		message += "    右吊臂: 挡板已移开"
	if _right_cabinet_state == 1:
		message += "    右片柜: 已解锁可取"
	elif _right_cabinet_state == 2:
		message += "    右片柜: 空槽已取出"
	if is_instance_valid(_nearby_switch):
		message += "    区域灯已亮" if lighting.is_switch_on(lighting.circuit_id(_nearby_switch)) else "    E 拉下照明电闸"
	status.text = message
