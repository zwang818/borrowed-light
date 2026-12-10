extends Node2D
## Bind the authored first encounter to the story room's existing map and player.

signal finished

const ARENA := preload("res://scenes/gameplay/spine_hauler_first_arena.tscn")
const HAULER := preload("res://tests/manual/b_combat/spine_hauler/map_hauler.gd")
const FIRST_HEALTH_HUD := preload("res://scenes/gameplay/spine_hauler_first_health_hud.gd")
const BOSS_BODY_LAYER := 6
const SHAKE_SECONDS := 0.30
const BRIEFING_STEP_SECONDS := 2.0
const BRIEFING_STEP_ONE_TEXT := "引导清运机撞击墙壁或障碍物，撞击三次破除头部保护壳"
const BRIEFING_STEP_TWO_TEXT := "冲锋方向锁定时，立即向侧面闪开，\n让它撞击墙壁或障碍物以破除头部保护壳"

enum Briefing { PENDING, STEP_ONE, STEP_TWO, DONE }

var arena: Node2D
var boss: HAULER
var encounter: Node2D
var combat: Node2D
var health_hud: FIRST_HEALTH_HUD
var active := false

var _map: Node2D
var _player: CharacterBody2D
var _valve: StaticBody2D
var _prior_player_mask := false
var _camera_blend := 0.0
var _camera_focus := Vector2.ZERO
var _shake_left := 0.0
var _briefing_stage: Briefing = Briefing.PENDING
var _briefing_left := 0.0


func configure(map: Node2D, player: CharacterBody2D) -> void:
	process_physics_priority = 1
	_map = map
	_player = player
	_valve = map.get_node("Covers/Valve0/Body")
	arena = ARENA.instantiate()
	add_child(arena)
	encounter = arena.get_node("Encounter")
	combat = arena.get_node("Combat")
	combat.show_world_health = false
	boss = HAULER.new()
	boss.name = "Hauler"
	add_child(boss)
	boss.encounter_finished.connect(_finish)
	boss.armored_obstacle_contact.connect(func(frontal: bool):
		_shake_left = maxf(_shake_left, 0.24 if frontal else 0.11))
	encounter.ground_contact.connect(func(_at: Vector2): _shake_left = SHAKE_SECONDS)
	var health_layer := CanvasLayer.new()
	health_layer.name = &"FirstHaulerHealthCanvas"
	health_layer.layer = 2
	add_child(health_layer)
	health_hud = FIRST_HEALTH_HUD.new()
	health_hud.name = &"FirstHaulerHealth"
	health_hud.configure_first(combat.combat_health, HAULER.FIRST_CHARGE.REQUIRED_ARMOR_HITS)
	health_layer.add_child(health_hud)
	_player.died.connect(health_hud.hide)
	reset()


func reset() -> void:
	_release_player_collision()
	set_process(false)
	health_hud.reset()
	boss.set_physics_process(false)
	boss.setup(arena, _map, _player, _valve, false)
	_briefing_stage = Briefing.PENDING
	_briefing_left = 0.0
	_camera_blend = 0.0
	_shake_left = 0.0


func _physics_process(delta: float) -> void:
	if not active:
		return
	if _briefing_stage == Briefing.PENDING and boss.phase == boss.Phase.WATCH:
		_briefing_stage = Briefing.STEP_ONE
		_briefing_left = BRIEFING_STEP_SECONDS
		boss.set_physics_process(false)
		_player.controls_enabled = false
		_player.velocity = Vector2.ZERO
		_player.pulse_gun.cancel()
		return
	if _briefing_stage == Briefing.STEP_ONE:
		_briefing_left -= delta
		if _briefing_left <= 0.0:
			_briefing_stage = Briefing.STEP_TWO
			_briefing_left = BRIEFING_STEP_SECONDS
		return
	if _briefing_stage == Briefing.STEP_TWO:
		_briefing_left -= delta
		if _briefing_left <= 0.0:
			_briefing_stage = Briefing.DONE
			boss.set_physics_process(true)
			if not _player.is_dead:
				_player.controls_enabled = true


func try_begin() -> bool:
	if active or boss.phase != boss.Phase.WAIT or not _player.controls_enabled:
		return false
	if not encounter.is_triggered(_player.global_position):
		return false
	_prior_player_mask = _player.get_collision_mask_value(BOSS_BODY_LAYER)
	_player.set_collision_mask_value(BOSS_BODY_LAYER, true)
	active = true
	boss.set_physics_process(true)
	boss.begin()
	set_process(true)
	return true


func _process(_delta: float) -> void:
	if _player.is_dead or _briefing_stage != Briefing.DONE \
		or boss.phase in [boss.Phase.ENTER, boss.Phase.WITHDRAW, boss.Phase.DONE]:
		health_hud.hide()
	elif combat.vulnerable and combat.health > 0:
		health_hud.show_body(combat.health)
	elif combat.state in [combat.Step.ARMORED, combat.Step.BREAK]:
		var charge := boss.first_charge
		health_hud.show_armor(charge.armor_remaining(), charge.locked)
	else:
		health_hud.hide()


func contains(at: Vector2) -> bool:
	return combat._inside(at)


func retry_position() -> Vector2:
	return arena.get_node("Spawn").global_position


func apply_camera(camera: Camera2D, delta: float) -> void:
	var cutscene: bool = active and encounter.stage != encounter.Stage.QUIET
	if cutscene:
		var marker: Marker2D = encounter.entry_camera if encounter.stage == encounter.Stage.ENTRY else encounter.exit_camera
		_camera_focus = marker.global_position
	_camera_blend = move_toward(_camera_blend, 1.0 if cutscene else 0.0, delta * 3.7)
	camera.global_position = camera.global_position.lerp(_camera_focus, _camera_blend)
	camera.zoom *= lerpf(1.0, 0.89, _camera_blend)
	_shake_left = maxf(_shake_left - delta, 0.0)
	camera.offset = Vector2(3.3, -5.8) * (_shake_left / SHAKE_SECONDS) * cos(_shake_left * 117.0)


func status_text() -> String:
	if boss.phase == boss.Phase.ENTER:
		return "管道深处传来机械声"
	if boss.phase == boss.Phase.WITHDRAW or combat.retreat_requested or combat.state == combat.Step.RETREAT:
		return "回流清运机正在撤出甲板"
	if _briefing_stage == Briefing.STEP_ONE:
		return BRIEFING_STEP_ONE_TEXT
	if _briefing_stage == Briefing.STEP_TWO:
		return BRIEFING_STEP_TWO_TEXT
	if health_hud.visible:
		return ""
	if combat.state == combat.Step.ARMORED:
		var charge := boss.first_charge
		return "已撞击 %d / %d 次" % [charge.armor_hits, charge.REQUIRED_ARMOR_HITS]
	return "头部保护壳已破除 · 攻击机身" if combat.vulnerable else "头部保护壳正在破裂"


func _finish() -> void:
	_release_player_collision()
	set_process(false)
	health_hud.reset()
	boss.set_physics_process(false)
	finished.emit()


func _release_player_collision() -> void:
	if active:
		_player.set_collision_mask_value(BOSS_BODY_LAYER, _prior_player_mask)
	active = false
