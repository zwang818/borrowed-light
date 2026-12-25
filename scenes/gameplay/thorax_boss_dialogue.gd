extends RefCounted
## Each attempt samples live objectives. Never queue a missed combat window.
const FLOW := preload("res://scenes/gameplay/thorax_salvage.gd")
const CLEAR := -1
const GAP := 3.0
const NORMAL := 4.5
const GUIDE := 6.0
const PALM_DOWN := 20
const GUIDES := [4, 5, 7, 10]
const LINES := {
	2: "神明：小一，最后这点光，借给你。",
	4: "神明：看左边发光的检修座，把它的左手引过去！",
	5: "神明：它的手腕被锁住了！快打碎上面的三枚腕销！",
	6: "小一：诶？怎么突然黑了……",
	7: "神明：站到右边的检修座上，让它的能量回流！",
	10: "神明：它在抢修手臂！快打掉那些金色的锁扣！",
	14: "神明：小一……你还撑得住吗？",
	15: "小一：嗯！我还要去见你呢！",
	16: "小一：" + FLOW.OPEN_LINE,
	PALM_DOWN: "小一：这下……它应该动不了了吧？",
}
const VOICES := {
	2: preload("res://assets/audio/voices/deity/c01.wav"),
	4: preload("res://assets/audio/voices/deity/c02.wav"),
	5: preload("res://assets/audio/voices/deity/c03.wav"),
	6: preload("res://assets/audio/voices/xiaoyi/x103.wav"),
	7: preload("res://assets/audio/voices/deity/c04.wav"),
	10: preload("res://assets/audio/voices/deity/c05.wav"),
	14: preload("res://assets/audio/voices/deity/c06.wav"),
	15: preload("res://assets/audio/voices/xiaoyi/x105.wav"),
	16: FLOW.OPEN_VOICE,
	PALM_DOWN: preload("res://assets/audio/voices/xiaoyi/x104.wav"),
}
var seen := {}
var current := 0
var remaining := 0.0
var _gap := 0.0
var _form := 0


# Positive IDs replace the caption, zero keeps it, CLEAR hides it.
func advance(boss, delta: float, speaking := false, opened := false, busy := false) -> int:
	var audio_busy := speaking or busy
	var core := 16 if opened else _candidate(boss)
	if seen.has(core):
		core = 0
	if core in [5, 6, PALM_DOWN, 16] and not audio_busy:
		return _start(core, boss.form)
	if current:
		remaining = maxf(0.0, remaining - delta)
		var stale: bool = boss.form != _form or (boss.phase in [boss.Phase.SHUTDOWN, boss.Phase.STOPPED] and current != 16)
		if speaking or (not stale and (remaining > 0.00001 or _window(boss) == current)):
			return 0
		_gap = 0.0 if current == 14 and not stale else GAP
		current = 0
		return CLEAR
	_gap = maxf(0.0, _gap - delta)
	if audio_busy or _gap > 0.00001 or core == 0:
		return 0
	return _start(core, boss.form)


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
		boss.Phase.MAINTAIN:
			var service = boss.service
			if service.clearing: return 0
			for i in service.sides.size():
				if service.sides[i].state == "repair" and service.vulnerable(i): return 10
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
		boss.Form.PULSE:
			if boss.phase == boss.Phase.TRANSITION:
				return 6 if boss.elapsed >= 1.8 else 0
			if boss.attack_name in [&"fan", &"bands"]: return 7
		boss.Form.MAINTENANCE:
			if boss.phase == boss.Phase.TRANSITION and boss.elapsed < 2.0:
				return PALM_DOWN
		boss.Form.OVERLOAD:
			if seen.has(14): return 15
			if boss.health > 0 and boss.health * 2 < boss.B.OVERLOAD_AT: return 14
	return 0
