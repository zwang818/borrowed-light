extends PanelContainer
## Top status messages for the Spine and Thorax journey HUDs.

var label := Label.new()

func _init(text := "") -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	theme = preload("res://scenes/gameplay/spine_flow_theme.tres")
	var style := StyleBoxEmpty.new()
	style.set_content_margin_all(12.0)
	style.content_margin_left = 50
	style.content_margin_right = 30
	add_theme_stylebox_override("panel", style)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 18)
	add_child(label)
	preload("res://scenes/gameplay/projection_hint.gd").new(label, true)
	hide()


static func top_stack(hud: CanvasLayer) -> VBoxContainer:
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	center.offset_left = 24.0
	center.offset_right = -24.0
	center.offset_top = 16.0
	center.offset_bottom = 16.0
	var notices := VBoxContainer.new()
	notices.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notices.add_theme_constant_override("separation", 8)
	center.add_child(notices)
	return notices
