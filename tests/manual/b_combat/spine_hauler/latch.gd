extends Area2D

signal struck(slot: int, burst: int)

var slot := 0
var health := 1
var exposed := false
var radius := 13.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0
	monitoring = false
	monitorable = false
	var shape := CircleShape2D.new()
	shape.radius = radius
	var collider := CollisionShape2D.new()
	collider.shape = shape
	add_child(collider)


func arm(index: int, hp: int) -> void:
	slot = index
	health = hp
	set_exposed(false)


func set_exposed(value: bool) -> void:
	exposed = value and health > 0
	set_deferred("collision_layer", 4 if exposed else 0)


func apply_damage(amount: int) -> void:
	_damage(amount, 0)


func receive_scatter_hit(amount: int, burst: int) -> void:
	_damage(amount, burst)


func _damage(amount: int, burst: int) -> void:
	if not exposed or health <= 0:
		return
	health = maxi(0, health - amount)
	if health == 0:
		set_exposed(false)
		struck.emit(slot, burst)
