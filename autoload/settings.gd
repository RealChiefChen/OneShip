extends Node
## Player preferences, saved to user://settings.cfg.

const PATH := "user://settings.cfg"

var player_name := ""
var last_address := "127.0.0.1"
var mouse_sensitivity := 1.0
var invert_pitch := false
var volume := 0.8
var fullscreen := false
## Whether the controls panel is open. Remembered between stations.
var show_help := true

## What each setting is before anything has been loaded.
var _defaults := {}


func _ready() -> void:
	for key in _keys():
		_defaults[key] = get(key)
	var file := ConfigFile.new()
	if file.load(PATH) == OK:
		for key in _keys():
			set(key, file.get_value("player", key, get(key)))
	if player_name.is_empty():
		player_name = OS.get_environment("USERNAME") if OS.has_environment("USERNAME") else OS.get_environment("USER")
		player_name = player_name.capitalize().left(14)
	apply()


func save() -> void:
	var file := ConfigFile.new()
	for key in _keys():
		file.set_value("player", key, get(key))
	file.save(PATH)


## What a setting is until the player changes it.
func default_of(setting: StringName) -> Variant:
	return _defaults[String(setting)]


func apply() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(0, volume <= 0.001)
	if DisplayServer.get_name() != "headless":
		var wanted := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		var is_full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		if fullscreen != is_full:
			DisplayServer.window_set_mode(wanted)


func _keys() -> Array[String]:
	return ["player_name", "last_address", "mouse_sensitivity", "invert_pitch", "volume", "fullscreen", "show_help"]
