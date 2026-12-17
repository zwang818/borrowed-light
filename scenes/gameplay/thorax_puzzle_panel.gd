extends CanvasLayer
## A relay commits one durable milestone. The rescue only takes over once the
## closing animation has finished and this panel has released its own pause.
signal committed
signal solved
signal closed(success: bool)

const DESIGN := Vector2(640, 360)
const BINDINGS := preload("res://scenes/gameplay/input_bindings.gd")
var complete := false
var board := Node2D.new()
var shade := ColorRect.new()
var _time_control := preload("res://scenes/gameplay/interaction_time_controller.gd").new()


func _ready() -> void:
	layer = 28
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	add_child(_time_control)
	shade.name = "Shade"
	shade.color = Color("03091063")
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.name = "Artwork"
	board.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(board)
	get_viewport().size_changed.connect(_fit_mechanism)
	_fit_mechanism()


func _fit_mechanism() -> void:
	var size := get_viewport().get_visible_rect().size
	var ratio := minf(size.x / DESIGN.x, size.y / DESIGN.y)
	board.scale = Vector2.ONE * ratio
	board.position = ((size - DESIGN * ratio) * 0.5).round()


func _open() -> bool:
	if visible or complete or not _time_control.begin_pause(self):
		return false
	_fit_mechanism()
	show()
	board.queue_redraw()
	return true


func _commit() -> void:
	if visible and not complete:
		complete = true
		committed.emit()


func _finish() -> void:
	if not visible or not complete:
		return
	_close(true)
	solved.emit()


func dismiss() -> void:
	if visible and not complete:
		_close(false)


func reset() -> void:
	complete = false
	if visible:
		_close(false)


func _close(success: bool) -> void:
	hide()
	_time_control.release()
	closed.emit(success)
