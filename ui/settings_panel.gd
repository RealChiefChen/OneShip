extends GridContainer
## Volume, mouse and display options, each with a button that puts it back to its
## default. Used on the main menu and the pause menu.

## The Reset button for each setting.
@onready var _resets := {
	&"volume": %ResetVolume,
	&"mouse_sensitivity": %ResetSensitivity,
	&"invert_pitch": %ResetInvert,
	&"fullscreen": %ResetFullscreen,
}


func _ready() -> void:
	_show_settings()
	%Volume.value_changed.connect(func(value: float) -> void: _change(&"volume", value))
	%Sensitivity.value_changed.connect(func(value: float) -> void: _change(&"mouse_sensitivity", value))
	%Invert.toggled.connect(func(on: bool) -> void: _change(&"invert_pitch", on))
	%Fullscreen.toggled.connect(func(on: bool) -> void: _change(&"fullscreen", on))
	for setting: StringName in _resets:
		_resets[setting].pressed.connect(_reset.bind(setting))


func _show_settings() -> void:
	%Volume.set_value_no_signal(Settings.volume)
	%Sensitivity.set_value_no_signal(Settings.mouse_sensitivity)
	%Invert.set_pressed_no_signal(Settings.invert_pitch)
	%Fullscreen.set_pressed_no_signal(Settings.fullscreen)
	_update_resets()


func _change(setting: StringName, value: Variant) -> void:
	Settings.set(setting, value)
	Settings.apply()
	_update_resets()


func _reset(setting: StringName) -> void:
	_change(setting, Settings.default_of(setting))
	_show_settings()


## There is nothing to reset while a setting is at its default.
func _update_resets() -> void:
	for setting: StringName in _resets:
		_resets[setting].disabled = is_equal_approx(float(Settings.get(setting)), float(Settings.default_of(setting)))
