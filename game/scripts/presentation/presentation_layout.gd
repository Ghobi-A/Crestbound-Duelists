class_name PresentationLayout
extends RefCounted
## Presentation geometry only; no battle rules or character statistics.

const CANVAS := Vector2(320, 180)
# Battle screen: the background covers the whole canvas; a turn-order rail,
# title box and command list float over the sky, and the party cards float
# over the floor from BATTLE_HEIGHT down (see BattleHud).
const BATTLE_HEIGHT := 140
const TOP_BAR_HEIGHT := 11
const DECK_HEIGHT := 33
const FOOTER_TOP := 173
# The formation: where feet stand in every fight, left to right, by how many
# are on that side. Kai and his allies hold the left; whoever is nearest the
# enemy is always at 80, and a lone enemy always at 196, over its own HP bar
# and just clear of the command list. Only the two rows below move a fighter
# up or down. No fighter or place has a spot of its own; a body too long for
# the lone spot (`step_in`, measured from its art) stands that much nearer.
const PARTY_SPOTS := {1: [80.0], 2: [38.0, 80.0], 3: [20.0, 50.0, 80.0]}
const ENEMY_SPOTS := {1: [196.0], 2: [148.0, 192.0], 3: [134.0, 165.0, 196.0]}
const LONE_BACK_STEP := 14.0
const BATTLE_LANE_SPLIT := 106.0
const BATTLE_MENU_LEFT := 200.0
const FRONT_Y := 128.0
const BACK_Y := 114.0
const DIALOGUE_RECT := Rect2(10, 130, 300, 44)
const PORTRAIT_RECT := Rect2(4, 4, 30, 36)
const TEXT_TOP := 14.0
const TEXT_HEIGHT := 20.0
const RIGHT_MARGIN := 12.0
const DIALOGUE_FONT_SIZE := 6
const DIALOGUE_LINE_GAP := 1


static func texture_box(node: TextureRect, rect: Rect2) -> void:
	# TextureRect otherwise derives its minimum size from the original PNG.
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	node.position = rect.position
	node.size = rect.size
	node.clip_contents = true
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE


static func stage_position(team: String, slot: int, count: int, row: String, step_in := 0.0) -> Vector2:
	var spots: Array = (PARTY_SPOTS if team == "player" else ENEMY_SPOTS)[clampi(count, 1, 3)]
	# More than three share the ground that three stand on.
	var x: float = spots[slot] if slot < spots.size() and count <= 3 else lerpf(spots[0], spots[-1], clampf(slot / maxf(1.0, count - 1.0), 0.0, 1.0))
	if count == 1 and team != "player":
		x -= step_in
	if count == 1 and row != "front":
		# A lone back-row fighter keeps the shared floor line; raising it alone
		# reads as floating. An ally stands farther back instead. An enemy's
		# lone spot is already as far back as the command list allows.
		return Vector2(x - (LONE_BACK_STEP if team == "player" else 0.0), FRONT_Y)
	return Vector2(roundf(x), FRONT_Y if row == "front" else BACK_Y)


static func needs_flip(native_facing: String, team: String) -> bool:
	var desired := "right" if team == "player" else "left"
	return native_facing != desired


static func mirrored_anchor(point: Vector2, width: float, flipped: bool) -> Vector2:
	return Vector2(width - point.x, point.y) if flipped else point
