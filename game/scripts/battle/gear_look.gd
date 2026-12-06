extends RefCounted
class_name GearLook
## How Kai's equipped gear changes his battle sprite (presentation only).
## Data from tools/build_gear_looks.py (assets/battle/gear/gear_looks.json):
## per class sheet, the weapon kind drawn into its frames and that weapon's
## grip-to-tip line per frame; per item, its art, colour ramp and effect.
##
##   same kind as the drawn weapon -> recolour it (guard_rim.gdshader)
##   a different kind              -> hide it and draw the item along the grip
##
## Combat never reads this: equipment rules live in BattleUnit/GameData.

const PATH := "res://assets/battle/gear/gear_looks.json"
const ANCHOR := 0.2   # where along the item art the hand sits (pommel to tip)

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty() and FileAccess.file_exists(PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = parsed if parsed is Dictionary else {"items": {}, "classes": {}}
	return _data


static func sheet_class(sheet_path: String) -> String:
	## "res://assets/battle/cast/kai_warrior.png" -> "warrior"; "" for anyone else.
	var name := sheet_path.get_file().get_basename()
	return name.trim_prefix("kai_") if name.begins_with("kai_") else ""


static func resolve(sheet_path: String, equipment_ids: Array) -> Dictionary:
	## The look for one sprite: {} when the sheet has no gear data or nothing
	## visible is worn. Otherwise {class, mask, weapon: item id, look, hide}.
	var class_id := sheet_class(sheet_path)
	var sheet: Dictionary = data().get("classes", {}).get(class_id, {})
	if sheet.is_empty():
		return {}
	for id in equipment_ids:
		var piece := GameData.get_equipment(str(id))
		if str(piece.get("slot", "")) != "main_hand":
			continue
		var look: Dictionary = data().get("items", {}).get(str(id), {})
		if look.is_empty():
			continue
		return {"class": class_id, "sheet": sheet, "weapon": str(id), "look": look,
			"hide": str(piece.get("kind", "")) != str(sheet.get("kind", ""))}
	return {}


static func ramp(look: Dictionary) -> Array:
	return (look.get("ramp", []) as Array).map(func(hex): return Color(str(hex)))


static func item_transform(look: Dictionary, line: Array, frame_w: float, flipped: bool) -> Transform2D:
	## Places the item art so its hand point sits on the frame's grip and it
	## points along grip->tip, sized from the drawn weapon's length that frame.
	var grip := Vector2(line[0], line[1])
	var tip := Vector2(line[2], line[3])
	var art_grip := Vector2(look.grip[0], look.grip[1])
	var art_tip := Vector2(look.tip[0], look.tip[1])
	var art_axis := art_tip - art_grip
	var reach := grip.distance_to(tip) * float(look.get("length", 1.0))
	var size := reach / (1.0 - ANCHOR) / maxf(1.0, art_axis.length())
	var hand := art_grip + art_axis * ANCHOR
	var angle := (tip - grip).angle() - art_axis.angle()
	var t := Transform2D(angle, Vector2(size, size), 0.0, grip)
	t = t * Transform2D(0.0, -hand)
	if flipped:
		t = Transform2D(Vector2(-1, 0), Vector2(0, 1), Vector2(frame_w, 0)) * t
	return t
