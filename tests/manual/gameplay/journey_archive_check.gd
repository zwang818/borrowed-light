extends SceneTree
## Exercises the real title. Each run has its own namespace, including when
## invoked manually. No access to the legacy journey or the default three slots.
const STORE := preload("res://scenes/gameplay/journey_archive.gd")
const SAVE := preload("res://scenes/gameplay/journey_save.gd")
const TITLE := preload("res://scenes/main.tscn")
const FOLDER := "user://test_archive_interface"
var archive := STORE.new(FOLDER,FOLDER+"/legacy.json")
var errors: Array[String] = []
var title
var panel
var output := ""
var film := false
var pointer := Vector2.ZERO
var dot: Control
var pressed := false


func _initialize() -> void:
	call_deferred("run")


static func seed_slot(store, id: int) -> bool:
	var data := {"blueprint_known":true,"pulse_learned":true,"workshop_seen":true,
		"ducts":["duct_arrival"],"explored":[],"achievements":["first_weapon"],
		"slot_id":id,"play_seconds":[1739,4092,8198][id-1]}
	var scene := SAVE.SCENE
	if id >= 2:
		data.first_level_cleared = true
		data.scatter_unlocked = true
		data.spine_flow = {"first_fall":true,"hatch_open":true,"hauler_first_cleared":true,
			"receipt_learned":true,"scatter_blueprint":true,"assembled":true,
			"checkpoint":"return","ammo":5 if id==2 else 3,"room":"spine"}
		scene = SAVE.SPINE
	if id == 2:
		data.snapshot = {"player":{"global_position":[10250,-1852],"health":5},"room":{},"enemies":{}}
	if id == 3:
		scene = SAVE.THORAX
		data.spine_flow.merge({"completed":true,"hauler_second_cleared":true,"hauler_parts_collected":true})
		data.thorax_flow = {"phase":"ready"}
		data.snapshot = {"player":{"global_position":[1067.84,725.68],"health":5},
			"room":{"thorax_twin":{"phase":"COMPLETE","rescue_version":2},"lit_switches":[],
			"right_gantry":{"pads":{"A":"pressure","B":"socket","C":"drop","D":"temp"},
				"turns":{"A":0,"B":2,"C":0,"D":0},"pressure":true,"power":true,"heavy":true,"done":true}},
			"enemies":{}}
	return SAVE.write_save(store.path(id),data,scene)==OK


func check(ok: bool, label: String) -> void:
	if not ok:
		errors.append(label)
		printerr("FAIL ",label)


func wait(n: int) -> void:
	for i in n: await process_frame


func screenshot(label: String) -> void:
	if not output.is_empty():
		await wait(4)
		root.get_texture().get_image().save_png(output.path_join(label+".png"))


func _render() -> void:
	if dot: dot.queue_redraw()
	RenderingServer.force_draw(false)


func _cursor() -> void:
	dot.draw_circle(pointer,7 if pressed else 5,Color("090e10"))
	dot.draw_circle(pointer,5 if pressed else 3,Color("ffc570" if pressed else "fff7e6"))


func move(button: Button) -> void:
	var pos := button.get_global_transform_with_canvas() * (button.size*0.5)
	var origin := pointer
	var n := 13 if film else 1
	for i in n:
		pointer = origin.lerp(pos,smoothstep(0.0,1.0,float(i+1)/n))
		var e := InputEventMouseMotion.new()
		e.position = pointer
		root.push_input(e,true)
		await process_frame


func click(button: Button) -> void:
	await move(button)
	for down in [true,false]:
		pressed = down
		var e := InputEventMouseButton.new()
		e.position = pointer
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		root.push_input(e,true)
		await wait(3 if film else 1)
	await wait(17 if film else 4)


func run() -> void:
	output = OS.get_environment("ARCHIVE_CAPTURES")
	film = "movie" in OS.get_cmdline_user_args()
	if not output.is_empty() or film:
		RenderingServer.viewport_set_update_mode(root.get_viewport_rid(),RenderingServer.VIEWPORT_UPDATE_ALWAYS)
		process_frame.connect(_render)
	if film:
		var layer := CanvasLayer.new()
		layer.layer = 50
		root.add_child(layer)
		dot = Control.new()
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.draw.connect(_cursor)
		layer.add_child(dot)
		pointer = Vector2(355,310)
	check(archive.setup()==OK,"initialize")
	for id in STORE.IDS:
		archive.delete_slot(id)
		check(seed_slot(archive,id),"seed slot")
	check(archive.mark_played(3)==OK,"set actual current slot")
	title = TITLE.instantiate()
	title.archive = archive
	root.add_child(title)
	current_scene = title
	await wait(25)
	await screenshot("title")
	await click(title.archive_button)
	panel = title.archive_panel
	if not is_instance_valid(panel):
		printerr("FAIL opening archive")
		quit(1)
		return
	await wait(24)
	check(panel.selected_id==3 and title.archive_overlay.visible,"latest selected")
	await screenshot("archive")
	await move(panel.slot_buttons[0])
	check(archive.latest()==3,"hover preserves recency")
	await click(panel.slot_buttons[1])
	check(panel.selected_id==2 and archive.latest()==3,"select preserves recency")
	await click(panel.delete_button)
	check(root.gui_get_focus_owner()==panel.cancel_button,"safe delete focus")
	await screenshot("confirm_delete")
	await click(panel.cancel_button)
	check(archive.slots()[1].status=="valid","cancel keeps data")
	await click(panel.copy_button)
	check(panel.action_buttons[1].disabled,"cannot copy to self")
	await click(panel.action_buttons[0])
	check(panel.confirm_overlay.visible and root.gui_get_focus_owner()==panel.cancel_button,"copy overwrite confirmation")
	await screenshot("confirm_copy")
	await click(panel.confirm_button)
	panel.confirm_button.pressed.emit()
	check(archive.slots()[0].data.get("scene")==SAVE.SPINE and archive.latest()==3,"confirmed copy")
	await click(panel.slot_buttons[0])
	await click(panel.delete_button)
	await click(panel.confirm_button)
	check(archive.slots()[0].status=="empty","confirmed delete")
	await screenshot("empty")
	await click(panel.slot_buttons[2])
	await click(panel.copy_button)
	await click(panel.action_buttons[0])
	check(archive.slots()[0].data.get("scene")==SAVE.THORAX,"copy into empty")
	await click(panel.back_button)
	await click(title.start_button)
	check(title.archive_overlay.visible and panel.selected_id==3 and not title._is_starting,"Continue opens slot picker at latest")
	check(panel.action_buttons[1].text=="继续旅程","Older journey is playable")
	await click(panel.back_button)
	await click(title.restart_button)
	await wait(15)
	await screenshot("new_or_resume")
	check(panel.resume_buttons[1].is_visible_in_tree(),"New journey also offers resume")
	await click(panel.slot_buttons[1])
	check(root.gui_get_focus_owner()==panel.resume_buttons[1],"Focus resume before overwrite")
	check(title.archive_overlay.visible and not title._is_starting,"all occupied requires selection")
	await click(panel.action_buttons[1])
	check(panel.confirm_overlay.visible and root.gui_get_focus_owner()==panel.cancel_button,"new overwrite guarded")
	await click(panel.cancel_button)
	await click(panel.back_button)
	if film:
		await wait(20)
		process_frame.disconnect(_render)
		output = ""
	var broken := FileAccess.open(archive.path(1),FileAccess.WRITE)
	broken.store_string("{broken")
	broken.close()
	await click(title.archive_button)
	await wait(15)
	check(archive.slots()[0].status=="recoverable","backup recognized")
	await screenshot("recover")
	await click(panel.action_buttons[0])
	check(panel.confirm_overlay.visible,"recover confirmation")
	await click(panel.confirm_button)
	check(archive.slots()[0].status=="valid" and FileAccess.file_exists(archive.path(1)+".corrupt"),"backup restored")
	for id in STORE.IDS:
		await click(panel.slot_buttons[id-1])
		await click(panel.delete_button)
		await click(panel.confirm_button)
	check(archive.latest()==0 and title.start_button.text=="开始旅程","all empty")
	await screenshot("all_empty")
	print("JOURNEY_ARCHIVE_UI_", "PASS" if errors.is_empty() else errors)
	title.queue_free()
	await process_frame
	quit(0 if errors.is_empty() else 1)
