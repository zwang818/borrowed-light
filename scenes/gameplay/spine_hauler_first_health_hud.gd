extends "res://scenes/gameplay/spine_hauler_health_hud.gd"
## Replace the armor plates with the body meter only when the head armor opens.

const RADIO := preload("res://scenes/gameplay/spine_deity_radio.gd")
const ARMOR_SHELL := Color("#2a3437")
const ARMOR_EDGE := Color("#738687")
const PLATE_LIGHT := Color("#c1dad6")
const PLATE_MID := Color("#89a5a4")
const PLATE_SHADE := Color("#455c65")
const PLATE_SPENT := Color("#3b3136")
const PLATE_CRACK := Color("#a08480")
const PLATE_GAP := 5.0

var armor_remaining := -1
var _armor_capacity := 0


func configure_first(body_capacity: int, armor_capacity: int) -> void:
	configure(body_capacity, [])
	_armor_capacity = armor_capacity


func reset() -> void:
	super.reset()
	armor_remaining = -1


func show_armor(remaining: int) -> void:
	var plates_changed := armor_remaining != remaining
	armor_remaining = remaining
	show()
	if plates_changed:
		# Keep the objective visible independently of the one-shot audio cue.
		set_tactical_prompt(RADIO.LURE if remaining > 0 else RADIO.EXPOSED)
		queue_redraw()


func show_body(body: int) -> void:
	if visible and armor_remaining < 0 and health == body:
		return
	if armor_remaining >= 0:
		armor_remaining = -1
		health = body
		_trail_health = body
	_update_health(body)
	set_tactical_prompt(RADIO.EXPOSED)
	set_process(_hit_left > 0.0)
	queue_redraw()


func _draw() -> void:
	if armor_remaining >= 0:
		_draw_frame("装甲 %d / %d" % [armor_remaining, _armor_capacity], ARMOR_SHELL, ARMOR_EDGE)
		_draw_armor()
	else:
		_draw_frame("机体 %d / %d" % [health, _maximum_health])
		_draw_cells()
	_draw_prompt(91)


func _draw_armor() -> void:
	var width := (BAR_WIDTH - (_armor_capacity - 1) * PLATE_GAP) / _armor_capacity
	for index in _armor_capacity:
		var x := -BAR_WIDTH * 0.5 + index * (width + PLATE_GAP)
		var plate := PackedVector2Array([
			Vector2(x, 46), Vector2(x + width, 46), Vector2(x + width, 54),
			Vector2(x + width - 3, 57), Vector2(x + 3, 57), Vector2(x, 54),
		])
		if index >= armor_remaining:
			draw_colored_polygon(plate, PLATE_SPENT)
			var crack := Vector2(x + width * 0.5, 47)
			draw_polyline(PackedVector2Array([
				crack + Vector2(3, 0), crack + Vector2(-3, 4),
				crack + Vector2(2, 6), crack + Vector2(-4, 9),
			]), PLATE_CRACK, 1.0, true)
		else:
			draw_polygon(plate, PackedColorArray([
				PLATE_MID, PLATE_MID, PLATE_SHADE, PLATE_SHADE, PLATE_SHADE, PLATE_SHADE,
			]))
			draw_rect(Rect2(x, 46, width, 1), PLATE_LIGHT)
			draw_rect(Rect2(x + 6, 50, 2, 3), PLATE_LIGHT)
			draw_rect(Rect2(x + width - 8, 50, 2, 3), PLATE_LIGHT)
