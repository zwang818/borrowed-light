extends RefCounted
## First-only sprite profile. All vector coordinates are local to one atlas cell.
const ROOT := "res://tests/manual/b_combat/spine_hauler/art/large/"
const SECTIONS := preload("art/large/sections.png")
const ACTIONS := preload("art/large/head_actions.png")
const ARMOR := preload("art/large/armor_sections.png")
const ACTION_ARMOR := preload("art/large/armor_actions.png")
const PART_RADII := [44.0, 33.0, 27.0, 34.0, 26.0, 23.0, 25.0]
const ENTRY_GRIP := 0
const ENTRY_SPRING := 1
const ENTRY_CONTACT := 2
const ENTRY_SETTLED := 3

var data: Dictionary
var cell: Vector2i
var pivot: Vector2
var columns: int
var section_frames: Array[AtlasTexture]
var action_frames: Array[AtlasTexture]
var plates: Array[AtlasTexture]
var action_plates: Array[AtlasTexture]
var action_sockets: Array[Dictionary] = []


func _init() -> void:
	data = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "mounts.json"))
	cell = Vector2i(int(data.cell[0]), int(data.cell[1]))
	pivot = point(data.pivot)
	columns = int(data.atlas_cols)
	section_frames = slice(SECTIONS)
	action_frames = slice(ACTIONS)
	plates = slice(ARMOR)
	action_plates = slice(ACTION_ARMOR)
	action_sockets.resize(action_frames.size() / columns)
	for group in data.action_rows.values():
		for row in group:
			action_sockets[int(row.row)] = row.directions


func slice(texture: Texture2D) -> Array[AtlasTexture]:
	var results: Array[AtlasTexture] = []
	for row in int(texture.get_height()) / cell.y:
		for column in columns:
			var frame := AtlasTexture.new()
			frame.atlas = texture
			frame.region = Rect2(Vector2i(column, row) * cell, cell)
			frame.filter_clip = true
			results.append(frame)
	return results


func head_mount(row: int, action: int, column: int, key: String) -> Vector2:
	var views: Dictionary = action_sockets[action] if action >= 0 else data.combat_frames[str(row)]
	return point(views[str(column)][key]) - pivot


func socket(section: int, column: int, front: bool) -> Vector2:
	var mounts: Dictionary = data.segments[section].sockets_by_column[column]
	return point(mounts["front" if front else "rear"]) - pivot


static func point(coords: Array) -> Vector2:
	return Vector2(coords[0], coords[1])
