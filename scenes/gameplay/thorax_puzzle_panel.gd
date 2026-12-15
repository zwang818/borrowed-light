extends CanvasLayer
## Replaceable switching-station puzzle. The rescue owns all world progression.
signal solved

const GOLD := Color("efc37b")
const FLOW := Color("80ecd9")
const BINDINGS := preload("res://scenes/gameplay/input_bindings.gd")
var board := Control.new()
var complete := false


func _ready() -> void:
	layer = 28
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	var shade := ColorRect.new()
	shade.color = Color("050c19ca")
	shade.theme = preload("res://scenes/gameplay/inventory_theme.tres")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := PanelContainer.new()
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color("10212e")
	plate.border_color = Color("bc915c")
	plate.set_border_width_all(2)
	plate.set_corner_radius_all(7)
	plate.set_content_margin_all(18)
	frame.add_theme_stylebox_override("panel", plate)
	center.add_child(frame)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	frame.add_child(layout)
	_build(layout)
	var back := Button.new()
	back.text = "返回"
	back.pressed.connect(dismiss)
	layout.add_child(back)


func _caption(parent: Control, text: String, size: int, tint: Color) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	parent.add_child(label)


func _build(_layout: VBoxContainer) -> void:
	pass


func reset() -> void:
	complete = false
	dismiss()


func dismiss() -> void:
	if not visible or complete:
		return
	hide()
	get_tree().paused = false


func _finish() -> void:
	complete = true
	await get_tree().create_timer(0.42).timeout
	if not visible or not complete:
		return
	hide()
	get_tree().paused = false
	solved.emit()
