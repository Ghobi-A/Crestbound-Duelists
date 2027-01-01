extends RefCounted
class_name GraphicsSettings
## Graphics presets for the painted outdoor look. High: full lighting,
## grading, highlight bloom and battle depth of field. Medium: the same art
## direction with cheaper grading without bloom or depth of field. Low: painted terrain
## and composition only. Web builds default to Medium; the choice persists
## in user://settings.cfg.

const HIGH := "high"
const MEDIUM := "medium"
const LOW := "low"
const PRESETS := [HIGH, MEDIUM, LOW]
const PATH := "user://settings.cfg"

## How the world is shown: the same map stood up in 3D (scripts/hd2d), which
## a new player starts with, or painted flat. Both play exactly alike, and
## Settings > World view changes it at any time.
const PAINTED := "painted"
const HD2D := "hd2d"

static var _preset := ""
static var _view := ""


static func preset() -> String:
	if _preset == "":
		var config := ConfigFile.new()
		var fallback := MEDIUM if OS.has_feature("web") else HIGH
		_preset = str(config.get_value("graphics", "preset", fallback)) if config.load(PATH) == OK else fallback
		if not PRESETS.has(_preset):
			_preset = fallback
	return _preset


static func set_preset(value: String) -> void:
	if not PRESETS.has(value):
		return
	_preset = value
	var config := ConfigFile.new()
	config.load(PATH)
	config.set_value("graphics", "preset", value)
	config.save(PATH)


static func cycle() -> String:
	set_preset(PRESETS[(PRESETS.find(preset()) + 1) % PRESETS.size()])
	return preset()


static func view() -> String:
	if _view == "":
		var config := ConfigFile.new()
		_view = str(config.get_value("graphics", "view", HD2D)) if config.load(PATH) == OK else HD2D
		if not _view in [PAINTED, HD2D]:
			_view = HD2D
	return _view


static func hd2d() -> bool:
	return view() == HD2D


static func set_view(value: String) -> void:
	_view = HD2D if value == HD2D else PAINTED
	var config := ConfigFile.new()
	config.load(PATH)
	config.set_value("graphics", "view", _view)
	config.save(PATH)


static func terrain_detail() -> float:
	return 0.0 if preset() == LOW else 1.0


static func lighting() -> bool:
	return preset() != LOW


static func bloom() -> bool:
	return preset() == HIGH


static func depth_of_field() -> bool:
	## Battle background blur needs a mipmapped screen copy every frame:
	## ~2.6 ms on ANGLE (the WebGL-like path), so High only.
	return preset() == HIGH
