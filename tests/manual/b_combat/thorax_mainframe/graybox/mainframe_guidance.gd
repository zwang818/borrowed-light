extends "res://scenes/gameplay/interaction_hint.gd"
## A single transient action strip. Dialogue and recovery always take priority.
const HOLD := 2.4
const COOLDOWN := 8.0
var _message := ""
var _expires := 0.0
var _cooldowns := {}
var _shown_lesson := false


func reset() -> void:
	_cooldowns.clear()
	_message = ""
	_expires = 0.0
	hide()


func sync(room) -> void:
	var boss = room.boss
	if room.player.is_dead or room.completed or room._caption.get_parent().visible:
		hide()
		return
	if not room._encounter_started:
		if room._near_console() and room.has_required_bridges():
			modulate.a = 1.0
			show_action("启动维护总机")
		else:
			hide()
		return
	var next := _cue(boss)
	if next != _message:
		hide()
		_message = next
		if next != "" and boss.fight_clock >= _cooldowns.get(next,0.0):
			_expires = boss.fight_clock + (3.0 if boss.phase == boss.Phase.INTRO else HOLD)
			_cooldowns[next] = boss.fight_clock + COOLDOWN
			if boss.phase == boss.Phase.INTRO: _shown_lesson = true
			label.text = next
			show()
	if boss.fight_clock >= _expires:
		hide()
	if visible:
		modulate.a = smoothstep(0.0,0.24,_expires - boss.fight_clock)
		var foot: Vector2 = room.player.get_global_transform_with_canvas().origin
		if get_global_rect().grow(38).has_point(foot):
			modulate.a = 0.0


func _cue(boss) -> String:
	match boss.phase:
		boss.Phase.INTRO:
			if not _shown_lesson or _message.begins_with("[1]"):
				return "[1] 脉冲    [2] 散射    [3] 热工"
		boss.Phase.WINDUP, boss.Phase.LOCKED:
			if boss.attack_name == &"bait": return "把左掌引到左侧检修座"
			if boss.attack_name == &"heavy": return "站入右侧检修座，诱导能量回流"
		boss.Phase.WRIST_LOCK:
			if boss.pins: return "腕部已锁住，拆掉腕销！"
		boss.Phase.PALM_LOCK:
			if boss.palm_health > 0:
				return "拆掉右掌两侧的卡扣" if boss.latches else "击穿掌心发射器"
		boss.Phase.FOCUS: return "击中门上金色焦点，解锁芯盖"
		boss.Phase.EXPOSED: return "攻击露出的铜芯"
		boss.Phase.MAINTAIN:
			for i in boss.service.sides.size():
				if boss.service.sides[i].state == "repair" and boss.service.vulnerable(i):
					return "打掉金色锁扣，阻止手臂重启"
	return ""
