extends GridContainer
## Volume, mouse and display options. Used on the main menu and the pause menu.


func _ready() -> void:
	%Volume.value = Settings.volume
	%Sensitivity.value = Settings.mouse_sensitivity
	%Invert.button_pressed = Settings.invert_pitch
	%Fullscreen.button_pressed = Settings.fullscreen
	%Volume.value_changed.connect(func(value: float) -> void: _change(&"volume", value))
	%Sensitivity.value_changed.connect(func(value: float) -> void: _change(&"mouse_sensitivity", value))
	%Invert.toggled.connect(func(on: bool) -> void: _change(&"invert_pitch", on))
	%Fullscreen.toggled.connect(func(on: bool) -> void: _change(&"fullscreen", on))


func _change(setting: StringName, value: Variant) -> void:
	Settings.set(setting, value)
	Settings.apply()
