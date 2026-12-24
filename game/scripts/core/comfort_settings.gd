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
const DEFAULTS := {"text_speed": "normal", "impact": "full", "minimap": true, "fullscreen": false}

static var _values: Dictionary = {}


static func value(key: String) -> Variant:
	if _values.is_empty():
		var config := ConfigFile.new()
		var loaded := config.load(PATH) == OK
		for name: String in DEFAULTS:
			_values[name] = config.get_value("comfort", name, DEFAULTS[name]) if loaded else DEFAULTS[name]
		# A hand-edited or damaged file falls back instead of failing.
		if not TEXT_SPEEDS.has(_values.text_speed): _values.text_speed = DEFAULTS.text_speed
		if not IMPACTS.has(_values.impact): _values.impact = DEFAULTS.impact
		if not _values.minimap is bool: _values.minimap = DEFAULTS.minimap
		if not _values.fullscreen is bool: _values.fullscreen = DEFAULTS.fullscreen
	return _values[key]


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
		"impact": set_value(key, IMPACTS[clampi(IMPACTS.find(value(key)) - direction, 0, IMPACTS.size() - 1)])
		"minimap": set_value(key, not value(key))
		"fullscreen":
			set_value(key, not value(key))
			apply_window()


static func text_rate() -> float:
	## Characters per second.
	return TEXT_RATES[value("text_speed")]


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
	if key in ["fullscreen", "minimap"]:
		return "On" if value(key) else "Off"
	return str(value(key)).capitalize()
