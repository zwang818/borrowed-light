extends PanelContainer
## Bottom action strip shared by the Spine and Thorax journey HUDs.

const INPUT := preload("res://scenes/gameplay/input_bindings.gd")
var label := Label.new()


func _init() -> void:
	name = "InteractionHint"
	theme = preload("res://scenes/gameplay/spine_flow_theme.tres")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxEmpty.new()
	add_theme_stylebox_override("panel", style)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	preload("res://scenes/gameplay/projection_hint.gd").new(label, false)
	hide()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	offset_left = -196
	offset_right = 196
	offset_top = -68
	offset_bottom = -34
	grow_horizontal = Control.GROW_DIRECTION_BOTH


func show_action(action: String) -> void:
	label.text = "[%s] %s" % [INPUT.action_label(&"interact"), action]
	show()
