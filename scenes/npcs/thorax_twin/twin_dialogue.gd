extends Control
## Presents the current conversation line. The encounter owns input and progression.

signal advance_requested
signal choice_selected(index: int)

const XIAOYI_LINES := {
	"两道光都亮了。咦？门没开……里面有什么在响。": preload("res://assets/audio/voices/xiaoyi/x65.wav"),
	"机械臂？你怎么知道？连门缝都还没打开……": preload("res://assets/audio/voices/xiaoyi/x66.wav"),
	"检修台上写着……「清除试图进入核心的外来机体」……它说的是我。": preload("res://assets/audio/voices/xiaoyi/x67.wav"),
	"我答应过孪生机，要带着它的那一份走出去。……我来启动总机。": preload("res://assets/audio/voices/xiaoyi/x68.wav"),
	"脊液已经耗尽了……怎么办？": preload("res://assets/audio/voices/xiaoyi/x60.wav"),
	"呼……还好留了一手。": preload("res://assets/audio/voices/xiaoyi/x61.wav"),
	"我到了。为什么门还关着？": preload("res://assets/audio/voices/xiaoyi/x21.wav"),
	"怎么了？": preload("res://assets/audio/voices/xiaoyi/x41.wav"),
	"那我的散弹岂不是用一发少一发？": preload("res://assets/audio/voices/xiaoyi/x62.wav"),
	"嘿嘿，还好我把它也带上了！": preload("res://assets/audio/voices/xiaoyi/x63.wav"),
	"放心，我现在可是有两种武器了！": preload("res://assets/audio/voices/xiaoyi/x64.wav"),
	"啊？那我要怎么过去？": preload("res://assets/audio/voices/xiaoyi/x43.wav"),
	"明白了，这次要借助光的力量！": preload("res://assets/audio/voices/xiaoyi/x44.wav"),
	"我看见你的灯了！你能爬上来吗？": preload("res://assets/audio/voices/xiaoyi/x22.wav"),
	"你坐稳了。等井口的灯亮起来，我就回来接你。": preload("res://assets/audio/voices/xiaoyi/x23.wav"),
	"我回来了！坐稳，我要启动平台了。": preload("res://assets/audio/voices/xiaoyi/x24.wav"),
	"还差一点。来，抓住我的手。": preload("res://assets/audio/voices/xiaoyi/x25.wav"),
	"站得稳吗？胳膊还好吗？": preload("res://assets/audio/voices/xiaoyi/x26.wav"),
	"左桥片。你知道它在哪儿吗？": preload("res://assets/audio/voices/xiaoyi/x27.wav"),
	"那就一起试试。你稳住一边，另一边交给我。": preload("res://assets/audio/voices/xiaoyi/x28.wav"),
	"等等……启动要透支一台小型机器人的全部核心能量？": preload("res://assets/audio/voices/xiaoyi/x29.wav"),
	"那我们再找找。一定还有别的路。": preload("res://assets/audio/voices/xiaoyi/x30.wav"),
	"可我们才刚见面……": preload("res://assets/audio/voices/xiaoyi/x31.wav"),
	"我还握着你的手呢。": preload("res://assets/audio/voices/xiaoyi/x32.wav"),
	"……我会带着你的那一份，去外面。": preload("res://assets/audio/voices/xiaoyi/x33.wav"),
}

const TWIN_LINES := {
	"上面……有人吗？我在井底！": preload("res://assets/audio/voices/twin/s01.wav"),
	"我摔坏了一条胳膊，抓不住梯子。脚下这台检修升降平台也断电了。": preload("res://assets/audio/voices/twin/s02.wav"),
	"左上方有座圆形的换向站。接通那里的管路，平台就有电了。": preload("res://assets/audio/voices/twin/s03.wav"),
	"动了……我能看见你了！": preload("res://assets/audio/voices/twin/s04.wav"),
	"抓住了！……谢谢你，真的回来接我了。": preload("res://assets/audio/voices/twin/s05.wav"),
	"能走。还有这只手，刚才抓你抓得可紧了。你来这里找什么？": preload("res://assets/audio/voices/twin/s06.wav"),
	"右上方那对储罐连着桥片柜。我一个人试了好多次，总够不到两边的开关。": preload("res://assets/audio/voices/twin/s07.wav"),
	"读到了。左上方的隔离舱一启动，左桥片就会弹出来。": preload("res://assets/audio/voices/twin/s08.wav"),
	"嗯。进了舱，就再也醒不过来了。": preload("res://assets/audio/voices/twin/s09.wav"),
	"在井底的时候，我一直盼着有人能拉我一把。": preload("res://assets/audio/voices/twin/s10.wav"),
	"你回来了，拉住了我。现在，换我替你把门打开。": preload("res://assets/audio/voices/twin/s11.wav"),
	"所以，这一次让我自己选。陪我走到舱门口，好吗？": preload("res://assets/audio/voices/twin/s12.wav"),
	"嗯。现在，可以松开了。等我进去，你就合上舱门吧。": preload("res://assets/audio/voices/twin/s13.wav"),
	"小一，门外的光……替我也看一眼。": preload("res://assets/audio/voices/twin/s14.wav"),
}

const OPTICAL := preload("res://scenes/gameplay/optical_ui.gd")
const TRANSMISSION := preload("res://scenes/gameplay/thorax_transmission.gd")
const XIAOYI_TINT := TRANSMISSION.GOLD
const SPEECH_DB := -2.0
const TWIN_GAIN_DB := 2.0
const TWIN_TINT := OPTICAL.LIGHT
const LISTENING := Color("#8e99ae")

@onready var _choices: VBoxContainer = %Choices
@onready var _xiaoyi_portrait: TextureRect = %XiaoyiPortrait
@onready var _twin_portrait: TextureRect = %TwinPortrait
@onready var _speaker: Label = %Speaker
@onready var _line: Label = %Line
@onready var _advance: Button = %Advance

var story := preload("res://scenes/npcs/thorax_twin/twin_story.gd").new()
var illustration := preload("res://scenes/npcs/thorax_twin/rescue_illustration.gd").new()
var _speech := AudioStreamPlayer.new()
var _choice_texts := PackedStringArray()


func _ready() -> void:
	var frame := $Dock/Frame as Control
	frame.draw.connect(_draw_transmission.bind(frame, TRANSMISSION.glass()))
	for face in [_xiaoyi_portrait, _twin_portrait]:
		face.get_parent().draw.connect(_draw_receiver.bind(face))
	OPTICAL.action(_advance, "play")
	_advance.custom_minimum_size = Vector2(162, 32)
	_advance.add_theme_font_size_override("font_size", 16)
	add_child(story)
	story.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	story.advance_requested.connect(_request_advance)
	add_child(_speech)
	add_child(illustration)
	move_child(illustration, 0)
	illustration.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	illustration.mouse_filter = Control.MOUSE_FILTER_IGNORE
	illustration.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	illustration.hide()
	illustration.visibility_changed.connect(_place_chat)
	_advance.pressed.connect(_request_advance)
	resized.connect(_fit_window)
	_fit_window()


func show_line(speaker: StringName, line: String, choices := PackedStringArray()) -> void:
	if story.visible:
		story.stop()
		$Dock.show()
	_speech.stop()
	var twin_is_speaking := speaker == &"twin"
	_speech.volume_db = SPEECH_DB + (TWIN_GAIN_DB if twin_is_speaking else 0.0)
	var voice: AudioStream
	if twin_is_speaking:
		voice = TWIN_LINES.get(line)
	elif speaker == &"xiaoyi":
		voice = XIAOYI_LINES.get(line)
	if voice != null:
		_speech.stream = voice
		_speech.play()
	_twin_portrait.get_parent().show()
	_speaker.text = "孪生机" if twin_is_speaking else "小一"
	_speaker.add_theme_color_override("font_color", TWIN_TINT if twin_is_speaking else XIAOYI_TINT)
	_xiaoyi_portrait.modulate = LISTENING if twin_is_speaking else Color.WHITE
	_twin_portrait.modulate = Color.WHITE if twin_is_speaking else LISTENING
	_refresh_channel()
	_line.text = line
	_advance.text = "[空格] 继续"
	_advance.visible = choices.is_empty()
	_choices.visible = not choices.is_empty()
	if choices != _choice_texts:
		_rebuild_choices(choices)
	show()


func present_story(farewell: bool, index: int) -> void:
	illustration.hide()
	$Dock.hide()
	story.present(farewell, index, _speaker.text, _line.text, _advance.text)


func close_dialogue() -> void:
	if story.visible:
		story.stop()
		$Dock.show()
	_speech.stop()
	illustration.hide()
	hide()


func is_open() -> bool:
	return is_visible_in_tree()


func activate_choice(index: int) -> void:
	if is_open() and index >= 0 and index < _choice_texts.size():
		choice_selected.emit(index)


func _request_advance() -> void:
	if is_open() and _choice_texts.is_empty():
		advance_requested.emit()


func _rebuild_choices(choices: PackedStringArray) -> void:
	for child in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	_choice_texts = choices.duplicate()
	for index in _choice_texts.size():
		var button := Button.new()
		button.text = "%d   %s" % [index + 1, _choice_texts[index]]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(activate_choice.bind(index))
		OPTICAL.action(button, "play")
		var glass := StyleBoxFlat.new()
		glass.bg_color = Color("031c2af5")
		button.add_theme_stylebox_override("normal", glass)
		glass.content_margin_left = 64
		var hover := glass.duplicate() as StyleBoxFlat
		hover.bg_color = Color("10535dfc")
		button.add_theme_stylebox_override("hover", hover)
		button.add_theme_stylebox_override("pressed", hover)
		_choices.add_child(button)
	_fit_window()


func _place_chat() -> void:
	# The shaft illustration owns the area above the bottom 220 pixels.
	var dock := $Dock as VBoxContainer
	var rescue := illustration.is_visible_in_tree()
	dock.offset_top = -220 if rescue else -224
	dock.offset_bottom = -12 if rescue else -96
	dock.alignment = BoxContainer.ALIGNMENT_CENTER if rescue else BoxContainer.ALIGNMENT_END


func _fit_window() -> void:
	var compact := size.x < 850.0 or size.y < 500.0
	var portrait_size := Vector2(56, 66) if compact else Vector2(82, 90)
	_xiaoyi_portrait.custom_minimum_size = portrait_size
	_twin_portrait.custom_minimum_size = portrait_size
	_speaker.add_theme_font_size_override("font_size", 16 if compact else 19)
	_line.add_theme_font_size_override("font_size", 18 if compact else 22)
	for child in _choices.get_children():
		var button := child as Button
		button.custom_minimum_size = Vector2(minf(290.0, size.x * 0.54), 34.0 if compact else 37.0)
		button.add_theme_font_size_override("font_size", 16 if compact else 19)

func show_gate_speaker(speaker: StringName, voice: AudioStream = null) -> void:
	_twin_portrait.get_parent().hide()
	if speaker == &"god":
		_speaker.text = "神明"
		if voice != null:
			_speech.stream = voice
			_speech.play()
		_xiaoyi_portrait.modulate = LISTENING

		_speaker.add_theme_color_override("font_color", OPTICAL.LIGHT)
	_refresh_channel()


func _refresh_channel() -> void:
	$Dock/Frame.queue_redraw()
	_xiaoyi_portrait.get_parent().queue_redraw()
	_twin_portrait.get_parent().queue_redraw()


func _draw_transmission(frame: Control, glass: Texture2D) -> void:
	var tint := _speaker.get_theme_color("font_color")
	TRANSMISSION.draw_glass(frame, glass)
	var start := _speaker.global_position - frame.global_position
	start.x += _speaker.get_minimum_size().x + 16
	start.y += _speaker.size.y * 0.5
	TRANSMISSION.waveform(frame, start, tint)
	frame.draw_line(start + Vector2(38, 0), Vector2(_speaker.global_position.x - frame.global_position.x + _speaker.size.x, start.y), Color(tint, 0.22))


func _draw_receiver(face: TextureRect) -> void:
	var ring := face.get_parent() as Control
	var tint := XIAOYI_TINT if face == _xiaoyi_portrait else TWIN_TINT
	if face.modulate == LISTENING:
		tint = Color(OPTICAL.MUTED, 0.32)
	var center := ring.size * 0.5
	var radius := minf(center.x, center.y)
	ring.draw_circle(center, radius, Color(tint, tint.a * 0.08))
	ring.draw_arc(center, radius, 0, TAU, 72, Color(tint, tint.a * 0.34), 1, true)
	for angle in [0.0, PI]:
		ring.draw_arc(center, radius, angle - 0.45, angle + 0.45, 20, tint, 2, true)
