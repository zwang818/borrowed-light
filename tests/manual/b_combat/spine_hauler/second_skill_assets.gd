extends RefCounted

const ART := preload("claw_stride_art.gd")
const ROOT := "res://tests/manual/b_combat/spine_hauler/art/second_encounter/skills/"
const PACKS := {
	"claw": preload("art/second_encounter/skills/claw/frames.json"),
	"claw_right": preload("art/second_encounter/skills/claw_right/frames.json"),
	"breath": preload("art/second_encounter/skills/breath/frames.json"),
	"dash": preload("art/second_encounter/skills/dash/frames.json"),
	"tail": preload("art/second_encounter/skills/tail/frames.json"),
	"fire": preload("art/second_encounter/skills/fire/frames.json"),
}
const EMITTERS := {
	"vortex": preload("art/second_encounter/skills/emitters/vortex.json"),
	"jet": preload("art/second_encounter/skills/emitters/jet.json"),
	"flame": preload("art/second_encounter/skills/emitters/flame.json"),
	"ground": preload("art/second_encounter/skills/emitters/ground.json"),
	"gear": preload("art/second_encounter/skills/emitters/gear.json"),
	"spark": preload("art/second_encounter/skills/emitters/spark.json"),
}

var textures: Dictionary = {}
var effects: Dictionary = {}


static func claw_clip(side: int) -> String:
	return "claw" if side == 0 else "claw_right"


func pack(clip: String) -> Dictionary:
	return PACKS[clip].data


func sockets(clip: String, direction: int, frame: int) -> Dictionary:
	var source := pack(clip)
	var key: String = ART.DIRECTIONS[direction]
	if clip == "fire":
		return source.directions[key][frame - 1]
	return source.directions[key].sockets_relative_to_pivot[frame - 1]


func cell(clip: String, direction: int, frame: int) -> Rect2:
	var layout := _layout(clip, direction)
	var size := ART.socket(layout.cell_size)
	var columns: int = int(layout.grid[0]) if clip == "fire" else int(layout.columns)
	return Rect2(Vector2((frame - 1) % columns, floori(float(frame - 1) / columns)) * size, size)


func pivot(clip: String, direction: int) -> Vector2:
	return ART.socket(_layout(clip, direction).pivot)


func sheet(clip: String, direction: int, layer: String) -> Texture2D:
	var file := "%s/%s_%s.png" % [clip, ART.DIRECTIONS[direction], layer]
	if not textures.has(file):
		textures[file] = load(ROOT + file)
	return textures[file]


func action_fx(clip: String, direction: int) -> SpriteFrames:
	var key := "%s/%d" % [clip, direction]
	if not effects.has(key):
		var result := SpriteFrames.new()
		var data := pack(clip)
		result.set_animation_speed(&"default", float(data.fps))
		result.set_animation_loop(&"default", false)
		result.set_meta("pivot", pivot(clip, direction))
		var atlas := sheet(clip, direction, "fx")
		for frame in range(1, int(data.frame_count) + 1):
			result.add_frame(&"default", _tile(atlas, cell(clip, direction, frame)))
		effects[key] = result
	return effects[key]


func emitter(name: String) -> SpriteFrames:
	if effects.has(name):
		return effects[name]
	var data: Dictionary = EMITTERS[name].data
	var result := SpriteFrames.new()
	result.set_animation_speed(&"default", float(data.fps))
	result.set_animation_loop(&"default", bool(data.loop))
	result.set_meta("pivot", ART.socket(data.pivot))
	var atlas := load(ROOT + "emitters/" + name + ".png") as Texture2D
	var size := ART.socket(data.frame_size)
	var columns := int(data.columns)
	for i in int(data.frame_count):
		var region := Rect2(Vector2(i % columns, floori(float(i) / columns)) * size, size)
		result.add_frame(&"default", _tile(atlas, region))
	effects[name] = result
	return result


func _tile(atlas: Texture2D, region: Rect2) -> AtlasTexture:
	var tile := AtlasTexture.new()
	tile.atlas = atlas
	tile.region = region
	tile.filter_clip = true
	return tile


func _layout(clip: String, direction: int) -> Dictionary:
	var source := pack(clip)
	return source if clip == "fire" else source.directions[ART.DIRECTIONS[direction]]
