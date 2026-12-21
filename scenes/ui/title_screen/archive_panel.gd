extends Control
## SaveOverlay handles visibility and session changes. No file operations here.
signal closed
signal requested(action: String, id: int, target: int)

class ArchiveHousing extends "res://scenes/gameplay/hud_status_panel.gd":
	signal foreground
	func _draw() -> void:
		super._draw()
		foreground.emit()


const SHELL := ArchiveHousing
const ART := preload("archive_art.gd")
const SUMMARY := preload("res://scenes/gameplay/journey_summary.gd")
const PREFS := preload("res://scenes/ui/user_settings.gd")
const BUTTON := preload("res://scenes/ui/ui_button_feedback.gd")
const LATCH := preload("res://assets/audio/mechanicals/08_duct_latch.wav")
const POWER := preload("res://assets/audio/mechanicals/06_terminal_power.wav")
const AMBER := Color("efc083")
const CYAN := Color("70e1db")
const CREAM := Color("eee8d7")
const MUTED := Color("a2b8b5")
const RED := Color("f19574")
const SLATE := Color("456065")
const FACE := Vector2(948,610)

var selected_id := 1
var slot_buttons: Array[Button] = []
var action_buttons: Array[Button] = []
var resume_buttons: Array[Button] = []
var copy_button: Button
var delete_button: Button
var restart_button: Button
var back_button: Button
var confirm_button: Button
var cancel_button: Button
var confirm_overlay := ColorRect.new()
var _body := SHELL.new()
var _question := SHELL.new()
var _cards: Array[Control] = []
var _summary: Array[Dictionary] = []
var _textures: Array[Texture2D] = []
var _rows := []
var _latest := 0
var _choice := false
var _source := 0
var _message := ""
var _pending := ""
var _busy := false
var _font: Font
var _fade: Tween
var _hover := 0
var _sound := AudioStreamPlayer.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	theme = preload("res://scenes/gameplay/gameplay_ui_theme.tres")
	var fonts := theme.default_font.duplicate() as FontVariation
	fonts.fallbacks = fonts.fallbacks + [preload("res://scenes/gameplay/spine_flow_theme.tres").default_font,
		preload("res://assets/fonts/noto_sans_sc_menu_regular.ttf"),preload("res://assets/fonts/noto_sans_sc_settings.ttf"),
		preload("res://scenes/ui/title_screen/archive_art/archive_glyphs.ttf")]
	_font = fonts
	PREFS.ensure_audio_buses()
	_sound.bus = PREFS.UI_BUS
	add_child(_sound)
	add_child(_body)
	_body.size = FACE
	_body.foreground.connect(_draw_case)
	for i in 3:
		var row := SHELL.new()
		_body.add_child(row)
		row.position = Vector2(28,100+139*i)
		row.size = Vector2(892,128)
		row.foreground.connect(_draw_row.bind(i))
		_cards.append(row)
		var slot := _button(row,"",Rect2(0,0,701,128),_select.bind(i+1),true)
		slot.name = "Select%02d"%(i+1)
		slot.focus_mode = FOCUS_NONE
		slot_buttons.append(slot)
		var action := _button(row,"",Rect2(723,40,142,48),_activate.bind(i+1))
		action.name = "Open%02d"%(i+1)
		action.focus_entered.connect(_focus.bind(i+1))
		action_buttons.append(action)
		var resume := _button(row,"继续旅程",Rect2(723,12,142,48),_resume.bind(i+1))
		resume.name = "Resume%02d"%(i+1)
		resume.focus_entered.connect(_focus.bind(i+1))
		resume_buttons.append(resume)
		for b in [slot,action,resume]:
			b.mouse_entered.connect(_hovered.bind(i+1))
			b.mouse_exited.connect(_hovered.bind(0))
	copy_button = _button(_body,"复制档案",Rect2(28,540,132,44),_copy)
	delete_button = _button(_body,"删除档案",Rect2(174,540,132,44),_ask.bind("delete"))
	restart_button = _button(_body,"重新开始旅程",Rect2(320,540,166,44),_ask.bind("restart"))
	back_button = _button(_body,"返回",Rect2(791,540,129,44),back)
	add_child(confirm_overlay)
	confirm_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	confirm_overlay.color = Color("040b10c9")
	confirm_overlay.hide()
	confirm_overlay.add_child(_question)
	_question.size = Vector2(578,316)
	_question.foreground.connect(_draw_question)
	cancel_button = _button(_question,"取消",Rect2(100,240,174,46),back)
	confirm_button = _button(_question,"确认",Rect2(304,240,174,46),_accept)
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	var ratio := minf(1.0,minf((size.x-24)/FACE.x,(size.y-22)/FACE.y))
	for control in [_body,_question]:
		control.scale = Vector2.ONE*ratio
		control.position = ((size-control.size*ratio)/2).round()


func _button(parent: Control, title: String, rect: Rect2, handler: Callable, clear := false) -> Button:
	var button := Button.new()
	parent.add_child(button)
	button.text = title
	button.position = rect.position
	button.size = rect.size
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.add_theme_font_override("font",_font)
	button.add_theme_font_size_override("font_size",19)
	for state in ["normal","hover","pressed","disabled","focus"]:
		button.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		button.add_theme_color_override(state,CREAM)
	button.add_theme_color_override("font_disabled_color",Color("728687"))
	if not clear:
		var plate := Control.new()
		plate.mouse_filter = MOUSE_FILTER_IGNORE
		plate.show_behind_parent = true
		button.add_child(plate)
		plate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		plate.draw.connect(_draw_key.bind(plate,button))
		for sig in [button.focus_entered,button.focus_exited,button.mouse_entered,button.mouse_exited,button.button_down,button.button_up]:
			sig.connect(plate.queue_redraw)
		BUTTON.attach(button,true)
	button.pressed.connect(handler)
	return button


func _tone(connecting := false) -> void:
	_sound.stream = POWER if connecting else LATCH
	_sound.volume_db = -12 if connecting else -23
	_sound.pitch_scale = 1.1 if connecting else 1.7
	_sound.play()


func open(rows: Array, latest: int, selected: int = 0, choose_new: bool = false) -> void:
	show()
	refresh(rows,latest,selected)
	_choice = choose_new
	_update()
	_select(selected_id)
	if _fade: _fade.kill()
	modulate.a = 0
	_fade = create_tween().set_parallel()
	_fade.tween_property(self,"modulate:a",1.0,0.18)
	for i in 3:
		_cards[i].modulate.a = 0
		_fade.tween_property(_cards[i],"modulate:a",1.0,0.13).set_delay(i*0.043)


func refresh(rows: Array, latest: int, selected: int, message: String = "") -> void:
	_rows = rows
	_latest = latest
	_choice = false
	_source = 0
	_pending = ""
	_busy = false
	_hover = 0
	_message = message
	confirm_overlay.hide()
	_summary.clear()
	_textures.clear()
	for row in rows:
		var info := SUMMARY.describe(row.data) if row.status in ["valid","recoverable"] else {}
		_summary.append(info)
		_textures.append(ART.picture(info))
	selected_id = clampi(selected if selected else latest,1,3)
	_update()
	if is_visible_in_tree(): action_buttons[selected_id-1].grab_focus()


func _update() -> void:
	var picking := _choice or _source != 0
	var current: String = _rows[selected_id-1].status
	for i in 3:
		var status: String = _rows[i].status
		var source := i+1 == _source
		var action := action_buttons[i]
		if _source:
			action.text = "复制来源" if source else ("复制到此" if status=="empty" else "覆盖至此")
		elif _choice:
			action.text = "开始旅程" if status == "empty" else "覆盖档案"
		else:
			action.text = {"valid":"继续旅程","empty":"开始旅程","recoverable":"恢复备份","corrupt":"新建旅程"}[status]
		var resume := resume_buttons[i]
		resume.visible = _choice and status == "valid"
		resume.disabled = not resume.visible or confirm_overlay.visible or _busy
		action.position.y = 68 if resume.visible else 40
		action.disabled = source or confirm_overlay.visible or _busy
		slot_buttons[i].disabled = action.disabled
		_cards[i].queue_redraw()
	copy_button.disabled = current != "valid"
	restart_button.disabled = current == "empty"
	delete_button.disabled = current == "empty"
	for b in [copy_button,restart_button,delete_button]: b.visible = not picking
	back_button.text = "取消复制" if _source else "返回"
	for button in action_buttons + resume_buttons + [copy_button,delete_button,restart_button,back_button]:
		button.focus_mode = FOCUS_NONE if confirm_overlay.visible or button.disabled or _busy else FOCUS_ALL
		button.get_child(0).queue_redraw()
	_body.queue_redraw()
	_question.queue_redraw()
	confirm_button.get_child(0).queue_redraw()


func _hovered(id: int) -> void:
	if confirm_overlay.visible or _busy or (id != 0 and _source == id): return
	_hover = id
	for card in _cards: card.queue_redraw()
	for button in action_buttons: button.get_child(0).queue_redraw()


func _focus(id: int) -> void:
	if _busy or confirm_overlay.visible or id == _source or selected_id == id: return
	selected_id = id
	_message = ""
	_tone()
	_update()


func _select(id: int) -> void:
	if not _busy and not confirm_overlay.visible and id != _source:
		var button := resume_buttons[id-1] if resume_buttons[id-1].visible else action_buttons[id-1]
		button.grab_focus()
		_focus(id)


func _resume(id: int) -> void:
	if _busy or confirm_overlay.visible or not _choice or _rows[id-1].status != "valid": return
	_select(id)
	_commit("continue")


func _copy() -> void:
	if _busy or confirm_overlay.visible or _source or _rows[selected_id-1].status != "valid": return
	_source = selected_id
	_select(_source%3+1)


func _activate(id: int) -> void:
	if _busy or confirm_overlay.visible or id == _source: return
	_select(id)
	var status: String = _rows[id-1].status
	if _source:
		if status == "empty": _commit("copy")
		else: _ask("copy")
	elif status == "empty": _commit("new")
	elif _choice or status == "corrupt": _ask("restart")
	elif status == "recoverable": _ask("recover")
	else: _commit("continue")


func _ask(action: String) -> void:
	if _busy or confirm_overlay.visible or _rows[selected_id-1].status == "empty": return
	_pending = action
	confirm_overlay.show()
	confirm_button.text = {"delete":"确认删除","restart":"确认覆盖","copy":"确认覆盖","recover":"恢复备份"}[action]
	_update()
	cancel_button.grab_focus()
	BUTTON.reveal(_question)


func _accept() -> void:
	if confirm_overlay.visible and not _pending.is_empty() and not _busy:
		_commit(_pending)


func _commit(action: String) -> void:
	_busy = true
	_pending = ""
	confirm_overlay.hide()
	_tone(true)
	_update()
	if action == "copy": requested.emit(action,_source,selected_id)
	else: requested.emit(action,selected_id,0)


func back() -> void:
	if _busy: return
	if confirm_overlay.visible:
		confirm_overlay.hide()
		_pending = ""
		_update()
		action_buttons[selected_id-1].grab_focus()
	elif _source:
		var id := _source
		_source = 0
		_update()
		_select(id)
	else:
		closed.emit()


func _draw() -> void:
	draw_rect(Rect2(-size,3*size),Color("030a12bf"))


func _label(node: Control, pos: Vector2, text: String, px: int, color: Color, width := -1.0) -> void:
	node.draw_string(_font,pos,text,HORIZONTAL_ALIGNMENT_LEFT,width,px,color)


func _draw_case() -> void:
	var n := _body
	ART.chip(n,Vector2(34,31),AMBER)
	_label(n,Vector2(88,60),"记忆档案",32,CREAM)
	var desc := "选择一段旅程，继续寻找光。"
	if _source: desc = "正在复制档案 %02d，请选择目标位置。"%_source
	elif _choice: desc = "选择档案继续旅程，或新建旅程。覆盖前需要再次确认。"
	elif _message: desc = _message
	_label(n,Vector2(245,57),desc,17,MUTED if not _message else AMBER,652)
	for i in 3:
		n.draw_rect(Rect2(865+i*18,39,10,18),CYAN if _latest==i+1 else SLATE)
	for y in [83,524]:
		n.draw_rect(Rect2(28,y,892,1),SLATE)
		n.draw_rect(Rect2(28,y+1,892,1),Color("050e12"))


func _draw_key(n: Control, b: Button) -> void:
	var lit := not b.disabled and (b.has_focus() or (b.is_hovered() and (b not in action_buttons or _hover == action_buttons.find(b)+1)))
	var danger := b == delete_button or (b == confirm_button and _pending != "recover")
	var accent := RED if danger else AMBER
	var border := accent if lit else (SLATE if not b.disabled else Color("293d42"))
	var rect := Rect2(Vector2.ZERO,n.size)
	var fill := Color("182c32") if not b.disabled else Color("112126")
	if lit: fill = fill.lerp(accent,0.27 if b.button_pressed else 0.13)
	n.draw_style_box(_key_style(fill),rect)
	ART.rim(n,rect.grow(-1),border,2 if lit else 1)
	if lit: n.draw_rect(Rect2(6,14,3,n.size.y-28),accent)


func _key_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(6)
	style.corner_detail = 1
	style.anti_aliasing = false
	return style


func _draw_row(i: int) -> void:
	if _rows.is_empty(): return
	var n := _cards[i]
	var selected := i+1 == selected_id
	var current := _latest == i+1
	var hover := _hover == i+1
	var data: Dictionary = _rows[i].data
	var status: String = _rows[i].status
	var info := _summary[i]
	var danger := status in ["recoverable","corrupt"]
	var edge := AMBER if selected else (Color("ad9d7d") if hover else SLATE)
	if selected or hover:
		n.draw_rect(Rect2(5,4,n.size.x-10,n.size.y-8),Color(AMBER,0.057 if selected else 0.025))
		ART.rim(n,Rect2(Vector2.ONE,n.size-Vector2.ONE*2),edge,2 if selected else 1)
	if selected: n.draw_rect(Rect2(0,43,4,42),AMBER)
	ART.preview(n,Rect2(22,15,176,99),_textures[i],edge)
	var ink := RED if danger else (AMBER if selected else MUTED)
	_label(n,Vector2(224,41),"%02d"%(i+1),24,ink)
	n.draw_rect(Rect2(267,21,1,24),SLATE)
	var chapter: String = info.get("chapter","空白记忆" if status=="empty" else "档案损坏")
	_label(n,Vector2(285,42),chapter,22,CREAM)
	if current and status=="valid":
		var light := CYAN if not (selected and _busy) else Color.WHITE
		n.draw_rect(Rect2(601,26,13,13),Color(light,0.22))
		n.draw_rect(Rect2(604,29,7,7),light)
		_label(n,Vector2(623,39),"最近游玩",15,light)
	var desc: String = info.get("progress_summary","等待新的旅程")
	if status=="corrupt": desc = "无法读取档案或备份。可以删除或新建旅程。"
	elif status=="recoverable": desc = "已找到可恢复的记忆档案。"
	_label(n,Vector2(224,74),desc,18,RED if danger else MUTED)
	n.draw_rect(Rect2(224,86,460,1),Color("344a4c"))
	n.draw_rect(Rect2(703,20,1,89),Color("344a4c"))
	if info:
		var seconds := maxi(0,int(data.play_seconds)) if typeof(data.get("play_seconds")) in [TYPE_FLOAT,TYPE_INT] else 0
		var elapsed := "%02d:%02d:%02d"%[floori(seconds/3600.0),floori(seconds/60.0)%60,seconds%60]
		_label(n,Vector2(224,110),"时长   "+elapsed,15,MUTED)
		_label(n,Vector2(439,110),"保存   "+str(data.get("saved_at","")).replace("T"," ").left(19),15,MUTED)
	else:
		for k in 12: n.draw_rect(Rect2(224+k*9,100,5,7),Color("31494c"))


func _draw_question() -> void:
	if _pending == "": return
	var n := _question
	var titles := {"restart":"重新开始记忆档案 %02d？","delete":"确定删除记忆档案 %02d？",
		"copy":"确定覆盖记忆档案 %02d？","recover":"恢复记忆档案 %02d？"}
	var alert := CYAN if _pending == "recover" else RED
	_label(n,Vector2(32,50),titles[_pending]%selected_id,26,alert)
	ART.preview(n,Rect2(34,78,176,99),_textures[selected_id-1],alert)
	var info := _summary[selected_id-1]
	_label(n,Vector2(237,115),info.get("chapter","档案损坏"),22,CREAM)
	_label(n,Vector2(237,151),info.get("progress_summary","无可读取的旅程进度"),17,MUTED)
	var warnings := {"delete":"此操作将清除该档案的旅程进度。","restart":"此档案的进度将由新旅程覆盖。",
		"copy":"此档案的进度将由记忆档案 %02d 的副本覆盖。"%_source,
		"recover":"将以最近的有效备份恢复此档案。"}
	_label(n,Vector2(32,213),warnings[_pending],18,alert)
