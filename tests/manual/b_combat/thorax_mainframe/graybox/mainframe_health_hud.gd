extends "res://scenes/gameplay/spine_hauler_health_hud.gd"
## Keep the Spine meter's screen layout, type treatment, hit trail and reset.
## Remaining health runs right to left across the four systems of the gate.

const B := preload("../four_phase/balance.gd")
const SHELL := Color("10213b")
const SHELL_EDGE := Color("516c92")
const VOID_CELL := Color("070e1d")
const METAL := Color("38659c")
const DEEP := Color("204477")
const RIM := Color("9fc7eb")
const GLINT := Color("ffe1a3")


func _ready() -> void:
	super._ready()
	_bold.base_font = SPINE_THEME.default_font


func show_battle_hp(hp: Vector2i) -> void:
	if hp.y != _maximum_health:
		configure(hp.y, [B.OVERLOAD_AT, B.CORE_HP, B.CORE_HP + B.PALM_HP + 2])
	if health == hp.x and (visible or hp.x == 0):
		return
	if not visible:
		_trail_health = hp.x
	_update_health(hp.x)
	set_process(_hit_left > 0.0)
	queue_redraw()
	if health == 0:
		_victory_fade = create_tween()
		_victory_fade.tween_interval(HIT_SECONDS)
		_victory_fade.tween_property(self, "modulate:a", 0.0, 0.24)
		_victory_fade.tween_callback(hide)


func _scale_factor() -> float:
	return minf(clampf(size.x / 1152.0, 0.78, 1.25), size.y / 600.0)


func caption_top() -> float:
	return ceilf(61.0 * _scale_factor())


func _draw() -> void:
	if _maximum_health <= 0:
		return
	var scale_factor := _scale_factor()
	draw_set_transform(Vector2(roundf(size.x * 0.5), -8 * scale_factor), 0, Vector2.ONE * scale_factor)
	_draw_text(_bold, Vector2(-245, 36), "胸腔维护总机", 19, Color("e3efff"))
	var count := "机体 %d / %d" % [health, _maximum_health]
	var font := SPINE_THEME.default_font
	var count_width := font.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	_draw_text(font, Vector2(244 - count_width, 36), count, 14, Color("bfd8f1"))
	var shell := PackedVector2Array([
		Vector2(-250, 43), Vector2(250, 43), Vector2(250, 48),
		Vector2(242, 61), Vector2(-242, 61), Vector2(-250, 48),
	])
	draw_colored_polygon(shell, SHELL)
	shell.append(shell[0])
	draw_polyline(shell, SHELL_EDGE, 1.0, true)
	_draw_cells()


func _draw_cells() -> void:
	var gap := (_maximum_health - 1) * CELL_SPACING + _phase_breaks.size() * PHASE_SPACING
	var width := (BAR_WIDTH - gap) / _maximum_health
	var x := -BAR_WIDTH * 0.5
	for i in _maximum_health:
		if i in _phase_breaks:
			draw_rect(Rect2(x + 1.5, 46, 1, 11), Color("819bbb"))
			x += PHASE_SPACING
		var cell := Rect2(x, 47, width, 9)
		if i < health:
			var blue := METAL.lerp(DEEP, float(i) / _maximum_health)
			draw_polygon(PackedVector2Array([
				cell.position, Vector2(cell.end.x, cell.position.y), cell.end, Vector2(x, cell.end.y),
			]), PackedColorArray([blue.lightened(0.19), blue.lightened(0.19), blue, blue]))
			draw_rect(Rect2(x, 47, width, 1), RIM)
		else:
			var flash := minf(_hit_left / 0.18, 1.0) if i < _trail_health else 0.0
			draw_rect(cell, VOID_CELL.lerp(Color("c78642"), flash))
			draw_rect(Rect2(x, 47, width, 1), Color("213452").lerp(GLINT, flash))
		x += width + CELL_SPACING
