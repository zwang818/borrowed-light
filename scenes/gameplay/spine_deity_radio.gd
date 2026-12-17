extends AudioStreamPlayer
## Only announce prompts that survived the HUD hold and interrupt rules.

const CALL := preload("res://assets/audio/voices/deity/call.wav")
const CALM := preload("res://assets/audio/voices/deity/calm.wav")
const GUIDE := preload("res://assets/audio/voices/deity/guide.wav")
const ALERT := preload("res://assets/audio/voices/deity/alert.wav")
const CUES := {
	"神明：锁定就侧闪，引它撞墙或阀体，三次正撞破甲。": GUIDE,
	"神明：方向锁定，小一，往侧面闪！": ALERT,
	"神明：它正往甲板上来。小一，先让开。": CALL,
	"神明：它正在向闸门移动。炮口还没就位。": GUIDE,
	"神明：听见落锁了吗？炮阵要成形了。": GUIDE,
	"神明：找空档接近。": GUIDE,
	"神明：侧移，离开炮线。": ALERT,
	"神明：听，炮阵停下了。轮到你了，小一。": CALM,
	"神明：等铜芯亮起。": CALM,
	"神明：打亮起的铜芯。": GUIDE,
	"神明：小一，退到下一段。": ALERT,
	"神明：小一，退向甲板入口。": ALERT,
	"神明：它换了炮。留意炮身两侧的锁。": GUIDE,
	"神明：打断两侧的锁。": GUIDE,
	"神明：离开地上的落点。": ALERT,
	"神明：炮架高起来了。接下来有两轮激光。": GUIDE,
	"神明：从放电空档通过。": GUIDE,
	"神明：向侧面闪开。": ALERT,
	"神明：小一，去阀体后面的临时脊液补给处补能。": CALL,
	"神明：小一，保持接入。": CALM,
	"神明：小一，靠近亮起的锁臂。": CALL,
}

var _last_prompt := ""
var _last_refill := ""


func clear() -> void:
	if playing:
		stop()
	_last_prompt = ""
	_last_refill = ""


func update_prompts(prompt: String, refill := "") -> void:
	# Ignore percentage updates and repeated dry fires while refilling.
	if not refill.is_empty():
		refill = refill.get_slice(" · ", 0) if refill.begins_with("神明：") else ""
	if prompt == _last_prompt and refill == _last_refill:
		return
	var primary: AudioStream = CUES.get(prompt) if prompt != _last_prompt else null
	var secondary: AudioStream = CUES.get(refill) if refill != _last_refill else null
	_last_prompt = prompt
	_last_refill = refill
	var cue := primary if primary == ALERT or secondary == null else secondary
	if cue == null or (playing and cue != ALERT):
		return
	stream = cue
	volume_db = -4.0 if cue == ALERT else -6.0
	play()
