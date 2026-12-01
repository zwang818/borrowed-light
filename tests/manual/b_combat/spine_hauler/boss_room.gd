extends "res://tests/manual/b_combat/spine_hauler/playtest.gd"
## The dedicated room uses V03 for fixed headings and the 8-direction set for curves.
@export_enum("左下 · front", "右上 · back") var drill_facing := 0

func scatter_spot() -> Vector2:
	var marker: Vector2 = gate.get_node("ScatterSpot").position
	return gate.to_global(Vector2(absf(marker.x) * boss.mirror_sign, marker.y))

func _enter_tree() -> void:
	pass


func _prepare_map() -> void:
	map.z_index = -20


func _style_exit_door() -> void:
	exit_door.z_index = 3


func restart(gate_battle: bool) -> void:
	map.set_training_valve(not gate_battle)
	first.scale = Vector2(-1, 1) if drill_facing == 1 else Vector2.ONE
	boss.visual.dim_dock_lamps = true
	boss.visual.set_fixed_art(-1 if gate_battle else drill_facing)
	super.restart(gate_battle)
	shortcuts_text.text = "F7 冲撞练习 / L 完整战 / R 复位 / 0 清空压力" if gate_battle \
		else "F7 冲撞练习 / L 完整战 / F9 换观察方向 / R 复位"


func _unhandled_input(event: InputEvent) -> void:
	if ready_for_input and not at_gate and event is InputEventKey and event.pressed \
			and not event.echo and event.physical_keycode == KEY_F9:
		drill_facing = 1 - drill_facing
		restart(false)
		get_viewport().set_input_as_handled()
		return
	super._unhandled_input(event)


func _update_camera() -> void:
	camera.position = map.global_position
	camera.zoom = Vector2.ONE * (camera_zoom if at_gate else maxf(camera_zoom, 0.92))


func _refresh_hud() -> void:
	super._refresh_hud()
	story_text.text = "清运机测试房 · 双车道完整战" if at_gate else (
		"清运机测试房 · V03 冲撞练习 · " + ("左下" if drill_facing == 0 else "右上"))
	if hero.is_dead:
		return
	if not at_gate and boss.phase == PHASE.WAIT:
		action_text.text = "走到黄色标记附近，引清运机撞阀"
	elif not at_gate and boss.phase == PHASE.DONE:
		action_text.text = "已击退 · L 切完整战，或走到前方标记按 E"
	elif boss.show_arrival_lamp():
		var side := "左" if gate.to_local(boss.arrival).x < 0 else "右"
		action_text.text = "%s端上轨亮灯 · 清运机即将入场" % side
	elif at_gate and boss.phase == PHASE.DONE:
		action_text.text = "测试完成 · R 再打一轮" if did_open_exit else "清运机已停机 · 靠近右侧测试终端按 E"
	var gap: int = boss.escape_crossing() if at_gate else -1
	if gap >= 0 and boss.phase in [PHASE.TAIL_HOLD, PHASE.TAIL_RETRACT, PHASE.SHIFT]:
		action_text.text = "碎料封口 · %s侧缺口可通行" % ["左", "中", "右"][gap]


func _draw_floor_cues() -> void:
	if not at_gate:
		super._draw_floor_cues()
		return
	if not ready_for_input:
		return
	if boss.phase == PHASE.DONE:
		_badge(exit_anchor, BLUE if did_open_exit else GOLD, 12.0)
		return
	for end in [-1, 1]:
		var port := gate.to_global(Vector2(595.0 * end, -132))
		var active: bool = boss.show_arrival_lamp() and port.distance_to(boss.arrival) < 1.0
		for spread in [-42.0, 42.0]:
			var lamp: Vector2 = port + gate.global_transform.y * spread
			board.draw_circle(lamp, 7, Color("#241f21"))
			board.draw_circle(lamp, 4, GOLD if active else Color("#695044"))
	var valve: Vector2 = gate.get_node("ValveUse").global_position
	_badge(valve, BLUE if boss.requested_side else Color("#9bab9e"), 13.0)
	board.draw_line(valve - Vector2(5, 0), valve + Vector2(5, 0), BLUE, 2.0)
	if show_aiming_spot and boss.phase == PHASE.OPEN and boss.home_side:
		_badge(scatter_spot(), GOLD, 13.0)
	var gap: int = boss.escape_crossing()
	if gap >= 0:
		for side in [-1, 1]:
			var mark := gate.to_global(Vector2(map.CROSSINGS[gap].x, 54.0 * side))
			_badge(mark, BLUE, 6.0)
