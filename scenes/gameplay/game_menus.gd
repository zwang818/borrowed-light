extends CanvasLayer
## Menus keep processing while their sibling gameplay nodes are paused.

signal retry_requested
signal restart_level_requested
signal title_requested

enum Page { CLOSED, PAUSE, SETTINGS, ACHIEVEMENTS, DEATH }
enum RecoveryPhase { IDLE, FALLING, WAITING, RESTORING, WAKING }
const UI_FX := preload("res://scenes/ui/projection_audio.gd")
const PREFS := preload("res://scenes/ui/user_settings.gd")
const SETTINGS_VIEW := preload("res://scenes/gameplay/pause_settings_view.gd")
const TOAST_SCRIPT := preload("res://scenes/gameplay/achievement_toasts.gd")
const OPTICAL := preload("res://scenes/gameplay/optical_ui.gd")
const PROJECTION := preload("res://scenes/gameplay/projection_menu.gd")
const UI_THEME := preload("res://scenes/gameplay/gameplay_ui_theme.tres")
const SHUTDOWN_VISUAL := preload("res://scenes/player/xiaoyi_shutdown_visual.gd")
const SHUTDOWN_AUDIO := preload("res://assets/audio/mechanicals/xiaoyi_shutdown.wav")
const FALL_SECONDS := 1.32
const STOPPED_HOLD_SECONDS := 0.28
const DEATH_MENU_FADE_SECONDS := 0.27
const WAKE_SECONDS := 0.57
static var _toasts: CanvasLayer
static var _journey_achievements: Dictionary = {}

const DEFINITIONS := {
	"first_weapon": {"title": "借来一束光", "description": "首次完成脉冲机械臂制造", "flavor": "昏暗里亮起的第一道光，握稳了。", "group": "第一关", "stars": 1},
	"first_terminal": {"title": "重新连接", "description": "首次激活腹腔检修终端", "flavor": "密码拼齐的那一刻，门后也有了回音。", "group": "第一关", "stars": 1},
	"first_clear": {"title": "清理完成", "description": "首次击败房间内所有敌人", "flavor": "通道终于安静下来了。", "group": "第一关", "stars": 2},
	"first_exit": {"title": "继续前行", "description": "首次抵达腹腔出口", "flavor": "真正的路，从走出这一层才刚开始。", "group": "第一关", "stars": 1},
	"first_web": {"title": "友好邻居？", "description": "首次击破一处室内蛛网", "flavor": "你的邻居可能不这么想。", "group": "第一关", "stars": 1},
	"web_sweeper": {"title": "接受失败的 man", "description": "在一次房间挑战中清除全部室内蛛网", "flavor": "蛛网：你清高，你了不起。", "group": "第一关", "stars": 2},
	"first_retry": {"title": "问题不大，重启一下", "description": "首次死亡后选择重试房间", "flavor": "不是坏了，是在更新。", "group": "第一关", "stars": 1},
	"workshop_reader": {"title": "我是谁？说明书呢", "description": "首次查看小房间操作台的制造记录", "flavor": "出厂设置里，会有答案吗？", "group": "第一关", "stars": 1},
	"duct_traveler": {"title": "这班地铁有点窄", "description": "首次通过已解锁管道传送", "flavor": "本次列车，不提供座位。", "group": "第一关", "stars": 1},
	"duct_network": {"title": "地下交通管理员", "description": "解锁腹腔全部三个管道口", "flavor": "路是自己一个个开出来的。", "group": "第一关", "stars": 2},
	"clean_clear": {"title": "保修期内", "description": "在一次房间挑战中不受伤并击败全部清扫者", "flavor": "外壳无划痕，售后很满意。", "group": "第一关", "stars": 3},
	"abdomen_boss_no_hit": {"title": "拔掉电源", "description": "全程不受伤击败腹腔守护者", "flavor": "省电模式，强制生效。", "group": "第一关", "stars": 3},
	"spine_hatch": {"title": "盖板之下", "description": "打开入口防线的检修盖板", "flavor": "正门太热情，还是走下面吧。", "group": "第二关", "stars": 1},
	"spine_record": {"title": "提前预约", "description": "读完侧路的旧记录", "flavor": "返程的时间，竟然比求救还要早。", "group": "第二关", "stars": 1},
	"spine_receipt": {"title": "维护回执", "description": "按清扫者的路线移动方块并接入维护协议", "flavor": "只要装得够像，自己人就不会拦你。", "group": "第二关", "stars": 2},
	"spine_quiet_transfer": {"title": "静默通行", "description": "未惊动巡逻队，借维护协议传送到门后掩体", "flavor": "别回头，假装自己只是个例行巡检员。", "group": "第二关", "stars": 2},
	"spine_scatter_assembled": {"title": "第二只手", "description": "在腹腔制造台装配散弹机械臂", "flavor": "现在左右开弓了。", "group": "第二关", "stars": 1},
	"spine_refill": {"title": "脊液满载", "description": "在脊液取液台完成右臂补能", "flavor": "压力拉满，感觉右臂都有劲了。", "group": "第二关", "stars": 1},
	"spine_patrol_clear": {"title": "巡逻清零", "description": "在一次挑战中击败检修区的 7 只巡逻清扫者", "flavor": "既然不让过，那就全下班吧。", "group": "第二关", "stars": 3},
	"spine_complete": {"title": "脊柱贯通", "description": "抵达胸腔入口，完成第二关", "flavor": "长廊尽头，离声音又近了一步。", "group": "第二关", "stars": 1},
	"spine_hauler_no_retry": {"title": "掩体还在", "description": "击败第二关回流清运机炮阵战，且全程不触发阵亡重试", "flavor": "火力再猛，也没能把我逼退半步。", "group": "第二关", "stars": 3},
	"spine_hauler_no_hit": {"title": "借光不沾尘", "description": "全程不受伤完成回流清运机炮阵战", "flavor": "红线划得挺好看，可惜一条没蹭到。", "group": "第二关", "stars": 4},
	"thorax_light_repel": {"title": "黑暗怕光，我不怕", "description": "在胸腔首次拉下区域电闸，借灯光逼退暗夜清扫者", "flavor": "它缩回管道的样子，其实有点礼貌。", "group": "第三关", "stars": 1},
	"thorax_twin_escort": {"title": "并肩而行", "description": "唤醒孪生机并护送她安全进入隔离舱，接通左桥片", "flavor": "这次，终于不是一个人走这段路了。", "group": "第三关", "stars": 1},
	"thorax_all_lights": {"title": "长明胸腔", "description": "校准并拉亮胸腔内全部 4 处区域灯光电闸", "flavor": "既然怕黑，就把整层灯都打开。", "group": "第三关", "stars": 2},
	"thorax_emergency_drip": {"title": "应急输液", "description": "在右臂脊液耗尽的状态下，启动应急滴注并点亮发电罐", "flavor": "哪怕一滴不剩，也总还有备用方案。", "group": "第三关", "stars": 2},
	"thorax_perfect_calibrator": {"title": "一气呵成", "description": "单次电闸校准中，三组滚轮零失误一次锁齐", "flavor": "手稳得不像刚跑完马拉松的机体。", "group": "第三关", "stars": 2},
	"thorax_cooling_optimal": {"title": "精确配比", "description": "仅用最短 6 步完成双罐冷却调配，量出恰好 4 升脊液", "flavor": "5 升和 3 升怎么凑出 4 升？小学奥数救了我。", "group": "第三关", "stars": 3},
	"thorax_gantry_optimal": {"title": "步步到位", "description": "不重置货箱、在最优 4 步内操控检修吊臂移开重型挡板", "flavor": "蓝翔毕业证，今天先发给你。", "group": "第三关", "stars": 3},
	"thorax_escort_no_hit": {"title": "护她周全", "description": "护送孪生机前往隔离舱期间，小一全程不受伤", "flavor": "有我在前面挡着，谁也别想碰她。", "group": "第三关", "stars": 3},
	"thorax_boss_clear": {"title": "终局关机", "description": "击败胸腔维护总机，解除核心大门的封锁", "flavor": "维护协议已终止，现在轮到我们做决定了。", "group": "第三关", "stars": 1},
	"thorax_boss_no_repair": {"title": "拒绝返修", "description": "在胸腔维护总机第三形态中，打断全部抢修锁扣，不让任意手臂重启", "flavor": "坏了就是坏了，不许现场打补丁。", "group": "第三关", "stars": 3},
	"thorax_boss_no_hit": {"title": "完美停机", "description": "全程不受任何伤害，击败胸腔维护总机全部四个形态", "flavor": "四重协议？抱歉，今天不想加班。", "group": "第三关", "stars": 4},
	"core_ending_sync": {"title": "借来的光，一起看", "description": "抵达核心并完成同步，带神明走出地下", "flavor": "这次不用传照片了，你可以自己看。", "group": "第三关", "stars": 1},
}

var achievements: Dictionary = _journey_achievements.get_or_add("", {})
var achievement_progress: Dictionary = {}

var page: Page = Page.CLOSED
var death_at_checkpoint := false
var death_retry_hint := ""
var death_retry_shortcut: Shortcut
var recovery_player: CharacterBody2D
var recovery_phase := RecoveryPhase.IDLE
var _recovery_revision := 0
var _recovery_tween: Tween
var _recovery_shade: ColorRect
var _death_visual: Node2D
var _shutdown_pose: SHUTDOWN_VISUAL
var _shutdown_sound: AudioStreamPlayer
var _portrait_live: Control
var _portrait_lost: Control
var _offline_pose: SHUTDOWN_VISUAL
var _portrait: VBoxContainer
var _location: Label
var _health: Label
var _content: VBoxContainer
var _overlay: Control
var _panel: PROJECTION
var _manual_list: VBoxContainer
var _manual_detail: VBoxContainer
var _selected_id := ""
var _manual_summary: Label
var _manual_progress: ProgressBar
var _search_text := ""
var _filter_index := 0
var settings_path := PREFS.DEFAULT_PATH
var _settings_view: SETTINGS_VIEW
var _settings_tab := 0


func set_achievement_progress(id: String, current: int, maximum: int) -> void:
	if not DEFINITIONS.has(id) or maximum <= 0:
		return
	var snapshot := Vector2i(clampi(current, 0, maximum), maximum)
	if achievement_progress.get(id) == snapshot:
		return
	achievement_progress[id] = snapshot
	if page == Page.ACHIEVEMENTS:
		_refresh_handbook()


func bind_achievement_journey(path: String, save_data: Dictionary = {}) -> void:
	achievements = _journey_achievements.get_or_add(path, {})
	if path.is_empty():
		return
	var saved_ids: Variant = save_data.get("achievements")
	if saved_ids is Array:
		for id in saved_ids:
			if id is String:
				unlock_achievement(id, false)
		return
	# Older journeys only saved story milestones. Restore the awards those fields prove.
	if save_data.get("pulse_learned", false) == true:
		unlock_achievement("first_weapon", false)
	if save_data.get("workshop_seen", false) == true:
		unlock_achievement("workshop_reader", false)
	var room: Dictionary = save_data.get("snapshot", {}).get("room", {})
	if save_data.get("first_level_cleared", false) == true:
		unlock_achievement("first_exit", false)
		unlock_achievement("first_terminal", false)
	elif room.get("terminal_activated", false) == true:
		unlock_achievement("first_terminal", false)
	var ducts: Array = save_data.get("ducts", [])
	if "duct_arrival" in ducts and "duct_weapon" in ducts and "duct_exit" in ducts:
		unlock_achievement("duct_network", false)


func saved_achievement_ids() -> Array[String]:
	var result: Array[String] = []
	for id in DEFINITIONS:
		if achievements.get(id, false):
			result.append(id)
	return result


func reset_journey_achievements() -> void:
	achievements.clear()
	_toasts.reset_notifications()


static func forget_journey(path: String) -> void:
	_journey_achievements.erase(path)


func _ready() -> void:
	add_to_group(&"journey_pause_menus")
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	if not is_instance_valid(_toasts):
		_toasts = TOAST_SCRIPT.new()
		_toasts.name = "AchievementNotifications"
		get_tree().root.add_child.call_deferred(_toasts)
	_overlay = Control.new()
	_overlay.theme = UI_THEME
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay)
	OPTICAL.backdrop(_overlay)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(center)
	_panel = PROJECTION.new()
	center.add_child(_panel)
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 14)
	var body := HBoxContainer.new()
	_panel.add_child(body)
	body.add_child(_content)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_portrait = VBoxContainer.new()
	_portrait.custom_minimum_size.x = 488
	_portrait.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(_portrait)
	_location = _manual_text("", 16, OPTICAL.MUTED)
	_location.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_portrait.add_child(_location)
	_portrait_live = OPTICAL.portrait(_portrait)
	_portrait_lost = OPTICAL.dial(_portrait, 326)
	_offline_pose = SHUTDOWN_VISUAL.new()
	_portrait_lost.add_child(_offline_pose)
	_offline_pose.pose_at(SHUTDOWN_VISUAL.STOPPED_TIME)
	_portrait_lost.resized.connect(_position_offline_pose)
	_health = _manual_text("", 15, OPTICAL.MUTED)
	_portrait.add_child(_health)
	_overlay.hide()
	_recovery_shade = ColorRect.new()
	_recovery_shade.color = Color(0.008, 0.016, 0.024, 0.0)
	_recovery_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_recovery_shade)
	_recovery_shade.hide()
	_shutdown_sound = AudioStreamPlayer.new()
	_shutdown_sound.stream = SHUTDOWN_AUDIO
	_shutdown_sound.volume_db = -5.0
	if AudioServer.get_bus_index("SFX") >= 0:
		_shutdown_sound.bus = &"SFX"
	add_child(_shutdown_sound)


func _input(event: InputEvent) -> void:
	if recovery_phase in [RecoveryPhase.FALLING, RecoveryPhase.RESTORING, RecoveryPhase.WAKING]:
		get_viewport().set_input_as_handled()
		return
	if page == Page.SETTINGS and is_instance_valid(_settings_view):
		if _settings_view.capture_event(event) or _settings_view.handle_scroll(event):
			get_viewport().set_input_as_handled()
		return
	if page != Page.ACHIEVEMENTS or not is_instance_valid(_manual_list):
		return
	var amount: float
	if event is InputEventPanGesture:
		amount = event.delta.y
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		amount = event.factor * (-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
	else:
		return
	var scroll := _manual_list.get_parent() as ScrollContainer
	if scroll.get_global_rect().has_point(event.position):
		var bar := scroll.get_v_scroll_bar()
		bar.value += amount * 24.0
		get_viewport().set_input_as_handled()


func consume_modal_input(event: InputEvent) -> bool:
	return page == Page.SETTINGS and is_instance_valid(_settings_view) and _settings_view.capture_event(event)


func has_open_popup() -> bool:
	return page == Page.SETTINGS and is_instance_valid(_settings_view) and _settings_view.popup_visible()


func toggle_pause() -> void:
	match page:
		Page.CLOSED:
			_show_page(Page.PAUSE)
			UI_FX.play(self, UI_FX.UNFOLD, -9.0)
		Page.PAUSE:
			close_and_resume()
		Page.SETTINGS:
			if is_instance_valid(_settings_view):
				if not _settings_view.waiting_action.is_empty():
					_settings_view.cancel_capture()
					return
				if _settings_view.popup_visible():
					return
				_settings_view.save_and_request_back()
			else:
				_show_page(Page.PAUSE)
		Page.ACHIEVEMENTS:
			_show_page(Page.PAUSE)
		Page.DEATH:
			pass


func show_death(at_checkpoint: bool = false, retry_hint: String = "") -> void:
	if recovery_phase != RecoveryPhase.IDLE:
		return
	death_at_checkpoint = at_checkpoint
	death_retry_hint = retry_hint
	_show_page(Page.DEATH)
	if is_instance_valid(recovery_player) and recovery_player.is_dead:
		_present_signal_loss()
	else:
		UI_FX.play(self, UI_FX.LOSS, -8.0)


func close_and_resume() -> void:
	if page == Page.PAUSE:
		UI_FX.play(self, UI_FX.FOLD, -12.0)
	page = Page.CLOSED
	_overlay.hide()
	# Room reset callbacks close their menus while the recovery owns the pause.
	if recovery_phase in [RecoveryPhase.RESTORING, RecoveryPhase.WAKING]:
		return
	_cancel_recovery()
	get_tree().paused = false


func _present_signal_loss() -> void:
	_set_death_buttons_enabled(false)
	_overlay.modulate.a = 0.0
	var revision := _start_shutdown()
	_recovery_tween.tween_property(_overlay, "modulate:a", 1.0, DEATH_MENU_FADE_SECONDS)
	var death_seconds := FALL_SECONDS + STOPPED_HOLD_SECONDS + DEATH_MENU_FADE_SECONDS
	await get_tree().create_timer(death_seconds, true).timeout
	if revision != _recovery_revision:
		return
	_overlay.modulate.a = 1.0
	recovery_phase = RecoveryPhase.WAITING
	_set_death_buttons_enabled(true)


func play_scripted_recovery(restore: Callable) -> bool:
	if recovery_phase != RecoveryPhase.IDLE or not is_instance_valid(recovery_player):
		return false
	get_tree().paused = true
	var revision := _start_shutdown()
	await get_tree().create_timer(FALL_SECONDS + STOPPED_HOLD_SECONDS, true).timeout
	if revision != _recovery_revision:
		return false
	return await _restore_after_shutdown(restore)


func _start_shutdown() -> int:
	recovery_phase = RecoveryPhase.FALLING
	_recovery_revision += 1
	add_to_group(&"achievement_toast_cover")
	_death_visual = recovery_player.get_node_or_null("Facing/XiaoyiCombatVisual")
	_recovery_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	if is_instance_valid(_death_visual):
		_shutdown_pose = SHUTDOWN_VISUAL.new()
		_shutdown_pose.has_laser = recovery_player.pulse_gun_equipped
		_shutdown_pose.has_scatter = recovery_player.scatter_unlocked
		var art_scale: float = _death_visual.display_height / 207.0
		_shutdown_pose.scale = Vector2.ONE * art_scale
		_shutdown_pose.position = -SHUTDOWN_VISUAL.STANDING_FOOT * art_scale
		_shutdown_pose.z_index = _death_visual.z_index + 1
		recovery_player.add_child(_shutdown_pose)
		_death_visual.hide()
		_recovery_tween.tween_method(_shutdown_pose.pose_at, 0.0, SHUTDOWN_VISUAL.STOPPED_TIME, FALL_SECONDS)
	else:
		_recovery_tween.tween_interval(FALL_SECONDS)
	_shutdown_sound.play()
	# The chassis has landed. Cut the signal before the loss panel appears.
	_recovery_tween.tween_callback(func(): UI_FX.play(self, UI_FX.LOSS, -8.0))
	_recovery_tween.tween_interval(STOPPED_HOLD_SECONDS)
	return _recovery_revision


func _request_retry() -> void:
	if recovery_phase == RecoveryPhase.IDLE:
		retry_requested.emit()
		return
	if recovery_phase != RecoveryPhase.WAITING:
		return
	_set_death_buttons_enabled(false)
	await _restore_after_shutdown(func(): retry_requested.emit())


func _restore_after_shutdown(restore: Callable) -> bool:
	recovery_phase = RecoveryPhase.RESTORING
	var revision := _recovery_revision
	_recovery_shade.show()
	_recovery_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_recovery_tween.tween_property(_recovery_shade, "color:a", 1.0, 0.22)
	await get_tree().create_timer(0.22, true).timeout
	if revision != _recovery_revision:
		return false
	_recovery_shade.color.a = 1.0
	_overlay.hide()
	restore.call()
	get_tree().paused = true
	recovery_player.controls_enabled = false
	recovery_player.reset_physics_interpolation()
	var camera := get_viewport().get_camera_2d()
	if camera != null:
		camera.reset_smoothing()
		camera.reset_physics_interpolation()
		camera.force_update_scroll()
	if is_instance_valid(_death_visual):
		_death_visual.call("update_animation", 0.0, Vector2.ZERO, true)
		_death_visual.hide()
	# Show the restored camera for a rendered frame beneath the opaque cover.
	await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	if revision != _recovery_revision:
		return false
	recovery_phase = RecoveryPhase.WAKING
	UI_FX.play(self, UI_FX.RECONNECT, -10.0)
	_recovery_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_recovery_tween.set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_recovery_tween.tween_property(_recovery_shade, "color:a", 0.0, 0.47)
	if is_instance_valid(_shutdown_pose):
		_shutdown_pose.waking = true
		_recovery_tween.tween_method(_shutdown_pose.pose_at, SHUTDOWN_VISUAL.STOPPED_TIME, 0.0, WAKE_SECONDS)
	await get_tree().create_timer(WAKE_SECONDS, true).timeout
	if revision != _recovery_revision:
		return false
	_cancel_recovery()
	recovery_player.controls_enabled = true
	page = Page.CLOSED
	get_tree().paused = false
	return true


func _set_death_buttons_enabled(enabled: bool) -> void:
	var buttons := _content.find_children("*", "Button", false, false)
	for button in buttons:
		button.disabled = not enabled
	if enabled and not buttons.is_empty():
		buttons[0].grab_focus()


func _cancel_recovery() -> void:
	_recovery_revision += 1
	if _recovery_tween != null:
		_recovery_tween.kill()
	_shutdown_sound.stop()
	if is_instance_valid(_shutdown_pose):
		_shutdown_pose.hide()
		_shutdown_pose.queue_free()
	_shutdown_pose = null
	if is_instance_valid(_death_visual):
		_death_visual.show()
	_death_visual = null
	_overlay.modulate.a = 1.0
	_recovery_shade.color.a = 0.0
	_recovery_shade.hide()
	remove_from_group(&"achievement_toast_cover")
	recovery_phase = RecoveryPhase.IDLE


func unlock_achievement(id: String, announce: bool = true) -> bool:
	if not DEFINITIONS.has(id) or achievements.get(id, false):
		return false
	achievements[id] = true
	if announce:
		_toasts.show_achievement(id, DEFINITIONS[id], _completed_count(), DEFINITIONS.size())
	if page == Page.ACHIEVEMENTS:
		_refresh_handbook()
	return true


func _show_page(next_page: Page) -> void:
	if page == Page.SETTINGS and next_page != Page.SETTINGS and is_instance_valid(_settings_view):
		_settings_tab = _settings_view.active_tab
		_settings_view = null
	page = next_page
	var is_wide := page in [Page.ACHIEVEMENTS, Page.SETTINGS]
	_portrait.visible = not is_wide
	_portrait_live.visible = page == Page.PAUSE
	_portrait_lost.visible = page == Page.DEATH
	_content.alignment = BoxContainer.ALIGNMENT_CENTER
	_content.add_theme_constant_override("separation", 11 if page == Page.SETTINGS else (12 if page == Page.PAUSE else 14))
	_panel.custom_minimum_size.x = 1040 if is_wide else 942
	if is_wide:
		_panel.configure(PROJECTION.Kind.HANDBOOK)
		if page == Page.SETTINGS:
			var pad: StyleBoxEmpty = _panel.get_theme_stylebox("panel").duplicate()
			pad.content_margin_top = 18
			pad.content_margin_bottom = 18
			_panel.add_theme_stylebox_override("panel", pad)
	else:
		_panel.configure(PROJECTION.Kind.LOSS if page == Page.DEATH else PROJECTION.Kind.PAUSE)
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	_overlay.show()
	get_tree().paused = true
	match page:
		Page.PAUSE:
			_build_pause()
		Page.SETTINGS:
			_build_settings()
		Page.ACHIEVEMENTS:
			_build_handbook()
			_button("返回暂停菜单", func(): _show_page(Page.PAUSE))
		Page.DEATH:
			_build_loss()
	var first_button := _content.find_children("*", "Button", false, false)
	if not first_button.is_empty():
		first_button[0].call_deferred("grab_focus")


func _position_offline_pose() -> void:
	_offline_pose.position = _portrait_lost.size * 0.5 - Vector2(118, 123)


func _build_loss() -> void:
	_update_portrait()
	if is_instance_valid(recovery_player):
		_offline_pose.has_laser = recovery_player.pulse_gun_equipped
		_offline_pose.has_scatter = recovery_player.scatter_unlocked
		_offline_pose.queue_redraw()
	var title := _label("信号中断", 40, OPTICAL.WHITE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var signal_trace := Control.new()
	signal_trace.custom_minimum_size.y = 40
	signal_trace.mouse_filter = Control.MOUSE_FILTER_IGNORE
	signal_trace.draw.connect(OPTICAL.draw_signal_loss.bind(signal_trace))
	_content.add_child(signal_trace)
	var default_hint := "重试将回到存档点" if death_at_checkpoint else "重试将回到本房间入口"
	var hint := _label(death_retry_hint if not death_retry_hint.is_empty() else default_hint, 17, OPTICAL.MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	hint.custom_minimum_size.y = 44
	_menu_action("重试", "retry", _request_retry, death_retry_shortcut)
	_menu_action("返回首页", "home", func(): title_requested.emit())


func _update_portrait() -> void:
	match get_parent().scene_file_path.get_file():
		"abdomen_level.tscn", "spine_workshop_visit.tscn":
			_location.text = "01    腹腔"
		"spine_level.tscn", "spine_story_playtest.tscn":
			_location.text = "02    输能脊柱"
		"thorax_level.tscn", "thorax_finale.tscn":
			_location.text = "03    胸腔"
		"core_entry.tscn":
			_location.text = "04    核心"
		_:
			_location.text = ""
	var caption := "小一"
	if is_instance_valid(recovery_player) and "health" in recovery_player and "max_health" in recovery_player:
		caption += "      /      HP  %02d - %02d" % [recovery_player.health, recovery_player.max_health]
	_health.text = caption
	_health.add_theme_color_override("font_color", OPTICAL.ALERT if page == Page.DEATH else OPTICAL.MUTED)


func _build_pause() -> void:
	var title := _label("暂停", 38, OPTICAL.WHITE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var inset := StyleBoxEmpty.new()
	inset.content_margin_left = 49
	title.add_theme_stylebox_override("normal", inset)
	title.draw.connect(func():
		for x in [6, 18]:
			title.draw_rect(Rect2(x, 20, 4, 28), OPTICAL.LIGHT))
	title.custom_minimum_size.y = 62
	_update_portrait()
	_menu_action("继续游戏", "play", close_and_resume)
	_menu_action("重试本房间", "retry", func(): restart_level_requested.emit())
	_menu_action("设置与操作", "settings", func(): _show_page(Page.SETTINGS))
	_menu_action("成就手册", "medal", func(): _show_page(Page.ACHIEVEMENTS))
	_menu_action("返回首页", "home", func(): title_requested.emit())
	var hint := _label("Esc    继续游戏", 15, OPTICAL.MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT


func _menu_action(caption: String, symbol: String, callback: Callable, shortcut: Shortcut = null) -> void:
	var action := Button.new()
	action.text = caption
	action.shortcut = shortcut
	action.custom_minimum_size.y = 54 if page == Page.PAUSE else 60
	OPTICAL.action(action, symbol)
	action.pressed.connect(callback)
	_content.add_child(action)


func _build_settings() -> void:
	_settings_view = SETTINGS_VIEW.new()
	_content.add_child(_settings_view)
	_settings_view.setup(settings_path, _settings_tab)
	_settings_view.back_requested.connect(func(): _show_page(Page.PAUSE))


func _completed_count() -> int:
	var count := 0
	for id in DEFINITIONS:
		if achievements.get(id, false):
			count += 1
	return count


func _build_handbook() -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	_content.add_child(header)
	var emblem := PROJECTION.MEDAL.new()
	emblem.optical = true
	header.add_child(emblem)
	header.add_child(_manual_text("成就手册", 30, OPTICAL.WHITE))
	_manual_summary = _manual_text("", 16, Color("bed5d5"))
	_manual_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_manual_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header.add_child(_manual_summary)
	_manual_progress = ProgressBar.new()
	_manual_progress.custom_minimum_size = Vector2(186, 5)
	_manual_progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_manual_progress.show_percentage = false
	_manual_progress.max_value = DEFINITIONS.size()
	_manual_progress.add_theme_stylebox_override("background", _strip(Color("203941")))
	_manual_progress.add_theme_stylebox_override("fill", _strip(PROJECTION.CYAN))
	_manual_progress.draw.connect(_draw_progress_ticks.bind(_manual_progress))
	header.add_child(_manual_progress)
	var toolbar := HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 14)
	_content.add_child(toolbar)
	var group := ButtonGroup.new()
	for index in [0, 2, 1]:
		var tab := Button.new()
		tab.text = ["全部成就", "未解锁", "已解锁"][index]
		tab.toggle_mode = true
		tab.button_group = group
		tab.button_pressed = _filter_index == index
		tab.custom_minimum_size.x = 90
		tab.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		tab.add_theme_stylebox_override("hover", _strip(Color("14323c")))
		for state in ["pressed", "hover_pressed", "focus"]:
			tab.add_theme_stylebox_override(state, _underline())
		tab.add_theme_color_override("font_pressed_color", PROJECTION.CYAN)
		tab.pressed.connect(_filter_handbook.bind(index))
		toolbar.add_child(tab)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar.add_child(spacer)
	var search := LineEdit.new()
	search.placeholder_text = "搜索名称或完成条件"
	search.text = _search_text
	search.custom_minimum_size = Vector2(258, 38)
	search.clear_button_enabled = true
	search.text_changed.connect(func(value: String):
		_search_text = value
		_refresh_handbook())
	search.add_theme_stylebox_override("normal", _strip(Color("102632"), 7))
	search.add_theme_stylebox_override("focus", _underline())
	search.add_theme_color_override("caret_color", PROJECTION.CYAN)
	toolbar.add_child(search)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 22)
	_content.add_child(columns)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(480, 365)
	scroll.follow_focus = true
	var rail := scroll.get_v_scroll_bar()
	rail.add_theme_stylebox_override("scroll", _strip(Color("132933"), 2))
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		rail.add_theme_stylebox_override(state, _strip(Color("578d90") if state == "grabber" else PROJECTION.CYAN, 2))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	columns.add_child(scroll)
	_manual_list = VBoxContainer.new()
	_manual_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_manual_list.add_theme_constant_override("separation", 1)
	scroll.add_child(_manual_list)
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _strip(Color.TRANSPARENT, 4))
	columns.add_child(panel)
	columns.move_child(panel, 0)
	_manual_detail = VBoxContainer.new()
	_manual_detail.alignment = BoxContainer.ALIGNMENT_CENTER
	_manual_detail.add_theme_constant_override("separation", 12)
	panel.add_child(_manual_detail)
	_refresh_handbook()


func _draw_progress_ticks(bar: ProgressBar) -> void:
	for i in range(1, DEFINITIONS.size()):
		var x := roundf(bar.size.x * i / DEFINITIONS.size())
		bar.draw_rect(Rect2(x - 1, 0, 2, bar.size.y), Color("04121b"))


func _manual_text(value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _filter_handbook(index: int) -> void:
	_filter_index = index
	_refresh_handbook()


func _refresh_handbook() -> void:
	_manual_summary.text = "已完成 %d / %d 项 · 本次旅程" % [_completed_count(), DEFINITIONS.size()]
	_manual_progress.value = _completed_count()
	for child in _manual_list.get_children():
		_manual_list.remove_child(child)
		child.queue_free()
	var query := _search_text.strip_edges().to_lower()
	var selected: Button
	for id in DEFINITIONS:
		var entry: Dictionary = DEFINITIONS[id]
		var unlocked: bool = achievements.get(id, false)
		if (_filter_index == 1 and unlocked) or (_filter_index == 2 and not unlocked):
			continue
		var tier: String = PROJECTION.MEDAL.tier_label(int(entry.get("stars", 1)))
		if not query.is_empty() and not (entry.title + " " + entry.description + " " + entry.get("flavor", "") + " " + entry.get("group", "") + " " + tier).to_lower().contains(query):
			continue
		var row := _achievement_row(id, entry, unlocked)
		_manual_list.add_child(row)
		if id == _selected_id:
			selected = row
	if selected:
		_show_achievement(selected.name, selected)
		_reveal_selection.call_deferred(selected)
	else:
		_clear_detail()
		if _manual_list.get_child_count() == 0:
			_manual_list.add_child(_manual_text("没有符合条件的成就", 16, Color("bed5d5")))
		else:
			var preview := _manual_list.get_child(0) as Button
			preview.set_pressed_no_signal(true)
			_render_detail(preview.name)


func _reveal_selection(row: Button) -> void:
	if is_instance_valid(row) and row.get_parent() == _manual_list and row.is_visible_in_tree():
		_manual_list.get_parent().ensure_control_visible(row)


func _achievement_row(id: String, entry: Dictionary, unlocked: bool) -> Button:
	var row := Button.new()
	row.name = id
	row.custom_minimum_size.y = 49
	row.toggle_mode = true
	var active := _strip(Color("186169bb"))
	active.border_width_left = 2
	active.border_color = PROJECTION.CYAN
	row.add_theme_stylebox_override("normal", _strip(Color("183d4b75")))
	row.add_theme_stylebox_override("hover", _strip(Color("132f39")))
	for state in ["pressed", "hover_pressed"]:
		row.add_theme_stylebox_override(state, active)
	row.add_theme_stylebox_override("focus", _underline())
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 12)
	row.add_child(line)
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 12
	line.offset_right = -14
	var medal := PROJECTION.MEDAL.new()
	medal.optical = true
	medal.show_badge(id, unlocked)
	line.add_child(medal)
	var title := _manual_text(entry.title, 17, OPTICAL.WHITE if unlocked else Color("a8bdc4"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(title)
	line.add_child(PROJECTION.MEDAL.make_stars(int(entry.get("stars", 1)), unlocked, 10.0))
	var status := "已解锁" if unlocked else "未解锁"
	if not unlocked and achievement_progress.has(id):
		var progress: Vector2i = achievement_progress[id]
		status = "%d / %d" % [progress.x, progress.y]
	line.add_child(_manual_text(status, 14, PROJECTION.CYAN if unlocked else Color("9ab5be")))
	row.pressed.connect(_show_achievement.bind(id, row))
	return row


func _clear_detail() -> void:
	for child in _manual_detail.get_children():
		_manual_detail.remove_child(child)
		child.queue_free()


func _show_achievement(id: String, row: Button) -> void:
	for item in _manual_list.get_children():
		item.set_pressed_no_signal(item == row)
	_selected_id = id
	_render_detail(id)


func _render_detail(id: String) -> void:
	_clear_detail()
	var entry: Dictionary = DEFINITIONS[id]
	var unlocked: bool = achievements.get(id, false)
	var index := DEFINITIONS.keys().find(id) + 1
	_manual_detail.add_child(_manual_text("%02d  /  %02d" % [index, DEFINITIONS.size()], 14, Color("92b2bc")))
	var medal := PROJECTION.MEDAL.new(125)
	medal.optical = true
	medal.show_badge(id, unlocked)
	OPTICAL.dial(_manual_detail, 184).add_child(medal)
	_manual_detail.add_child(_manual_text(entry.title, 24, OPTICAL.WHITE if unlocked else Color("d1e0e1")))
	var stars := int(entry.get("stars", 1))
	var meta_row := HBoxContainer.new()
	meta_row.alignment = BoxContainer.ALIGNMENT_CENTER
	meta_row.add_theme_constant_override("separation", 8)
	meta_row.add_child(PROJECTION.MEDAL.make_stars(stars, unlocked, 12.0))
	var tag_parts: Array[String] = [PROJECTION.MEDAL.tier_label(stars)]
	if entry.has("group"):
		tag_parts.append(String(entry.group))
	meta_row.add_child(_manual_text(" · ".join(tag_parts), 14, PROJECTION.MEDAL.tier_color(stars, unlocked)))
	_manual_detail.add_child(meta_row)
	var status := "已解锁" if unlocked else "未解锁"
	if not unlocked and achievement_progress.has(id):
		var progress: Vector2i = achievement_progress[id]
		status += "  ·  %d / %d" % [progress.x, progress.y]
	_manual_detail.add_child(_manual_text(status, 16, PROJECTION.CYAN if unlocked else Color("9ab5be")))
	var condition := _manual_text(entry.description, 17, Color("c9dadd"))
	condition.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_manual_detail.add_child(condition)
	if entry.has("flavor"):
		_manual_detail.add_child(_manual_text(entry.flavor, 15, Color("94b3b9")))


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	_content.add_child(label)
	return label


func _button(text: String, callback: Callable, shortcut: Shortcut = null) -> void:
	var button := Button.new()
	button.text = text
	button.shortcut = shortcut
	button.custom_minimum_size.y = 44
	if page == Page.ACHIEVEMENTS:
		button.custom_minimum_size.x = 330
		button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 18)
	_panel.decorate_button(button)
	button.pressed.connect(callback)
	_content.add_child(button)


func _strip(background: Color, margin := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.set_content_margin_all(margin)
	return style


func _underline() -> StyleBoxFlat:
	var style := _strip(Color.TRANSPARENT)
	style.border_width_bottom = 2
	style.border_color = PROJECTION.CYAN
	return style
