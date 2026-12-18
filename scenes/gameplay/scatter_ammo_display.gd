extends "res://scenes/gameplay/hud_status_panel.gd"

const SHELL := [
	"000111000", "001333100", "012322210", "012322210",
	"012222210", "012222210", "012222210", "014444410",
	"014344410", "145555541", "111111111",
]
const LOADED_COLORS := [
	Color.TRANSPARENT, Color("72867e"), Color("d99564"), Color("f1d6a3"), Color("9e6549"), Color("bb9972"),
]
const EMPTY_COLORS := [
	Color.TRANSPARENT, Color("566d66"), Color("16292e"), Color("24383a"), Color("203638"), Color("344b4d"),
]
const PIXEL := 2.0
var _remaining := 0
var _capacity := 0

func _ready() -> void:
	super._ready()
	_setup_header("右臂弹量")

func attach_above_health(health: Control) -> void:
	hide()
	health.add_child(self)
	set_anchors_preset(Control.PRESET_TOP_WIDE)
	offset_left = 0.0
	offset_right = 0.0
	offset_top = -90.0
	offset_bottom = -8.0

func set_ammo(remaining: int, capacity: int, available: bool) -> void:
	visible = available
	if not available or (remaining == _remaining and capacity == _capacity):
		return
	_remaining = remaining
	_capacity = capacity
	value_label.text = "%d / %d" % [remaining, capacity]
	queue_redraw()

func _draw() -> void:
	super._draw()
	draw_rect(Rect2(16, 33, size.x - 32, 1), Color("30494c"))
	# The practice arena supplies eight charges. Keep the original spacing
	# for regular inventory sizes and only tighten it for the larger rack.
	var pitch := mini(34, floori((size.x - 36 - 9 * PIXEL) / maxi(1, _capacity - 1)))
	for slot in _capacity:
		var origin := Vector2(18 + slot * pitch, 44)
		var palette := LOADED_COLORS if slot < _remaining else EMPTY_COLORS
		for y in SHELL.size():
			var row: String = SHELL[y]
			for x in row.length():
				var color_index := int(row[x])
				if color_index != 0:
					draw_rect(Rect2(origin + Vector2(x, y) * PIXEL, Vector2.ONE * PIXEL), palette[color_index])
