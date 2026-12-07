extends Node2D
## Bind the authored first encounter to the story room's existing map and player.

signal finished

const ARENA := preload("res://scenes/gameplay/spine_hauler_first_arena.tscn")
const HAULER := preload("res://tests/manual/b_combat/spine_hauler/map_hauler.gd")
const BOSS_BODY_LAYER := 6
const SHAKE_SECONDS := 0.30

var arena: Node2D
var boss: HAULER
var encounter: Node2D
var combat: Node2D
var active := false

var _map: Node2D
var _player: CharacterBody2D
var _valve: StaticBody2D
var _prior_player_mask := false
var _camera_blend := 0.0
var _camera_focus := Vector2.ZERO
var _shake_left := 0.0


func configure(map: Node2D, player: CharacterBody2D) -> void:
	_map = map
	_player = player
	_valve = map.get_node("Covers/Valve0/Body")
	arena = ARENA.instantiate()
	add_child(arena)
	encounter = arena.get_node("Encounter")
	combat = arena.get_node("Combat")
	boss = HAULER.new()
	boss.name = "Hauler"
	add_child(boss)
	boss.encounter_finished.connect(_finish)
	boss.armored_obstacle_contact.connect(func(frontal: bool):
		_shake_left = maxf(_shake_left, 0.24 if frontal else 0.11))
	encounter.ground_contact.connect(func(_at: Vector2): _shake_left = SHAKE_SECONDS)
	reset()


func reset() -> void:
	_release_player_collision()
	boss.set_physics_process(false)
	boss.setup(arena, _map, _player, _valve, false)
	_camera_blend = 0.0
	_shake_left = 0.0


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
	return true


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
	if boss.phase == boss.Phase.WITHDRAW:
		return "回流清运机正在撤出甲板"
	if combat.state == combat.Step.ARMORED:
		var maximum: int = boss.first_charge.REQUIRED_VALVE_HITS
		var instruction := "方向已锁定，向侧面闪开" if boss.first_charge.locked else "引导清运机撞向阀体"
		return "%s · 装甲 %d/%d" % [instruction, maximum - boss.first_charge.valve_hits, maximum]
	return "头甲破损 · 攻击机身" if combat.vulnerable else "头甲正在开裂"


func _finish() -> void:
	_release_player_collision()
	boss.set_physics_process(false)
	finished.emit()


func _release_player_collision() -> void:
	if active:
		_player.set_collision_mask_value(BOSS_BODY_LAYER, _prior_player_mask)
	active = false
