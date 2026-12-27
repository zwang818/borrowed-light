extends SceneTree

# Optionally pass an existing screenshot directory after -- in windowed mode.
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var level = load("res://scenes/gameplay/abdomen_level.tscn").instantiate()
	root.add_child(level)
	current_scene = level
	while not level.entry_ready:
		await process_frame
	var voice = level.abdomen_voice
	var ids := [level.VOICE_POINT, &"pulse_blueprint", &"pulse_workbench"]
	var shaders := ["call", "blueprint", "bg"]
	var args := OS.get_cmdline_user_args()
	for group in 3:
		if group == 0:
			level._start_abdomen_voice()
		else:
			level._begin_story_dialogue(ids[group])
		var count := 3 if group == 2 else 5
		assert(voice._page_count() == count)
		for page in count:
			await process_frame
			assert(paused and voice.visible and voice.page == page)
			var layers = voice._animation
			var expected: String = "blue" if group == 2 and page == 0 else shaders[group]
			assert(voice._art.material.shader.resource_path.ends_with("/" + expected + ".gdshader"))
			assert(is_instance_valid(layers.puppet) == ((group == 1 and page >= 2) or (group == 2 and page > 0)))
			assert(not voice._subtitle.text.is_empty())
			if not args.is_empty() and DisplayServer.get_name() != "headless":
				voice._process(2.14 if group == 2 else 1.1)
				await RenderingServer.frame_post_draw
				var path := args[0].path_join("%02d-%02d.png" % [group + 1, page + 1])
				var result := root.get_texture().get_image().save_png(path)
				assert(result == OK)
			if page < count - 1:
				voice._advance()
		level._toggle_pause()
		await process_frame
		assert(not paused and not voice.visible and voice._animation.crop == null)
		assert(not level.pulse_learned and not level.blueprint_known)
	for group in 3:
		if group == 0:
			level._begin_story_dialogue(&"workshop_origin")
		elif group == 1:
			var lines: Array[String] = ["终端：已通电。", "终端：请输入四位维护口令。"]
			voice.present(22, lines, level.TERMINAL_INTRO_ART, "输入口令", 11)
		else:
			var lines: Array[String] = ["小一：门开了。"]
			voice.present(23, lines, level.TERMINAL_OPEN_ART, "返回关卡", voice.DOOR_OPEN)
		var count := 3 - group
		for page in count:
			await process_frame
			var id: int = [41, 51, 53][group] + page
			assert(voice._art.material.get_shader_parameter("id") == id)
			assert(is_instance_valid(voice._animation.puppet) == (id in [41, 53]))
			if not args.is_empty() and DisplayServer.get_name() != "headless":
				voice._process(2.18)
				await RenderingServer.frame_post_draw
				var path := args[0].path_join("%d.png" % id)
				var result := root.get_texture().get_image().save_png(path)
				assert(result == OK)
			if page < count - 1:
				voice._advance()
		if group == 0:
			level._toggle_pause()
			await process_frame
			assert(not level.workshop_seen and not paused)
		else:
			voice.dismiss()
	level.queue_free()
	await process_frame
	await create_timer(0.35).timeout
	print("PASS: 19 abdomen shots and cancellation")
	quit()
