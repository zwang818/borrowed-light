extends Node
## A standalone F6 art bench. All symbols, hints and bindings stay outside the texture sheets.

const MEMORY := preload("breaker_memory.gd")
const BREAKER := "bench"

@onready var panel = $PowerCalibrator
@onready var ground: ColorRect = $Background
@onready var info: Label = $Overlay/Result
var _light := false
var _gray := false
var unlocked := false
var progress_file := "user://power_calibrator_bench.cfg"


func _ready() -> void:
	panel.powered.connect(_on_power)
	panel.closed.connect(_on_closed)
	unlocked = MEMORY.unlocked(progress_file, BREAKER)
	_set_ground()
	if unlocked:
		info.text = "已校准   E  开启照明"
	else:
		_open()


func _set_ground() -> void:
	ground.color = Color("24696c") if _light and not panel.is_open() else (Color("919191") if _gray else Color.BLACK)


func _open() -> void:
	if _light or panel.is_open():
		return
	if unlocked:
		_light = true
		_set_ground()
		info.text = "照明已开启   P  熄灯"
	elif panel.open_panel():
		info.text = "三轮校准"


func _on_power() -> void:
	unlocked = true
	MEMORY.store(progress_file, BREAKER, true)
	_light = true
	info.text = "F17  ·  通电"


func _on_closed(ok: bool) -> void:
	_set_ground()
	info.text = "已接通   P  熄灯" if ok and _light else "已取消   E  再试"


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_E:
			_open()
		KEY_G:
			_gray = not _gray
			_set_ground()
		KEY_1, KEY_2, KEY_3:
			var reel: int = event.physical_keycode - KEY_1
			if panel.get_reel_state(reel) == &"roll":
				panel.stop_reel(reel)
			else:
				panel.restart_reel(reel)
		KEY_LEFT, KEY_RIGHT:
			var reel: int = panel.current_reel()
			if reel >= 0:
				panel.stop_reel(reel)
				var offset := 1 if event.physical_keycode == KEY_RIGHT else -1
				panel.set_roll_frame(reel, posmod(panel.get_roll_frame(reel) + offset, 24))
		KEY_P:
			panel.reset_panel()
			_light = false
			_set_ground()
			if event.shift_pressed:
				unlocked = false
				MEMORY.store(progress_file, BREAKER, false)
			if unlocked:
				info.text = "已校准   E  开启照明"
			else:
				_open()
		_:
			return
	get_viewport().set_input_as_handled()
