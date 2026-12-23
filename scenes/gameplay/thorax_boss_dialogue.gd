extends RefCounted
## Each attempt samples live objectives. Never queue a missed combat window.
const FLOW := preload("res://scenes/gameplay/thorax_salvage.gd")
const CLEAR := -1
const GAP := 3.0
const NORMAL := 4.5
const GUIDE := 6.0
const HAMMER := 17
const RETRY_WRIST := 18
const PALM_DOWN := 20
const FIELD := 21
const ARMS_DOWN := 22
const LASER := 23
const REPAIR_START := 24
const RETRY_PALM := 25
const LEFT_DOWN := 26
const SEARCH := 27
const CLEANERS := 29
const GUIDES := [4, 5, 7, 8, 10, 11, 13]
const LINES := {
	2: "神明：小一，最后这点光，借给你。",
	3: "神明：注意地上的掌影，别被它拍中了！",
	4: "神明：看左边发光的检修座，把它的左手引过去！",
	5: "神明：它的手腕被锁住了！快打碎上面的三枚腕销！",
	6: "小一：诶？怎么突然黑了……",
	7: "神明：站到右边的检修座上，让它的能量回流！",
	8: "神明：先打掉两侧的卡扣，再击穿掌心的发射器！",
	10: "神明：它在抢修手臂！快打掉那些金色的锁扣！",
	11: "神明：先躲开它的攻击，等它过热再攻击控制器！",
	12: "神明：还没结束……它还在执行最后一道指令。",
	13: "神明：击中门中央的金色光点，再攻击露出来的铜芯！",
	14: "神明：小一……你还撑得住吗？",
	15: "小一：嗯！我还要去见你呢！",
	16: "小一：" + FLOW.OPEN_LINE,
	HAMMER: "小一：怎么还没停下来呀！",
	RETRY_WRIST: "神明：没关系，再把它引过来一次。",
	RETRY_PALM: "神明：再来一次！把它的攻击引到右边的检修座上！",
	PALM_DOWN: "小一：这下……它应该动不了了吧？",
	FIELD: "神明：先解决其中一只，它们的电场就会消失！",
	ARMS_DOWN: "小一：这次……总算修不好了吧？",
	LASER: "神明：等红线变成金色，再往旁边躲！",
	LEFT_DOWN: "小一：成功了！还剩下一只手！",
	SEARCH: "神明：当心，别让那道光追上你！",
	CLEANERS: "小一：又是这些清扫者！",
	REPAIR_START: "神明：等等……它在尝试修复自己的手臂。",
}
var seen := {}
var current := 0
var remaining := 0.0
var _gap := 0.0
var _form := 0
var _previous_phase := -1
var _retry := 0
var _previous_form := 0
var _last_event := 0
var _finished_events := {}
var _after_extra := false


# Positive IDs replace the caption, zero keeps it, CLEAR hides it.
func advance(boss, delta: float, speaking := false, opened := false) -> int:
	# A lock changes the objective immediately. Recovery after a lock is a
	# timeout, unlike an ordinary missed lure, which never entered the lock.
	if boss.phase != boss.Phase.RECOVERY:
		_retry = 0
	elif _previous_phase == boss.Phase.WRIST_LOCK and boss.pins:
		_retry = RETRY_WRIST
	elif _previous_phase == boss.Phase.PALM_LOCK and boss.palm_health > 0:
		_retry = RETRY_PALM
	var extra := _reaction(boss)
	_previous_phase = boss.phase
	_previous_form = boss.form
	if extra == PALM_DOWN and not speaking and not current and _gap <= 0.0 and not seen.has(extra):
		return _start(extra, boss.form)
	if _retry and not speaking and not seen.has(_retry):
		return _start(_retry, boss.form)
	var core := 16 if opened else _candidate(boss)
	if seen.has(core): core = 0
	if core in [5, 8, LEFT_DOWN, 6, SEARCH, REPAIR_START, CLEANERS] and not speaking:
		return _start(core, boss.form)
	var urgent := core in GUIDES or core == 16
	if current:
		remaining = maxf(0.0, remaining - delta)
		var stale: bool = boss.form != _form or (boss.phase in [boss.Phase.SHUTDOWN, boss.Phase.STOPPED] and current != 16)
		var reaction := current >= HAMMER
		var replace := reaction and urgent
		if speaking or (not replace and not stale and (remaining > 0.00001 or _window(boss) == current)):
			return 0
		_after_extra = reaction
		_gap = 0.0 if current == 14 and not stale else GAP
		current = 0
		if not replace:
			return CLEAR
	_gap = maxf(0.0, _gap - delta)
	if speaking or (_gap > 0.00001 and not (_after_extra and urgent)):
		return 0
	var id := core if core else extra
	if id == 0 or seen.has(id):
		return 0
	return _start(id, boss.form)


func _start(id: int, form: int) -> int:
	_gap = 0.0
	seen[id] = true
	current = id
	_form = form
	remaining = GUIDE if id in GUIDES else NORMAL
	return id


func _window(boss) -> int:
	match boss.phase:
		boss.Phase.WINDUP:
			if boss.attack_name == &"bait": return 4
			if boss.attack_name == &"heavy": return 7
		boss.Phase.WRIST_LOCK:
			if boss.pins: return 5
		boss.Phase.RETURNING, boss.Phase.PALM_LOCK:
			if boss.palm_health > 0: return 8
		boss.Phase.MAINTAIN:
			var service = boss.service
			if service.clearing: return 0
			for side in service.sides:
				if side.state == "revived" and not seen.has(11): return 11
			for i in service.sides.size():
				if service.sides[i].state == "repair" and service.vulnerable(i): return 10
			for side in service.sides:
				if side.state == "revived": return 11
		boss.Phase.FOCUS, boss.Phase.UNLOCK, boss.Phase.OPENING, boss.Phase.EXPOSED:
			return 13
	return 0


func _candidate(boss) -> int:
	if boss.phase in [boss.Phase.SHUTDOWN, boss.Phase.STOPPED, boss.Phase.PLAYER_DOWN]:
		return 0
	var action := _window(boss)
	if action and not seen.has(action):
		return action
	match boss.form:
		boss.Form.PALMS:
			if boss.phase == boss.Phase.INTRO:
				return 2 if boss.elapsed >= boss.B.SMASH_LEFT else 0
			# Warn before the bait, while the last hammer is still falling.
			if boss.attack_name == &"hammer" and boss.variant >= 2: return 4
			if boss.attack_name in [&"slam", &"sweep", &"cage", &"clamp"]: return 3
		boss.Form.PULSE:
			if boss.phase == boss.Phase.TRANSITION:
				return LEFT_DOWN if boss.elapsed < 1.8 else 6
			if boss.attack_name == &"search" and boss.phase in [boss.Phase.WINDUP, boss.Phase.LOCKED, boss.Phase.STRIKE]:
				return SEARCH
			if boss.attack_name in [&"fan", &"bands"]: return 7
		boss.Form.MAINTENANCE:
			if boss.phase == boss.Phase.TRANSITION:
				if boss.elapsed >= boss.service.PAIR_RELEASE_TIME: return CLEANERS
				# Allow a brief reaction to the falling palm only when the channel was free.
				if current == PALM_DOWN and boss.elapsed < 1.5:
					return 0
				return REPAIR_START
		boss.Form.OVERLOAD:
			if (boss.phase == boss.Phase.TRANSITION and boss.elapsed >= 2.0 and current != ARMS_DOWN) or (boss.attack_name == &"rows" and boss.cycle == 0):
				return 12
			if seen.has(14): return 15
			if boss.health > 0 and boss.health * 2 < boss.B.OVERLOAD_AT: return 14
	return 0


# Sample each transient event even during cooldown, so missed reactions never queue.
func _reaction(boss) -> int:
	var id := 0
	match boss.phase:
		boss.Phase.WINDUP, boss.Phase.LOCKED, boss.Phase.STRIKE:
			match boss.attack_name:
				&"hammer":
					if boss.variant < 2: id = HAMMER
				&"head_fan":
					# The red tracks keep turning after launch until the shot locks.
					if boss.phase != boss.Phase.STRIKE or boss.attacks._steering.has(true):
						id = LASER
		boss.Phase.TRANSITION:
			if boss.form == boss.Form.MAINTENANCE:
				if _previous_form == boss.Form.PULSE: id = PALM_DOWN
			elif boss.form == boss.Form.OVERLOAD and _previous_form == boss.Form.MAINTENANCE:
				id = ARMS_DOWN
		boss.Phase.MAINTAIN:
			if boss.service.pair.link.is_displaying(): id = FIELD
	if _last_event != id:
		if _last_event: _finished_events[_last_event] = true
		_last_event = id
	return 0 if _finished_events.has(id) else id
