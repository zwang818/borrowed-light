extends Node2D
## Safe landing beyond the inner gate. No synchronization or ending is committed here.
const SAVE := preload("res://scenes/gameplay/journey_save.gd")
const FLOW := preload("res://scenes/gameplay/thorax_salvage.gd")
const SPAWN := Vector2(0, 156)
const MIN_FOOT := Vector2(-126, -72)
const MAX_FOOT := Vector2(126, 208)
var transfer_payload: Dictionary
var menus := preload("res://scenes/gameplay/game_menus.gd").new()
var initialized := false
@onready var player = $Player


func _ready() -> void:
	if transfer_payload.is_empty() and get_tree().has_meta("journey_session"):
		transfer_payload = get_tree().get_meta("journey_session")
		get_tree().remove_meta("journey_session")
	var data: Dictionary = transfer_payload.get("data", {})
	menus.recovery_player = player
	menus.bind_achievement_journey(transfer_payload.get("path", ""), data)
	add_child(menus)
	menus.restart_level_requested.connect(_restart)
	menus.title_requested.connect(_home)
	var pause := preload("res://scenes/gameplay/pause_input.gd").new()
	pause.target = self
	pause.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(pause)
	var visual := preload("res://scenes/weapons/thermal_module/thermal_actor_visual.gd").new()
	visual.name = "XiaoyiCombatVisual"
	visual.display_height = 60
	player.facing.get_node("Body").hide()
	player.facing.get_node("DirectionIndicator").hide()
	player.facing.add_child(visual)
	while not visual.preparation_complete:
		await get_tree().process_frame
	player.restore_player(SPAWN, player.max_health, [])
	if data.get("scene") == SAVE.CORE:
		player.global_position = SAVE.SNAPSHOT.vector(data.snapshot.player.global_position, SPAWN).clamp(MIN_FOOT, MAX_FOOT)
	var close := preload("res://scenes/gameplay/journey_window_close.gd").new()
	close.save_before_exit = _save
	add_child(close)
	process_physics_priority = 10
	initialized = true


func is_entry_ready() -> bool:
	return initialized


func finish_flow_transfer(payload: Dictionary) -> bool:
	return FLOW.phase(payload.data) == FLOW.OPEN and _save()


func _physics_process(_delta: float) -> void:
	player.global_position = player.global_position.clamp(MIN_FOOT, MAX_FOOT)


func _restart() -> void:
	menus.close_and_resume()
	player.global_position = SPAWN


func _toggle_pause() -> void:
	menus.toggle_pause()


func _save() -> bool:
	var path: String = transfer_payload.get("path", "")
	if path.is_empty():
		return true
	var data: Dictionary = transfer_payload.data.duplicate(true)
	data.snapshot = {"player": {"global_position": SAVE.SNAPSHOT.pack_vector(player.global_position),
		"health": player.health}, "room": {}, "enemies": {}}
	data.achievements = menus.saved_achievement_ids()
	if SAVE.write_save(path, data, SAVE.CORE) != OK:
		$HUD/Title.text = "存档失败，请检查磁盘空间或文件权限。"
		return false
	return true


func _home() -> void:
	if _save():
		preload("res://scenes/ui/intro_cutscene/entry_loading.gd").return_home(get_tree())


func _draw() -> void:
	draw_rect(Rect2(-2500,-1600,5000,3200), Color("090f1c"))
	var port := Vector2(0,-152)
	for radius in [430, 362, 306, 284, 227, 204, 160]:
		draw_arc(port, radius, 0, TAU, 128, Color("19293a"), 5)
	for i in 24:
		var axis := Vector2.RIGHT.rotated(i * TAU / 24)
		draw_line(port + axis * 106, port + axis * 203, Color("233343"), 12)
		draw_line(port + axis * 163, port + axis * 173, Color("dca760"), 3)
	draw_rect(Rect2(-150,-120,300,356), Color("233544"))
	for y in range(-88,230,32):
		draw_line(Vector2(-133,y), Vector2(133,y), Color("192937"), 2)
	for side in [-1,1]:
		draw_line(Vector2(141*side,-106), Vector2(141*side,229), Color("ebb975"), 3)
		for y in range(-67,220,48):
			draw_rect(Rect2(122*side-3,y,6,18), Color("708f9c"))
	draw_circle(port, 108, Color("111c2b"))
	for radius in [99,82,46,32]:
		draw_arc(port,radius,0,TAU,96,Color("e6b56e"),3)
	draw_circle(port,21,Color("ffebbc"))
