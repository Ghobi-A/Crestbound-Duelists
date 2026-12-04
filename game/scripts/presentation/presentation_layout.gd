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
const PLAYER_CENTER_X := 58.0
const ENEMY_CENTER_X := 151.0
const BATTLE_LANE_SPLIT := 102.0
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


static func stage_position(team: String, slot: int, count: int, row: String, opponent_count: int = 3) -> Vector2:
	var center_x := PLAYER_CENTER_X if team == "player" else ENEMY_CENTER_X
	if count == 1 and opponent_count == 1:
		center_x = 82.0 if team == "player" else 169.0
	# Two fighters stand a full body apart; three share the 62 px band.
	var spread := 40.0 if count == 2 else minf(32.0, 62.0 / maxf(1.0, float(count - 1)))
	var x := center_x + (slot - (count - 1) / 2.0) * spread
	if count == 1 and row != "front":
		# A lone back-row fighter keeps the shared floor line and stands
		# farther from the foe; raising it alone reads as floating.
		return Vector2(roundf(x + (-14.0 if team == "player" else 14.0)), FRONT_Y)
	return Vector2(roundf(x), FRONT_Y if row == "front" else BACK_Y)


static func needs_flip(native_facing: String, team: String) -> bool:
	var desired := "right" if team == "player" else "left"
	return native_facing != desired


static func mirrored_anchor(point: Vector2, width: float, flipped: bool) -> Vector2:
	return Vector2(width - point.x, point.y) if flipped else point
