extends RefCounted

const LASER_BLUEPRINT := &"pulse_blueprint"
const SCATTER_BLUEPRINT := &"scatter_blueprint"
const STARTUP_CHIP := &"startup_chip"
const THERMAL_MODULE := &"thermal_module"
const BLUEPRINT := &"blueprint"
const LEFT_BRIDGE := &"left_bridge"
const RIGHT_BRIDGE := &"right_bridge"
const KEY_PART := &"key_part"

const CATEGORIES := {
	BLUEPRINT: "图纸",
	KEY_PART: "关键零件",
}

const BRIDGE_IMAGE := preload("res://assets/sprites/environment/thorax/parts/core_bridge_cartridge.png")

const ITEMS := {
	LASER_BLUEPRINT: {
		"name": "激光图纸",
		"category": BLUEPRINT,
		"image": preload("res://assets/sprites/ui/pulse_arm_blueprint.svg"),
		"acquisition_info": "用于装配左臂激光模块",
		"description": "用于在腹腔制造台装配左臂激光模块。装配后可蓄力发射脉冲。",
	},
	SCATTER_BLUEPRINT: {
		"name": "散弹图纸",
		"category": BLUEPRINT,
		"image": preload("res://assets/sprites/ui/scatter_arm_blueprint.svg"),
		"acquisition_info": "用于装配右臂散弹模块",
		"description": "通过返程井带回腹腔制造台，用于装配右臂散弹模块。装配后可在脊液补能处补充弹量。",
	},
	STARTUP_CHIP: {
		"name": "启动芯片",
		"category": KEY_PART,
		"image": preload("res://assets/sprites/ui/startup_chip.svg"),
		"acquisition_info": "用于解除吊臂机械锁",
		"description": "从停机的回流清运机上拆下。用于解除右胸检修吊臂的机械锁。",
	},
	LEFT_BRIDGE: {
		"name": "左桥片",
		"category": KEY_PART,
		"image": BRIDGE_IMAGE,
		"acquisition_info": "用于门左检修台的上杆",
		"description": "隔离舱关闭后取得。插入门左检修台的上杆。",
	},
	RIGHT_BRIDGE: {
		"name": "右桥片",
		"category": KEY_PART,
		"image": BRIDGE_IMAGE,
		"acquisition_info": "用于门左检修台的下杆",
		"description": "吊臂移开挡板后取得。插入门左检修台的下杆。",
	},
	THERMAL_MODULE: {
		"name": "热工模块",
		"category": KEY_PART,
		"image": preload("res://assets/sprites/ui/thermal_module.svg"),
		"acquisition_info": "用于发电罐点火",
		"description": "从停机的回流清运机上拆下。用于点火启动右胸发电罐。",
	},
}
