extends "map_hauler.gd"

const HEAVY_CLAW_VISUAL := preload("heavy_claw_visual.gd")


func _ready() -> void:
	visual.free()
	visual = HEAVY_CLAW_VISUAL.new()
	super._ready()


func _physics_process(dt: float) -> void:
	if is_instance_valid(player) and player.is_dead and is_instance_valid(first_fight):
		if first_fight.state == first_fight.Step.OPENING_CLAW:
			first_fight.advance(dt)
		else:
			first_fight.opening_claw.fade(dt)
		return
	super._physics_process(dt)
