extends Node2D
## Two isolated checkpoints on the real spine mesh. Only this room grants test equipment.

const VISUAL := preload("res://tests/manual/b_combat/xiaoyi_scatter_pose_visual.gd")
const DOOR := preload("res://tests/manual/a_map/preview_door.gd")
const INPUT := preload("res://scenes/gameplay/input_bindings.gd")
const FONT := preload("res://assets/fonts/noto_sans_sc_menu_regular.ttf")
const PHASE := preload("res://tests/manual/b_combat/spine_hauler/hauler.gd").Phase
const HERO := preload("res://scenes/gameplay/spine_flow_player.gd")
const FORWARD := Vector2(0.9063078, -0.4226183)
const GOLD := Color("#eec083")
const BLUE := Color("#a2dad8")
const SHAKE_TIME := 0.16

@export_enum("暗道出口", "胸腔大门前") var start_encounter := 0
@export_range(0, 8) var starting_pressure := 4
@export_range(0.55, 1.5, 0.05) var camera_zoom := 0.90
@export_range(20.0, 110.0, 1.0) var interact_reach := 65.0
@export var show_aiming_spot := true

@onready var boss := $Hauler as Node2D

var map: Node2D
var hero: HERO
var first: Node2D
var gate: Node2D
var camera: Camera2D
var first_encounter: Node2D
var at_gate := false
var ready_for_input := false
var exit_door: Node2D
var exit_anchor: Vector2
var did_open_exit := false
var panel: PanelContainer
var story_text: Label
var combat_text: Label
var action_text: Label
var controls_text: Label
var shortcuts_text: Label
var board: Node2D
var shake_left := 0.0
var impact_shake := 0.0
var encounter_blend := 0.0
var encounter_focus := Vector2.ZERO


func _enter_tree() -> void:
	# The original painted SpineArt supplies the foreground and depth.
	for name in ["DeepStructure", "BackgroundMachines"]:
		for child in get_node("Map/" + name).get_children():
			child.free()


func _prepare_map() -> void:
	map.z_index = -100
	map.set_service_passage_state(map.ServicePassage.OPEN)
	for name in ["GuideLabels", "BoundaryDebug", "Reservations"]:
		map.get_node(name).hide()
	for marker in map.get_node("Markers").get_children():
		marker.show_guide = false


func _ready() -> void:
	if map == null:
		_bind_preview_nodes()
	_prepare_map()
	exit_anchor = map.get_node("Markers/ExitTerminal").global_position
	_build_exit_door()
	_build_hud()
	board = Node2D.new()
	board.name = "FloorCues"
	board.z_index = 1
	board.draw.connect(_draw_floor_cues)
	add_child(board)
	hero.controls_enabled = false
	hero.collision_mask |= 32
	hero.up_right_movement_axis = FORWARD
	hero.sprint_multiplier = 1.5
	hero.pulse_gun.configure_space(map.get_meta("map_bounds"), func(_target): return false)
	hero.equip_revised_weapons(self)
	var rig := VISUAL.new()
	rig.name = "XiaoyiCombatVisual"
	rig.display_height = 60.0
	rig.relaxed_walk_arms = true
	rig.dynamic_walk_preview = true
	rig.enhanced_gait = true
	rig.face_firing_beam = true
	rig.sparks_enabled = false
	hero.facing.add_child(rig)
	boss.encounter_finished.connect(board.queue_redraw)
	boss.heavy_scrap_landed.connect(func(_at: Vector2): shake_left = SHAKE_TIME)
	if is_instance_valid(first_encounter):
		first_encounter.ground_contact.connect(func(_at: Vector2): impact_shake = 0.30)
		boss.armored_obstacle_contact.connect(func(frontal: bool):
			impact_shake = maxf(impact_shake, 0.24 if frontal else 0.11))
	camera.zoom = Vector2.ONE * camera_zoom
	camera.make_current()
	while not rig.preparation_complete:
		await get_tree().process_frame
	ready_for_input = true
	restart(start_encounter == 1)


func _bind_preview_nodes() -> void:
	map = $Map
	hero = $Actors/Player
	first = $First
	gate = $Gate
	camera = $Camera2D
	first_encounter = first.get_node_or_null("Encounter")


func _build_exit_door() -> void:
	var marker: Node2D = map.get_node("Markers/Door")
	exit_door = DOOR.new()
	exit_door.name = "TrialExit"
	exit_door.position = marker.global_position
	exit_door.rotation = marker.global_rotation
	exit_door.size = marker.footprint
	var wall := StaticBody2D.new()
	wall.name = "Body"
	wall.collision_layer = 1
	wall.collision_mask = 0
	var shape := CollisionShape2D.new()
	shape.name = "Collision"
	wall.add_child(shape)
	exit_door.add_child(wall)
	var occluder := LightOccluder2D.new()
	occluder.name = "Occluder"
	exit_door.add_child(occluder)
	add_child(exit_door)
	_style_exit_door()


func _style_exit_door() -> void:
	map.get_node("SpineArt").make_door_skin(exit_door, false)
	exit_door.self_modulate.a = 0.0


func _build_hud() -> void:
	var hud := CanvasLayer.new()
	add_child(hud)
	panel = PanelContainer.new()
	panel.position = Vector2(20, 18)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.045, 0.054, 0.064, 0.91)
	style.border_color = Color("#74614f")
	style.set_border_width_all(1)
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		style.set_content_margin(side, 12.0)
	panel.add_theme_stylebox_override("panel", style)
	hud.add_child(panel)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 4)
	panel.add_child(stack)
	story_text = _label(stack, 18, Color("#f0e0ce"))
	combat_text = _label(stack, 14, BLUE)
	action_text = _label(stack, 14, GOLD)
	controls_text = _label(stack, 12, Color("#adc0bb"))
	controls_text.text = "WASD 移动 / 左键攻击 / 1 左臂 · 2 右臂 / E 交互"
	shortcuts_text = _label(stack, 12, Color("#adc0bb"))
	shortcuts_text.text = "F7 初遇 / L 或 F8 门前战 / R 重试 / 0 清空压力"
	story_text.text = "回流清运机 · 准备甲板"


func _label(stack: VBoxContainer, size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	stack.add_child(label)
	return label


func restart(gate_battle: bool) -> void:
	shake_left = 0.0
	impact_shake = 0.0
	encounter_blend = 0.0
	camera.offset = Vector2.ZERO
	at_gate = gate_battle
	did_open_exit = false
	exit_door.set_open(false)
	var active := gate if at_gate else first
	var where: Vector2 = active.get_node("Spawn").global_position
	hero.restore_player(where, hero.max_health, [&"pulse_gun"])
	hero.scatter_unlocked = at_gate
	hero.pressure_limited = true
	hero.pressure = starting_pressure if at_gate else 0
	hero.selected_mode = hero.AttackMode.LASER
	var valve: StaticBody2D = map.get_node("Covers/Valve0/Body")
	boss.setup(active, map, hero, valve, at_gate)
	if at_gate:
		boss.begin()
	_update_camera()
	camera.reset_smoothing()
	_refresh_hud()
	board.queue_redraw()


func _physics_process(_dt: float) -> void:
	if not ready_for_input or hero.is_dead or boss.phase != PHASE.WAIT:
		return
	var active := gate if at_gate else first
	if not at_gate and is_instance_valid(first_encounter):
		if first_encounter.is_triggered(hero.global_position):
			boss.begin()
		return
	if active.to_local(hero.global_position).x >= (-208.0 if at_gate else -200.0):
		boss.begin()


func _process(delta: float) -> void:
	if not ready_for_input:
		return
	shake_left = maxf(0.0, shake_left - delta)
	camera.offset = Vector2(2.8, -1.6) * (shake_left / SHAKE_TIME) * sin(shake_left * 180.0)
	impact_shake = maxf(0.0, impact_shake - delta)
	camera.offset += Vector2(3.3, -5.8) * (impact_shake / 0.30) * cos(impact_shake * 117.0)
	var show_encounter: bool = not at_gate and is_instance_valid(first_encounter) and first_encounter.stage != first_encounter.Stage.QUIET
	if show_encounter:
		var marker: Marker2D = first_encounter.entry_camera if first_encounter.stage == first_encounter.Stage.ENTRY else first_encounter.exit_camera
		encounter_focus = marker.global_position
	encounter_blend = move_toward(encounter_blend, 1.0 if show_encounter else 0.0, delta * 3.7)
	_update_camera()
	_refresh_hud()
	if board != null:
		board.queue_redraw()


func _update_camera() -> void:
	var follow := hero.global_position + FORWARD * (152.0 if at_gate else 142.0)
	camera.position = follow.lerp(encounter_focus, encounter_blend)
	camera.zoom = Vector2.ONE * (camera_zoom * lerpf(1.0, 0.89, encounter_blend))


func _unhandled_input(event: InputEvent) -> void:
	if not ready_for_input:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_F7:
				restart(false)
			KEY_L, KEY_F8:
				restart(true)
			KEY_R:
				restart(at_gate)
			KEY_0:
				hero.pressure = 0
			_:
				if event.is_action_pressed("interact"):
					interact()
				else:
					return
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact"):
		interact()
		get_viewport().set_input_as_handled()


func interact() -> bool:
	if hero.is_dead:
		return false
	if not at_gate:
		if boss.phase == PHASE.DONE and _near(first.get_node("Continue").global_position):
			restart(true)
			return true
		return false
	if boss.phase == PHASE.DONE and _near(exit_anchor):
		if not did_open_exit:
			did_open_exit = true
			exit_door.set_open(true)
		return true
	if boss.phase != PHASE.WAIT and boss.phase != PHASE.DONE and boss.phase != PHASE.WITHDRAW 			and _near(gate.get_node("ValveUse").global_position):
		boss.select_side_dock()
		return true
	return false


func _near(where: Vector2) -> bool:
	return hero.global_position.distance_to(where) <= interact_reach


func _refresh_hud() -> void:
	story_text.text = "回流清运机 · 胸腔大门前" if at_gate else "回流清运机 · 暗道出口"
	combat_text.text = ("耐久 %d/%d   ·   货节卡扣 %d/2   ·   右臂蓄压 %d/%d"
		% [hero.health, hero.max_health, boss.hp, hero.pressure, starting_pressure] if at_gate
			else "耐久 %d/%d   ·   左臂脉冲" % [hero.health, hero.max_health])
	var fight = boss.get("first_fight") if not at_gate and is_instance_valid(first_encounter) else null
	var charge = boss.first_charge if is_instance_valid(fight) else null
	if charge != null and fight.state in [fight.Step.ARMORED, fight.Step.BREAK] and not fight.vulnerable:
		combat_text.text += "   ·   阀体撞击 %d/%d" % [charge.valve_hits, charge.REQUIRED_VALVE_HITS]
	if hero.is_dead:
		action_text.text = "按 R 重试这一场"
		return
	if at_gate and boss.phase == PHASE.DONE:
		action_text.text = "胸腔闸已开启" if did_open_exit else "清运机已停机 · 靠近原终端按 E"
	elif not at_gate and boss.phase == PHASE.DONE:
		action_text.text = "已击退 · 继续向前到标记，按 E 试玩门前战"
	elif boss.phase == PHASE.OPEN:
		action_text.text = ("侧卸货口 · 两枚卡扣同时可打" if boss.home_side else "默认卸货口 · 左臂可打单枚卡扣") if at_gate else "前盖打开 · 可攻击检修扣"
	elif boss.phase == PHASE.STOPPING:
		action_text.text = "两枚卡扣已破坏 · 清运机正在停机"
	elif boss.phase == PHASE.WITHDRAW:
		action_text.text = "清运机正在撤出甲板"
	elif is_instance_valid(fight) and fight.is_fighting():
		if fight.state == fight.Step.BREAK:
			action_text.text = "头甲开裂 · 开火可损伤机身" if fight.vulnerable else "第三次撞击 · 头甲开裂"
		else:
			action_text.text = "甲板封锁 · 攻击受损机身"
	elif at_gate and boss.phase == PHASE.WINDUP and boss.attack_is_tail:
		action_text.text = "重尾横扫 · 离开琥珀弧带"
	elif at_gate and boss.phase == PHASE.TAIL_HOLD:
		action_text.text = "尾刷卡住 · 趁现在绕侧"
	elif at_gate and _near(gate.get_node("ValveUse").global_position):
		action_text.text = "%s  导流 · 当前指向%s" % [INPUT.action_label(&"interact"), "侧卸货口" if boss.requested_side else "原卸货口"]
	elif boss.phase == PHASE.SHIFT or (boss.phase == PHASE.ENTER and at_gate and boss.home_side):
		action_text.text = "正在改道 · 看侧卸货口"
	elif at_gate:
		action_text.text = "躲开扫道 · 靠近青色阀位切换卸货口"
	elif boss.phase == PHASE.WAIT:
		action_text.text = "沿暗道出口前进，去第一个阀体"
	elif charge != null and boss.phase == PHASE.RECOVER:
		action_text.text = "正面撞停 · 装甲受损"
	elif charge != null and charge.impact_left > 0.0 and not charge.heavy_impact:
		action_text.text = "擦过阀体 · 重新找角度" if charge.last_terminal == &"glance" else "撞到障碍 · 重新找角度"
	elif is_instance_valid(fight) and boss.phase == PHASE.WINDUP:
		action_text.text = "方向已锁定 · 横移躲开" if boss.first_charge.locked else "把预警线引向阀体 · 等待锁向"
	elif not at_gate and boss.phase == PHASE.ENTER and is_instance_valid(first_encounter):
		action_text.text = "管道深处传来机械声"
	else:
		action_text.text = "站到铲颚与阀体之间 · 锁向后横移" if is_instance_valid(fight) else "让铲颚撞上原阀体 · 撞停后绕侧面打检修扣"


func _draw_floor_cues() -> void:
	if not ready_for_input:
		return
	if at_gate:
		if boss.phase == PHASE.DONE:
			_badge(exit_anchor, GOLD if not did_open_exit else BLUE, 12.0)
			return
		var valve: Vector2 = gate.get_node("ValveUse").global_position
		_badge(valve, BLUE, 16.0)
		board.draw_rect(Rect2(valve - Vector2(10, 8), Vector2(20, 16)), Color("#433d3c"))
		board.draw_arc(valve, 7.0, 0, TAU, 12, BLUE, 2.0)
		board.draw_line(valve - Vector2(5, 0), valve + Vector2(5, 0), BLUE, 2.0)
		if boss.requested_side or boss.home_side:
			# Floor lamps indicate the selected berth.
			for x in range(-75, 82, 19):
				_badge(gate.to_global(Vector2(x, 89)), BLUE, 3.0)
		if show_aiming_spot and boss.phase == PHASE.OPEN and boss.home_side:
			_badge(gate.get_node("ScatterSpot").global_position, GOLD, 13.0)
	elif boss.phase == PHASE.DONE:
		_badge(first.get_node("Continue").global_position, BLUE, 12.0)
	elif boss.phase in [PHASE.WAIT, PHASE.ENTER] or (not is_instance_valid(first_encounter)
			and boss.phase in [PHASE.WATCH, PHASE.WINDUP]):
		_badge(first.get_node("Bait").global_position, GOLD, 13.0)


func _badge(at: Vector2, color: Color, radius: float) -> void:
	board.draw_circle(at, radius + 2, Color(0.07, 0.09, 0.09, 0.69))
	board.draw_arc(at, radius, 0, TAU, 24, color, 2.0)
	board.draw_circle(at, minf(3.0, radius), color)
