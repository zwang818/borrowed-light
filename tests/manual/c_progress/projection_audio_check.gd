extends SceneTree
## Exercise paused UI events without loading a save or changing user preferences.
const FX := preload("res://scenes/ui/projection_audio.gd")
const ITEMS := preload("res://scenes/gameplay/inventory_items.gd")
const INVENTORY := preload("res://scenes/gameplay/inventory_panel.gd")
const AWARD := preload("res://scenes/gameplay/item_acquisition_panel.gd")
const SUBMIT := preload("res://scenes/gameplay/blueprint_submission_panel.gd")
const PROTOCOL := preload("res://scenes/gameplay/spine_protocol_panel.gd")
const SHEET := preload("res://scenes/gameplay/interaction_sheet.gd")


func _initialize() -> void:
	run.call_deferred()


func has_cue(host: Node, clip: AudioStream) -> bool:
	var voice := host.get_node_or_null("ProjectionAudio") as AudioStreamPlayer
	return voice != null and voice.stream == clip and voice.playing and voice.can_process() \
		and voice.bus == FX.PREFS.UI_BUS and not voice.stream_paused


func run() -> void:
	var bag := INVENTORY.new()
	root.add_child(bag)
	bag.present([ITEMS.LASER_BLUEPRINT, ITEMS.STARTUP_CHIP])
	assert(paused and has_cue(bag, FX.SCAN))
	bag._entries.get_child(0).pressed.emit()
	assert(has_cue(bag, FX.SCAN))
	bag._entries.get_child(1).pressed.emit()
	assert(has_cue(bag, FX.SELECT))
	bag.get_node("ProjectionAudio").stop()
	bag._entries.get_child(1).pressed.emit()
	assert(not bag.get_node("ProjectionAudio").playing)
	bag.dismiss()
	var award := AWARD.new()
	root.add_child(award)
	award.present(ITEMS.LEFT_BRIDGE)
	assert(paused and has_cue(award, FX.RECEIVE))
	award.get_node("ProjectionAudio").stop()
	award.present(ITEMS.LEFT_BRIDGE)
	assert(not award.get_node("ProjectionAudio").playing)
	award.dismiss()
	var submit := SUBMIT.new()
	root.add_child(submit)
	submit.present(ITEMS.RIGHT_BRIDGE)
	submit.dismiss()
	assert(not submit.has_node("ProjectionAudio"))
	submit.present(ITEMS.RIGHT_BRIDGE, false)
	assert(has_cue(submit, FX.REJECT) and submit._confirm.disabled)
	submit.dismiss()
	var protocol := PROTOCOL.new()
	protocol.expected.assign([1, 2])
	protocol.expected_stop = 1
	root.add_child(protocol)
	protocol._send()
	assert(has_cue(protocol, FX.REJECT))
	protocol.get_node("ProjectionAudio").stop()
	protocol.directions.assign(protocol.expected)
	protocol._send()
	assert(has_cue(protocol, FX.REJECT))
	protocol._close()
	var sheet := SHEET.new()
	root.add_child(sheet)
	paused = true
	sheet.present(7, {"summary": "", "input_mode": "terminal_code", "title": "Test", "confirm": "Enter"})
	sheet.show_code_error(6)
	assert(not sheet.has_node("ProjectionAudio"))
	sheet._advance_or_finish()
	assert(has_cue(sheet, FX.REJECT))
	sheet.get_node("ProjectionAudio").stop()
	sheet.show_code_error(7)
	assert(has_cue(sheet, FX.REJECT))
	sheet.dismiss()
	paused = false
	for node in [sheet, submit, award, bag]:
		node.queue_free()
	await process_frame
	# Give the mixer time to retire the voices removed with the panels.
	await create_timer(0.72).timeout
	print("PROJECTION_AUDIO_PASS")
	quit()
