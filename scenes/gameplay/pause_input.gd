extends Node
## Routes the gameplay modal shortcuts even while the scene tree is paused.

const BINDINGS := preload("res://scenes/gameplay/input_bindings.gd")

var target: Node


func _input(event: InputEvent) -> void:
	# Cutscenes and loading own input, including the loader's Return screen.
	if not is_instance_valid(target) or get_tree().has_group(&"achievement_toast_cover"): return
	if event.is_action_pressed("pause"):
		target.call("_toggle_pause")
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(BINDINGS.INVENTORY) and target.has_method("_toggle_inventory"):
		if target.call("_toggle_inventory"):
			get_viewport().set_input_as_handled()
