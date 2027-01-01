extends Control
class_name SettingsPanel
## Volumes, text speed, impact strength and display, shared by the title screen and
## the field menu. Up/Down picks a row, Left/Right (or Confirm) changes it;
## every change persists at once (AudioSettings, GraphicsSettings, ComfortSettings).

const ROWS := [["Master", "Master volume"], ["Music", "Music"], ["Ambience", "Ambience"], ["SFX", "Effects"], ["Voice", "Voices"], ["text_speed", "Text speed"], ["battle_speed", "Battle speed"], ["timing", "Timed blows"], ["run", "Run"], ["impact", "Screen shake and flashes"],
	["minimap", "Minimap"], ["view", "World view"], ["graphics", "Graphics"], ["fullscreen", "Fullscreen"]]
const CHOICES := ["text_speed", "battle_speed", "timing", "run", "impact", "minimap", "view", "graphics", "fullscreen"]   # rows with a word, not a level
const NOTE_HEIGHT := 9.0

var row := 0
var active := false   # draws the selection only while the player is in it
var note := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _rows() -> Array:
	return ROWS if ComfortSettings.can_fullscreen() else ROWS.slice(0, ROWS.size() - 1)


func _pitch() -> float:
	return minf(15.0, (size.y - NOTE_HEIGHT) / _rows().size())


func handle(event: InputEvent) -> bool:
	## Applies one input; returns true when it was used.
	var vertical := int(event.is_action_pressed("move_down")) - int(event.is_action_pressed("move_up"))
	var horizontal := int(event.is_action_pressed("move_right")) - int(event.is_action_pressed("move_left"))
	if vertical != 0:
		row = wrapi(row + vertical, 0, _rows().size())
		AudioRouter.play_sfx("ui", "move", -6.0)
	elif horizontal != 0 or event.is_action_pressed("interact"):
		change(str(ROWS[row][0]), horizontal if horizontal != 0 else 1)
	else:
		return false
	queue_redraw()
	return true


func change(key: String, direction: int) -> void:
	if key == "graphics":
		GraphicsSettings.cycle()
		note = "Graphics apply on entering an area."
	elif key == "view":
		GraphicsSettings.set_view(GraphicsSettings.PAINTED if GraphicsSettings.hd2d() else GraphicsSettings.HD2D)
		get_tree().call_group(WorldLocation.VIEW_GROUP, "refresh_view")
		note = "The same world, painted flat or standing in 3D."
	elif CHOICES.has(key):
		ComfortSettings.step(key, direction)
		note = "" if key != "timing" else ("Press Confirm as the ring closes on a blow." if ComfortSettings.value(key) else "No rings. Every blow counts as well timed.")
	else:
		AudioSettings.step(key, direction)
		note = ""
	AudioRouter.play_sfx("ui", "move", -2.0)


static func _choice(key: String) -> String:
	match key:
		"graphics": return GraphicsSettings.preset().capitalize()
		"view": return "HD-2D" if GraphicsSettings.hd2d() else "Painted"
	return ComfortSettings.label(key)


func _draw() -> void:
	var rows := _rows()
	var pitch := _pitch()
	for i in rows.size():
		var key := str(rows[i][0])
		var band := Rect2(2, i * pitch, size.x - 4, pitch - 1.5)
		var baseline := band.position.y + band.size.y / 2.0 + 2.6
		var selected := active and i == row
		var value_end := band.end.x - 6.0
		var track_x := band.position.x + band.size.x * 0.48
		if selected:
			UiStyle.draw_selection_band(self, band)
		UiStyle.draw_text(self, Vector2(band.position.x + 5, baseline), str(rows[i][1]), 7,
			UiStyle.GOLD_BRIGHT if selected else UiStyle.TEXT, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
		if CHOICES.has(key):
			var choice := _choice(key)
			# Same arrows on every row: they say "this changes left and right".
			var middle := value_end - 26.0
			var arrows := UiStyle.GOLD_BRIGHT if selected else UiStyle.GOLD_DIM
			UiStyle.draw_text(self, Vector2(middle - 24, baseline), choice, 7, UiStyle.TEXT, 48, HORIZONTAL_ALIGNMENT_CENTER, UiStyle.INTERFACE)
			UiStyle.draw_pointer(self, Vector2(middle + 28, baseline - 2.4), arrows, 2.0)
			draw_colored_polygon(PackedVector2Array([Vector2(middle - 28, baseline - 2.4), Vector2(middle - 26, baseline - 4.0), Vector2(middle - 26, baseline - 0.8)]), arrows)
		else:
			var level := AudioSettings.level(key)
			UiStyle.draw_slider(self, Rect2(track_x, band.position.y + band.size.y / 2.0 - 2.0, value_end - track_x - 17, 4),
				float(level) / AudioSettings.MAX_LEVEL, selected)
			UiStyle.draw_text(self, Vector2(value_end - 14, baseline), str(level), 7, UiStyle.TEXT, 14,
				HORIZONTAL_ALIGNMENT_RIGHT, UiStyle.INTERFACE)
	if note != "":
		UiStyle.draw_text(self, Vector2(6, rows.size() * pitch + 7), note, 6, UiStyle.GOLD, size.x - 12,
			HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
