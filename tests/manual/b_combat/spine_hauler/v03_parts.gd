extends RefCounted
## The two fixed V03 drills use the combat atlas baked from matching front
## (down-left) and back (up-right) views, without rotating the whole cutout.
const COLUMNS := [3, 7]


static func column(facing: int) -> int:
	return COLUMNS[facing]
