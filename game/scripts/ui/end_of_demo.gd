extends Control
class_name EndOfDemoScreen
## Where the story pauses. After Chapter One the credits roll, then a card
## offers Chapter Two (Civara, save intact), Quick Battle and Title; Confirm or
## Back during the roll jumps straight to the card. After the opening of Chapter
## Two, the end of what is built so far, the card comes at once.

const BOOT_SCENE := "res://scenes/boot/boot.tscn"
const PARTY_SETUP_SCENE := "res://scenes/ui/party_setup.tscn"
const QUICK_BATTLE_CLASS := "warrior"
const ROLL_SPEED := 14.0  # logical px per second
## The story save stands where the story stopped, so the first option of either
## card simply loads it.
const CARDS := {
	"chapter_one": {"title": "END OF CHAPTER ONE", "line": "The hard part starts tomorrow.", "options": ["Chapter Two", "Quick Battle", "Title"]},
	"opening": {"title": "TO BE CONTINUED", "line": "The Crossing opens at first bell.", "options": ["Continue", "Quick Battle", "Title"]},
}
const CREDITS := [
	["title", "CRESTBOUND DUELISTS"],
	["sub", "Chapter One: The Crest at Greymere"],
	["gap", ""],
	["head", "Direction, story and design"],
	["line", "The Crestbound Duelists project"],
	["gap", ""],
	["head", "Combat and balance"],
	["line", "Python reference engine and Monte Carlo lab"],
	["line", "Godot battle runtime, replayed for parity"],
	["gap", ""],
	["head", "Art"],
	["line", "Pixel art generated with PixelLab"],
	["line", "and reviewed frame by frame"],
	["gap", ""],
	["head", "Music and sound"],
	["line", "Original score tracks"],
	["line", "Sound effects generated with ElevenLabs"],
	["gap", ""],
	["head", "Built with"],
	["line", "Godot 4"],
	["line", "Claude Code"],
	["gap", ""],
	["head", "Thank you for playing"],
]

## Set by the title screen's Credits: the roll, then straight back to the title.
static var credits_only := false

var _roll := 0.0
var _card := false
var _index := 0
var _text: Dictionary = CARDS.chapter_one
var _options: Array = _text.options
var _hints: HintBar


func _ready() -> void:
	# The background is drawn in _draw: a child would paint over it.
	_hints = HintBar.create(self, Rect2(0, 166, 320, 12), [["interact", "Skip"]])
	AudioRouter.play_music("main_theme" if credits_only else "chapter_ending")
	AudioRouter.stop_ambience()
	if credits_only:
		return
	SaveManager.save_game()
	if GameState.has_flag("chapter_two_opening_complete"):
		_text = CARDS.opening
		_options = _text.options
		_show_card()


func _process(delta: float) -> void:
	if not _card:
		_roll += delta * ROLL_SPEED
		if _roll > _credits_height() + 190.0:
			_show_card()
	queue_redraw()


func _credits_height() -> float:
	return CREDITS.size() * 12.0


func _show_card() -> void:
	if credits_only:
		credits_only = false
		SceneTransition.change_scene(BOOT_SCENE)
		set_process(false)
		return
	_card = true
	_hints.set_items([["move_v", "Choose"], ["interact", "Confirm"]])


func _unhandled_input(event: InputEvent) -> void:
	if not _card:
		if event.is_action_pressed("interact") or event.is_action_pressed("cancel"):
			get_viewport().set_input_as_handled()
			_show_card()
		return
	var step := int(event.is_action_pressed("move_down")) - int(event.is_action_pressed("move_up"))
	if step != 0:
		_index = wrapi(_index + step, 0, _options.size())
		AudioRouter.play_sfx("ui", "move")
	elif event.is_action_pressed("interact"):
		AudioRouter.play_sfx("ui", "confirm")
		match _options[_index]:
			"Chapter Two", "Continue":
				if SaveManager.load_game():
					SceneTransition.change_scene(GameState.current_scene)
				else:
					SceneTransition.change_scene(BOOT_SCENE)
			"Quick Battle":
				GameState.start_quick_battle(QUICK_BATTLE_CLASS)
				SceneTransition.change_scene(PARTY_SETUP_SCENE, "spectral")
			"Title":
				SceneTransition.change_scene(BOOT_SCENE)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, PresentationLayout.CANVAS), Color(0.035, 0.04, 0.055))
	if not _card:
		var y := 190.0 - _roll
		for row in CREDITS:
			var kind := str(row[0])
			var text := str(row[1])
			match kind:
				"title":
					UiStyle.draw_text(self, Vector2(0, y), text, 12, UiStyle.GOLD_BRIGHT, 320, HORIZONTAL_ALIGNMENT_CENTER, UiStyle.DISPLAY, 2.0)
				"sub":
					UiStyle.draw_text(self, Vector2(0, y), text, 7, UiStyle.TEXT, 320, HORIZONTAL_ALIGNMENT_CENTER, UiStyle.SERIF)
				"head":
					UiStyle.draw_text(self, Vector2(0, y), text.to_upper(), 6, UiStyle.GOLD, 320, HORIZONTAL_ALIGNMENT_CENTER, UiStyle.MEDIUM, 1.0)
				"line":
					UiStyle.draw_text(self, Vector2(0, y), text, 7, UiStyle.TEXT, 320, HORIZONTAL_ALIGNMENT_CENTER, UiStyle.SERIF)
			y += 12.0
		return
	UiStyle.draw_text(self, Vector2(0, 52), str(_text.title), 14, UiStyle.GOLD_BRIGHT, 320, HORIZONTAL_ALIGNMENT_CENTER, UiStyle.DISPLAY, 2.0)
	UiStyle.draw_text(self, Vector2(0, 68), str(_text.line), 7, UiStyle.TEXT, 320, HORIZONTAL_ALIGNMENT_CENTER, UiStyle.SERIF)
	for i in _options.size():
		var band := Rect2(110, 92 + i * 14, 100, 11)
		if i == _index:
			UiStyle.draw_selection_band(self, band)
		UiStyle.draw_text(self, Vector2(0, band.position.y + 8.5), str(_options[i]), 7,
			UiStyle.GOLD_BRIGHT if i == _index else UiStyle.TEXT, 320, HORIZONTAL_ALIGNMENT_CENTER, UiStyle.SERIF)
