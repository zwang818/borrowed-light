extends "res://scenes/gameplay/spine_flow_player.gd"

const NIGHT_CLEANER_DAMAGE := 1
const PARALYSIS_TIME := 0.30
const PARALYSIS_SPARKS_PATH := "res://scenes/enemies/night_cleaner/night_cleaner_paralysis.tscn"
signal weapon_noise(at: Vector2)

@onready var _paralysis_effect: PackedScene = load(PARALYSIS_SPARKS_PATH)
var _paralysis_left := 0.0
var _paralysis_sparks: Node2D


func _ready() -> void:
	super._ready()
	died.connect(clear_paralysis)


func fire_scatter(direction: Vector2) -> bool:
	if not super.fire_scatter(direction):
		return false
	weapon_noise.emit(global_position)
	return true


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not is_paralyzed():
		return
	_paralysis_left = maxf(0.0, _paralysis_left - delta)
	if is_zero_approx(_paralysis_left):
		clear_paralysis()


func map_movement_direction(direction: Vector2) -> Vector2:
	return Vector2.ZERO if is_paralyzed() else super.map_movement_direction(direction)


func is_paralyzed() -> bool:
	return _paralysis_left > 0.0


func apply_night_cleaner_hit() -> bool:
	var previous_health := health
	apply_damage(NIGHT_CLEANER_DAMAGE)
	if health == previous_health:
		return false
	apply_paralysis()
	return true


func apply_paralysis() -> void:
	if is_dead:
		return
	clear_paralysis()
	_paralysis_left = PARALYSIS_TIME
	velocity = Vector2.ZERO
	_paralysis_sparks = _paralysis_effect.instantiate() as Node2D
	_paralysis_sparks.name = "ParalysisSparks"
	add_child(_paralysis_sparks)


func clear_paralysis() -> void:
	_paralysis_left = 0.0
	if is_instance_valid(_paralysis_sparks):
		remove_child(_paralysis_sparks)
		_paralysis_sparks.queue_free()
	_paralysis_sparks = null


func restore_player(location: Vector2, checkpoint_health: int, retained_weapons: Array) -> void:
	clear_paralysis()
	super.restore_player(location, checkpoint_health, retained_weapons)
