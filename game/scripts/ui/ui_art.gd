class_name UiArt
extends RefCounted
## Large interface illustrations, looked up by id. Every slot is optional:
## a screen asks for its picture and falls back to art the game already has
## until the file is delivered (docs/UI_ART_REQUESTS.md lists them).
##   res://assets/ui/art/crests/<crest_id>.png
##   res://assets/ui/art/characters/<canonical character id>.png  (conversations)
##   res://assets/ui/art/figures/<canonical character id>.png     (Status)
##   res://assets/ui/art/portraits/<canonical character id>.png   (battle cards, turn order, menus)
##   res://assets/ui/art/items/<item_id>.png

const ROOT := "res://assets/ui/art/"


static func picture(kind: String, id: String) -> Texture2D:
	var path := "%s%s/%s.png" % [ROOT, kind, id]
	return load(path) as Texture2D if id != "" and ResourceLoader.exists(path) else null


static func apply_figure(node: TextureRect, sprite_key: String) -> void:
	## A Duelist's full figure in battle dress (menus): its own picture, or the
	## one on the battle sheet. The "characters" paintings stop at mid-thigh
	## and belong to conversations (StoryStage).
	var record := CharacterPresentation.record_for(sprite_key)
	node.texture = null
	node.material = null
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if not record.is_empty():
		node.texture = picture("figures", str(record.canonical_id))
		if node.texture == null and record.has("battle_rect"):
			var crop := AtlasTexture.new()
			crop.atlas = CharacterPresentation.atlas(record)
			crop.region = CharacterPresentation.rect(record.battle_rect)
			crop.filter_clip = true
			node.texture = crop
			node.material = CharacterPresentation.key_material(record)
	node.visible = node.texture != null


static func apply_painting(node: TextureRect, stand: Vector2, sprite_key: String, aside := 0.0) -> void:
	## A Duelist's conversation painting filling a stand from top to bottom,
	## head in the middle (moved `aside`) whatever the figure holds out to the
	## side; a Duelist without a painting stands there as in battle.
	var painted := picture("characters", str(CharacterPresentation.record_for(sprite_key).get("canonical_id", "")))
	if painted == null:
		PresentationLayout.texture_box(node, Rect2(Vector2(8, 2), stand - Vector2(16, 4)))
		apply_figure(node, sprite_key)
		return
	node.texture = painted
	node.material = null
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var width := painted.get_width() * stand.y / painted.get_height()
	PresentationLayout.texture_box(node, Rect2((stand.x - width) / 2.0 + aside, 1, width, stand.y))
	node.visible = true
