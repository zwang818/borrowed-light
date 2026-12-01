extends "res://scenes/player/xiaoyi_journey_player.gd"

## Only the independent graybox grants scatter before its story evolution.
func _ready() -> void:
	scatter_unlocked = true
	super._ready()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_1 or event.physical_keycode == KEY_2:
			set_attack_mode(AttackMode.LASER if event.physical_keycode == KEY_1 else AttackMode.SCATTER)
			get_viewport().set_input_as_handled()
			return
	# Leave the independent graybox's R reset available.
	if not event.is_action_pressed(INPUT_BINDINGS.SWITCH_ARM):
		super._unhandled_input(event)
