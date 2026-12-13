extends SceneTree
## Command-line shortcut to the same F1 preset and F2 overlay as the shared F6 room.

const ENTRY := preload("res://tests/manual/b_combat/thorax_mainframe/thorax_mainframe_playtest.tscn")
const STARTS := preload("../graybox/start_points.gd")

var room
var selected := 1


func _initialize() -> void:
	boot.call_deferred()


func boot() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		selected = clampi(args[0].to_int(), 1, 4)
	room = ENTRY.instantiate()
	root.add_child(room)
	current_scene = room
	while not room.entry_ready:
		await process_frame
	room.select_start(selected)
	room.contacts.toggle()


static func start_fixture(host, stage: int) -> void:
	STARTS.prepare(host, stage, false)
