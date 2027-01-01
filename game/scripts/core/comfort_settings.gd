extends RefCounted
class_name ComfortSettings
## Reading and motion preferences: how fast dialogue appears, how hard the
## screen reacts to a blow, and whether the game fills the display. Saved
## beside the graphics and volume choices in user://settings.cfg.

const PATH := GraphicsSettings.PATH
const TEXT_SPEEDS := ["slow", "normal", "fast", "instant"]
const TEXT_RATES := {"slow": 32.0, "normal": 55.0, "fast": 110.0, "instant": INF}
const IMPACTS := ["full", "reduced", "off"]
const IMPACT_SCALE := {"full": 1.0, "reduced": 0.4, "off": 0.0}
const BATTLE_SPEEDS := ["normal", "fast", "faster"]
const BATTLE_RATES := {"normal": 1.0, "fast": 1.5, "faster": 2.25}
const RUNS := ["hold", "always"]   # hold the run button to run, or run and hold it to walk
const DEFAULTS := {"text_speed": "normal", "battle_speed": "normal", "run": "hold", "impact": "full", "timing": true, "minimap": true, "fullscreen": false}

static var _values: Dictionary = {}


static func value(key: String) -> Variant:
	if _values.is_empty():
		var config := ConfigFile.new()
		var loaded := config.load(PATH) == OK
		for name: String in DEFAULTS:
			_values[name] = config.get_value("comfort", name, _first(name)) if loaded else _first(name)
		# A hand-edited or damaged file falls back instead of failing.
		if not TEXT_SPEEDS.has(_values.text_speed): _values.text_speed = DEFAULTS.text_speed
		if not BATTLE_SPEEDS.has(_values.battle_speed): _values.battle_speed = DEFAULTS.battle_speed
		if not RUNS.has(_values.run): _values.run = DEFAULTS.run
		if not IMPACTS.has(_values.impact): _values.impact = DEFAULTS.impact
		if not _values.timing is bool: _values.timing = DEFAULTS.timing
		if not _values.minimap is bool: _values.minimap = DEFAULTS.minimap
		if not _values.fullscreen is bool: _values.fullscreen = DEFAULTS.fullscreen
	return _values[key]


static func _first(key: String) -> Variant:
	## What a new player starts with. A phone's pad has no run button to hold.
	return "always" if key == "run" and InputDevice.touch_pad() else DEFAULTS[key]


static func set_value(key: String, choice: Variant) -> void:
	value(key)
	_values[key] = choice
	var config := ConfigFile.new()
	config.load(PATH)
	config.set_value("comfort", key, choice)
	config.save(PATH)


static func step(key: String, direction: int) -> void:
	match key:
		"text_speed": set_value(key, TEXT_SPEEDS[clampi(TEXT_SPEEDS.find(value(key)) + direction, 0, TEXT_SPEEDS.size() - 1)])
		"battle_speed": set_value(key, BATTLE_SPEEDS[clampi(BATTLE_SPEEDS.find(value(key)) + direction, 0, BATTLE_SPEEDS.size() - 1)])
		"run": set_value(key, "hold" if value(key) == "always" else "always")
		"impact": set_value(key, IMPACTS[clampi(IMPACTS.find(value(key)) - direction, 0, IMPACTS.size() - 1)])
		"timing", "minimap": set_value(key, not value(key))
		"fullscreen":
			set_value(key, not value(key))
			apply_window()


static func text_rate() -> float:
	## Characters per second.
	return TEXT_RATES[value("text_speed")]


static func battle_rate() -> float:
	## How fast a round plays out once it is chosen.
	return BATTLE_RATES[value("battle_speed")]


static func runs(held: bool) -> bool:
	## Whether Kai runs, given whether the run button is down.
	return held != (value("run") == "always")


static func impact() -> float:
	## Multiplies screen shake and full-field flashes.
	return IMPACT_SCALE[value("impact")]


static func can_fullscreen() -> bool:
	## Browsers and phones own their own window.
	return not (OS.has_feature("web") or OS.has_feature("mobile") or DisplayServer.get_name() == "headless")


static func apply_window() -> void:
	if not can_fullscreen():
		return
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if value("fullscreen") else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)


static func label(key: String) -> String:
	if key in ["fullscreen", "minimap", "timing"]:
		return "On" if value(key) else "Off"
	return str(value(key)).capitalize()
