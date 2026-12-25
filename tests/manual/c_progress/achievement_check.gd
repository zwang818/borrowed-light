extends SceneTree

const LEGACY_FILE := "user://achievements.cfg"
var failures: Array[String] = []


func _initialize() -> void:
	root.size = Vector2i(1152, 648)
	call_deferred("run_checks")


func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		printerr("FAIL: " + message)


func run_checks() -> void:
	var legacy_exists := FileAccess.file_exists(LEGACY_FILE)
	var legacy_bytes := FileAccess.get_file_as_bytes(LEGACY_FILE) if legacy_exists else PackedByteArray()
	var font: FontVariation = load("res://scenes/gameplay/gameplay_ui_theme.tres").default_font
	check(not font.base_font.allow_system_fallback, "Product text uses bundled font without system fallback")
	for fallback in font.fallbacks:
		check(not fallback.allow_system_fallback, "Achievement glyphs use the bundled fallback")
	var glyphs: Dictionary = {}
	for source in ["abdomen_level.gd", "game_menus.gd", "achievement_toasts.gd", "interaction_sheet.gd", "interaction_point.gd", "health_hearts.gd", "facility_visual.gd", "duct_visual.gd"]:
		for character in FileAccess.get_file_as_string("res://scenes/gameplay/" + source):
			var codepoint: int = character.unicode_at(0)
			if codepoint >= 32:
				glyphs[codepoint] = true
	for codepoint in glyphs:
		check(font.has_char(codepoint), "Bundled font covers U+%04X" % codepoint)
	var script = load("res://scenes/gameplay/game_menus.gd")
	var menus = script.new()
	root.add_child(menus)
	await process_frame
	await process_frame
	var toasts = root.get_node("AchievementNotifications")
	toasts.display_seconds = 0.04
	check(menus.achievements.is_empty(), "Achievement state starts empty")
	check(menus.unlock_achievement("first_weapon"), "First achievement unlocks")
	check(not paused and toasts._active_id == "first_weapon", "Toast appears without pausing game")
	check(menus.unlock_achievement("first_terminal"), "Second achievement unlocks")
	check(toasts._queue.size() == 1, "Simultaneous achievements queue")
	check(not menus.unlock_achievement("first_weapon"), "Duplicate unlock ignored")
	check(not menus.unlock_achievement("invalid"), "Invalid achievement ignored")
	check(toasts._queue.size() == 1, "Duplicates do not add notifications")
	for control in toasts._host.find_children("*", "Control", true, false):
		check(control.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Toast does not block input")
	await create_timer(0.55, true).timeout
	check(toasts._active_id == "first_terminal", "Queue advances to second achievement")
	await create_timer(0.55, true).timeout
	check(toasts._active_id.is_empty() and not toasts._card.visible, "Notifications dismiss after display")
	menus.toggle_pause()
	menus._show_page(menus.Page.ACHIEVEMENTS)
	await process_frame
	check(paused and menus._manual_list.get_child_count() == script.DEFINITIONS.size(), "Handbook lists locked and unlocked entries")
	check(menus._manual_summary.text == "已完成 2 / %d 项 · 本次旅程" % script.DEFINITIONS.size(), "Summary counts unlocks for the current journey")
	var tabs = menus._content.find_children("*", "Button", true, false)
	var locked_tab = tabs[2]
	var unlocked_tab = tabs[1]
	var first = menus._manual_list.get_child(0)
	var second = menus._manual_list.get_child(1)
	check(menus._selected_id.is_empty(), "Opening the handbook waits for a selection")
	first.pressed.emit()
	second.mouse_entered.emit()
	second.grab_focus()
	check(menus._selected_id == first.name and first.button_pressed, "Hover and focus preserve the selected achievement")
	var scroll = menus._manual_list.get_parent()
	var wheel := InputEventMouseButton.new()
	wheel.position = scroll.get_global_rect().get_center()
	wheel.pressed = true
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	root.push_input(wheel, true)
	check(scroll.scroll_vertical == 24 and menus._selected_id == first.name, "Wheel moves half a row without selecting")
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	root.push_input(wheel, true)
	check(scroll.scroll_vertical == 0, "Wheel scrolls back up")
	second.pressed.emit()
	check(menus._selected_id == "first_terminal" and not first.button_pressed, "Press selects the new achievement")
	for id in script.DEFINITIONS:
		check(script.PROJECTION.MEDAL.MARKS.has(id), "Medal exists for " + id)
	locked_tab.pressed.emit()
	check(menus._manual_list.get_child_count() == script.DEFINITIONS.size() - 2, "Locked filter lists remaining achievements")
	var search = menus._content.find_children("*", "LineEdit", true, false)[0]
	search.text = "出口"
	search.text_changed.emit("出口")
	check(menus._manual_list.get_child_count() == 1, "Search matches completion conditions")
	check(menus._manual_list.find_children("*", "Label", true, false)[0].text.contains("继续前行"), "Search finds correct locked achievement")
	search.text = "第二关"
	search.text_changed.emit(search.text)
	check(menus._manual_list.get_child_count() == 10, "All second-level achievements are searchable together")
	search.text = "第三关"
	search.text_changed.emit(search.text)
	check(menus._manual_list.get_child_count() == 12, "All third-level achievements are searchable together")
	search.text = "硬核"
	search.text_changed.emit(search.text)
	check(menus._manual_list.get_child_count() == 2, "Difficulty tier labels are searchable")
	search.text = "不存在的名称"
	search.text_changed.emit(search.text)
	check(menus._manual_list.get_child(0).text == "没有符合条件的成就", "Search shows empty state")
	search.text = ""
	search.text_changed.emit("")
	unlocked_tab.pressed.emit()
	check(menus._manual_list.get_child_count() == 2, "Unlocked filter lists completed achievements")
	check(menus.unlock_achievement("first_clear"), "Unlock while handbook open")
	check(menus._manual_list.get_child_count() == 3 and menus._manual_summary.text.contains("3 / %d" % script.DEFINITIONS.size()), "Handbook refreshes without resetting filters")
	locked_tab.pressed.emit()
	search.text = "清高"
	search.text_changed.emit(search.text)
	check(menus._manual_list.get_child_count() == 1, "Funny flavor text is searchable")
	menus.set_achievement_progress("web_sweeper", 9, 10)
	var found_progress := false
	for label in menus._manual_list.find_children("*", "Label", true, false):
		if label.text.contains("9 / 10"):
			found_progress = true
	check(found_progress, "Locked achievement displays live room progress")
	menus.close_and_resume()
	menus.queue_free()
	await process_frame
	check(is_instance_valid(toasts) and toasts._active_id == "first_clear", "Toast survives owning scene removal")
	var reloaded = script.new()
	root.add_child(reloaded)
	check(reloaded._completed_count() == 3, "A new menu sees the same in-memory achievements")
	check(not reloaded.unlock_achievement("first_clear"), "Duplicate unlock does not replay on menu recreation")
	check(reloaded.unlock_achievement("first_exit") and toasts._queue.size() == 1, "Reset fixture has a pending toast")
	reloaded.reset_journey_achievements()
	check(reloaded._completed_count() == 0, "New journey resets completed achievements")
	check(toasts._active_id.is_empty() and not toasts._card.visible and toasts._queue.is_empty(), "New journey discards active and queued toasts")
	check(reloaded.unlock_achievement("first_clear") and toasts._active_id == "first_clear", "New journey can unlock the same achievement again")
	var flow = load("res://scenes/gameplay/spine_flow_state.gd")
	var saved_state: Dictionary = flow.sanitize({"hatch_open": true, "calibrated": true, "completed": true})
	flow.restore_achievements(reloaded, saved_state)
	check(reloaded.achievements.has("spine_hatch") and reloaded.achievements.has("spine_scatter_assembled")
		and reloaded.achievements.has("spine_complete") and not reloaded.achievements.has("spine_quiet_transfer"),
		"Old saves restore only confirmed second-level milestones")
	check(toasts._queue.is_empty(), "Restored achievements do not replay notifications")
	var saved_ids: Array = reloaded.saved_achievement_ids()
	reloaded.bind_achievement_journey("achievement_check_reloaded", {"achievements": saved_ids})
	check(reloaded._completed_count() == saved_ids.size(), "A fresh journey scope restores every saved achievement")
	reloaded.reset_journey_achievements()
	reloaded.bind_achievement_journey("achievement_check_legacy", {"first_level_cleared": true, "pulse_learned": true, "workshop_seen": true})
	check(reloaded._completed_count() == 4 and not reloaded.achievements.has("web_sweeper"),
		"Legacy journey restores only achievements proven by the old save")
	reloaded._show_page(reloaded.Page.ACHIEVEMENTS)
	var cover = load("res://scenes/ui/intro_cutscene/entry_loading.gd").new()
	root.add_child(cover)
	check(reloaded.unlock_achievement("spine_complete") and reloaded._manual_progress.value == 5,
		"The completion immediately adds one to the visible handbook while loading")
	await create_timer(0.55, true).timeout
	check(toasts._queue.size() == 1 and not toasts._card.is_visible_in_tree(), "Loading does not consume a queued toast")
	cover.queue_free()
	await create_timer(0.12, true).timeout
	check(toasts._active_id == "spine_complete" and toasts._card.is_visible_in_tree(), "The toast appears when the loading cover leaves")
	var corner: Vector2 = toasts._card.get_global_rect().end
	var bounds := root.get_visible_rect()
	check(bounds.has_point(corner) and corner.x > bounds.get_center().x and corner.y > bounds.get_center().y,
		"The toast is inside the bottom-right corner of the viewport")
	cover = load("res://scenes/ui/intro_cutscene/entry_loading.gd").new()
	root.add_child(cover)
	await create_timer(0.55, true).timeout
	check(toasts._active_id == "spine_complete" and not toasts._card.is_visible_in_tree(), "A new cover pauses a toast already playing")
	cover.queue_free()
	await create_timer(0.55, true).timeout
	check(toasts._active_id.is_empty(), "An interrupted toast finishes after the cover leaves")
	check(FileAccess.file_exists(LEGACY_FILE) == legacy_exists
		and (not legacy_exists or FileAccess.get_file_as_bytes(LEGACY_FILE) == legacy_bytes), "Achievements never write the legacy file")
	reloaded.queue_free()
	print("ACHIEVEMENT CHECKS: ", "PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)
