class_name UiIcons
extends RefCounted
## Tinted icon lookup for the interface.
##
## Icons are authored white (tools/generate_icons.py) and tinted at the
## call site, so one atlas serves every accent in the palette — a gold
## icon reads as the player's own command, a violet one as something
## acting on them, matching the panel accent grammar in UiStyle.

const ATLAS_PATH := "res://assets/ui/icons.png"
const MANIFEST_PATH := "res://assets/ui/icons_manifest.json"

static var _manifest: Dictionary = {}
static var _atlas: Texture2D
static var _loaded := false


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	if not ResourceLoader.exists(ATLAS_PATH) or not FileAccess.file_exists(MANIFEST_PATH):
		return
	var json := JSON.new()
	if json.parse(FileAccess.open(MANIFEST_PATH, FileAccess.READ).get_as_text()) != OK:
		push_error("Invalid icons manifest.")
		return
	_manifest = json.data
	_atlas = load(ATLAS_PATH)


static func size() -> int:
	_ensure_loaded()
	return int(_manifest.get("icon_size", 7))


static func has(icon_name: String) -> bool:
	_ensure_loaded()
	return _atlas != null and _manifest.get("icons", {}).has(icon_name)


static func draw_icon(canvas: CanvasItem, icon_name: String, at: Vector2, tint: Color) -> void:
	## No-op when the atlas is missing, so a checkout without generated
	## assets still renders readable text-only menus.
	if not has(icon_name):
		return
	var cell: Array = _manifest["icons"][icon_name]
	var side := size()
	var region := Rect2(int(cell[0]) * side, int(cell[1]) * side, side, side)
	canvas.draw_texture_rect_region(_atlas, Rect2(at, Vector2(side, side)), region, tint)


static func make_texture(icon_name: String) -> AtlasTexture:
	## For node-based screens that want an icon as a TextureRect rather
	## than drawing it in `_draw()`. Returns null when the atlas is absent.
	if not has(icon_name):
		return null
	var cell: Array = _manifest["icons"][icon_name]
	var side := size()
	var atlas := AtlasTexture.new()
	atlas.atlas = _atlas
	atlas.region = Rect2(int(cell[0]) * side, int(cell[1]) * side, side, side)
	return atlas


# ── Item art (gear and supplies) ─────────────────────────────────────
# Full-colour icons, one per equipment or item id, packed by
# tools/build_gpt_art.py. Drawn untinted at any size (the cells are 48 px,
# 4x the 12 px they usually show at on the 320x180 canvas).

const ITEM_ATLAS_PATH := "res://assets/ui/item_icons.png"
const ITEM_MANIFEST_PATH := "res://assets/ui/item_icons.json"

static var _item_manifest: Dictionary = {}
static var _item_atlas: Texture2D
static var _items_loaded := false


static func _ensure_items_loaded() -> void:
	if _items_loaded:
		return
	_items_loaded = true
	if not ResourceLoader.exists(ITEM_ATLAS_PATH) or not FileAccess.file_exists(ITEM_MANIFEST_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ITEM_MANIFEST_PATH))
	if parsed is Dictionary:
		_item_manifest = parsed
		_item_atlas = load(ITEM_ATLAS_PATH)


static func has_item(item_id: String) -> bool:
	_ensure_items_loaded()
	return _item_atlas != null and _item_manifest.get("icons", {}).has(item_id)


static func _item_region(item_id: String) -> Rect2:
	var cell: Array = _item_manifest["icons"][item_id]
	var side := int(_item_manifest.get("icon_size", 48))
	return Rect2(int(cell[0]) * side, int(cell[1]) * side, side, side)


static func draw_item(canvas: CanvasItem, item_id: String, rect: Rect2, modulate := Color.WHITE) -> void:
	## Draws an item's icon into rect; nothing for an id without art.
	if not has_item(item_id):
		return
	canvas.draw_texture_rect_region(_item_atlas, rect, _item_region(item_id), modulate)


static func item_texture(item_id: String) -> AtlasTexture:
	if not has_item(item_id):
		return null
	var atlas := AtlasTexture.new()
	atlas.atlas = _item_atlas
	atlas.region = _item_region(item_id)
	return atlas


static func slot_icon(slot: String) -> String:
	## Maps a move's data-defined slot onto its icon. Unknown slots fall
	## back to the basic blade rather than drawing nothing.
	match slot:
		"signature":
			return "slot_signature"
		"gambit":
			return "slot_gambit"
		_:
			return "slot_basic"
