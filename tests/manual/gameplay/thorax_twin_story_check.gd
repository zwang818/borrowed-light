extends SceneTree
## Run headless, or pass an existing capture directory after -- with a renderer.
const ENCOUNTER := preload("res://scenes/npcs/thorax_twin/thorax_left_rescue.gd")
const DIALOGUE := preload("res://scenes/npcs/thorax_twin/twin_dialogue.tscn")
const CLIP := preload("res://scenes/npcs/thorax_twin/twin_sequence.gd")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var view = DIALOGUE.instantiate()
	root.add_child(view)
	var story = view.story
	if view.get_node("%TwinPortrait").flip_h or story.shot.transform.x.x >= 0 or story.panel.scale.x <= 0:
		push_error("Twin portrait, rescue camera or subtitle orientation changed")
		quit(1)
		return
	if CLIP.camera_for("03.04") != Transform2D.IDENTITY or CLIP.camera_for("05.02").x.x >= 0:
		push_error("Twin rear and front views must preserve the missing right arm")
		quit(1)
		return
	var groups := {1: ENCOUNTER.HELP_LINES, 2: ENCOUNTER.CLIMB_LINES,
		3: ENCOUNTER.RESCUE_LINES, 4: ENCOUNTER.DECISION_LINES, 6: ENCOUNTER.FAREWELL_LINES}
	var args := OS.get_cmdline_user_args()
	for chapter in groups:
		for index in groups[chapter].size():
			var entry: Array = groups[chapter][index]
			var id := "%02d.%02d" % [chapter, index + 1]
			view.show_line(entry[0], entry[1])
			view.present_story(chapter, index)
			await process_frame
			await process_frame
			var ok: bool = story.visible and story.label.text == entry[1] and story.speaker.text.ends_with("：")
			ok = ok and story.panel.position.x >= 0 and story.panel.get_rect().end.x < story.next_button.position.x
			if chapter == 2:
				story._process(0.7)
				var clip := ["twin_switch", "twin_lift", "twin_joint", "twin_grip"][index] as String
				ok = ok and story.motion_sound.playing and story.motion_sound.stream.resource_path.ends_with(clip + ".wav")
			if chapter == 6 and index == 0:
				ok = ok and story.sequence.visible and story.sequence.id == "05.03"
				story.sequence._process(4.0)
			if chapter in [2, 6]:
				ok = ok and story.shot.texture != null and not story.sequence.visible
			else:
				ok = ok and story.sequence.id == id and story.sequence.tex != null
				story.sequence._process(1.3)
			if not ok:
				push_error("Invalid story page or subtitle bounds: " + id)
				quit(1)
				return
			if not args.is_empty():
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(args[0].path_join(id + ".png"))
			if story.sequence.visible:
				story.sequence._process(12.0)
				if story.sequence.is_processing() or not story.sequence.visible:
					quit(1)
					return
		view.close_dialogue()
		if view.is_open() or story.motion_sound.playing or story.sequence.tex != null or story.shot.texture != null:
			quit(1)
			return
	var inset := CLIP.new()
	root.add_child(inset)
	inset.finished.connect(inset.stop)
	for id in ["05.01", "05.02"]:
		inset.play(id)
		inset._process(1.6)
		await process_frame
		if inset.tex == null or not inset.visible or view.is_open():
			quit(1)
			return
		inset._process(5.0)
		if inset.visible or inset.is_processing():
			quit(1)
			return
	inset.queue_free()
	view.queue_free()
	await process_frame
	# Let the real-time mixer release the last dialogue clip.
	OS.delay_msec(100)
	await process_frame
	print("THORAX_TWIN_STORY_28_PASS")
	quit()
