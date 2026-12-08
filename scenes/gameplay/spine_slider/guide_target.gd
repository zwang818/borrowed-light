extends StaticBody2D

signal destroyed

var durability := 2

func apply_damage(amount: int) -> void:
	if durability <= 0:
		return
	durability -= amount
	if durability <= 0:
		destroyed.emit()
