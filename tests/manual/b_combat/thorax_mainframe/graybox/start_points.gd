extends RefCounted
## One list for inspector presets, the F1 panel and command-line diagnostics.
enum Start { BOSS, PALMS, PULSE, MAINTENANCE, OVERLOAD }

const TITLES := [
	"完整 Boss 战", "双掌镇压", "黑暗逮捕", "紧急维护协议", "最后的维护指令",
]
const NOTES := [
	"门左按 E，观看总机唤醒并依次挑战四个形态",
	"诱导重拍，击破左腕固定销",
	"躲开探照激光，引导右掌回流",
	"强光下反杀清扫者，再阻止两侧轮流抢修",
	"双臂断电，射击门上焦点打开芯盖",
]


static func is_practice(id: int) -> bool:
	return id >= Start.PALMS and id <= Start.OVERLOAD


static func prepare(host: Node2D, stage: int, play_transition := true) -> void:
	# This runs only after the same door-side E interaction as a full fight.
	if not is_practice(stage):
		return
	var boss = host.boss
	if stage >= Start.PULSE:
		boss.pin_health.fill(0)
		host.left_seat.capture_wrist()
	if stage >= Start.MAINTENANCE:
		boss.latches = 0
		boss.palm_health = 0
	if stage == Start.MAINTENANCE:
		host.right_seat.capture_wrist()
		boss.form = boss.Form.PULSE
		boss._enter(boss.Phase.PALM_LOCK, boss.B.CLASP_WINDOW)
		boss._change_form(stage)
		return
	if stage == Start.OVERLOAD:
		boss.health = boss.B.OVERLOAD_AT
		if play_transition:
			# Replay the no-repair victory through the actual transition.
			boss.form = boss.Form.MAINTENANCE
			boss.service.active = true
			boss.service.clock = 6.0
			boss.service.deployment = 1.0
			for side in boss.service.sides:
				side.panel_rise = 1.0
				side.state = "broken"
				side.hp = 0
				side.lift = 0.0
				side.age = 1.0
			boss._enter(boss.Phase.MAINTAIN, INF)
		else:
			boss.core.set_operating(true)
		boss.health_changed.emit(boss.health, boss.max_health)
	if play_transition and stage >= Start.PULSE:
		boss._change_form(stage)
	else:
		boss.form = stage
		boss._ready_to_attack(1.3)
		boss.form_changed.emit(stage)
