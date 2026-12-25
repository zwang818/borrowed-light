extends "res://scenes/gameplay/spine_level.gd"
## Interactive v5 flow on A's source map and B's real player/weapons/enemies.
const FLOW := preload("res://scenes/gameplay/spine_flow_state.gd")
const INPUT := preload("res://scenes/gameplay/input_bindings.gd")
const HUD_NOTICE := preload("res://scenes/gameplay/spine_hud_notice.gd")
const OBJECTIVE_HUD := preload("res://scenes/gameplay/journey_objective_hud.gd")
const AMMO_DISPLAY := preload("res://scenes/gameplay/scatter_ammo_display.gd")
const CHECKPOINT_BEACON := preload("res://scenes/gameplay/checkpoint_beacon.gd")
const HAULER_FIRST := preload("res://scenes/gameplay/spine_hauler_first.gd")
const HAULER_SECOND := preload("res://tests/manual/b_combat/spine_hauler/second_playtest.gd")
const HAULER_SECOND_SCENE := preload("res://tests/manual/b_combat/spine_hauler/spine_hauler_second_encounter.tscn")
const MUSIC := preload("res://scenes/gameplay/spine_music.gd")
const FOOTSTEPS := preload("res://scenes/gameplay/abdomen_footsteps.gd")
const SLIDER := preload("res://scenes/gameplay/spine_slider/slider_fixture.gd")
const CHECKPOINT_MARKERS := {
	FLOW.SPAWN_CHECKPOINT: &"SpawnApproach",
	FLOW.SERVICE_CHECKPOINT: &"ServiceExit",
	FLOW.PATROL_CHECKPOINT: &"PatrolApproach",
	FLOW.BLUEPRINT_CHECKPOINT: &"BlueprintApproach",
}
const INTERACTION_POINT := preload("res://scenes/gameplay/interaction_point.gd")
const INVENTORY_PANEL := preload("res://scenes/gameplay/inventory_panel.gd")
const ITEM_ACQUISITION := preload("res://scenes/gameplay/item_acquisition_panel.gd")
const ITEMS := preload("res://scenes/gameplay/inventory_items.gd")
const INTERACTION_RANGE := 44.5

const TRANSMISSION := preload("res://scenes/gameplay/thorax_transmission.gd")
const REFILL_HINT := "小一，附近有一处脊液补能装置，去试试吧。"
const EMPTY_HINT := "别着急，右臂的能量耗尽了，左臂还能用。"
const BLUEPRINT_GUIDE := "原来我的右臂也能装上武器呀！"
const SCATTER_GATE_HINT := "等等，先回制造台把右臂装好，前面会用到它。"
const SCATTER_GATE_HINT_SECONDS := 4.0
const ILLUSTRATED_DIALOGUE := preload("res://scenes/gameplay/abdomen_voice.gd")
const RECORD_ALERT_ART := preload("res://assets/backgrounds/spine_dialogue/record-alert.webp")
const RECORD_REACTION_ART := preload("res://assets/backgrounds/spine_dialogue/record-reaction.webp")
const SCATTER_RETURN_ART := preload("res://assets/backgrounds/spine_dialogue/scatter-return.webp")
const RECORD_ART := preload("res://assets/backgrounds/spine_dialogue/record.webp")
const SCATTER_ART := preload("res://assets/backgrounds/spine_dialogue/scatter.webp")
const RECORD_TICK := preload("res://assets/audio/mechanicals/08_duct_latch.wav")
const SCATTER_SEAT := preload("res://assets/audio/mechanicals/01_connector_seat.wav")
const REFILL_PORT_ART := preload("res://assets/backgrounds/spine_dialogue/refill-port.webp")
const REFILL_FLUID_ART := preload("res://assets/backgrounds/spine_dialogue/refill-fluid.webp")
const REFILL_ARM_ART := preload("res://assets/backgrounds/spine_dialogue/refill-arm.webp")
const EXIT_PORT_ART := preload("res://assets/backgrounds/spine_dialogue/exit-port.webp")
const EXIT_LOCK_ART := preload("res://assets/backgrounds/spine_dialogue/exit-lock.webp")
const EXIT_PASSAGE_ART := preload("res://assets/backgrounds/spine_dialogue/exit-passage.webp")
const FLUID_CUE := preload("res://assets/audio/mechanicals/04_compressor_spinup.wav")
const GATE_CUE := preload("res://assets/audio/mechanicals/03_bulkhead_unlock.wav")
const TERMINAL_CUE := preload("res://assets/audio/mechanicals/06_terminal_power.wav")
const SERVICE_HATCH_ART := preload("res://assets/backgrounds/spine_dialogue/service-hatch.webp")
const FRONT_READER_ART := preload("res://assets/backgrounds/spine_dialogue/front-reader.webp")
const REAR_READER_ART := preload("res://assets/backgrounds/spine_dialogue/rear-reader.webp")
const RETURN_SHAFT_ART := preload("res://assets/backgrounds/spine_dialogue/return-shaft.webp")
const DUCT_SLIDE := preload("res://assets/audio/mechanicals/07_duct_slide.wav")

const SIDE_PIPE_ART := preload("res://assets/backgrounds/spine_dialogue/side-01.webp")
const SIDE_SEAM_ART := preload("res://assets/backgrounds/spine_dialogue/side-02.webp")
const SIDE_OPEN_ART := preload("res://assets/backgrounds/spine_dialogue/side-03.webp")
const INTERACTION_ANCHORS := ["MaintenanceHatch", "MaintenanceRecord",
	"ProtocolGateReader", "ProtocolTransferReceiver", "ScatterEvolution", "ReturnDuct",
	"SpinalFluidTapUse", "ExitTerminal"]
const CIRCUIT := "ProtocolTerminalUse"
const SLIDER_INSTRUCTIONS := "记住那只清扫者的巡逻路线和停下的位置。"
const SOLID_INTERACTION_FIXTURES := {
	"MaintenanceRecord": "Fittings/OptionalRecord",
	"ProtocolGateReader": "ProtocolFittings/ProtocolGateReader",
	"ProtocolTransferReceiver": "ProtocolFittings/ProtocolTransferReceiver",
	"ScatterEvolution": "Fittings/ScatterEvolution",
	"SpinalFluidTapUse": "SpinalFluidStation/SpinalFluidTap",
	"ExitTerminal": "Fittings/ExitTerminal",
}
const FIXTURE_INTERACTION_CLEARANCE := 14.0
const F := Vector2(0.9063078,-0.4226183)
const GUARD_PATROL_DISTANCE := 72.0
const GUARD_PATROL_TRAVEL := 1.5
const GUARD_PATROL_PAUSE := 0.25
const GUARD_PATROL_HALF_CYCLE := GUARD_PATROL_TRAVEL + GUARD_PATROL_PAUSE
const GUARD_PATROL_CYCLE := 2.0 * GUARD_PATROL_HALF_CYCLE
const GUARD_FORMATION_VERSION := 3
const SHIFTED_CLEANER_LAYOUT := 2
const SHIFTED_CLEANERS := [&"p2_cleaner_03", &"p2_cleaner_04", &"p2_cleaner_05"]
@export var isolate_progress := false
@export_enum("入口", "检修观察位", "图纸返程平台") var playtest_start := 0
var transfer_payload: Dictionary = {}
var state := FLOW.fresh()
var story_ready := false
var busy := false
var sheet
var inventory_panel: INVENTORY_PANEL
var item_acquisition: ITEM_ACQUISITION
var dialog_action: Callable
var dialog_token := 0
var dialog_required := false
var defense
var signals
var illustrated_dialogue: ILLUSTRATED_DIALOGUE
var checkpoint_beacons: Dictionary[String, CHECKPOINT_BEACON] = {}
var _footsteps: FOOTSTEPS
const RADIO := preload("res://scenes/gameplay/spine_deity_radio.gd")
var deity_radio := RADIO.new()
var story_speech := AudioStreamPlayer.new()
var pending_speech: Array[Dictionary] = []
var last_live_voice: AudioStream
const DECK_VOICES := [
	preload("res://assets/audio/voices/deity/a74.wav"),
	preload("res://assets/audio/voices/deity/a75.wav"),
	preload("res://assets/audio/voices/deity/a76.wav"),
]
var deck_ends: Array[float] = []
var hauler_first: HAULER_FIRST
var hauler_second: HAULER_SECOND
var hauler_second_roster: Array[Node2D] = []
var hauler_second_retried := false
var hauler_second_combat_damaged := false
var _hauler_second_in_combat := false
var _hauler_second_last_health := 0
var resume_hauler_second_combat := false
var slider_fixture: SLIDER
var slider_camera_weight := 0.0
var demo_cleaner
var patrol_guards: Array[CharacterBody2D] = []
var guard_patrol_time := 0.0
var guard_alerted := false
var authorized_gate
var exit_gate
var baseline_exit := false
var record_cued := false
var patrol_intro_seen := false
var objective_hud: OBJECTIVE_HUD
var patrol_reminder_pending := false
var patrol_intro: Tween
var patrol_camera_weight := 0.0
var patrol_camera_bounds: Rect2
var patrol_notice := TRANSMISSION.new()
var patrol_guide := TRANSMISSION.new()
var transmission := TRANSMISSION.new()
var transmission_left := 0.0
const DECK_GUIDE := [
	"小一，小心些……前面的甲板上布满了哨塔。",
	"你刚装好的散弹装置，正好能派上用场。",
	"弹药用完了也别担心，阀体后面还有临时补给装置。",
]
var deck_guide_elapsed := -1.0
var sprint_hint_pending := false
var sprint_hint_delay := -1.0
var boss_intro := Label.new()
var slider_hint_seen := false
var empty_hint_seen := false
var at_scatter_gate := false
var patrol_guide_tween: Tween
var hatch_preview: Tween
var hatch_camera_weight := 0.0
var refill_time := -1.0
var complete_panel: CanvasLayer
var status_notice: PanelContainer
var status_label: Label
var status_message := ""
var status_message_left := 0.0
var pressure_panel: AMMO_DISPLAY
var interaction_points: Dictionary[String, INTERACTION_POINT] = {}
var interaction_panel := preload("res://scenes/gameplay/interaction_hint.gd").new()
var interaction_label: Label
var death_pending := false
var protocol_suspended := false
var tree_installed := false
var pending_live_snapshot: Dictionary = {}
var thorax_transfer_pending := false
var thorax_exit_retry_blocked := false
var salvage_wreck: Node2D
@onready var first_fall_spawn: Marker2D = map.get_node("FirstFallRespawn")
@onready var spine_music: MUSIC = $SpineMusic
@onready var protocol_zone: Node2D = map.get_node("Reservations/ProtocolZone")
@onready var protocol_approach: Node2D = map.get_node("Reservations/ProtocolApproach")
@onready var guard_patrol_zone: Node2D = map.get_node("Reservations/CleanerPatrolZone")
@onready var observation_floor: Polygon2D = map.get_node("Floors/ProtocolObservationBay/Top")

func hero(): return $SpawnPoints/PlayerSpawn/Player
func anchor(key: String) -> Vector2:
	var aliases := {"MaintenanceRecord":"OptionalRecord", "ReturnDuct":"BlueprintDuct", "ScatterCheckpoint":"Checkpoint", "ThoraxEntry":"ToThorax"}
	return map.get_node("Markers/"+aliases.get(key,key)).global_position

func _enter_tree() -> void:
	if tree_installed: return # A cancelled transactional transfer reattaches this room.
	tree_installed = true
	super._enter_tree()
	$SpawnPoints/PlayerSpawn/Player.set_script(preload("res://tests/manual/b_combat/spine_hauler/second_player.gd"))
	$SpawnPoints/CleanerSpawn/Cleaner.set_script(preload("res://scenes/gameplay/spine_patrol_demo.gd"))
	hauler_second = HAULER_SECOND_SCENE.instantiate()
	hauler_second.name = "HaulerSecondEncounter"
	hauler_second.prepare_story_map($Map)

func _ready() -> void:
	# The base creates menus during _ready: establish the real save owner first.
	if not transfer_payload.is_empty():
		save_path = transfer_payload.get("path","")
		var transfer_data: Dictionary = transfer_payload.get("data",{}).duplicate(true)
		transfer_data.erase("snapshot") # Never restore the source abdomen in the spine.
		get_tree().set_meta("journey_session",{"path":save_path,"data":transfer_data})
	await super._ready()
	hero().equip_revised_weapons(self)
	entry_ready = false
	add_child(deity_radio)
	deity_radio.process_mode = Node.PROCESS_MODE_PAUSABLE
	story_speech.process_mode = Node.PROCESS_MODE_PAUSABLE
	story_speech.volume_db = -2.0
	add_child(story_speech)
	var end := 0.0
	for voice in DECK_VOICES:
		end += voice.get_length() + 0.12
		deck_ends.append(end)
	add_child(scatter_approach) # Own the base prompt even though this flow hides it.
	scatter_approach.hide()
	# The formal story defense owns damage/timing; keep B preview hazards separate.
	entrance_hazards.process_mode = Node.PROCESS_MODE_DISABLED
	entrance_hazards.hide()
	if isolate_progress: save_path = ""
	var saved_flow: Variant = transfer_payload.get("state", save_data.get("spine_flow", {}))
	state = FLOW.sanitize(saved_flow)
	if transfer_payload.is_empty() and not save_data.has("spine_flow") and save_data.get("scatter_unlocked",false):
		state.scatter_blueprint = true
		state.assembled = true
	if not transfer_payload.is_empty():
		save_path = transfer_payload.get("path","")
		save_data = transfer_payload.get("data",{}).duplicate(true)
		isolate_progress = transfer_payload.get("isolated",false)
	state.room = "spine"
	hero().pressure_limited = true
	hero().pressure = state.ammo
	hero().scatter_unlocked = state.assembled
	hero().pressure_changed.connect(func(value):
		state.ammo = value
		if value == 0 and _can_interact():
			_on_scatter_empty())
	hero().scatter_empty.connect(_on_scatter_empty)
	$SpawnPoints/SentrySpawn.global_position = anchor("ProtocolGateSentry")
	$SpawnPoints/SentrySpawn/Sentry.entity_id = "p2_protocol_gate_sentry"
	$SpawnPoints/SentrySpawn/Sentry.reset_physics_interpolation()
	demo_cleaner = $SpawnPoints/CleanerSpawn/Cleaner
	demo_cleaner.entity_id = "p2_cleaner_01"
	$CombatAudio.spatial_enemy_feedback = true
	baselines[0].position = $SpawnPoints/SentrySpawn/Sentry.global_position
	for i in range(2): baselines[i].state = enemies[i].get_combat_state().duplicate(true)
	for i in range(enemies.size()):
		var unit := enemies[i]
		unit.add_child(preload("res://scenes/gameplay/journey_enemy_audio.gd").new())
		if unit is StaticBody2D:
			unit.model.collapse_audio_enabled = true
		if unit is CharacterBody2D:
			if unit != demo_cleaner:
				patrol_guards.append(unit)
				unit.patrol_offsets = PackedVector2Array([Vector2.ZERO, -F * GUARD_PATROL_DISTANCE])
				unit.patrol_cycle_query = _guard_patrol_cycle
				unit.target_defeated.connect(_queue_patrol_reminder)
				unit.died.connect(_on_patrol_guard_died)
				baselines[i].position = unit.home
				baselines[i].state.position = unit.home
				baselines[i].state.patrol_index = 0
				unit.restore_combat_state(baselines[i].state)
				unit.get_node("Facing").global_rotation = (-F).angle()
			unit.set_meta("story_patrol_home", unit.home)
			unit.set_meta("story_patrol",unit.patrol_offsets)
			unit.visibility_query = _cleaner_on_screen
			unit.protocol_query = _test_protocol_active
	authorized_gate = _door("p2_authorized_door")
	exit_gate = _door("p2_exit_door")
	if _door("p2_defense_isolation_gate") == null: _make_door(map.get_node("Markers/IsolationGate"))
	_door("p2_defense_isolation_gate").set_open(false)
	_restore_baseline()
	map.set_service_passage_state(map.ServicePassage.OPEN if state.hatch_open else (map.ServicePassage.REVEALED if state.first_fall else map.ServicePassage.CONCEALED))
	defense = preload("res://scenes/gameplay/spine_story_defense.gd").new()
	defense.name = "EntranceDefenseGameplay"
	defense.flow = self
	add_child(defense)
	defense.configure(map,hero())
	signals = preload("res://scenes/gameplay/spine_story_signals.gd").new()
	add_child(signals)
	_setup_slider()
	sheet = preload("res://scenes/gameplay/interaction_sheet.gd").new()
	add_child(sheet)
	sheet.finished.connect(_dialog_finished)
	illustrated_dialogue = ILLUSTRATED_DIALOGUE.new()
	add_child(illustrated_dialogue)
	illustrated_dialogue.layer = 121
	illustrated_dialogue.finished.connect(_dialog_finished)
	inventory_panel = INVENTORY_PANEL.new()
	add_child(inventory_panel)
	item_acquisition = ITEM_ACQUISITION.new()
	add_child(item_acquisition)
	item_acquisition.layer = illustrated_dialogue.layer
	var hud := CanvasLayer.new()
	add_child(hud)
	notice.hide()
	health_display.theme = preload("res://scenes/gameplay/spine_flow_theme.tres")
	sheet.presentation_theme = health_display.theme
	_setup_interaction_points(hud)
	_setup_top_notices(hud)
	slider_fixture.panel.visibility_changed.connect(func(): hud.visible = not slider_fixture.panel.visible)
	_setup_pressure_panel()
	_setup_checkpoints()
	hauler_first = HAULER_FIRST.new()
	hauler_first.name = "HaulerFirstEncounter"
	add_child(hauler_first)
	hauler_first.configure(map, hero())
	hauler_first.finished.connect(_on_hauler_first_finished)
	_setup_hauler_second()
	await hauler_second.warm_story_resources()
	if resume_at_checkpoint:
		var spawn := _retry_spawn()
		if pending_live_snapshot.is_empty():
			hero().global_position = spawn
		else:
			pending_live_snapshot = JOURNEY.SNAPSHOT.with_player_spawn(pending_live_snapshot, spawn)
	elif pending_live_snapshot.is_empty() and (not transfer_payload.is_empty() or state.checkpoint == "return"):
		hero().global_position = anchor("ScatterReturnEntry")
	elif pending_live_snapshot.is_empty() and checkpoint_beacons.has(state.checkpoint):
		hero().global_position = _retry_spawn()
	elif pending_live_snapshot.is_empty() and state.first_fall:
		hero().global_position = first_fall_spawn.global_position
	if playtest_start > 0 and isolate_progress:
		state.first_fall = true
		state.hatch_open = true
		map.set_service_passage_state(map.ServicePassage.OPEN)
		if playtest_start == 2:
			state.receipt_learned = true
			hero().global_position = anchor("ScatterReturnEntry")
		else:
			state.hauler_first_cleared = true
			patrol_intro_seen = true
			_place_at_slider()
	baseline_exit = exit_gate.is_open
	var saved_exit: Dictionary = pending_live_snapshot.get("room", {}).get("story_gates", {}).get("p2_exit_door", {})
	var legacy_flow: bool = not (saved_flow is Dictionary and saved_flow.has("hauler_second_cleared"))
	if legacy_flow and state.assembled and (baseline_exit or saved_exit.get("open", false) == true
			or saved_exit.get("opening", false) == true):
		state.hauler_second_cleared = true
	if not pending_live_snapshot.is_empty():
		_apply_live_snapshot(pending_live_snapshot)
		pending_live_snapshot = {}
	if _hauler_second_done():
		_restore_hauler_second_victory()
	elif exit_gate.is_open or exit_gate.opening or baseline_exit:
		# Bring incomplete journeys back to the approach if their old spawn is beyond the gate.
		if exit_gate.to_local(hero().global_position).x >= -exit_gate.size.x:
			hero().global_position = hauler_second.get_node("Second/Spawn").global_position
			hero().reset_physics_interpolation()
		baseline_exit = false
		exit_gate.set_open(false)
	if not state.assembled:
		hauler_second.lock_story_approach(checkpoint_beacons[FLOW.BLUEPRINT_CHECKPOINT].global_position)
	_footsteps = FOOTSTEPS.new()
	_footsteps.name = "XiaoyiFootsteps"
	_footsteps.player = hero()
	add_child(_footsteps)
	slider_fixture.reset(state.receipt_learned)
	hero().protocol_after_move = _after_player_move
	pressure_panel.set_ammo(hero().pressure, state.capacity, state.assembled and not hero().is_dead)
	story_ready = true
	if resume_hauler_second_combat and not _hauler_second_done():
		_begin_hauler_second(true)
	_after_player_move()
	entry_ready = true
	_update_camera()
	$Camera2D.reset_smoothing()
	var patrol_cleared := _update_patrol_achievement_progress()
	if not save_path.is_empty():
		state.patrol_cleared = state.patrol_cleared or patrol_cleared
		FLOW.restore_achievements(menus, state)
	# The base cannot capture story nodes before this asynchronous setup finishes.
	if not defer_entry_save and not save_path.is_empty() and transfer_payload.is_empty():
		_save_progress(false)
	if not get_tree().root.has_node("EntryLoading"): on_entry_revealed()

func _setup_slider() -> void:
	var art := map.get_node("SpineArt")
	art.protocol_console.hide()
	art.demo_reader.hide()
	slider_fixture = SLIDER.new()
	slider_fixture.name = "MaintenanceSlider"
	add_child(slider_fixture)
	slider_fixture.configure(demo_cleaner, anchor("ProtocolCleaner"), F)
	slider_fixture.panel.closed.connect(_finish_slider_hookup)

func _place_at_slider() -> void:
	hero().global_position = slider_fixture.to_global(SLIDER.APPROACH)

func _setup_hauler_second() -> void:
	hauler_second.bind_story(map, hero(), $Camera2D, exit_gate, menus, state.capacity)
	hauler_second.story_defeated.connect(_on_hauler_second_defeated)
	hauler_second.refill_audio_active_changed.connect(spine_music.set_refill_audio_active)
	add_child(hauler_second)
	salvage_wreck = hauler_second.barrage_art
	# Put the existing player and encounter fixtures in one Y-sort without moving the player node.
	y_sort_enabled = true
	$SpawnPoints.y_sort_enabled = true
	$SpawnPoints/PlayerSpawn.y_sort_enabled = true
	hauler_second.y_sort_enabled = true
	for marker_name: StringName in HAULER_SECOND.SENTRY_MARKERS:
		var marker := map.get_node(NodePath("Markers/" + String(marker_name)))
		for unit in enemies:
			if unit.entity_id == marker.object_id:
				hauler_second_roster.append(unit)
				break

func _hauler_second_done() -> bool:
	return state.hauler_second_cleared or state.completed

func _begin_hauler_second(resume_combat := false) -> void:
	refill_time = -1.0
	hero().set_protocol_active(false)
	hauler_second.begin_story(hauler_second_roster, resume_combat)

func _mark_hauler_second_roster_cleared() -> void:
	for sentry in hauler_second_roster:
		var snapshot: Dictionary = sentry.get_combat_state()
		snapshot.health = 0
		snapshot.alive = false
		if sentry.health > 0:
			sentry.restore_combat_state(snapshot)
		sentry.hide()
		baselines[enemies.find(sentry)] = {"position": sentry.global_position, "state": snapshot}

func _place_hauler_wreck() -> void:
	hauler_second.retain_story_wreck(state.get("hauler_wreck_x", 0.0))
	var at: Vector2 = hauler_second.barrage_art.finisher_lock_world() + Vector2.LEFT * 20
	map.get_node("Markers/HaulerSalvage").global_position = at
	interaction_points["HaulerSalvage"].global_position = at

func _restore_hauler_second_victory() -> void:
	_place_hauler_wreck()
	_mark_hauler_second_roster_cleared()
	baseline_exit = true
	hauler_second.show_story_victory(state.hauler_second_valves)

func _on_hauler_second_defeated(broken_valves: int) -> void:
	state.hauler_second_cleared = true
	state.hauler_second_valves = broken_valves
	state.hauler_wreck_x = salvage_wreck.position.x
	_place_hauler_wreck()
	baseline_exit = true
	_mark_hauler_second_roster_cleared()
	$Camera2D.offset = Vector2.ZERO
	if not hauler_second_retried:
		menus.unlock_achievement("spine_hauler_no_retry")
	if not hauler_second_combat_damaged:
		menus.unlock_achievement("spine_hauler_no_hit")
	_hauler_second_in_combat = false
	if _save_progress(false):
		_say("已经安全了。去看看它的残骸，应该能找到启动芯片。", preload("res://assets/audio/voices/deity/a88.wav"), "神明", 5.0)

func _make_door(marker: Node2D) -> void:
	var door = preload("res://scenes/gameplay/spine_flow_gate.gd").new()
	door.transform = marker.transform
	door.size = marker.footprint
	door.fixed_closed = marker.object_id == "p2_authorized_door"
	door.set_meta("stable_id",marker.object_id)
	var body := StaticBody2D.new()
	body.name = "Body"
	body.collision_layer = 1
	body.collision_mask = 0
	var collision := CollisionShape2D.new()
	collision.name = "Collision"
	body.add_child(collision)
	door.add_child(body)
	var occluder := LightOccluder2D.new()
	occluder.name = "Occluder"
	door.add_child(occluder)
	add_child(door)
	door.set_open(false)
	doors.append(door)
	if marker.object_id in ["p2_authorized_door", "p2_exit_door"]:
		map.get_node("SpineArt").make_door_skin(door, marker.object_id == "p2_authorized_door")
	if marker.object_id == "p2_defense_isolation_gate":
		map.get_node("SpineArt/EntranceFittings/IsolationGate").track_door(door)
	if marker.object_id in ["p2_authorized_door", "p2_exit_door", "p2_shortcut_door", "p2_defense_isolation_gate"]:
		door.self_modulate.a = 0.0

func _door(id: String):
	for door in doors:
		if door.get_meta("stable_id","") == id: return door
	return null

func _install_electric_seams(_parent: Node) -> void:
	pass # v5's eight emitters/seven rings replace the obsolete entry seam overlay.

func _test_enemy_readable(enemy: Node2D) -> bool:
	return super._test_enemy_readable(enemy) and _line_clear(hero().global_position,enemy.global_position)

func _sentry_on_screen(enemy: Node2D) -> bool:
	return super._sentry_on_screen(enemy) and _line_clear(hero().global_position,enemy.global_position)

func _cleaner_on_screen(enemy: Node2D) -> bool:
	return (story_ready and guard_alerted and patrol_intro == null
		and not _hauler_first_owns_deck(enemy.global_position) and super._cleaner_on_screen(enemy)
		and _line_clear(hero().global_position,enemy.global_position))

func _hauler_first_owns_deck(at: Vector2) -> bool:
	return is_instance_valid(hauler_first) and hauler_first.active and hauler_first.contains(at)

func _in_guard_patrol_area(position: Vector2) -> bool:
	# The reservation follows the inner edges of the two deck bands.
	return Rect2(Vector2.ZERO, guard_patrol_zone.size).has_point(guard_patrol_zone.to_local(position))

func _line_clear(from: Vector2, to: Vector2) -> bool:
	return get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(from,to,1)).is_empty()

func _update_camera() -> void:
	if is_instance_valid(hauler_second) and hauler_second.story_active:
		return
	super._update_camera()
	if hatch_camera_weight > 0.0:
		var target := interaction_points["MaintenanceHatch"].global_position
		_frame_camera(Rect2(target, Vector2.ZERO).grow(80.0), hatch_camera_weight, 1.1)
		return
	if patrol_camera_weight > 0.0:
		_frame_camera(patrol_camera_bounds, patrol_camera_weight, 1.35)
		return
	var weight: float = map.service_camera_weight()
	if weight > 0.0:
		var deck: Polygon2D = map.get_node("Floors/ServiceCatwalk/Top")
		var bounds := Rect2(hero().global_position, Vector2.ZERO)
		for vertex in deck.polygon:
			bounds = bounds.expand(deck.to_global(vertex))
		_frame_camera(bounds.grow(85.0), weight, $Camera2D.zoom.x * 0.86)
		return
	if not is_instance_valid(slider_fixture) or not story_ready or hauler_first.active:
		return
	var framing_slider: bool = not state.receipt_learned and hero().global_position.distance_to(slider_fixture.global_position) < 280.0
	slider_camera_weight = move_toward(slider_camera_weight, float(framing_slider), get_process_delta_time() * 1.9)
	if slider_camera_weight > 0.0:
		var center := slider_fixture.to_global(Vector2(35, -5))
		var bounds := Rect2(center, Vector2.ZERO).grow_individual(213, 118, 213, 118)
		_frame_camera(bounds, smoothstep(0.0, 1.0, slider_camera_weight), $Camera2D.zoom.x)

func _frame_camera(bounds: Rect2, weight: float, zoom_limit: float) -> void:
	var view := get_viewport_rect().size / bounds.size
	var camera := $Camera2D as Camera2D
	var zoom := minf(minf(view.x, view.y), zoom_limit)
	camera.global_position = camera.global_position.lerp(bounds.get_center(), weight)
	camera.zoom = camera.zoom.lerp(Vector2.ONE * zoom, weight)

func _process(delta: float) -> void:
	if not story_ready: return
	_update_spine_music()
	_update_camera()
	hauler_first.apply_camera($Camera2D, delta)
	health_display.set_health(hero().health,hero().max_health)
	var in_hauler_combat: bool = is_instance_valid(hauler_second) and hauler_second.story_active \
		and hauler_second.stage == HAULER_SECOND.Stage.COMBAT
	if in_hauler_combat:
		if not _hauler_second_in_combat:
			_hauler_second_in_combat = true
			hauler_second_combat_damaged = false
			_hauler_second_last_health = hero().health
		elif hero().health < _hauler_second_last_health:
			hauler_second_combat_damaged = true
		_hauler_second_last_health = hero().health
	elif _hauler_second_in_combat:
		_hauler_second_in_combat = false
	pressure_panel.set_ammo(hero().pressure, state.capacity, state.assembled and not hero().is_dead)
	hero().modulate = Color(0.62,0.83,0.92,0.82) if hero().has_protocol else Color.WHITE
	_update_interaction_prompts()
	_update_status(delta)
	if sprint_hint_pending and sprint_hint_delay >= 0.0 and _can_interact():
		sprint_hint_delay -= delta
		if sprint_hint_delay <= 0.0:
			sprint_hint_pending = false
			_say("这条路好长，可以按住[%s]跑起来。" % INPUT.action_label(&"b_sprint"), preload("res://assets/audio/voices/xiaoyi/x92.wav"), "小一")
	var art := map.get_node("SpineArt")
	art.gate_reader.set_active(state.receipt_learned)
	art.transfer_receiver.set_active(state.receipt_learned)
	art.fluid_station.set_fluid_state(hero().pressure, refill_time / 1.6)

func _physics_process(delta: float) -> void:
	if not story_ready: return
	guard_patrol_time = fposmod(guard_patrol_time + delta, GUARD_PATROL_CYCLE)
	if hero().is_dead or busy or hauler_second.story_active: return
	if hero().controls_enabled:
		for id in checkpoint_beacons:
			if id == FLOW.SERVICE_CHECKPOINT and not state.hatch_open: continue
			checkpoint_beacons[id].check_contact(hero().global_position, id != state.checkpoint)
		if state.hatch_open and not state.hauler_first_cleared and hauler_first.try_begin():
			hero().pulse_gun.cancel()
		if state.assembled and not hauler_first.active and not _hauler_second_done() \
				and hauler_second.story_trigger_reached(hero().global_position):
			_begin_hauler_second()
			return
		if not hauler_first.active and (patrol_reminder_pending or (not patrol_intro_seen and not state.receipt_learned)):
			_update_patrol_notice()
	if not record_cued and hero().global_position.distance_to(map.get_node("RouteWaypoints/RecordRoute/Point00").global_position) < 110:
		record_cued = true
		signals.record_at = anchor("MaintenanceRecord")
		signals.record_clock = 0
	# Keep the old automatic fallback for journeys that have not lit the beacon.
	if state.checkpoint == "entry" and state.assembled and hero().global_position.distance_to(anchor("ScatterCheckpoint")) < 48:
		state.checkpoint = "return"
	if refill_time >= 0:
		if hero().global_position.distance_to(interaction_points["SpinalFluidTapUse"].global_position) > 68.0:
			refill_time = -1
			_show_status_message("已离开补能位，脊液接入中断")
		else:
			refill_time += delta
			if refill_time >= 1.6:
				hero().pressure = state.capacity
				state.ammo = hero().pressure
				var first_refill: bool = not state.fluid_tutorial
				state.fluid_tutorial = true
				refill_time = -1
				menus.unlock_achievement("spine_refill")
				if _save_progress(false):
					if first_refill:
						_say("充满了！感觉右臂都变得有劲了！", preload("res://assets/audio/voices/xiaoyi/x95.wav"), "小一")
					else:
						_show_status_message("脊液补能完成")
	var at_thorax_exit: bool = hero().global_position.distance_to(anchor("ThoraxEntry")) < 76
	if not at_thorax_exit:
		thorax_exit_retry_blocked = false
	elif _hauler_second_done() and exit_gate.is_open and not thorax_exit_retry_blocked:
		_finish_level()

func _current_goal() -> String:
	if not _has_player_control() or thorax_transfer_pending or death_pending or is_instance_valid(complete_panel) \
			or inventory_panel.visible or item_acquisition.visible:
		return ""
	if hauler_first.active:
		if not hauler_first.health_hud.visible:
			return ""
		return "引导回流清运机撞向墙壁" if hauler_first.health_hud.armor_remaining > 0 else "击退回流清运机"
	if hauler_second.story_active:
		match hauler_second.stage:
			HAULER_SECOND.Stage.SENTRIES, HAULER_SECOND.Stage.SUCTION:
				return "继续探索脊柱区域"
			HAULER_SECOND.Stage.COMBAT:
				match hauler_second.barrage.state:
					&"finisher_ready": return "靠近锁臂完成终结"
					&"finisher", &"done": return ""
				return "击败回流清运机"
		return ""
	# Check later milestones first so legacy journeys can skip earlier flags.
	if state.hauler_parts_collected:
		return "进入胸腔"
	if _hauler_second_done():
		return "从残骸拆取启动芯片"
	if state.assembled:
		return "继续探索脊柱区域" if state.fluid_tutorial else "补充脊液"
	if state.scatter_blueprint:
		return "通过返程井返回腹腔"
	if state.receipt_learned:
		if authorized_gate.to_local(hero().global_position).x >= 0.0:
			return "继续探索脊柱区域"
		return "穿过清扫者群"
	if patrol_intro_seen:
		return "接入维护协议"
	if state.hauler_first_cleared:
		return "继续探索脊柱区域"
	if state.hatch_open:
		return "穿过检修暗道"
	return "查找检修通道" if state.first_fall else "探索输能脊柱"


func _setup_top_notices(hud: CanvasLayer) -> void:
	var notices := HUD_NOTICE.top_stack(hud)
	objective_hud = OBJECTIVE_HUD.new(_current_goal, notices)
	hud.add_child(objective_hud)
	status_notice = HUD_NOTICE.new()
	notices.add_child(patrol_notice)
	notices.add_child(patrol_guide)
	notices.add_child(transmission)
	# Both arrivals have spoken cues before the combat meter appears.
	var meter := preload("res://scenes/gameplay/spine_hauler_health_hud.gd")
	boss_intro.add_theme_font_override("font", meter.SPINE_THEME.default_font)
	boss_intro.add_theme_font_size_override("font_size", meter.DIVINE_PROMPT_SIZE)
	boss_intro.add_theme_color_override("font_color", meter.CORE_HOT)
	boss_intro.add_theme_color_override("font_outline_color", meter.INK)
	boss_intro.add_theme_constant_override("outline_size", meter.DIVINE_PROMPT_OUTLINE)
	boss_intro.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_intro.hide()
	notices.add_child(boss_intro)
	notices.add_child(status_notice)
	status_label = status_notice.get_child(0) as Label
	get_viewport().size_changed.connect(_resize_top_notices)
	_resize_top_notices()

func _setup_pressure_panel() -> void:
	pressure_panel = AMMO_DISPLAY.new()
	pressure_panel.attach_above_health(health_display)

func _resize_top_notices() -> void:
	var available := maxf(0.0, get_viewport_rect().size.x - 48.0)
	status_notice.custom_minimum_size.x = minf(560.0, available)

func _queue_patrol_reminder() -> void:
	patrol_reminder_pending = true

func _update_patrol_achievement_progress() -> bool:
	var defeated := 0
	for guard in patrol_guards:
		if guard.health == 0:
			defeated += 1
	menus.set_achievement_progress("spine_patrol_clear", defeated, patrol_guards.size())
	return defeated > 0 and defeated == patrol_guards.size()

func _on_patrol_guard_died(_id: StringName) -> void:
	if _update_patrol_achievement_progress():
		state.patrol_cleared = true
		menus.unlock_achievement("spine_patrol_clear")

func _update_patrol_notice() -> void:
	var position: Vector2 = hero().global_position
	var at_approach := Rect2(Vector2.ZERO, protocol_approach.size).has_point(protocol_approach.to_local(position))
	if at_approach or (patrol_reminder_pending and _in_guard_patrol_area(position)):
		_start_patrol_intro()

func _start_patrol_intro() -> void:
	sprint_hint_pending = false
	objective_hud.clear_goal()
	patrol_intro_seen = true
	patrol_reminder_pending = false
	var bounds := Rect2(anchor("ExitCleaner"), Vector2.ZERO)
	for unit in patrol_guards:
		bounds = bounds.expand(unit.home).expand(unit.home - F * GUARD_PATROL_DISTANCE)
	patrol_camera_bounds = bounds.grow(72.0)
	hero().controls_enabled = false
	hero().velocity = Vector2.ZERO
	hero().pulse_gun.cancel()
	patrol_notice.modulate.a = 0.0
	_stop_story()
	_play_story(preload("res://assets/audio/voices/deity/a64.wav"))
	patrol_notice.present("神明", "小一，先别过去……这里的清扫者太多了。")
	patrol_intro = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	patrol_intro.tween_property(self, "patrol_camera_weight", 1.0, 0.75)
	patrol_intro.tween_property(patrol_notice, "modulate:a", 1.0, 0.3)
	patrol_intro.tween_interval(3.5)
	patrol_intro.tween_property(self, "patrol_camera_weight", 0.0, 0.65)
	patrol_intro.parallel().tween_property(patrol_notice, "modulate:a", 0.0, 0.45)
	patrol_intro.finished.connect(_finish_patrol_intro)

func _finish_patrol_intro() -> void:
	_stop_patrol_intro()
	_update_camera()
	$Camera2D.force_update_scroll()
	if state.receipt_learned: return
	patrol_guide.modulate.a = 1.0
	_play_story(preload("res://assets/audio/voices/deity/a65.wav"))
	patrol_guide.present("神明", "不过，只要接入维护协议，它们就看不见你了。")
	patrol_guide_tween = create_tween()
	patrol_guide_tween.tween_interval(preload("res://assets/audio/voices/deity/a65.wav").get_length())
	patrol_guide_tween.tween_callback(_play_story.bind(preload("res://assets/audio/voices/deity/a66.wav")))
	patrol_guide_tween.tween_callback(patrol_guide.present.bind("神明", SLIDER_INSTRUCTIONS))
	patrol_guide_tween.tween_interval(preload("res://assets/audio/voices/deity/a66.wav").get_length())
	patrol_guide_tween.tween_property(patrol_guide, "modulate:a", 0.0, 0.35)
	patrol_guide_tween.finished.connect(func():
		patrol_guide.hide()
		patrol_guide_tween = null)

func _stop_patrol_intro() -> void:
	if patrol_intro != null or patrol_guide_tween != null:
		story_speech.stop()
	if patrol_guide_tween != null:
		patrol_guide_tween.kill()
		patrol_guide_tween = null
		patrol_guide.hide()
	if patrol_intro == null: return
	patrol_intro.kill()
	patrol_intro = null
	patrol_camera_weight = 0.0
	patrol_notice.hide()
	if not hero().is_dead:
		hero().controls_enabled = true

func _guard_patrol_cycle() -> float:
	var leg := floorf(guard_patrol_time / GUARD_PATROL_HALF_CYCLE)
	var elapsed := fposmod(guard_patrol_time, GUARD_PATROL_HALF_CYCLE)
	return leg + clampf((elapsed - GUARD_PATROL_PAUSE) / GUARD_PATROL_TRAVEL, 0.0, 1.0)

func _setup_checkpoints() -> void:
	var art := map.get_node("SpineArt")
	var feet: CircleShape2D = hero().get_node("CollisionShape2D").shape
	for id in CHECKPOINT_MARKERS:
		var marker_name: StringName = CHECKPOINT_MARKERS[id]
		var marker := map.get_node("Checkpoints/" + String(marker_name))
		var skin = art.checkpoint_skins[marker_name]
		var beacon := CHECKPOINT_BEACON.new()
		beacon.name = "CheckpointBeacon"
		beacon.use_default_visual = false
		beacon.contact_outlines = skin.checkpoint_contact_outlines()
		beacon.contact_radius = feet.radius
		match id:
			FLOW.SPAWN_CHECKPOINT:
				beacon.configure_pass_zone(F, 180.0, 1200.0)
			FLOW.SERVICE_CHECKPOINT:
				beacon.configure_pass_zone(F, 260.0, 1800.0)
			FLOW.PATROL_CHECKPOINT:
				beacon.configure_pass_zone(F, 220.0, 1200.0)
			FLOW.BLUEPRINT_CHECKPOINT:
				beacon.configure_pass_zone(F, 220.0, 2200.0)
		marker.add_child(beacon)
		beacon.activation_changed.connect(skin.set_active)
		beacon.activated = id in state.saved_beacons
		beacon.touched.connect(_activate_checkpoint.bind(id))
		checkpoint_beacons[id] = beacon

func _activate_checkpoint(id: String) -> void:
	var beacon := checkpoint_beacons[id]
	var previous_checkpoint: String = state.checkpoint
	var previous_beacons: Array = state.saved_beacons.duplicate()
	state.checkpoint = id
	if id not in state.saved_beacons:
		state.saved_beacons.append(id)
	if not _save_progress(false):
		state.checkpoint = previous_checkpoint
		state.saved_beacons = previous_beacons
		_show_status_message("存档失败，请稍后再试")
		return
	beacon.confirm_saved()
	_show_status_message("存档点已保存")

func _on_hauler_first_finished() -> void:
	deity_radio.clear()
	if last_live_voice == preload("res://assets/audio/voices/xiaoyi/x91.wav") and story_speech.playing:
		transmission_left = story_speech.stream.get_length() - story_speech.get_playback_position() + 0.15
	sprint_hint_pending = true
	sprint_hint_delay = -1.0
	state.hauler_first_cleared = true
	_save_progress(false)

func _test_protocol_active() -> bool:
	# Read the regional boundary at the player's current position, including the crossing frame.
	return story_ready and state.receipt_learned and not hero().is_dead \
		and not hauler_second.story_active and not protocol_suspended and _in_protocol_area(hero().global_position)

func _after_player_move() -> void:
	if _can_interact():
		if sprint_hint_pending and sprint_hint_delay < 0.0 and not hero().sprint_motion.is_zero_approx():
			sprint_hint_delay = 5.0
		var blocked: bool = not state.assembled and hauler_second.touches_story_approach_seal()
		if blocked and not at_scatter_gate:
			_say(SCATTER_GATE_HINT, preload("res://assets/audio/voices/deity/a69.wav"), "神明", SCATTER_GATE_HINT_SECONDS)
		at_scatter_gate = blocked
	_sync_protocol()
	if not guard_alerted and not hero().is_dead and not hero().has_protocol:
		guard_alerted = _in_guard_patrol_area(hero().global_position)

func _sync_protocol() -> void:
	if not story_ready:
		return
	if protocol_suspended and not _in_protocol_area(hero().global_position):
		protocol_suspended = false
	var active := _test_protocol_active()
	if hero().has_protocol != active:
		hero().set_protocol_active(active)

func _in_protocol_area(position: Vector2) -> bool:
	var local := protocol_zone.to_local(position)
	if local.x < 0.0 or local.x >= protocol_zone.size.x:
		return false
	return (local.y >= 0.0 and local.y < protocol_zone.size.y) \
		or Geometry2D.is_point_in_polygon(observation_floor.to_local(position), observation_floor.polygon)

func _update_scatter_prompt() -> void:
	if is_instance_valid(scatter_prompt): scatter_prompt.hide()
	if is_instance_valid(scatter_station): scatter_station.hide()

func try_unlock_scatter() -> bool:
	# The original abdomen workbench owns scatter assembly.
	return false

func _setup_interaction_points(hud: CanvasLayer) -> void:
	var markers := Node2D.new()
	markers.name = "InteractionPoints"
	add_child(markers)
	for key in INTERACTION_ANCHORS:
		var point := _add_interaction_point(markers, key, anchor(key))
		if SOLID_INTERACTION_FIXTURES.has(key):
			_place_solid_interaction(key, point)
	var salvage := _add_interaction_point(markers, "HaulerSalvage", anchor("HaulerSalvage"))
	salvage.rotation = F.angle()
	var terminal := _add_interaction_point(markers, CIRCUIT, slider_fixture.to_global(SLIDER.USE))
	terminal.global_rotation = slider_fixture.global_rotation
	# The closed seal is the hatch itself. Intervening walls still block the ray.
	var hatch := map.get_node("EntranceDefense/ServiceSeals/MaintenanceHatch") as StaticBody2D
	interaction_points["MaintenanceHatch"].target_body = hatch.get_rid()

	hud.add_child(interaction_panel)
	interaction_label = interaction_panel.label

func _add_interaction_point(markers: Node2D, key: String, position: Vector2) -> INTERACTION_POINT:
	var point := INTERACTION_POINT.new()
	point.name = key
	point.interaction_id = StringName(key)
	point.hide()
	point.z_index = 8
	markers.add_child(point)
	point.global_position = position
	interaction_points[key] = point
	return point

func _place_solid_interaction(key: String, point: Node2D) -> void:
	var fixture = map.get_node("SpineArt/" + SOLID_INTERACTION_FIXTURES[key])
	var collision: CollisionPolygon2D
	if key == "SpinalFluidTapUse":
		# Refit the existing plinth hitbox so the tap has just one solid body.
		collision = map.get_node("Covers/SpinalFluidPlinth/Body/Collision")
	else:
		var body := StaticBody2D.new()
		body.name = "Body"
		body.collision_layer = 1
		body.collision_mask = 0
		fixture.add_child(body)
		collision = CollisionPolygon2D.new()
		collision.name = "Collision"
		body.add_child(collision)
	collision.polygon = collision.global_transform.affine_inverse() * fixture.global_transform * fixture.solid_outline()
	point.global_position = fixture.interaction_position(FIXTURE_INTERACTION_CLEARANCE)
	point.global_rotation = fixture.global_rotation

func _interaction_candidates() -> Dictionary:
	var candidates := {
		"MaintenanceRecord": "查看旧记录",
		"ScatterEvolution": "重看散射图纸" if state.scatter_blueprint else "读取散射图纸",
		"ReturnDuct": "进入返程井",
		"SpinalFluidTapUse": "接入脊液补能",
	}
	if not state.hatch_open:
		candidates["MaintenanceHatch"] = "开启检修盖板" if state.first_fall else "检查装甲接缝"
	if not state.receipt_learned or protocol_suspended:
		candidates[CIRCUIT] = "恢复维护协议" if state.receipt_learned else "操作检修台"
	var reader_prompt := "检查检修传送装置"
	if state.receipt_learned:
		reader_prompt = "传送至门后掩体" if _test_protocol_active() else "接入维护协议后传送"
	candidates["ProtocolGateReader"] = reader_prompt
	candidates["ProtocolTransferReceiver"] = "传送回门前" if state.receipt_learned else "检查检修传送装置"
	if not exit_gate.is_open and not exit_gate.opening:
		candidates["ExitTerminal"] = "接入胸腔终端"
	if _hauler_second_done() and not state.hauler_parts_collected:
		candidates["HaulerSalvage"] = "从清运机残骸拆取启动芯片"
	return candidates

func _has_player_control() -> bool:
	return story_ready and not get_tree().paused and not busy and not hero().is_dead \
		and hero().controls_enabled

func _can_interact() -> bool:
	return _has_player_control() and not hauler_first.active and not hauler_second.story_active

func _nearest_interaction(origin: Vector2, candidates: Dictionary) -> String:
	var nearest := ""
	var distance := INTERACTION_RANGE
	for key in candidates:
		var point := interaction_points[key]
		if point.can_interact_from(origin, distance):
			nearest = key
			distance = origin.distance_to(point.global_position)
	return nearest

func _update_interaction_prompts() -> void:
	var origin: Vector2 = hero().global_position
	var candidates := {} if hauler_first.active or hauler_second.story_active else _interaction_candidates()
	var nearest := _nearest_interaction(origin, candidates) if _can_interact() else ""
	for key in interaction_points:
		var point := interaction_points[key]
		var selected := key == nearest
		# Before the recovery dialogue, the sealed passage only reacts up close.
		point.visible = candidates.has(key) and (key != "MaintenanceHatch" or state.first_fall or selected)
		point.set_focused(selected)
	interaction_panel.visible = not nearest.is_empty()
	if interaction_panel.visible:
		interaction_panel.show_action(candidates[nearest])

func _on_scatter_empty() -> void:
	if not _can_interact() or empty_hint_seen or (deck_guide_elapsed >= 0.0 and deck_guide_elapsed < deck_ends[2]):
		return
	empty_hint_seen = true
	# Empty fire supersedes the previous refill confirmation.
	_stop_story()
	_say(EMPTY_HINT, preload("res://assets/audio/voices/deity/a73.wav"))

func _say(message: String, voice: AudioStream, speaker := "神明", seconds := 4.5) -> void:
	if (story_speech.playing and transmission_left > 0.0) or patrol_intro != null or patrol_guide.visible:
		if story_speech.stream == voice:
			return
		for entry in pending_speech:
			if entry.voice == voice:
				return
		pending_speech.append({"message": message, "voice": voice, "speaker": speaker, "seconds": seconds})
		return
	_play_story(voice)
	transmission_left = maxf(seconds, voice.get_length() + 0.15)
	transmission.present(speaker, message)


func _play_story(voice: AudioStream) -> void:
	deity_radio.clear_current()
	story_speech.stream = voice
	story_speech.play()


func _stop_story() -> void:
	pending_speech.clear()
	last_live_voice = null
	story_speech.stop()
	transmission_left = 0.0
	transmission.hide()


# Called by the live HUD every frame. Only the rising edge starts a clip.
func _live_line(speaker: String, message: String, voice: AudioStream) -> void:
	if last_live_voice != voice:
		pending_speech.clear()
		last_live_voice = voice
		_play_story(voice)
	transmission.present(speaker, message)

func _show_status_message(message: String, seconds := 2.5) -> void:
	status_message = message
	status_message_left = seconds
	_update_status(0.0)

func _update_deity_radio(delta: float) -> void:
	if hero().is_dead or not (hauler_first.active or hauler_second.story_active):
		deity_radio.clear()
		return
	if hauler_first.active:
		deity_radio.advance(delta)
		if not hauler_first.status_text().is_empty():
			return
		var first := hauler_first
		if first.boss.phase == first.boss.Phase.ENTER:
			if first.encounter.gripped:
				deity_radio.offer(RADIO.OPENING)
		elif first.combat.vulnerable and first.combat.health > 0:
			deity_radio.offer(RADIO.EXPOSED)
		elif first.combat.state == first.combat.Step.ARMORED:
			deity_radio.offer(RADIO.LURE)
		return
	var hud = hauler_second.chase_health_hud
	if hauler_second.stage != HAULER_SECOND.Stage.COMBAT or not hud.visible:
		deity_radio.clear()
		return
	var barrage = hauler_second.barrage
	deity_radio.advance_barrage(delta, hud, barrage.pattern, barrage.state, barrage.chase_segment)


func _deck_guide_line(delta: float) -> String:
	if not state.assembled or _hauler_second_done() or hero().is_dead or hauler_first.active:
		return ""
	if hauler_second.story_active and hauler_second.stage != hauler_second.Stage.SENTRIES:
		return ""
	if deck_guide_elapsed < 0.0:
		# Crossing the beacon's row counts even when the player walks around it.
		var beacon := checkpoint_beacons[FLOW.BLUEPRINT_CHECKPOINT]
		if not hauler_second.story_active and (not _can_interact() or transmission_left > 0.0 				or status_message_left > 0.0 or (hero().global_position - beacon.global_position).dot(F) < 0.0):
			return ""
		deck_guide_elapsed = 0.0
	if deck_guide_elapsed >= deck_ends[2] or refill_time >= 0.0 or transmission_left > 0.0 and not hauler_second.story_active:
		return ""
	if hauler_second.story_active and not hauler_second.story_status_text().is_empty():
		return ""
	deck_guide_elapsed += delta
	if deck_guide_elapsed < deck_ends[0]:
		return DECK_GUIDE[0]
	if deck_guide_elapsed < deck_ends[1]:
		return DECK_GUIDE[1]
	return DECK_GUIDE[2]


func _show_hauler_arrival() -> bool:
	var encounter := hauler_second
	if not encounter.story_active or hero().is_dead or encounter.chase_health_hud.visible:
		return false
	match encounter.stage:
		HAULER_SECOND.Stage.SUCTION:
			# The last sentry starts the five-second suction sequence immediately.
			if encounter.stage_age < 1.5:
				_live_line("小一", "嗯？甲板下面有什么声音……", preload("res://assets/audio/voices/xiaoyi/x96.wav"))
			else:
				_live_line("神明", "小一，快躲到阀体后面！别被吸进去！", preload("res://assets/audio/voices/deity/a77.wav"))
		HAULER_SECOND.Stage.CLIMB:
			if encounter.entry_frame < HAULER_SECOND.ENTRY.BOTH_GRIPS:
				return false
			_live_line("小一", "诶？是之前那个大家伙！", preload("res://assets/audio/voices/xiaoyi/x97.wav"))
		HAULER_SECOND.Stage.COMBAT:
			match encounter.barrage.state:
				&"crawl_to_mount":
					_live_line("神明", "小心，它这次的样子有些不对劲。", preload("res://assets/audio/voices/deity/a78.wav"))
				&"assembly":
					_live_line("小一", "嗯！我会小心的！", preload("res://assets/audio/voices/xiaoyi/x98.wav"))
				_:
					return false
		_:
			return false
	return true


func _update_status(delta: float) -> void:
	status_message_left = maxf(0.0, status_message_left - delta)
	transmission_left = maxf(0.0, transmission_left - delta)
	_update_deity_radio(delta)
	var line := deity_radio.current
	if not line.is_empty() and (story_speech.playing or not pending_speech.is_empty()):
		_stop_story()
	var opening := line == RADIO.OPENING and hauler_first.boss.phase == hauler_first.boss.Phase.ENTER
	var second_hud = hauler_second.chase_health_hud
	var boss_line := line if hauler_second.story_active else ""
	second_hud.set_tactical_prompt(boss_line)
	boss_intro.visible = not second_hud.visible and not boss_line.is_empty()
	boss_intro.text = boss_line if boss_intro.visible else ""
	var guide := _deck_guide_line(delta)
	if not guide.is_empty() or _show_hauler_arrival():
		if not guide.is_empty():
			_live_line("神明", guide, DECK_VOICES[DECK_GUIDE.find(guide)])
		status_notice.hide()
		status_label.text = ""
		return
	if hauler_first.active or hauler_second.story_active or hero().is_dead or refill_time >= 0:
		transmission_left = 0.0
	if hauler_first.active or hauler_second.story_active:
		var text: String = hauler_first.status_text() if hauler_first.active else hauler_second.story_status_text()
		if hero().is_dead:
			text = ""
		if opening:
			transmission.present("神明", line.trim_prefix("神明："))
		elif hauler_first.active and not text.is_empty():
			_live_line("小一", text, preload("res://assets/audio/voices/xiaoyi/x90.wav") if hauler_first.boss.phase == hauler_first.boss.Phase.ENTER else preload("res://assets/audio/voices/xiaoyi/x91.wav"))
		else:
			transmission.hide()
		status_notice.visible = hauler_second.story_active and not text.is_empty()
		status_label.text = text if status_notice.visible else ""
		return
	if not pending_speech.is_empty() and (not story_speech.playing or transmission_left <= 0.0) and not patrol_guide.visible and patrol_intro == null and _can_interact():
		var entry: Dictionary = pending_speech.pop_front()
		_say(entry.message, entry.voice, entry.speaker, entry.seconds)
	if transmission_left <= 0.0:
		transmission.hide()
	var showing_patrol := patrol_intro != null or patrol_guide.visible
	var lines: Array[String] = []
	if not showing_patrol and not transmission.visible and hero().has_protocol and refill_time < 0.0:
		lines.append("维护协议已启用")
	if status_message_left > 0.0:
		lines.append(status_message)
	elif not showing_patrol and not slider_hint_seen and not state.receipt_learned and _can_interact() \
			and hero().global_position.distance_to(slider_fixture.global_position) <= 260.0:
		slider_hint_seen = true
		_say("在检修台上还原它，就可以接入维护协议。", preload("res://assets/audio/voices/deity/a67.wav"))
	if not showing_patrol and refill_time >= 0:
		lines.append("脊液接入  %d%%" % int(refill_time / 1.6 * 100))
	status_label.text = "\n".join(lines)
	status_notice.visible = not lines.is_empty() and not hero().is_dead

func _unhandled_key_input(event: InputEvent) -> void:
	if not story_ready or event.is_echo(): return
	if event.is_action_pressed("interact") and hauler_second.story_active and hauler_second.try_start_barrage_finisher():
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("protocol_exit") and hero().has_protocol:
		hero().set_protocol_active(false)
		protocol_suspended = true
		get_viewport().set_input_as_handled()
	if event.is_action_pressed("interact") and _can_interact():
		var nearest := _nearest_interaction(hero().global_position, _interaction_candidates())
		if not nearest.is_empty():
			_interact(nearest)
			get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	# Remapped mouse buttons and scripted actions share the same interaction gate.
	if not event is InputEventKey: _unhandled_key_input(event)

func _interact(key: String) -> void:
	match key:
		"HaulerSalvage":
			if not _hauler_second_done() or state.hauler_parts_collected:
				return
			state.hauler_parts_collected = true
			if not _save_progress(false):
				state.hauler_parts_collected = false
				return
			hero().pulse_gun.cancel()
			hero().velocity = Vector2.ZERO
			_stop_story()
			item_acquisition.dismissed.connect(_say.bind("找到了！先收好，说不定后面能派上用场。", preload("res://assets/audio/voices/xiaoyi/x102.wav"), "小一"), CONNECT_ONE_SHOT)
			item_acquisition.present(ITEMS.STARTUP_CHIP)
		"MaintenanceHatch":
			if not state.first_fall:
				_illustrate(["小一：装甲下面，好像有气流。"], [SERVICE_HATCH_ART], 27,
					[RECORD_TICK], "结束通讯", Callable())
			else:
				_illustrate(["开启检修盖板"], [SIDE_OPEN_ART], 40, [DUCT_SLIDE],
					"开启检修盖板", _open_maintenance_hatch)
		"MaintenanceRecord":
			_illustrate(["记录：较早，返程路线已预约。", "记录：较晚，收到求救通讯。", "小一：这条返程记录……比那次通话还早。"],
				[RECORD_ART, RECORD_ALERT_ART, RECORD_REACTION_ART], 14, [RECORD_TICK, RECORD_TICK], "结束通讯", func():
					state.record_read = true
					menus.unlock_achievement("spine_record")
					_save_progress(false))
		CIRCUIT: _begin_slider_hookup()
		"ProtocolGateReader": _transfer_at_reader("ProtocolTransferReceiver")
		"ProtocolTransferReceiver": _transfer_at_reader("ProtocolGateReader")
		"ScatterEvolution":
			_illustrate(["小一：右臂的接口……原来还空着。",
				"神明：把图纸带回腹腔的制造台。旁边的返程井还接着你醒来的地方。"],
				[SCATTER_ART, SCATTER_RETURN_ART], 19, [SCATTER_SEAT], "收下图纸", _finish_scatter_blueprint)
		"ReturnDuct":
			if not state.scatter_blueprint:
				_illustrate(["小一：井边的图纸台还留着一份记录。"],
					[RETURN_SHAFT_ART], 32, [RECORD_TICK], "结束通讯", Callable())
			else:
				_illustrate(["进入返程井"], [RETURN_SHAFT_ART], 33, [DUCT_SLIDE],
					"进入返程井", _enter_return_duct)
		"SpinalFluidTapUse":
			if not state.assembled:
				_illustrate(["小一：压力接口和右臂的图纸一致，装配后再来接入吧。"],
					[REFILL_PORT_ART], 21, [TERMINAL_CUE], "结束通讯", Callable())
			elif not state.fluid_tutorial:
				_illustrate(["神明：这里循环的是蓄压脊液。你的右臂每次发射重弹，都要释放一份压力。",
					"小一：空了就回来补充。左臂的脉冲枪还能继续用。"],
					[REFILL_FLUID_ART, REFILL_ARM_ART], 22, [FLUID_CUE, SCATTER_SEAT], "接入脊液", func(): refill_time = 0)
			else: refill_time = 0
		"ExitTerminal":
			if not state.assembled:
				_illustrate(["神明：胸腔的接口需要你的双臂模块。先把右臂带回来，小一。"],
					[EXIT_PORT_ART], 24, [TERMINAL_CUE], "结束通讯", Callable())
			elif not _hauler_second_done():
				_illustrate(["神明：回流清运机锁住了闸门。切断它的攻击装置供能，闸门才会开启。"],
					[EXIT_LOCK_ART], 25, [RECORD_TICK], "结束通讯", Callable())
			else:
				_illustrate(["神明：沿着这些管线走，小一。我在更深的地方。"],
					[EXIT_PASSAGE_ART], 26, [GATE_CUE], "开启闸门", func(): exit_gate.unlock())
	_update_interaction_prompts()

func _open_maintenance_hatch() -> void:
	state.hatch_open = true
	map.set_service_passage_state(map.ServicePassage.OPEN, true)
	menus.unlock_achievement("spine_hatch")
	_save_progress(false)


func _enter_return_duct() -> void:
	signals.record_at = anchor("ReturnDuct")
	signals.record_clock = 0
	_begin_workshop_trip()


func _finish_scatter_blueprint() -> void:
	var acquired: bool = not state.scatter_blueprint and not state.assembled
	state.scatter_blueprint = true
	var saved := _save_progress(false)
	if acquired:
		if saved:
			item_acquisition.dismissed.connect(_say.bind(BLUEPRINT_GUIDE, preload("res://assets/audio/voices/xiaoyi/x93.wav"), "小一"), CONNECT_ONE_SHOT)
		item_acquisition.present(ITEMS.SCATTER_BLUEPRINT)

func _illustrate(lines: Array[String], art: Array[Texture2D], first_shot: int,
		cues: Array[AudioStream], confirm: String, action: Callable) -> void:
	_begin_dialogue(action, false)
	illustrated_dialogue.present(dialog_token, lines, art, confirm, first_shot, cues)


func _begin_dialogue(action: Callable, required: bool) -> void:
	_stop_story()
	busy = true
	dialog_required = required
	dialog_action = action
	dialog_token += 1
	hero().pulse_gun.cancel()
	hero().velocity = Vector2.ZERO
	get_tree().paused = true


func _talk(title: String, lines: Array, action: Callable, required: bool = false) -> void:
	var dialogue: Array = []
	for line in lines:
		var pair: PackedStringArray = line.split("|",true,1)
		dialogue.append({"speaker":pair[0],"text":pair[1]})
	_begin_dialogue(action, required)
	sheet.present(dialog_token,{"title":title,"category":"通讯","summary":"","confirm":"结束通讯","dialogue":dialogue})

func _dialog_finished(token: int, completed: bool) -> void:
	if token != dialog_token: return
	illustrated_dialogue.dismiss()
	var action := dialog_action
	if dialog_required: map.set_service_passage_state(map.ServicePassage.REVEALED)
	dialog_action = Callable()
	busy = false
	get_tree().paused = false
	if completed and action.is_valid(): action.call()

func _begin_slider_hookup() -> void:
	if busy or get_tree().paused:
		return
	_stop_story()
	_stop_patrol_intro()
	if state.receipt_learned:
		protocol_suspended = false
		_sync_protocol()
		return
	busy = true
	hero().controls_enabled = false
	hero().velocity = Vector2.ZERO
	hero().pulse_gun.cancel()
	slider_fixture.panel.open()

func _finish_slider_hookup(solved: bool) -> void:
	busy = false
	if hero().is_dead:
		return
	hero().controls_enabled = true
	if not solved: return
	state.receipt_learned = true
	if not _save_progress(false):
		state.receipt_learned = false
		slider_fixture.panel._undo()
		return
	protocol_suspended = false
	menus.unlock_achievement("spine_receipt")
	_sync_protocol()
	_update_interaction_prompts()
	_stop_patrol_intro()
	_say("好了，现在它们发现不了你了。", preload("res://assets/audio/voices/deity/a68.wav"))
	slider_fixture.reset(true)
	slider_fixture.flash_protocol(hero())

func _transfer_at_reader(destination_key: String, show_sequence := true) -> void:
	var forward := destination_key == "ProtocolTransferReceiver"
	var art: Texture2D = FRONT_READER_ART if forward else REAR_READER_ART
	var shot := 30 if forward else 31
	if not state.receipt_learned:
		_illustrate(["小一：传送需要维护回执。先在检修台还原巡检路线，接入维护协议。"],
			[art], shot, [RECORD_TICK], "结束通讯", Callable())
		return
	if forward and not _test_protocol_active():
		_illustrate(["小一：需要重新接入维护协议，才能传送到门后。"],
			[art], shot, [RECORD_TICK], "结束通讯", Callable())
		return
	var player: CharacterBody2D = hero()
	var destination := interaction_points[destination_key].global_position
	if not _can_stand_at(destination, player.collision_mask | 4):
		_illustrate(["小一：目的地被挡住了，等它空出来再试。"],
			[art], shot, [RECORD_TICK], "结束通讯", Callable())
		return
	if show_sequence:
		var label := "前往门后" if forward else "传送回门前"
		var arrival: Texture2D = REAR_READER_ART if forward else FRONT_READER_ART
		_illustrate([label, "目的地已确认"], [art, arrival], 34 if forward else 36,
			[TERMINAL_CUE, SCATTER_SEAT], label, _transfer_at_reader.bind(destination_key, false))
		return
	player.pulse_gun.cancel()
	player.velocity = Vector2.ZERO
	player.global_position = destination
	player.reset_physics_interpolation()
	_sync_protocol()
	_update_camera()
	$Camera2D.reset_smoothing()
	$Camera2D.force_update_scroll()
	_update_interaction_prompts()
	if destination_key == "ProtocolTransferReceiver" and not guard_alerted:
		state.quiet_transfer = true
		menus.unlock_achievement("spine_quiet_transfer")

func _on_player_died() -> void:
	_stop_story()
	deity_radio.clear()
	spine_music.stop_battle()
	if death_pending or (is_instance_valid(hauler_second) and hauler_second.story_active): return
	_stop_hatch_preview()
	_stop_patrol_intro()
	slider_camera_weight = 0.0
	if story_ready:
		status_notice.hide()
		pressure_panel.hide()
		_update_interaction_prompts()
	if not state.first_fall:
		death_pending = true
		health_display.set_health(hero().health, hero().max_health)
		_recover_first_fall.call_deferred()
	else:
		menus.show_death(state.checkpoint != "entry")

func _toggle_pause() -> void:
	if is_instance_valid(illustrated_dialogue) and illustrated_dialogue.visible:
		_dialog_finished(dialog_token, false)
		return
	if is_instance_valid(item_acquisition) and item_acquisition.visible:
		item_acquisition.dismiss()
		return
	if is_instance_valid(inventory_panel) and inventory_panel.visible:
		inventory_panel.dismiss()
		return
	super._toggle_pause()
	if story_ready:
		_update_interaction_prompts()

func _inventory_items() -> Array[StringName]:
	var items: Array[StringName] = []
	if state.scatter_blueprint and not state.assembled:
		items.append(ITEMS.SCATTER_BLUEPRINT)
	if state.hauler_parts_collected:
		items.append(ITEMS.STARTUP_CHIP)
	return items

func _toggle_inventory() -> bool:
	if is_instance_valid(inventory_panel) and inventory_panel.visible:
		inventory_panel.dismiss()
		return true
	if not _can_interact() or is_instance_valid(complete_panel):
		return false
	hero().pulse_gun.cancel()
	hero().velocity = Vector2.ZERO
	inventory_panel.present(_inventory_items())
	_update_interaction_prompts()
	return true

func _recover_first_fall() -> void:
	busy = true
	var recovered: bool = await menus.play_scripted_recovery(_restore_first_fall_player)
	death_pending = false
	if not recovered:
		busy = false
		return
	state.first_fall = true
	map.set_service_passage_state(map.ServicePassage.REVEALED)
	_present_service_route()

func _present_service_route() -> void:
	_begin_dialogue(_preview_maintenance_hatch, true)
	illustrated_dialogue.present(dialog_token, [
		"神明：等一下……我记得装甲下面有一道检修缝。你顺着那根回流管找找。",
		"小一：我看见接缝里的灯了。我会从下面过去。",
	], [SIDE_PIPE_ART, SIDE_SEAM_ART], "返回", 38, [TERMINAL_CUE, RECORD_TICK])

func _restore_first_fall_player() -> void:
	hero().restore_player(first_fall_spawn.global_position,hero().max_health,[&"pulse_gun"])
	hero().scatter_unlocked = state.assembled
	hero().pressure = state.ammo
	health_display.set_health(hero().health, hero().max_health)
	defense.clear_ordnance()
	_update_camera()

func _preview_maintenance_hatch() -> void:
	_save_progress(false)
	hero().controls_enabled = false
	hero().velocity = Vector2.ZERO
	hatch_preview = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	hatch_preview.tween_property(self, "hatch_camera_weight", 1.0, 0.7)
	hatch_preview.tween_interval(1.2)
	hatch_preview.tween_property(self, "hatch_camera_weight", 0.0, 0.65)
	hatch_preview.finished.connect(_stop_hatch_preview)

func _stop_hatch_preview() -> void:
	if hatch_preview == null: return
	hatch_preview.kill()
	hatch_preview = null
	hatch_camera_weight = 0.0
	if not hero().is_dead:
		hero().controls_enabled = true
	_update_camera()
	$Camera2D.force_update_scroll()

func _retry() -> void:
	_stop_story()
	sprint_hint_pending = false
	deity_radio.clear()
	if is_instance_valid(hauler_second) and hauler_second.story_active:
		if hauler_second.stage != hauler_second.Stage.SENTRIES:
			if hauler_second.stage == hauler_second.Stage.COMBAT:
				hauler_second_retried = true
				hauler_second_combat_damaged = false
				_hauler_second_in_combat = false
			hauler_second.retry_story()
			return
		hauler_second.abort_story_for_checkpoint()
		for sentry in hauler_second_roster:
			if is_instance_valid(sentry):
				sentry.configure(hero(), _test_enemy_readable, $EnemyProjectiles)
	_stop_hatch_preview()
	_stop_patrol_intro()
	busy = false
	refill_time = -1
	protocol_suspended = false
	status_message_left = 0.0
	transmission_left = 0.0
	transmission.hide()
	slider_hint_seen = false
	deck_guide_elapsed = -1.0
	at_scatter_gate = false
	sheet.dismiss()
	guard_alerted = false
	guard_patrol_time = 0.0
	menus.close_and_resume()
	var interrupted_hauler := hauler_first.active
	if not state.hauler_first_cleared:
		hauler_first.reset()
	for unit in enemies:
		if unit is CharacterBody2D:
			unit.home = unit.get_meta("story_patrol_home", unit.home)
			unit.patrol_offsets = unit.get_meta("story_patrol", PackedVector2Array([Vector2.ZERO]))
			unit.set_physics_process(true)
			if unit.patrol_cycle_query.is_valid():
				unit.get_node("Facing").global_rotation = (-F).angle()
	reset_test_combat()
	slider_fixture.reset(state.receipt_learned)
	_update_patrol_achievement_progress()
	hero().scatter_unlocked = state.assembled
	hero().pressure = state.capacity if state.assembled else state.ammo
	if state.assembled:
		hero().pressure_changed.emit(hero().pressure)
	hero().set_protocol_active(false)
	var spawn := hauler_first.retry_position() if interrupted_hauler and state.checkpoint == "entry" else _retry_spawn()
	hero().global_position = spawn
	if isolate_progress and playtest_start == 1:
		_place_at_slider()
	$Camera2D.offset = Vector2.ZERO
	exit_gate.set_open(baseline_exit)
	_door("p2_defense_isolation_gate").set_open(false)
	map.set_service_passage_state(map.ServicePassage.OPEN if state.hatch_open else (map.ServicePassage.REVEALED if state.first_fall else map.ServicePassage.CONCEALED))
	_update_camera()
	$Camera2D.reset_smoothing()
	defense.reset_motion()
	$BackgroundMusic.stop()

func _retry_spawn() -> Vector2:
	if checkpoint_beacons.has(state.checkpoint):
		return checkpoint_beacons[state.checkpoint].global_position
	if state.checkpoint == "return":
		return anchor("ScatterCheckpoint")
	return first_fall_spawn.global_position if state.first_fall else anchor("PlayerSpawn")

func _snapshot_world() -> Dictionary:
	var units: Array = []
	for unit in enemies:
		units.append({"id":String(unit.entity_id),"health":unit.health,"position":[unit.global_position.x,unit.global_position.y]})
	return {"units":units,"gate":authorized_gate.is_open,"exit":exit_gate.is_open}

func _restore_baseline() -> void:
	for saved in state.baseline.get("units",[]):
		if not saved is Dictionary or not saved.get("position") is Array or saved.position.size()!=2: continue
		for i in range(enemies.size()):
			var unit = enemies[i]
			if String(unit.entity_id) != saved.get("id",""): continue
			var snapshot: Dictionary = unit.get_combat_state()
			snapshot.health = clampi(int(saved.get("health",unit.max_health)),0,unit.max_health)
			snapshot.alive = snapshot.health > 0
			snapshot.position = Vector2(float(saved.position[0]),float(saved.position[1]))
			if snapshot.alive and unit is CharacterBody2D and unit != demo_cleaner \
					and _partition_overlaps(unit, snapshot.position, true):
				snapshot.position = unit.home
			unit.restore_combat_state(snapshot)
			baselines[i] = {"position":snapshot.position,"state":snapshot.duplicate(true)}
	exit_gate.set_open(state.baseline.get("exit",false))

func _begin_workshop_trip() -> void:
	busy = true
	hero().pulse_gun.cancel()
	var candidate := state.duplicate(true)
	candidate.baseline = _snapshot_world()
	candidate.room = "workshop"
	var loader = preload("res://scenes/gameplay/spine_flow_loading.gd").new()
	loader.name = "EntryLoading"
	loader.source = self
	loader.payload = {"state":candidate,"path":save_path,"data":save_data.duplicate(true),"health":hero().health,"isolated":isolate_progress or save_path.is_empty()}
	get_tree().root.add_child(loader)
	loader.begin("res://scenes/gameplay/spine_workshop_visit.tscn")

func _can_stand_at(destination: Vector2, collision_mask: int) -> bool:
	if not map.is_walkable_point(destination): return false
	var feet := hero().get_node("CollisionShape2D") as CollisionShape2D
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = feet.shape
	query.transform = feet.global_transform.translated(destination - hero().global_position)
	query.collision_mask = collision_mask
	return get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()

func finish_flow_transfer(payload: Dictionary) -> bool:
	if not _can_stand_at(hero().global_position, 1): return false
	state.room = "spine"
	hero().health = clampi(int(payload.get("health",hero().max_health)),1,hero().max_health)
	if not _save_progress(false): return false
	if state.assembled:
		_say(REFILL_HINT, preload("res://assets/audio/voices/deity/a72.wav"))
	return true

func flow_transfer_cancelled() -> void:
	busy = false
	_start_spine_music()
	if thorax_transfer_pending:
		thorax_transfer_pending = false
		thorax_exit_retry_blocked = true
		hero().controls_enabled = not hero().is_dead
		_show_status_message("胸腔载入失败，离开出口后可再次进入。", 5.0)

func _save_progress(show_result: bool = true) -> bool:
	if not story_ready: return true
	state.ammo = hero().pressure
	var candidate := save_data.duplicate(true)
	candidate.achievements = menus.saved_achievement_ids()
	candidate.snapshot = _capture_room_snapshot(hero())
	var result := FLOW.save(save_path,candidate,state)
	if result == OK:
		save_data = candidate
		if show_result and not save_path.is_empty():
			_show_status_message("旅程已保存。")
	else:
		_show_status_message("存档失败，请检查磁盘空间或文件权限。")
	return result == OK


func _restore_room_snapshot(_player: Node2D, snapshot: Dictionary) -> void:
	if story_ready:
		_stop_story()
		deity_radio.clear()
	# The base restores before the story's extra sentry, gates and defense exist.
	pending_live_snapshot = snapshot.duplicate(true)

func _capture_room_snapshot(player: Node2D) -> Dictionary:
	var snapshot := super._capture_room_snapshot(player)
	var gate_state := {}
	for gate in doors:
		gate_state[gate.get_meta("stable_id","")] = {"open":gate.is_open,"aperture":gate.aperture,"opening":gate.opening}
	snapshot.room["story_gates"] = gate_state
	snapshot.room["story_defense"] = defense.capture_journey_state()
	snapshot.room["story_runtime"] = {"protocol_suspended": protocol_suspended,
		"record_cued": record_cued, "patrol_intro_seen": patrol_intro_seen, "patrol_reminder_pending": patrol_reminder_pending,
		"guard_patrol_time": guard_patrol_time, "guard_formation": GUARD_FORMATION_VERSION, "guard_alerted": guard_alerted,
		"hauler_first_active": hauler_first.active, "hauler_second_combat": hauler_second.owns_story_checkpoint()}
	return snapshot

func _partition_overlaps(actor: Node2D, position: Vector2, include_far_side := false) -> bool:
	var feet: CircleShape2D = actor.get_node("CollisionShape2D").shape
	var clearance: float = authorized_gate.size.x * 0.5 + feet.radius
	var along: float = authorized_gate.to_local(position).x
	return along >= -clearance and (include_far_side or along <= clearance)

func _update_saved_guard_positions(snapshot: Dictionary, runtime: Dictionary, old_passage: bool) -> Dictionary:
	var old_formation: bool = runtime.get("guard_formation", 0) != GUARD_FORMATION_VERSION
	var shifted: bool = not state.receipt_learned and runtime.get("observation_layout", 0) == SHIFTED_CLEANER_LAYOUT
	if not old_formation and not shifted and not old_passage:
		return snapshot
	var updated := snapshot.duplicate(true)
	var progress := 1.0 - absf(1.0 - _guard_patrol_cycle())
	for unit in enemies:
		if not unit is CharacterBody2D or unit == demo_cleaner:
			continue
		var origin: Vector2 = unit.get_meta("story_patrol_home", unit.home)
		var patrol_position := origin - F * GUARD_PATROL_DISTANCE * progress
		var saved: Dictionary = updated.enemies.get(String(unit.entity_id), {})
		if saved.is_empty():
			if old_formation and unit.state == unit.State.PATROL:
				unit.global_position = patrol_position
			continue
		var crossed: bool = old_passage and saved.health > 0 \
			and _partition_overlaps(unit, JOURNEY.SNAPSHOT.vector(saved.global_position), true)
		if crossed or (shifted and unit.entity_id in SHIFTED_CLEANERS):
			saved.global_position = JOURNEY.SNAPSHOT.pack_vector(origin)
		elif old_formation and saved.health > 0 and saved.state == unit.State.PATROL:
			saved.global_position = JOURNEY.SNAPSHOT.pack_vector(patrol_position)
	return updated

func _apply_live_snapshot(snapshot: Dictionary) -> void:
	var runtime: Dictionary = snapshot.room.get("story_runtime",{})
	resume_hauler_second_combat = state.assembled and not _hauler_second_done() \
		and runtime.get("hauler_second_combat", false) == true
	if resume_hauler_second_combat:
		snapshot = JOURNEY.SNAPSHOT.with_player_spawn(snapshot, hauler_second.story_checkpoint_spawn())
		snapshot.projectiles = []
	if not state.hauler_first_cleared and runtime.get("hauler_first_active", false) == true:
		snapshot = JOURNEY.SNAPSHOT.with_player_spawn(snapshot, hauler_first.retry_position())
		snapshot.projectiles = []
	var patrol_time: Variant = runtime.get("guard_patrol_time", 0.0)
	guard_patrol_time = fposmod(float(patrol_time), GUARD_PATROL_CYCLE) if JOURNEY.SNAPSHOT.number(patrol_time) else 0.0
	var partition: Dictionary = snapshot.room.get("story_gates", {}).get("p2_authorized_door", {})
	var old_passage: bool = partition.get("open", false) == true or partition.get("opening", false) == true
	if old_passage:
		var position := JOURNEY.SNAPSHOT.vector(snapshot.player.global_position)
		if _partition_overlaps(hero(), position):
			var safe_reader := "ProtocolTransferReceiver" if authorized_gate.to_local(position).x >= 0.0 else "ProtocolGateReader"
			snapshot = JOURNEY.SNAPSHOT.with_player_spawn(snapshot, interaction_points[safe_reader].global_position)
			snapshot.player.gun = snapshot.player.get("gun", {}).duplicate()
			snapshot.player.gun["state"] = hero().pulse_gun.State.IDLE
	snapshot = _update_saved_guard_positions(snapshot, runtime, old_passage)
	super._restore_room_snapshot(hero(),snapshot)
	for gate in doors:
		if gate == authorized_gate: continue
		var saved: Dictionary = snapshot.room.get("story_gates",{}).get(gate.get_meta("stable_id",""),{})
		if saved.is_empty(): continue
		gate.set_open(saved.get("open",false)==true)
		if JOURNEY.SNAPSHOT.number(saved.get("aperture")): gate.aperture = clampf(float(saved.aperture),0,1)
		gate.opening = saved.get("opening",false)==true and not gate.is_open
	if snapshot.room.get("story_defense") is Dictionary:
		defense.restore_journey_state(snapshot.room.story_defense)
	protocol_suspended = runtime.get("protocol_suspended",
		runtime.get("rail_suspended", runtime.get("saved_receipt", false))) == true
	var legacy_alert: bool = not hero().has_protocol and _in_guard_patrol_area(hero().global_position)
	guard_alerted = runtime.get("guard_alerted", legacy_alert) == true
	if not guard_alerted:
		for unit in enemies:
			if (unit is CharacterBody2D and unit.health > 0
					and (unit.web_phase != 0 or unit.state in [unit.State.CHASE, unit.State.WARNING, unit.State.ATTACK])):
				unit.web_phase = 0
				unit.begin_recovery()
				unit.update_visuals()
	for silk in get_tree().get_nodes_in_group("b_cleaner_webs"):
		if silk.source == demo_cleaner or (not guard_alerted and is_ancestor_of(silk)):
			silk.spent = true
			silk.queue_free()
	record_cued = runtime.get("record_cued", false) == true
	patrol_intro_seen = runtime.get("patrol_intro_seen", false) == true
	patrol_reminder_pending = runtime.get("patrol_reminder_pending", false) == true

func on_entry_revealed() -> void:
	if not story_ready:
		return
	_start_spine_music()
	if hero().is_dead:
		if state.first_fall:
			menus.show_death(state.checkpoint != "entry")
		else:
			_on_player_died()
		return
	var spawn_beacon := checkpoint_beacons[FLOW.SPAWN_CHECKPOINT]
	spawn_beacon.check_contact(hero().global_position, state.checkpoint != FLOW.SPAWN_CHECKPOINT)


func _start_spine_music() -> void:
	if not story_ready:
		return
	spine_music.reveal()
	_update_spine_music()

func _update_spine_music() -> void:
	if hero().is_dead:
		return
	var cue := MUSIC.Cue.EXPLORATION
	if hauler_first.active:
		cue = MUSIC.Cue.FIRST
	elif hauler_second.story_active:
		match hauler_second.stage:
			HAULER_SECOND.Stage.CLIMB: cue = MUSIC.Cue.FINAL_ARRIVAL
			HAULER_SECOND.Stage.COMBAT:
				var barrage = hauler_second.barrage
				cue = MUSIC.Cue.FINAL_COMBAT
				if barrage.state in [&"crawl_to_mount", &"assembly"]:
					cue = MUSIC.Cue.FINAL_ARRIVAL
				elif barrage.state in [&"finisher_ready", &"finisher"]:
					cue = MUSIC.Cue.FINISHER
	_footsteps.set_boss_battle(cue in [MUSIC.Cue.FIRST, MUSIC.Cue.FINAL_ARRIVAL, MUSIC.Cue.FINAL_COMBAT])
	spine_music.set_cue(cue)

func _finish_level() -> void:
	if busy or not _hauler_second_done(): return
	var completed_before: bool = state.completed
	# No return route from Thorax. Carry missed parts through the exit as well.
	var collected_before: bool = state.hauler_parts_collected
	state.hauler_parts_collected = true
	state.completed = true
	if not _save_progress(false):
		state.hauler_parts_collected = collected_before
		state.completed = completed_before
		thorax_exit_retry_blocked = true
		return
	menus.unlock_achievement("spine_complete")
	if isolate_progress:
		_talk("输能脊柱 · 试玩完成", ["系统|输能脊柱 · 试玩完成。", "小一|胸腔就在前面了。"], _return_title)
		return
	_begin_thorax_transfer()


func _begin_thorax_transfer() -> void:
	busy = true
	thorax_transfer_pending = true
	var player = hero()
	player.controls_enabled = false
	player.velocity = Vector2.ZERO
	player.pulse_gun.cancel()
	var loader := preload("res://scenes/gameplay/spine_flow_loading.gd").new()
	loader.source = self
	var data := save_data.duplicate()
	loader.payload = {"path": save_path, "data": data, "state": state,
		"health": player.health, "attack_mode": player.selected_mode}
	var transition := preload("res://scenes/ui/intro_cutscene/level_transition.gd").new()
	transition.destination_path = JOURNEY.THORAX
	transition.destination_loader = loader
	transition.video_path = "res://assets/video/spine_to_thorax.ogv"
	get_tree().root.add_child(transition)
