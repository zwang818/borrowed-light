extends SceneTree
const SAVE = preload("res://scenes/gameplay/journey_save.gd")
const ENTRY = preload("res://scenes/gameplay/core_entry.tscn")
var path := "user://core_check_%s.json" % OS.get_process_id()

func _initialize():
	run.call_deferred()

func frames(count):
	for i in count:
		await process_frame

func run():
	var data := {"blueprint_known":true,"pulse_learned":true,"workshop_seen":true,
		"first_level_cleared":true,"ducts":[],"explored":[],"thorax_flow":{"phase":"open"}}
	var room = ENTRY.instantiate()
	room.transfer_payload = {"path":path,"data":data}
	root.add_child(room)
	current_scene = room
	await frames(5)
	assert(room.finish_flow_transfer(room.transfer_payload))
	Input.action_press("move_up")
	await frames(100)
	Input.action_release("move_up")
	await frames(2)
	print("FEET ",room.player.position)
	assert(room._save())
	var snapshot = SAVE.read_save(path)
	assert(not snapshot.snapshot.room.synchronized)
	room.queue_free()
	await frames(2)
	room = ENTRY.instantiate()
	room.transfer_payload = {"path":path,"data":snapshot}
	root.add_child(room)
	current_scene = room
	await frames(5)
	assert(room.player.position.y < 550)
	for i in room.TALK.size()+1:
		Input.action_press("interact")
		await frames(2)
		Input.action_release("interact")
		await frames(2)
	assert(room.phase == room.Phase.ARM)
	Input.action_press("interact")
	await frames(25)
	Input.action_release("interact")
	await frames(4)
	assert(room.held == 0 and not room.completed)
	Input.action_press("interact")
	await frames(65)
	Input.action_release("interact")
	assert(room.phase == room.Phase.SYNC)
	await frames(50)
	assert(room.film.video.is_playing())
	var position: float = room.film.video.stream_position
	paused = true
	await frames(12)
	assert(absf(room.film.video.stream_position - position) < 0.05)
	paused = false
	await frames(1930)
	assert(not SAVE.read_save(path).snapshot.room.synchronized)
	await frames(180)
	assert(room.phase == room.Phase.SKY)
	assert(SAVE.read_save(path).snapshot.room.synchronized)
	await frames(1750)
	for i in 900:
		if current_scene and current_scene.scene_file_path == "res://scenes/main.tscn":
			break
		OS.delay_msec(8)
		await process_frame
	print("ENDING ",current_scene.scene_file_path)
	assert(current_scene.scene_file_path == "res://scenes/main.tscn")
	SAVE.erase(path)
	print("CORE_ENDING_PASS")
	quit()
