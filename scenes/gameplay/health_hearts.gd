extends "res://scenes/gameplay/hud_status_panel.gd"
## Pure HUD view: one mechanical heart per HP at the default capacity.
## Fractional snapshots are supported visually; this component never deals damage.
const PARAMETERS := preload("res://scenes/weapons/combat_parameters.gd")
const MASK := [
	"0011100011100", "0111110111110", "1111111111111",
	"1111111111111", "1111111111111", "0111111111110",
	"0011111111100", "0001111111000", "0000111110000",
	"0000011100000", "0000001000000",
]
var current_health := float(PARAMETERS.PLAYER_HEALTH)
var maximum_health := float(PARAMETERS.PLAYER_HEALTH)
var _initialized := false
var _damage_remaining := 0.0
var _pulse_time := 0.0
var _status: Label

func _ready() -> void:
	super._ready()
	custom_minimum_size = Vector2(252, 82)
	_setup_header("机体耐久")
	_status = _label("", Vector2(160, 42), 12, Color("9fbcb4"))
	_status.size = Vector2(76, 22)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_refresh_labels()

func set_health(value: float, maximum: float) -> void:
	maximum = maxf(maximum, 1)
	value = clampf(value, 0, maximum)
	if _initialized and is_equal_approx(value, current_health) and is_equal_approx(maximum, maximum_health):
		return
	if _initialized and value < current_health:
		_damage_remaining = 0.3
	elif value >= current_health:
		_damage_remaining = 0.0
	current_health = value
	maximum_health = maximum
	_initialized = true
	_refresh_labels()
	queue_redraw()

func heart_count() -> int:
	return clampi(ceili(maximum_health), 1, 6)

func heart_fill(index: int) -> float:
	var capacity := maximum_health / heart_count()
	return clampf((current_health - index * capacity) / capacity, 0, 1)

func _refresh_labels() -> void:
	if not is_instance_valid(value_label):
		return
	value_label.text = "HP %s / %s" % [str(current_health).trim_suffix(".0"), str(maximum_health).trim_suffix(".0")]
	_status.text = "离线" if current_health <= 0 else ("危急" if current_health <= 1 else "稳定")
	_status.modulate = Color("f1aa83") if current_health <= 1 else Color.WHITE

func _process(delta: float) -> void:
	if current_health > 0 and current_health <= 1:
		_pulse_time += delta
		queue_redraw()
	if _damage_remaining > 0:
		_damage_remaining = maxf(0, _damage_remaining - delta)
		queue_redraw()

func _occupied(x: int, y: int) -> bool:
	return x >= 0 and x < 13 and y >= 0 and y < MASK.size() and MASK[y][x] == "1"

func _draw_heart(origin: Vector2, fill: float, pixel: float) -> void:
	var core := Color("d99564")
	if current_health > 0 and current_health <= 1:
		core = core.lerp(Color("f2b37b"), (sin(_pulse_time * TAU * 0.8) + 1) * 0.12)
	if _damage_remaining > 0:
		core = core.lerp(Color("ffe2b1"), _damage_remaining / 0.3)
	var split := roundi(13 * fill)
	for y in MASK.size():
		for x in 13:
			if not _occupied(x, y):
				continue
			var border := not _occupied(x - 1, y) or not _occupied(x + 1, y) or not _occupied(x, y - 1) or not _occupied(x, y + 1)
			var color := Color("72867e") if border else Color("16292e")
			if border and y > 5:
				color = Color("3f5759")
			if not border and x < split:
				color = core.darkened(0.22 if y > 5 else 0)
				if y == 2 and x in [2, 3, 8, 9]:
					color = Color("f1d6a3")
			draw_rect(Rect2(origin + Vector2(x, y) * pixel, Vector2.ONE * pixel), color)
	# Tiny casing fasteners reinforce the mechanical rather than organic shape.
	for x in [2, 10]:
		draw_rect(Rect2(origin + Vector2(x, 3) * pixel, Vector2.ONE * pixel), Color("a9b3a0"))

func _draw() -> void:
	super._draw()
	draw_rect(Rect2(16, 33, size.x - 32, 1), Color("30494c"))
	var count := heart_count()
	var pixel := 2.0
	var pitch := 13 * pixel + (8 if count <= 4 else 6)
	for i in count:
		_draw_heart(Vector2(18 + i * pitch, 44), heart_fill(i), pixel)
