extends Control
class_name BattleChrome
## Static framing for the battle screen, drawn under the interactive HUD:
## the encounter title (name, round, objective) at top left, the thread
## that links the turn order, the fade under the party cards, and the
## footer hints. Presentation only; every string is supplied by BattleHud.

const TITLE := Vector2(20, 11)
const TITLE_WIDTH := 84.0

var title := ""
var round_text := ""
var objective := ""
var hurry := false              # Confirm is held: the round runs fast
var footer_left := ""
var footer_right := ""
var hints: HintBar
var rail: Array[Vector2] = []   # token centres in turn order


func _init() -> void:
	size = PresentationLayout.CANVAS
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	hints = HintBar.create(self, Rect2(8, PresentationLayout.FOOTER_TOP, 174, 7), [], HORIZONTAL_ALIGNMENT_LEFT)
	hints.colour = UiStyle.TEXT


func _draw() -> void:
	var width := PresentationLayout.CANVAS.x
	var deck := float(PresentationLayout.BATTLE_HEIGHT)
	var footer := float(PresentationLayout.FOOTER_TOP)

	# A soft sky shade keeps the title and turn order legible over bright art.
	UiStyle.draw_vignette_band(self, Rect2(0, 0, width, 42), 0.7, 0.0)

	# The encounter: the crest mark, its name, the round and the objective.
	UiStyle.draw_crest(self, Vector2(11, 11), 7.0, UiStyle.GOLD)
	var heading := title.to_upper()
	var size := 7
	var tracking := 1.4
	# Long names step down in tracking, then size, measured exactly as drawn,
	# so a name is never cut.
	for option in [[7, 1.4], [7, 0.6], [6, 0.8], [6, 0.3], [5, 0.4], [5, 0.0]]:
		size = option[0]
		tracking = option[1]
		if UiStyle.text_width(heading, size, UiStyle.DISPLAY, tracking) <= TITLE_WIDTH:
			break
	UiStyle.draw_text(self, TITLE, heading, size, UiStyle.TEXT, TITLE_WIDTH, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.DISPLAY, tracking)
	UiStyle.draw_fade(self, TITLE + Vector2(0, 2.8), TITLE_WIDTH, Color(UiStyle.GOLD, 0.7))
	UiStyle.draw_text(self, TITLE + Vector2(0, 10.0), round_text.capitalize(), 6, UiStyle.TEXT_DIM, TITLE_WIDTH, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
	if hurry:
		var after := TITLE + Vector2(UiStyle.text_width(round_text.capitalize(), 6, UiStyle.INTERFACE) + 7.0, 8.0)
		for i in 2:
			UiStyle.draw_pointer(self, after + Vector2(4.0 * i, 0), UiStyle.GOLD_BRIGHT, 2.4)
	if objective != "":
		UiStyle.draw_glyph(self, "objective", Vector2(11, 31.0), 1.9, UiStyle.GOLD)
		UiStyle.draw_text(self, Vector2(20, 33.0), objective, 6, UiStyle.TEXT, 120, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)

	# Turn order: one thread through every token, first to act on the left.
	if not rail.is_empty():
		var thread := Color(UiStyle.GOLD, 0.55)
		draw_line(rail[0], rail[-1], thread, UiStyle.HAIR)
		UiStyle.draw_fade(self, rail[0], -18.0, thread)
		UiStyle.draw_fade(self, rail[-1], 18.0, thread)
		UiStyle.draw_pointer(self, rail[-1] + Vector2(TurnToken.LEAD / 2.0 + 3.0, 0), thread, 2.2)

	# The floor darkens under the party cards instead of meeting a hard deck.
	UiStyle.draw_vignette_band(self, Rect2(0, deck - 14, width, 180 - deck + 14), 0.0, 0.8)
	if footer_left != "":
		UiStyle.draw_text(self, Vector2(8, footer + 5.4), footer_left.to_upper(), 5, UiStyle.GOLD_BRIGHT, 140, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.DISPLAY, 0.7)
	UiStyle.draw_text(self, Vector2(width - 156, footer + 5.4), footer_right.to_upper(), 5, UiStyle.TEXT_DIM, 148, HORIZONTAL_ALIGNMENT_RIGHT, UiStyle.DISPLAY)
