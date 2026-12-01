extends AnimatableBody2D

# Layer 6 blocks the player. Layer 3 stops an actual shot on the armored shell.
const SOLID := 32
const ARMOR := 4

var radius := 20.0
var hull := CircleShape2D.new()
var bridge_shape := CapsuleShape2D.new()
var bridge := CollisionShape2D.new()
var bridge_active := false
var solid := false
var player_passable := false
var flash := 0.0
var first_fight: Node
var health: int:
	get:
		return first_fight.health if is_instance_valid(first_fight) else 0


func _ready() -> void:
	sync_to_physics = false
	collision_layer = 0
	collision_mask = 0
	hull.radius = radius
	var collider := CollisionShape2D.new()
	collider.shape = hull
	add_child(collider)
	bridge.shape = bridge_shape
	bridge.disabled = true
	add_child(bridge)


func resize_hull(next_radius: float) -> void:
	radius = next_radius
	hull.radius = radius


func update_bridge(previous: Node2D, width: float) -> void:
	var active: bool = previous != null and previous.solid and solid
	if bridge_active != active:
		bridge_active = active
		bridge.set_deferred("disabled", not active)
	if not active:
		return
	var span := to_local(previous.global_position)
	bridge.position = span * 0.5
	bridge.rotation = span.angle() - PI / 2.0
	bridge_shape.radius = width * 0.5
	bridge_shape.height = span.length() + width


func set_solid(value: bool) -> void:
	if solid == value:
		return
	solid = value
	_update_layers()


func set_player_passable(value: bool, immediate := false) -> void:
	if player_passable == value:
		return
	player_passable = value
	_update_layers(immediate)


func _update_layers(immediate := false) -> void:
	var layers := SOLID | ARMOR if solid and not player_passable else 0
	if immediate:
		collision_layer = layers
	else:
		set_deferred("collision_layer", layers)


func apply_damage(amount: int) -> void:
	receive_scatter_hit(amount, 0)


func receive_scatter_hit(amount: int, burst: int) -> void:
	if player_passable:
		return
	flash = 0.085
	if is_instance_valid(first_fight):
		first_fight.hit_shell(self, amount, burst)
