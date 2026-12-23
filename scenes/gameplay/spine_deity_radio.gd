extends AudioStreamPlayer
## Each attempt tracks spoken cues separately from the barrage caption.

const OPENING := "神明：小一，当心！它要撞过来了！"
const LURE := "神明：引它撞上墙壁或阀体，三次就能撞碎它的装甲！"
const EXPOSED := "神明：趁现在，用脉冲攻击它的机身！"
const BARRAGE := "神明：小一，别着急，趁炮火的间隙慢慢攻击它！"
const CORE := "神明：看到了吗？发光的铜芯就是它的弱点！"
const BROKEN := "小一：有用！它的铜芯碎了！"
const LOCKS := "神明：它换武器了！先打掉炮身两侧的锁！"
const SECOND_CORE := "神明：就像刚才那样，击碎它的铜芯！"
const LASER := "神明：小心，躲过第一轮激光后还有一轮！"
const LAST_CORE := "神明：还没结束！快击碎最后一颗铜芯！"
const FINISH := "神明：它撑不住了！快靠近那只发光的锁臂！"
const RETREAT := [
	"神明：小一，快往后退！它要压过来了！",
	"小一：又来了！得赶紧往后退！",
	"神明：小心！快退到甲板入口！",
	"小一：已经没有退路了……只能在这里解决它了！",
]
const DISPLAY_SECONDS := 4.5
const CUES := {
	OPENING: preload("res://assets/audio/voices/deity/a61.wav"),
	LURE: preload("res://assets/audio/voices/deity/a62.wav"),
	EXPOSED: preload("res://assets/audio/voices/deity/a63.wav"),
	BARRAGE: preload("res://assets/audio/voices/deity/a79.wav"),
	CORE: preload("res://assets/audio/voices/deity/a80.wav"),
	BROKEN: preload("res://assets/audio/voices/xiaoyi/x99.wav"),
	LOCKS: preload("res://assets/audio/voices/deity/a81.wav"),
	SECOND_CORE: preload("res://assets/audio/voices/deity/a82.wav"),
	LASER: preload("res://assets/audio/voices/deity/a83.wav"),
	LAST_CORE: preload("res://assets/audio/voices/deity/a84.wav"),
	RETREAT[0]: preload("res://assets/audio/voices/deity/a85.wav"),
	RETREAT[1]: preload("res://assets/audio/voices/xiaoyi/x100.wav"),
	RETREAT[2]: preload("res://assets/audio/voices/deity/a86.wav"),
	RETREAT[3]: preload("res://assets/audio/voices/xiaoyi/x101.wav"),
	FINISH: preload("res://assets/audio/voices/deity/a87.wav"),
}

var current := ""
var _seen := {}
var _caption_age := 0.0


func clear() -> void:
	if playing:
		stop()
	current = ""
	_caption_age = 0.0
	_seen.clear()


func advance_barrage(delta: float, hud: Control, pattern: StringName, state: StringName, segment: int) -> void:
	_caption_age += delta
	if _caption_age >= DISPLAY_SECONDS and not playing:
		current = ""
	var line := ""
	if state in [&"advance_warning", &"advance", &"advance_lock"] and segment >= 1 and segment <= RETREAT.size():
		line = RETREAT[segment - 1]
	else:
		if current in RETREAT:
			clear_current()
		line = _barrage_line(hud, pattern)
	if line.is_empty() or _seen.has(line):
		return
	current = line
	_caption_age = 0.0
	_seen[line] = true
	_play_cue(line)


func _barrage_line(hud: Control, pattern: StringName) -> String:
	if hud.completed_cores == 3:
		return FINISH
	if hud.health == 0:
		return LAST_CORE
	if pattern == &"charge":
		return LASER
	# The first core can break and start the weapon swap in the same tick.
	if hud.completed_cores == 1 and not _seen.has(BROKEN):
		return BROKEN
	if current == BROKEN and _caption_age < CUES[BROKEN].get_length():
		return ""
	if pattern == &"lock":
		return SECOND_CORE if hud.open_core == 1 else LOCKS
	return CORE if hud.open_core == 0 else BARRAGE


func advance(delta: float) -> void:
	_caption_age += delta
	if _caption_age >= DISPLAY_SECONDS and not playing:
		current = ""


func clear_current() -> void:
	stop()
	current = ""


func offer(line: String) -> void:
	if _seen.has(line):
		return
	# Finish the landing warning before the armor tutorial. Do not delay a weak point.
	if line == LURE and current == OPENING and playing:
		return
	_seen[line] = true
	current = line
	_caption_age = 0.0
	_play_cue(line)


func _play_cue(line: String) -> void:
	stream = CUES[line]
	volume_db = -2.0
	play()
