extends TabContainer
## All the settings, each with a button that puts it back to its default. Used on the main
## menu and the pause menu. What they do is up to autoload/settings.gd.

const DISPLAY_SERVERS := {"default": "Automatic", "x11": "X11", "wayland": "Wayland"}

## Whether the button that starts the game again is there. Not in the middle of a mission.
@export var can_restart := false

## The page that new rows go to.
var _page: GridContainer
## For each setting, something that shows its value and its Reset button.
var _showing := {}
var _resets := {}
var _restart: Button

@onready var _is_compatibility := Settings.is_compatibility()
@onready var _is_forward_plus := RenderingServer.get_current_rendering_method() == "forward_plus"


func _ready() -> void:
	visibility_changed.connect(_refresh)
	_refresh()


func _add_general() -> void:
	_add_page("General")
	_add_slider(&"volume", "Volume", 0.0, 1.0, 0.05, "%d%%", 100.0)
	_add_slider(&"mouse_sensitivity", "Mouse sensitivity", 0.2, 3.0, 0.1, "%.1f")
	_add_check(&"invert_pitch", "Invert pitch", "Mouse up pitches down")
	if Trackpad.is_there:
		_add_trackpad()
	_add_slider(&"menu_scale", "Menu size", 0.6, 1.4, 0.05, "%d%%", 100.0, "Of this menu and all the others. The control panels on the ship always fill the window.", true)


func _add_trackpad() -> void:
	var why := "Linux switches the trackpad off for as long as a letter key is down. "
	if Trackpad.can_help:
		_add_check(&"trackpad", "Trackpad", "Works while you hold keys", why + "The game turns that off during a mission, and back on afterwards.")
	else:
		var advice := Label.new()
		advice.text = "Ask your desktop"
		advice.mouse_filter = Control.MOUSE_FILTER_PASS
		_add_row(&"trackpad", "Trackpad", advice, why + "The game cannot change that on this desktop. Look for \"Disable while typing\" in its settings.", func(_on: bool) -> void: pass)


func _add_display() -> void:
	_add_page("Display")
	_add_choice(&"screen", "Window mode", {Settings.Screen.WINDOW: "Windowed", Settings.Screen.FULLSCREEN: "Full screen", Settings.Screen.EXCLUSIVE: "Exclusive full screen"},
			"Exclusive is the fastest: nothing else on the desktop has to be drawn, and on Linux the compositor stays out of the way. Switching to another window takes longer.")
	if DisplayServer.get_screen_count() > 1:
		var monitors := {-1: "Where it opens"}
		for i in DisplayServer.get_screen_count():
			monitors[i] = "Monitor %d" % (i + 1)
		_add_choice(&"monitor", "Monitor", monitors, "The monitor that the game is on.")
	var rhythms := {DisplayServer.VSYNC_DISABLED: "Off", DisplayServer.VSYNC_ENABLED: "On", DisplayServer.VSYNC_ADAPTIVE: "Adaptive"}
	if not _is_compatibility:
		rhythms[DisplayServer.VSYNC_MAILBOX] = "Fast"
	_add_choice(&"vsync", "V-Sync", rhythms,
			"On waits for the monitor, so that the picture never tears. Adaptive does not wait when a frame is late. Off reacts the fastest. Fast draws as much as it can and shows the newest picture.")
	_add_choice(&"fps_limit", "Frame rate limit", {0: "None", 30: "30 per second", 60: "60 per second", 75: "75 per second", 90: "90 per second", 120: "120 per second", 144: "144 per second", 165: "165 per second", 240: "240 per second"},
			"The most pictures that are drawn in a second. A lower number keeps the computer cool and quiet.")
	_add_choice(&"background_fps", "In the background", {0: "Not limited", 10: "10 per second", 30: "30 per second", 60: "60 per second"},
			"The frame rate while you are using another window. The ship flies on all the same.")
	_add_slider(&"brightness", "Brightness", 0.5, 1.6, 0.05, "%d%%", 100.0, "Of everything in space. The panels stay as they are.")
	_add_check(&"show_fps", "Frame rate", "Show it in the corner", "How many pictures are drawn in a second, and how long the slowest of them took.")
	_add_choice(&"renderer", "Renderer", _renderers(),
			"Compatibility uses OpenGL. It runs everywhere and is the fastest on most computers. The other two use Vulkan, or what comes closest to it.")
	if OS.has_feature("linux") or OS.has_feature("bsd"):
		_add_choice(&"display_server", "Display server", DISPLAY_SERVERS,
				"How the game talks to the desktop. On a Wayland desktop, Wayland itself saves a detour and can feel smoother, but it is newer.")
	_restart = Button.new()
	_restart.pressed.connect(Settings.restart)
	_page.get_parent().add_child(_restart)
	_add_card()


func _add_graphics() -> void:
	_add_page("Graphics")
	_add_choice(&"quality", "Quality", {Settings.LOW: "Low", Settings.MEDIUM: "Medium", Settings.HIGH: "High", Settings.ULTRA: "Ultra", Settings.CUSTOM: "Custom"},
			"Sets everything on this page at once. High is what the game is meant to look like.")
	_add_slider(&"resolution", "3D resolution", 0.4, 1.5, 0.05, "%d%%", 100.0, "Size of the 3D picture compared to the window. This makes the biggest difference for a slow graphics card. Panels and letters stay sharp.")
	if _is_forward_plus:
		_add_choice(&"upscaling", "Upscaling", {Viewport.SCALING_3D_MODE_BILINEAR: "Simple", Viewport.SCALING_3D_MODE_FSR: "FSR 1", Viewport.SCALING_3D_MODE_FSR2: "FSR 2"},
				"How a 3D picture that is smaller than the window is made larger. FSR looks sharper but takes more time.")
	var ways := {Settings.Smoothing.NONE: "Off"}
	if not _is_compatibility:
		ways[Settings.Smoothing.FXAA] = "FXAA"
		if Engine.get_version_info().hex >= 0x040500:
			ways[Settings.Smoothing.SMAA] = "SMAA"
	ways.merge({Settings.Smoothing.MSAA_2X: "MSAA 2x", Settings.Smoothing.MSAA_4X: "MSAA 4x", Settings.Smoothing.MSAA_8X: "MSAA 8x"})
	_add_choice(&"smoothing", "Smooth edges", ways, "Makes the edges of things less jagged. Higher numbers look better and need a faster graphics card.")
	_add_choice(&"shadows", "Shadows", {Settings.OFF: "Off", Settings.LOW: "Low", Settings.MEDIUM: "Medium", Settings.HIGH: "High", Settings.ULTRA: "Ultra"}, "How sharp and how smooth the shadows are. With Low, only what is close has some.")
	_add_choice(&"fog", "Fog", {Settings.LOW: "Low", Settings.MEDIUM: "Medium", Settings.HIGH: "High"}, "Distant things turn blurry in the fog. Low leaves out the blur.")
	_add_check(&"glow", "Glow", "Around bright lights", "Bright lights shine beyond their edges.")
	_add_choice(&"detail", "Model detail", {Settings.LOW: "Low", Settings.MEDIUM: "Medium", Settings.HIGH: "High", Settings.ULTRA: "Ultra"}, "How soon simpler models are used for things that are further away. With Low, the light on the control panels is simpler, too.")
	_add_choice(&"effects", "Effects", {Settings.LOW: "Low", Settings.MEDIUM: "Medium", Settings.HIGH: "High"}, "Sparks, debris and the light of explosions.")
	_add_slider(&"dust", "Space dust", 0.0, 1.0, 0.1, "%d%%", 100.0, "Specks that drift past and show how fast the ship is.")
	_add_choice(&"screen_rate", "Instruments", {15: "15 per second", 20: "20 per second", 30: "30 per second", 60: "60 per second", 0: "Every frame"}, "How often the small screens and the instruments are drawn again.")
	_add_card()


## Says what draws the game. Without a proper driver that is the processor, which is slow.
func _add_card() -> void:
	var card := Label.new()
	card.theme_type_variation = &"Caption"
	card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	card.text = "%s, %s" % [RenderingServer.get_video_adapter_name(), DisplayServer.get_name()]
	if Settings.failed:
		card.text = "%s does not work on this computer, so the game went back to what does. (%s)" % [_renderers().merged(DISPLAY_SERVERS)[Settings.failed], card.text]
		Console.color_text(card, Console.WARNING)
	elif Settings.is_software():
		card.text = "The processor has to draw everything, because the driver of the graphics card is missing. (%s)" % card.text
		Console.color_text(card, Console.WARNING)
	_page.get_parent().add_child(card)


func _renderers() -> Dictionary:
	var names := {"compatibility": "Compatibility"}
	if OS.has_feature("linux") or OS.has_feature("bsd"):
		names["compatibility_es"] = "Compatibility (OpenGL ES)"
	names.merge({"mobile": "Mobile", "forward_plus": "Forward+"})
	return names


# ------------------------------------------------------------------- rows

## Pages can be longer than the panel, and scroll then.
func _add_page(title: String) -> void:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override(&"separation", 12)
	scroll.add_child(column)
	_page = GridContainer.new()
	_page.columns = 3
	_page.add_theme_constant_override(&"h_separation", 14)
	_page.add_theme_constant_override(&"v_separation", 7)
	column.add_child(_page)


## Puts a setting on the page: its name, whatever changes it, and its Reset button. `show_value`
## makes the control show the value it is given.
func _add_row(setting: StringName, title: String, control: Control, note: String, show_value: Callable) -> void:
	var label := Label.new()
	label.text = title
	label.tooltip_text = note
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	control.tooltip_text = note
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var reset := Button.new()
	reset.text = "Reset"
	reset.tooltip_text = "Reset to default"
	reset.theme_type_variation = &"CompactButton"
	reset.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	reset.pressed.connect(func() -> void: _change(setting, _default_of(setting)))
	for part: Control in [label, control, reset]:
		_page.add_child(part)
	control.name = String(setting).to_pascal_case()
	reset.name = "Reset" + control.name
	_showing[setting] = show_value
	_resets[setting] = reset


func _add_check(setting: StringName, title: String, text: String, note := "") -> void:
	var box := CheckBox.new()
	box.text = text
	box.toggled.connect(func(on: bool) -> void: _change(setting, on))
	_add_row(setting, title, box, note, box.set_pressed_no_signal)


## `text` is how the number next to the slider is written, after it was multiplied by `times`. With
## `let_go`, nothing happens until the player lets go of the slider. That is for settings that
## move the slider itself.
func _add_slider(setting: StringName, title: String, from: float, to: float, step: float, text: String, times := 1.0, note := "", let_go := false) -> void:
	var row := HBoxContainer.new()
	var slider := HSlider.new()
	slider.min_value = from
	slider.max_value = to
	slider.step = step
	slider.custom_minimum_size.x = 120.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.tooltip_text = note
	var number := Label.new()
	number.custom_minimum_size.x = 48.0
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(slider)
	row.add_child(number)
	var show_value := func(value: float) -> void:
		slider.set_value_no_signal(value)
		number.text = text % snappedf(value * times, 0.01)
	if let_go:
		slider.drag_started.connect(slider.set_meta.bind(&"held", true))
		slider.drag_ended.connect(func(_moved: bool) -> void:
			slider.set_meta(&"held", false)
			_change(setting, slider.value))
	slider.value_changed.connect(func(value: float) -> void:
		if slider.get_meta(&"held", false):
			show_value.call(value)
		else:
			_change(setting, value))
	_add_row(setting, title, row, note, show_value)


## `choices` has a name for every value that the setting can have.
func _add_choice(setting: StringName, title: String, choices: Dictionary, note := "") -> void:
	var button := OptionButton.new()
	button.fit_to_longest_item = false
	MenuScale.sharpen_choices(button)
	button.theme_type_variation = &"CompactOption"
	var values := choices.keys()
	for value: Variant in values:
		button.add_item(choices[value])
	button.item_selected.connect(func(index: int) -> void: _change(setting, values[index]))
	_add_row(setting, title, button, note, func(value: Variant) -> void: button.select(values.find(value)))


# ----------------------------------------------------------------- values

## Quality is not a setting of its own. It stands for the ones below it.
func _value_of(setting: StringName) -> Variant:
	return Settings.quality() if setting == &"quality" else Settings.get(setting)


func _default_of(setting: StringName) -> Variant:
	return Settings.HIGH if setting == &"quality" else Settings.default_of(setting)


func _change(setting: StringName, value: Variant) -> void:
	if setting != &"quality":
		Settings.set(setting, value)
	elif value != Settings.CUSTOM:
		Settings.use_quality(value)
	Settings.apply()
	_refresh()


func _refresh() -> void:
	if not is_visible_in_tree():
		return
	if _showing.is_empty():
		# This makes a lot of nodes, so not before somebody wants to see them.
		_add_general()
		_add_display()
		_add_graphics()
	for setting: StringName in _showing:
		_showing[setting].call(_value_of(setting))
		# There is nothing to reset while a setting is at its default.
		_resets[setting].disabled = Settings.is_same(_value_of(setting), _default_of(setting))
	_restart.visible = Settings.needs_restart()
	_restart.disabled = not can_restart
	_restart.text = "Start the game again to use it" if can_restart else "Used from the next start of the game on"
