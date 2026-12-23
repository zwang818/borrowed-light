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
const START_INTERVAL := 6.0
const CALL := preload("res://assets/audio/voices/deity/call.wav")
const GUIDE := preload("res://assets/audio/voices/deity/guide.wav")
const ALERT := preload("res://assets/audio/voices/deity/alert.wav")
const CUES := {
	OPENING: CALL, LURE: GUIDE, EXPOSED: ALERT,
	BARRAGE: GUIDE, CORE: GUIDE, LOCKS: GUIDE, SECOND_CORE: GUIDE,
	LASER: ALERT, LAST_CORE: ALERT, FINISH: GUIDE,
}

var current := ""
var _seen := {}
var _elapsed := START_INTERVAL
var _caption_age := 0.0


func clear() -> void:
	if playing:
		stop()
	current = ""
	_caption_age = 0.0
	_seen.clear()
	_elapsed = START_INTERVAL


func advance_barrage(delta: float, hud: Control, pattern: StringName, state: StringName, segment: int) -> void:
	_elapsed += delta
	_caption_age += delta
	if _caption_age >= DISPLAY_SECONDS:
		current = ""
	var line := ""
	if state in [&"advance_warning", &"advance", &"advance_lock"] and segment >= 1 and segment <= RETREAT.size():
		line = RETREAT[segment - 1]
	else:
		if current in RETREAT:
			current = ""
		line = _barrage_line(hud, pattern)
	if line.is_empty() or _seen.has(line):
		return
	current = line
	_caption_age = 0.0
	_seen[line] = true
	if CUES.has(line) and _elapsed >= START_INTERVAL and not playing:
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
	if current == BROKEN and _caption_age < 2.0:
		return ""
	if pattern == &"lock":
		return SECOND_CORE if hud.open_core == 1 else LOCKS
	return CORE if hud.open_core == 0 else BARRAGE


func advance(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= DISPLAY_SECONDS:
		current = ""


# Re-evaluate live opportunities rather than queueing warnings that may expire.
func offer(line: String) -> void:
	if _elapsed < START_INTERVAL or playing or _seen.has(line):
		return
	_seen[line] = true
	current = line
	_play_cue(line)


func _play_cue(line: String) -> void:
	_elapsed = 0.0
	stream = CUES[line]
	volume_db = -4.0 if stream == ALERT else -6.0
	play()
