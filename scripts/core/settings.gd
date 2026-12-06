class_name Settings
extends RefCounted
## Impostazioni utente persistenti (user://impostazioni.cfg).

const PATH := "user://impostazioni.cfg"
const DEFAULTS := {"fullscreen": false, "autosave": 6, "ui_scale": 1.0, "volume": 0.7, "tutorial": true, "edge_pan": false, "lang": ""}

static var values := {}


static func load_settings() -> void:
	values = DEFAULTS.duplicate()
	var cf := ConfigFile.new()
	if cf.load(PATH) == OK:
		for k in DEFAULTS:
			values[k] = cf.get_value("game", k, DEFAULTS[k])
	if String(values["lang"]) == "":
		values["lang"] = "it" if OS.get_locale_language() == "it" else "en"


static func save_settings() -> void:
	var cf := ConfigFile.new()
	for k in values:
		cf.set_value("game", k, values[k])
	cf.save(PATH)


static func get_value(k: String):
	if values.is_empty():
		load_settings()
	return values.get(k, DEFAULTS.get(k))


static func set_value(k: String, v) -> void:
	if values.is_empty():
		load_settings()
	values[k] = v
	save_settings()
	apply()


static func apply() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var fs: bool = get_value("fullscreen")
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fs else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != want and not (not fs and DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MAXIMIZED):
		DisplayServer.window_set_mode(want)
	var tree := Engine.get_main_loop() as SceneTree
	if tree:
		tree.root.content_scale_factor = float(get_value("ui_scale"))
	var bus := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(float(get_value("volume")), 0.0001)))
