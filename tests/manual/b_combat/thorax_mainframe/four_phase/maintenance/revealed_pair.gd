extends Node2D
## Only this fight can permanently burn out the two cleaners' camouflage.
## The protocol advances both enemies from its own physics clock.

const CLEANER := preload("revealed_cleaner.tscn")
const UNIT := preload("revealed_cleaner.gd")
const LINK := preload("link_field.gd")
const LOCK_INTERVAL := 1.9

var units: Array[UNIT] = []
var link := LINK.new()
var _boss
var _released := false
var _exposed := false
var attacks_allowed := true
var _lock_left := 0.0
var _priority := 0


func setup(boss: Node2D) -> void:
	_boss = boss
	name = "RevealedPair"
	for i in 2:
		var unit := CLEANER.instantiate() as UNIT
		unit.name = "WestCleaner" if i == 0 else "EastCleaner"
		unit.stalk_speed = 105.0 if i == 0 else 88.0
		unit.reserve_attack = _reserve_attack.bind(i)
		unit.attack_contact.connect(_on_contact)
		unit.conductor_lost.connect(_lost_partner)
		add_child(unit)
		units.append(unit)
	add_child(link)
	link.setup(boss, units)


func reset() -> void:
	link.reset()
	attacks_allowed = true
	_released = false
	_exposed = false
	_lock_left = 0.0
	_priority = 0
	for unit in units:
		unit.deactivate()
	if is_instance_valid(_boss.player):
		_boss.player.clear_paralysis()


func power_down() -> void:
	link.reset()
	_exposed = false
	_lock_left = 0.0
	for unit in units:
		unit.power_down()
	if is_instance_valid(_boss.player):
		_boss.player.clear_paralysis()


func collapse(elapsed: float, delta: float) -> void:
	for i in units.size():
		units[i].settle(maxf(0.0, elapsed - 0.09 * i), delta)


func release_pair() -> void:
	if _released:
		return
	_released = true
	# Use the two grilles on the row away from Xiao Yi, clear of the giant hands.
	var player: Node2D = _boss.player
	var row := "South" if player.global_position.y < _boss.room.arena_bounds.get_center().y else "Center"
	for i in units.size():
		var grate := _boss.room.map.get_node("Art/" + row + ("WestVent" if i == 0 else "EastVent")) as Sprite2D
		var origin := grate.to_global(grate.get_rect().get_center())
		# The west vent sits against the console. The torso needs room above its feet.
		if row == "Center":
			origin.y += 24.0
		units[i].release_from(player, origin, _boss.room.arena_bounds, _boss.effects)


func reveal() -> void:
	if not _released or _exposed:
		return
	_exposed = true
	_lock_left = 0.6
	for unit in units:
		unit.reveal()


func living() -> int:
	var count := 0
	for unit in units:
		if unit.health > 0:
			count += 1
	return count


func tick(delta: float) -> void:
	if not _exposed:
		return
	_lock_left = maxf(0.0, _lock_left - delta)
	if link.step(delta, attacks_allowed and living() == 2):
		# A shared cast owns both actors; neither can also swing its baton.
		_lock_left = maxf(_lock_left, 0.48)
		return
	var first := _priority
	for i in 2:
		units[(first + i) % 2].advance(delta)
		# A fatal strike may have synchronously reset the protocol.
		if not _exposed:
			return


func attacking() -> bool:
	if link.is_displaying():
		return true
	for unit in units:
		if unit.health > 0 and unit.get_encounter_state() in [unit.WINDUP, unit.STRIKE]:
			return true
	return false


func _lost_partner() -> void:
	if link.is_displaying():
		link.break_link()
		_lock_left = 0.64
		_boss.room.show_intro_line("电场已断开", 1.0)


func _reserve_attack(index: int) -> bool:
	if not attacks_allowed or _lock_left > 0.0 or attacking():
		return false
	_lock_left = LOCK_INTERVAL
	_priority = 1 - index
	return true


func _on_contact(_at: Vector2) -> void:
	if _exposed and not _boss.player.is_dead and _boss.player.apply_night_cleaner_hit():
		_boss.room.request_shake(2.2, 0.12)
