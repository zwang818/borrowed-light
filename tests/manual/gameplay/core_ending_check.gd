extends SceneTree
const SAVE = preload("res://scenes/gameplay/journey_save.gd")
const ENTRY = preload("res://scenes/gameplay/core_entry.tscn")
var path := "user://core_check_%s.json" % OS.get_process_id()

func _initialize():
	run.call_deferred()

func frames(count):
	for i in count:
		await process_frame

func retry_room(room):
	room._toggle_pause()
	await frames(4)
	assert(paused)
	var retry: Button
	for button in room.menus._content.get_children():
		if button is Button and button.text == "重试本房间":
			retry = button
	assert(retry != null)
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = retry.get_global_transform_with_canvas() * (retry.size / 2)
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		root.push_input(click, true)
	await frames(2)
	var loader = root.get_node("EntryLoading")
	assert(loader.background.texture == loader.CORE_CARD)
	assert(loader.thorax_copy.get_node("Heading").text == "心的摇篮")
	assert(loader.thorax_copy.get_node("Description").text.contains("见到他了"))
	for tick in 3000:
		if not root.has_node("EntryLoading"):
			break
		OS.delay_msec(2)
		await process_frame
	assert(not root.has_node("EntryLoading"))
	await frames(2)
	room = current_scene
	assert(not paused and room.phase == room.Phase.WALK and not room.cradle.locked)
	assert(room.player.position == room.cradle.START and room.cradle.facing == 4)
	assert(room.cradle.clock < 0.2 and room.cradle.stride == 0 and room.cradle.focus == 0)
	assert(room.index == 0 and room.held == 0 and not room.released and not room.save_error)
	assert(not room.panel.visible and room.caption.text.is_empty() and room.film == null)
	assert(room.get_node("HUD/Panel/Progress").anchor_right == 0)

func run():
	var data := {"blueprint_known":true,"pulse_learned":true,"workshop_seen":true,
		"first_level_cleared":true,"ducts":[],"explored":[],"thorax_flow":{"phase":"open"}}
	var room = ENTRY.instantiate()
	room.transfer_payload = {"path":path,"data":data}
	root.add_child(room)
	current_scene = room
	await frames(5)
	assert(not room.panel.visible)
	assert(room.music.playing and room.music.bus == room.SETTINGS.MUSIC_BUS)
	var track: AudioStreamWAV = room.music.stream
	assert(track.loop_mode == AudioStreamWAV.LOOP_FORWARD and track.loop_begin == 4 * track.mix_rate)
	assert(track.loop_end >= 100 * track.mix_rate - 1)
	var initial_view = room.cradle.stage.transform
	assert(room.finish_flow_transfer(room.transfer_payload))
	Input.action_press("move_up")
	await frames(100)
	Input.action_release("move_up")
	await frames(2)
	Input.action_press("interact")
	await frames(2)
	Input.action_release("interact")
	Input.action_press("dialogue_next")
	await frames(2)
	Input.action_release("dialogue_next")
	assert(room.index == 1 and room.cradle.focus > 0.9)
	assert(room.speech.playing and room.speech.stream == room.VOICES[1])
	await retry_room(room)
	room = current_scene
	assert(room.music.playing)
	assert(room.cradle.stage.transform.is_equal_approx(initial_view))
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
	Input.action_press("interact")
	await frames(2)
	Input.action_release("interact")
	await frames(2)
	assert(room.phase == room.Phase.TALKING)
	Input.action_press("interact")
	await frames(2)
	Input.action_release("interact")
	await frames(2)
	assert(room.TALK.size() == 16 and room.VOICES.size() == room.TALK.size())
	var voice_ids := {"神明":53, "小一":83}
	for i in room.TALK.size():
		assert(room.caption.text == room.TALK[i])
		assert(room.caption.text.begins_with("神明：") or room.caption.text.begins_with("小一："))
		if i == 9:
			assert(room.caption.text == "神明：……")
			assert(not room.speech.playing and room.speech.stream == null)
		else:
			var speaker: String = room.caption.text.get_slice("：", 0)
			var prefix := "deity/a" if speaker == "神明" else "xiaoyi/x"
			var expected := "res://assets/audio/voices/%s%d.wav" % [prefix, voice_ids[speaker]]
			assert(room.speech.playing and room.speech.stream.resource_path == expected)
			voice_ids[speaker] += 1
		Input.action_press("dialogue_next")
		await frames(2)
		Input.action_release("dialogue_next")
		await frames(2)
	assert(room.phase == room.Phase.ARM and not room.speech.playing)
	Input.action_press("interact")
	await frames(25)
	var fading: float = room.music.volume_linear
	assert(fading > 0.0 and fading < db_to_linear(-10.0))
	Input.action_release("interact")
	await frames(4)
	assert(room.held == 0 and not room.completed)
	assert(room.music.playing and room.music.volume_linear > fading)
	Input.action_press("interact")
	await frames(65)
	Input.action_release("interact")
	assert(room.phase == room.Phase.SYNC and not room.music.playing)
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
	# Let the title transition finish before tearing down the scene tree.
	for i in 120:
		if not root.has_node("EntryLoading"):
			break
		await process_frame
	current_scene.queue_free()
	# The audio mixer uses real time even under --fixed-fps.
	for i in 24:
		OS.delay_msec(10)
		await process_frame
	print("CORE_ENDING_PASS")
	quit()
