extends RefCounted

const LASER_BLUEPRINT := &"pulse_blueprint"
const SCATTER_BLUEPRINT := &"scatter_blueprint"
const BLUEPRINT := &"blueprint"

const CATEGORIES := {
	BLUEPRINT: "图纸",
}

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
}
