extends RefCounted
## Derive the card from the validated journey. Never trust a cached description
## or an asset path supplied by JSON. Keep this independent of the save writer.
const CHAPTERS := ["", "第一关 · 腹腔", "第二关 · 输能脊柱", "第三关 · 胸腔", "第四关 · 心的摇篮"]
const RIGHT := {
	"unlocked":["已插入启动芯片", "gantry"],
	"seek_module":["寻找热工模块", "gantry"],
	"cooling":["正在校准冷却液", "gantry"],
	"cooled":["冷却循环已启动", "gantry"],
	"module":["已取得热工模块", "gantry"],
	"filled":["发电罐等待点火", "gantry"],
	"running":["右胸吊臂已启动", "gantry"],
	"moved":["已移开封锁板", "gantry"],
	"carrying":["已取得右桥片", "bridge"],
	"ready":["双桥片归位 · 维护总机战前", "gate"],
	"open":["核心门已开启", "open"],
}
const LEFT := {
	"GATE":["抵达生命之门","gate"],
	"UNCOVER":["寻找左桥片","gate"],
	"INSPECT":["检修井盖已打开","well"],
	"CALIBRATE":["发现井底孪生机","well"],
	"WAKING":["救援平台复电","well"],
	"CLIMB":["救援平台复电","well"],
	"TALK_READY":["与孪生机会合","twin"],
	"TALK":["与孪生机会合","twin"],
	"JOIN":["前往双罐装置","twin"],
	"SYNC":["双核心同步","twin"],
	"DECISION":["与孪生机商量护送","twin"],
	"ESCORT":["正在护送孪生机","escort"],
	"MEET_AT_CHAMBER":["抵达隔离舱","escort"],
	"FAREWELL":["抵达隔离舱","escort"],
	"ENTER_CHAMBER":["抵达隔离舱","escort"],
	"SEAL":["等待手动封舱","escort"],
	"SEALING":["等待手动封舱","escort"],
	"TAKE_BRIDGE":["左桥片柜已开启","bridge"],
	"SEAT_BRIDGE":["已取得左桥片","bridge"],
	"COMPLETE":["已接通右胸控制线路","bridge"],
}


static func _section(parent: Dictionary, key: String) -> Dictionary:
	var data = parent.get(key)
	return data if data is Dictionary else {}


static func _entry(chapter: int, checkpoint: String, label: String, preview: String) -> Dictionary:
	return {"chapter_id":chapter,"chapter":CHAPTERS[chapter],"checkpoint_id":checkpoint,
		"progress_summary":label,"preview_id":preview}


static func describe(data: Dictionary) -> Dictionary:
	var room := _section(_section(data,"snapshot"),"room")
	var flow := _section(data,"spine_flow")
	match data.get("scene"):
		"res://scenes/gameplay/core_entry.tscn":
			if room.get("synchronized", false):
				return _entry(4,"core_entry","已通关，可回看终章","core")
			return _entry(4,"core_entry","已抵达心的摇篮","core")
		"res://scenes/gameplay/thorax_level.tscn":
			var phase = _section(data,"thorax_flow").get("phase")
			if is_same(phase, "ready") and is_same(room.get("mainframe_engaged"), true):
				return _entry(3,"mainframe","维护总机战斗 · 从战前继续","mainframe")
			if phase is String and phase in RIGHT:
				var pair: Array = RIGHT[phase]
				if phase == "running" and is_same(_section(room,"right_gantry").get("heavy"), true):
					return _entry(3,"heavy","吊臂重载已接通","gantry")
				return _entry(3,phase,pair[0],pair[1])
			var twin = _section(room,"thorax_twin").get("phase")
			if not twin is String or twin not in LEFT: twin = "GATE"
			return _entry(3,twin,LEFT[twin][0],LEFT[twin][1])
		"res://scenes/gameplay/spine_level.tscn":
			return _spine(data,room,flow)
	if is_same(data.get("first_level_cleared"), true) and (data.get("version") in [1, 1.0] or is_same(flow.get("room"), "workshop")):
		return _spine(data,room,flow)
	if is_same(room.get("terminal_activated"), true) or is_same(data.get("first_level_cleared"), true):
		return _entry(1,"abdomen_exit","腹腔出口已开启","exit")
	if is_same(_section(room,"parallel_cleaner").get("defeated"), true):
		return _entry(1,"terminal","检修终端已通电","terminal")
	if is_same(data.get("abdomen_checkpoint"), "p1_boss_approach"):
		return _entry(1,"p1_boss_approach","并行清扫者战前","pulse")
	if is_same(room.get("terminal_powered"), true):
		return _entry(1,"terminal","检修终端已通电","terminal")
	if is_same(data.get("pulse_learned"), true):
		return _entry(1,"pulse","脉冲机械臂已解锁","pulse")
	if is_same(data.get("blueprint_known"), true):
		return _entry(1,"pulse_blueprint","已取得脉冲图纸","blueprint")
	if is_same(data.get("workshop_seen"), true):
		return _entry(1,"workshop","已查看操作台记录","workshop")
	return _entry(1,"arrival","初次苏醒","arrival")


static func _spine(data: Dictionary, room: Dictionary, flow: Dictionary) -> Dictionary:
	var runtime := _section(room,"story_runtime")
	if is_same(flow.get("hauler_parts_collected"), true):
		return _entry(2,"salvage","已拆取启动芯片","spine_exit")
	if is_same(flow.get("completed"), true) or is_same(flow.get("hauler_second_cleared"), true):
		return _entry(2,"thorax_gate","胸腔入口已开启","spine_exit")
	if is_same(runtime.get("hauler_second_combat"), true):
		return _entry(2,"hauler_second","回流清运机 · 炮阵战","barrage")
	if is_same(flow.get("room"), "workshop"):
		return _entry(2,"workshop","已装配散射臂","assembly") if is_same(flow.get("assembled"), true) else _entry(2,"workshop","已返回制造台","workshop")
	if is_same(flow.get("assembled"), true) or is_same(flow.get("calibrated"), true) or is_same(data.get("scatter_unlocked"), true):
		return _entry(2,"return","回流清运机 · 炮阵战前","spine_return")
	if is_same(flow.get("scatter_blueprint"), true):
		return _entry(2,"scatter_blueprint","已取得散射图纸","scatter")
	if is_same(flow.get("receipt_learned"), true):
		return _entry(2,"protocol","检修协议已接通","protocol")
	if is_same(flow.get("record_read"), true):
		return _entry(2,"record","已查看检修记录","record")
	if is_same(flow.get("hauler_first_cleared"), true):
		return _entry(2,"first_clear","暗道出口已解除封锁","service")
	if is_same(runtime.get("hauler_first_active"), true):
		return _entry(2,"hauler_first","回流清运机 · 初遇","service")
	if is_same(flow.get("hatch_open"), true):
		return _entry(2,"hatch","检修舱口已开启","hatch")
	return _entry(2,"spine_entry","进入输能脊柱","spine")
