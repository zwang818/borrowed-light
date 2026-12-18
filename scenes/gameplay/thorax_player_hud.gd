extends RefCounted
## One mounting point for the exploration room, mainframe journey and F6 arena.
const HEARTS := preload("health_hearts.gd")
const AMMO := preload("scatter_ammo_display.gd")


static func install(hud: CanvasLayer, player: CharacterBody2D) -> AMMO:
	var health := HEARTS.new()
	health.name = "PlayerDurability"
	health.theme = preload("spine_flow_theme.tres")
	hud.add_child(health)
	health.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	health.offset_left = 20.0
	health.offset_right = 20.0 + health.custom_minimum_size.x
	health.offset_top = -20.0 - health.custom_minimum_size.y
	health.offset_bottom = -20.0
	health.set_health(player.health, player.max_health)
	player.health_changed.connect(health.set_health)
	var ammo := AMMO.new()
	ammo.name = "RightArmPressure"
	ammo.attach_above_health(health)
	return ammo
