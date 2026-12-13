extends "../../combat_art/art_room.gd"
## Compatibility preset for the old F6 bookmark. The shared room owns all input.


func _enter_tree() -> void:
	# The inherited scene applies its exported default after _init.
	start_point = STARTS.Start.MAINTENANCE
