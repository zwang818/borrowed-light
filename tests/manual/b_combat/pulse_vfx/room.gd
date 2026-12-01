extends "res://tests/manual/b_combat/combat_test.gd"

const DIRECTIONAL_GUN := preload("res://scenes/weapons/directional_pulse/gun.gd")
const FLOOR_ART := preload("res://scenes/levels/abdomen/abdomen_floor_art.gd")
const HIT_FLASH_SECONDS := 0.04
const STATIONS := {
	KEY_4: ["贴身", Vector2(300, 430), Vector2(360, 430)],
	KEY_5: ["远射", Vector2(245, 485), Vector2(448, 485)],
	KEY_6: ["贴墙", Vector2(355, 240), Vector2(560, 500)],
	KEY_7: ["空射", Vector2(245, 485), Vector2(560, 560)],
}

@onready var player := $SpawnPoints/PlayerSpawn/Player
@onready var cleaner := $SpawnPoints/CleanerSpawn/Cleaner
@onready var sentry := $SpawnPoints/SentrySpawn/Sentry

var trial_gun: DIRECTIONAL_GUN
var trial_floor: Node2D
var station := "自由试射"


func _ready() -> void:
	player.equip_revised_weapons(self)
	trial_gun = player.pulse_gun
	player.selected_mode = player.AttackMode.LASER
	player.controls_enabled = false
	install_trial_floor()
	for enemy in [cleaner, sentry]:
		install_hit_flash_timer(enemy)
	await super._ready()
	player.controls_enabled = true
	player.update_combat_mode()


func install_hit_flash_timer(enemy: Node) -> void:
	# Fixed stations stop enemy AI, so their hit flashes need a separate clock.
	var timer := Timer.new()
	timer.one_shot = true
	timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	add_child(timer)
	timer.timeout.connect(func():
		enemy.hurt_flash = 0.0
		enemy.update_visuals()
	)
	enemy.health_changed.connect(func(current: int, _maximum: int):
		if current > 0 and enemy.hurt_flash > 0.0:
			timer.start(HIT_FLASH_SECONDS)
		else:
			timer.stop()
	)


func install_trial_floor() -> void:
	trial_floor = FLOOR_ART.new()
	trial_floor.name = "PulseTrialAbdomenPlates"
	trial_floor.size = Vector2(960, 640)
	trial_floor.z_index = -1
	add_child(trial_floor)
	$Floor.hide()
	$Grid.hide()


func select_station(key: int) -> void:
	var selected: int = player.selected_mode
	reset_test_combat()
	var placement: Array = STATIONS[key]
	station = placement[0]
	cleaner.set_physics_process(false)
	sentry.set_physics_process(false)
	player.global_position = placement[1]
	player.selected_mode = selected
	player.update_combat_mode()
	cleaner.global_position = placement[2]


func reset_test_combat() -> void:
	super.reset_test_combat()
	player.selected_mode = player.AttackMode.LASER
	player.update_combat_mode()
	station = "自由试射"
	cleaner.set_physics_process(true)
	sentry.set_physics_process(true)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if trial_gun.map_bounds.has_area() and STATIONS.has(event.physical_keycode):
			select_station(event.physical_keycode)
			get_viewport().set_input_as_handled()
			return
	super._unhandled_input(event)


func _process(_delta: float) -> void:
	var weapon := "机械折角脉冲"
	var status := "按住左键蓄力 · 松手发射 · 满 0.8 秒自动发射"
	if player.selected_mode == player.AttackMode.SCATTER:
		weapon = "重弹散射"
		status = "左键发射重弹"
		if player.scatter_remaining > 0.0:
			status = "散射冷却 %.2f 秒" % player.scatter_remaining
	else:
		if trial_gun.state == trial_gun.State.CHARGING:
			status = "蓄力 %.2f 秒 · 射程 %.0f" % [trial_gun.CHARGE_DURATION - trial_gun.remaining, trial_gun.directional_range()]
		elif trial_gun.last_wave_damage > 0:
			status = "上一发伤害 %d · 清扫者耐久 %d / %d" % [trial_gun.last_wave_damage, cleaner.health, cleaner.max_health]
		elif trial_gun.last_shot_reach > 0.0:
			status = "本发射程 %.0f · 松手发射 · 满蓄自动发射" % trial_gun.last_shot_reach
	if player.is_dead:
		status = "已停机 · 按 R 重置"
	elif player.has_protocol:
		status = "协议启用 · 按 P 退出"
	$TestOverlay/WeaponStatus.text = "%s · %s\n%s\n1 左臂 · 2 右臂 · R 重置 · P 协议\n4 贴身 · 5 远射 · 6 贴墙 · 7 空射" % [weapon, station, status]
