extends CanvasLayer
## Play a full-screen cutscene before handing off to the destination loader.
signal cancelled
const ENTRY_LOADING := preload("res://scenes/ui/intro_cutscene/entry_loading.gd")
var destination_path := "res://scenes/gameplay/spine_level.tscn"
var destination_loader: CanvasLayer
var video_path := "res://assets/video/abdomen_to_spine.ogv"
var video: VideoStreamPlayer
var handing_off := false
var previous_pause := false

func _exit_tree() -> void:
	if not handing_off and is_instance_valid(destination_loader):
		destination_loader.free()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(&"achievement_toast_cover")
	layer = 190
	previous_pause = get_tree().paused
	get_tree().paused = true
	var cover := ColorRect.new()
	cover.color = Color.BLACK
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(cover)
	video = VideoStreamPlayer.new()
	video.expand = true
	video.stream = load(video_path) as VideoStream
	if video.stream == null:
		video.free()
		_finish.call_deferred()
		return
	cover.add_child(video)
	get_viewport().size_changed.connect(_fit_video)
	_fit_video()
	video.finished.connect(_finish)
	video.play()

func _fit_video() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var film := Vector2(2172, 724)
	video.size = film * minf(viewport_size.x / film.x, viewport_size.y / film.y)
	video.position = (viewport_size-video.size)/2.0

func _input(_event: InputEvent) -> void:
	if not handing_off:
		get_viewport().set_input_as_handled()

func _finish() -> void:
	if handing_off: return
	handing_off = true
	get_tree().paused = previous_pause
	if is_instance_valid(video):
		video.stop()
	var loading := destination_loader if destination_loader != null else ENTRY_LOADING.new()
	loading.name = "EntryLoading"
	loading.cancelled.connect(func(): cancelled.emit())
	loading.tree_exited.connect(queue_free, CONNECT_ONE_SHOT)
	get_tree().root.add_child(loading)
	loading.begin(destination_path)
