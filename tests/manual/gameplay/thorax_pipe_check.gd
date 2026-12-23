extends "res://tests/manual/gameplay/thorax_salvage_check.gd"


func has_line(text: String, clip: String) -> bool:
	var line = current_scene._transmission
	var speech: AudioStreamPlayer = current_scene._monologue_voice
	return (line.is_visible_in_tree() and line._name == "小一" and line._message == text
		and not current_scene.status.label.visible and speech.playing
		and speech.stream.resource_path.ends_with("/" + clip + ".wav"))


func talk() -> void:
	for i in current_scene.left_rescue._lines().size():
		if not current_scene.left_rescue.is_dialogue_open():
			break
		await press(&"dialogue_next")


func use_at(point: Vector2, offset := 15.0) -> void:
	current_scene.player.global_position = point + Vector2.DOWN * offset
	await physics_frame
	if current_scene.player.is_paralyzed():
		await PANEL_INPUTS.wait_until(self, func(): return not current_scene.player.is_paralyzed(), 30)
	await press(&"interact")
	if current_scene.calibrator.is_open():
		await PANEL_INPUTS.close_breaker(self, current_scene.calibrator)


func reached(step: int, ticks := 300) -> bool:
	for i in ticks:
		if current_scene.left_rescue.phase == step:
			return true
		await physics_frame
	var rescue = current_scene.left_rescue
	return expect(false, "Expected %d got %s at %s" % [step, [rescue.phase, rescue.snapshot()], rescue.twin.global_position])


func check_round_trip() -> bool:
	if not seed_legacy_save():
		return false
	var data := SAVE.read_save(save_path)
	data.snapshot.room = {"thorax_twin": {"phase": "INSPECT"}}
	if SAVE.write_save(save_path, data, SAVE.THORAX) != OK or not await resume_from_title(SAVE.THORAX):
		return false
	var chest = current_scene
	var rescue = chest.left_rescue
	var phase = rescue.Phase
	await use_at(chest.map.get_node("Markers/CoreMaintenanceConsole").global_position)
	if not expect(not chest.item_submission.visible and not rescue.twin.visible, "No empty submission"):
		return false
	await use_at(chest.door_check.global_position)
	if not expect(rescue.is_dialogue_open(), "Gate dialogue"):
		return false
	await talk()
	if not await reached(phase.UNCOVER):
		return false
	await physics_frame
	for id in ["LeftNearSwitch", "LeftFarSwitch", "TwinReleaseLever"]:
		var marker = chest.map.get_node("Markers/" + id)
		if not expect(chest.breaker_points[marker].visible and rescue.interaction_cue.visible, "Hatch and " + id):
			return false
	if "breakers_only" in OS.get_cmdline_user_args():
		for id in ["LeftNearSwitch", "LeftFarSwitch"]:
			var marker = chest.map.get_node("Markers/" + id)
			# Approach the handles from the deck as in the four-circuit test.
			await use_at(marker.global_position, 44.0)
			if not expect(chest.lighting.is_switch_on(marker.object_id) and not chest.player.is_dead
					and rescue.phase == phase.UNCOVER, "Early " + id):
				return false
			if id == "LeftNearSwitch":
				if not expect(not chest._left_retreat_seen and not has_line("嘿嘿，果然怕光！", "x80"), "Switch alone must not trigger the line"):
					return false
				var cleaner = chest.night_encounter.cleaner
				if not expect(await PANEL_INPUTS.wait_until(self, func(): return cleaner.get_encounter_state() == cleaner.RETREAT, 300)
						and has_line("嘿嘿，果然怕光！", "x80"), "First actual left retreat triggers the line"):
					return false
			elif not expect(chest.status.label.visible and not chest._transmission.visible, "Later breaker"):
				return false
		return true
	var breaker = chest.map.get_node("Markers/TwinReleaseLever")
	if not expect(breaker.position == Vector2(710, 1450) and rescue._supply_cable.points[-1].distance_to(rescue._rest_point.position) < 19, "Cable ends at hatch"):
		return false
	await use_at(rescue.get_objective_position())
	if not await reached(phase.INSPECT) or not expect(has_line("咦？下面好像有什么声音……", "x81") and not rescue.twin.visible and not rescue.is_dialogue_open()
			and rescue._vent.position.x < rescue._closed_position.x and rescue._vent.position.y == rescue._closed_position.y, "Slide only"):
		return false
	await press(&"interact")
	if not expect(rescue.is_dialogue_open() and rescue._dialogue.story.sequence.id == "01.01" and not rescue.twin.visible, "Distress below deck"):
		return false
	await talk()
	if not await reached(phase.CALIBRATE) or not await save_and_continue(SAVE.THORAX):
		return false
	chest = current_scene
	rescue = chest.left_rescue
	if not expect(not rescue.twin.visible and rescue.phase == phase.CALIBRATE, "Resume calibration"):
		return false
	await use_at(rescue.get_objective_position())
	if not expect(paused and rescue.puzzle.visible, "Open station"):
		return false
	await press(&"pause")
	if not expect(not paused, "Cancel"):
		return false
	await press(&"interact")
	if not await PANEL_INPUTS.solve_station(self, rescue.puzzle):
		return false
	if not await reached(phase.CLIMB, 300) or not expect(rescue._live_cable.points[-1].is_equal_approx(rescue._supply_cable.points[-1])
			and not rescue.is_dialogue_open() and chest.player.controls_enabled and not rescue.twin.visible
			and has_line("亮起来了！快回去接她吧！", "x82"), "Wait at powered shaft"):
		return false
	await press(&"interact")
	if rescue.is_dialogue_open() or not await save_and_continue(SAVE.THORAX):
		return false
	chest = current_scene
	rescue = chest.left_rescue
	if not expect(rescue.phase == phase.CLIMB and not rescue.is_dialogue_open() and not rescue.twin.visible, "Resume before assist"):
		return false
	await use_at(rescue._rest_point.global_position + Vector2.DOWN * 25)
	if not expect(rescue.is_dialogue_open() and rescue._dialogue.story.is_visible_in_tree()
			and not rescue.twin.visible, "Start lift at shaft"):
		return false
	await talk()
	if not expect(rescue.phase == phase.TALK_READY and rescue.twin.visible and rescue.is_interaction_available(), "Arrive beside player"):
		return false
	await press(&"interact")
	if not expect(rescue.phase == phase.TALK and rescue._dialogue.story.sequence.id == "03.01", "Speak without walking back"):
		return false
	await talk()
	if not await reached(phase.SYNC, 400):
		return false
	if "rescue_only" in OS.get_cmdline_user_args():
		breaker = chest.map.get_node("Markers/TwinReleaseLever")
		if not expect(not breaker.get_node("Breaker/PowerWindow").visible, "Rescue leaves breaker off"):
			return false
		rescue.restore_snapshot({"phase": "ESCORT"})
		await use_at(breaker.global_position)
		return expect(chest.lighting.is_switch_on(breaker.object_id) and breaker.get_node("Breaker/PowerWindow").visible
			and chest.lighting.can_pull_switch("p3_left_near_switch"), "Backup leaves the near handle ready")
	if not await save_and_continue(SAVE.THORAX):
		return false
	chest = current_scene
	rescue = chest.left_rescue
	await use_at(rescue.get_objective_position())
	var panel = rescue.sync_puzzle
	if not expect(paused and panel.visible, "Open sync"):
		return false
	await press(&"interact")
	if not expect(panel.stage == 0, "Miss"):
		return false
	await press(&"pause")
	await press(&"interact")
	await capture_frame()
	if not await PANEL_INPUTS.solve_cores(self, panel):
		return false
	if not await reached(phase.DECISION):
		return false
	if not expect(rescue._dialogue.story.sequence.id == "04.01", "Cabinet story after sync"):
		return false
	await talk()
	if not await reached(phase.ESCORT):
		return false
	if not expect(rescue.escort_inset.id == "05.01" and not rescue.is_dialogue_open(), "Non-blocking escort start"):
		return false
	for id in ["LeftNearSwitch", "LeftFarSwitch"]:
		var marker = chest.map.get_node("Markers/" + id)
		await use_at(marker.global_position)
		if not expect(chest.lighting.is_switch_on(marker.object_id), id):
			return false
	for tick in 1200:
		if rescue.phase != phase.ESCORT:
			break
		chest.player.global_position = rescue.twin.global_position + Vector2.DOWN * 25
		await physics_frame
	if not await reached(phase.MEET_AT_CHAMBER):
		return false
	if not expect(rescue.escort_inset.id == "05.03", "Arrival at chamber"):
		return false
	await use_at(rescue.get_objective_position())
	await talk()
	if not await reached(phase.SEAL):
		return false
	await use_at(rescue.get_objective_position())
	if not await reached(phase.TAKE_BRIDGE, 400):
		return false
	await use_at(rescue.get_objective_position())
	await talk()
	return expect(rescue.has_left_bridge and chest.item_acquisition.visible, "Award")
