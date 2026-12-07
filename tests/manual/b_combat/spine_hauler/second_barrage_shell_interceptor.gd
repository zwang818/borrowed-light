extends Node2D
## Exposes a flying shell's occupied segment to scatter fragments for the current tick.

var intercept: Callable
var radius := 8.0
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _until := 1.0
var _frame := -1
var _retired := false


func _ready() -> void:
	add_to_group(&"scatter_fragment_interceptors")


func present_step(from: Vector2, to: Vector2, until: float = 1.0) -> void:
	_from = from
	_to = to
	_until = until
	_frame = Engine.get_physics_frames()


func scatter_intercept_fraction(from: Vector2, to: Vector2, fragment_step: float) -> float:
	if _retired or fragment_step <= 0.0:
		return -1.0
	var current := _frame == Engine.get_physics_frames()
	var shell_step := _until if current else 1.0
	var overlap := minf(shell_step, fragment_step)
	if overlap <= 0.0:
		return -1.0
	var shell_start := _from if current else _to
	var relative_start := from - shell_start
	if relative_start.length_squared() <= radius * radius:
		return 0.0
	var relative_end := from.lerp(to, overlap / fragment_step) - shell_start.lerp(_to, overlap / shell_step)
	if relative_start.is_equal_approx(relative_end):
		return -1.0
	var fraction := Geometry2D.segment_intersects_circle(relative_start, relative_end, Vector2.ZERO, radius)
	return fraction * overlap / fragment_step if fraction >= 0.0 else -1.0


func receive_scatter_contact(amount: int, burst: int, at: Vector2, normal: Vector2) -> bool:
	return amount > 0 and not _retired and intercept.is_valid() and intercept.call(burst, at, normal)


func retire() -> void:
	_retired = true
	remove_from_group(&"scatter_fragment_interceptors")
	queue_free()
