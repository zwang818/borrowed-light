extends CanvasLayer
## Play a full-screen cutscene before handing off to the destination loader.
signal cancelled
const ENTRY_LOADING := preload("res://scenes/ui/intro_cutscene/entry_loading.gd")
var destination_path := "res://scenes/gameplay/spine_level.tscn"
var destination_loader: CanvasLayer
var cinematic_scene: PackedScene
var cinematic: Control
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
	if cinematic_scene != null:
		cinematic = cinematic_scene.instantiate()
		cinematic.finished.connect(_finish, CONNECT_ONE_SHOT)
		cover.add_child(cinematic)
		return
	video = VideoStreamPlayer.new()
	video.expand = true
	video.stream = load("res://assets/video/abdomen_to_spine.ogv")
	cover.add_child(video)
	get_viewport().size_changed.connect(_fit_video)
	_fit_video()
	video.finished.connect(_finish)
	video.play()

func _fit_video() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var scale_factor := minf(viewport_size.x/1152.0,viewport_size.y/648.0)
	video.size = Vector2(1152,648)*scale_factor
	video.position = (viewport_size-video.size)/2.0

func _input(_event: InputEvent) -> void:
	if not handing_off:
		get_viewport().set_input_as_handled()

func _finish() -> void:
	if handing_off: return
	handing_off = true
	get_tree().paused = previous_pause
	if is_instance_valid(cinematic):
		cinematic.queue_free()
	var loading := destination_loader if destination_loader != null else ENTRY_LOADING.new()
	loading.name = "EntryLoading"
	loading.cancelled.connect(func(): cancelled.emit())
	loading.tree_exited.connect(queue_free, CONNECT_ONE_SHOT)
	get_tree().root.add_child(loading)
	loading.begin(destination_path)
