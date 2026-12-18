extends Node2D
## All plans are the live simulation's read-only geometry, including simultaneous
## maintenance tools, restored arms and the head laser.
var room
var label := Label.new()
var last_contact := ""


func setup(host: Node2D) -> void:
	name = "ContactOverlay"
	room = host
	z_index = 30
	label.theme = preload("res://scenes/gameplay/spine_flow_theme.tres")
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_constant_override("outline_size", 5)
	label.add_theme_color_override("font_outline_color", Color("080e1a"))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room.get_node("HUD").add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	label.offset_right = -16
	label.offset_left = -388
	label.offset_top = 63
	room.encounter_reset.connect(func(): last_contact = "")
	room.boss.weapon_contact.connect(_report)
	_enable(false)


func toggle() -> void:
	_enable(not visible)
	room._refresh_hud()


func _enable(enabled: bool) -> void:
	visible = enabled
	label.visible = enabled
	set_process(enabled)
	if enabled:
		_process(0)


func _report(part: StringName, weapon: StringName, damage: int, at: Vector2) -> void:
	var outcome := "有效 ×%d" % damage
	if damage <= 0:
		outcome = "装甲拦截"
		if part == &"gate_focus":
			outcome = "门上焦点已解锁"
		elif part == &"palm" and room.boss.latches != 0:
			outcome = "掌扣未拆"
		elif part == &"core" and not room.boss.accepts_thermal_burn():
			outcome = "芯盖闭合"
		elif weapon == &"scatter":
			outcome = "同发保护或已达上限"
	last_contact = "%s → %s  %s  %s" % [weapon, part, outcome, str(at.round())]


func _plans() -> Array:
	var boss = room.boss
	if boss.phase == boss.Phase.MAINTAIN:
		var plans := [boss.service.tracks[0], boss.service.tracks[1], boss.service.laser]
		if boss.service.pair.link.is_displaying():
			plans.append(boss.service.pair.link)
		return plans
	return [boss.attacks]


func _process(_delta: float) -> void:
	var boss = room.boss
	var status := "F2  判定  ·  %d  ·  %s" % [boss.form, boss.Phase.keys()[boss.phase]]
	for plan in _plans():
		if plan.is_displaying():
			var state := "命中" if plan.firing else "锁定" if plan.locked else "跟踪"
			status += "\n%s  %s  %s" % [plan.name_id, state, plan.target.round()]
	label.text = status + "\n" + last_contact
	queue_redraw()


func _draw() -> void:
	for part in room.boss.parts.values():
		if part.collision_layer != 0:
			var hue := Color("ffdf85") if part._lit else Color("abb6c6")
			draw_arc(part.global_position, part._shape.radius, 0.0, TAU, 36, hue, 4.0)
	for plan in _plans():
		for outline: PackedVector2Array in plan.warning_regions():
			outline.append(outline[0])
			draw_polyline(outline, Color("ef6375"), 3.0)
		for region: PackedVector2Array in plan.active_regions():
			draw_colored_polygon(region, Color(0.97, 0.16, 0.09, 0.52))
		if plan.locked:
			draw_circle(plan.target, 10.0, Color.WHITE)
	draw_circle(room.player.global_position, 8.0, Color("95f7ff"))
