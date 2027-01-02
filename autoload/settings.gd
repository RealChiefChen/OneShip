extends Node
## Everything a player can set, saved to user://settings.cfg, and what it means for the
## window and the renderer. ui/settings_panel.gd puts it on the screen.
##
## To add a setting, add a variable with its default here, its name to KEYS and a row to
## ui/settings_panel.gd. What it does belongs in apply(). If it is about a single node,
## that node can also follow `changed`.

## Something has been set to another value.
signal changed

const PATH := "user://settings.cfg"
## Godot reads this before it starts to draw. See `renderer`.
const RENDERER_PATH := "user://renderer.cfg"
## What that file says about `renderer` and `display_server`. It ends up in the project settings.
const KEPT_RENDERER := "oneship/renderer"
const KEPT_DISPLAY_SERVER := "oneship/display_server"

## How much work goes into a part of the picture.
enum { OFF, LOW, MEDIUM, HIGH, ULTRA, CUSTOM }
enum Screen { WINDOW, FULLSCREEN, EXCLUSIVE }
enum Smoothing { NONE, FXAA, SMAA, MSAA_2X, MSAA_4X, MSAA_8X }

const KEYS: Array[StringName] = [
	&"player_name", &"last_address", &"show_help",
	&"volume", &"mouse_sensitivity", &"invert_pitch", &"trackpad", &"menu_scale",
	&"screen", &"monitor", &"vsync", &"fps_limit", &"background_fps", &"brightness", &"show_fps", &"renderer", &"display_server",
	&"resolution", &"upscaling", &"smoothing", &"shadows", &"fog", &"glow", &"detail", &"effects", &"dust", &"screen_rate",
]

## Settings that belong together. HIGH is what the game is meant to look like.
const QUALITIES := {
	LOW: {&"resolution": 0.75, &"smoothing": Smoothing.NONE, &"shadows": OFF, &"fog": LOW, &"glow": false, &"detail": LOW, &"effects": LOW, &"dust": 0.4, &"screen_rate": 15},
	MEDIUM: {&"resolution": 1.0, &"smoothing": Smoothing.MSAA_2X, &"shadows": MEDIUM, &"fog": MEDIUM, &"glow": true, &"detail": MEDIUM, &"effects": MEDIUM, &"dust": 1.0, &"screen_rate": 20},
	HIGH: {&"resolution": 1.0, &"smoothing": Smoothing.MSAA_4X, &"shadows": HIGH, &"fog": HIGH, &"glow": true, &"detail": HIGH, &"effects": HIGH, &"dust": 1.0, &"screen_rate": 30},
	ULTRA: {&"resolution": 1.0, &"smoothing": Smoothing.MSAA_8X, &"shadows": ULTRA, &"fog": HIGH, &"glow": true, &"detail": ULTRA, &"effects": HIGH, &"dust": 1.0, &"screen_rate": 0},
}

## Ways to draw the game: what Godot calls the renderer, and its driver if that matters.
const RENDERERS := {
	"compatibility_es": ["gl_compatibility", "opengl3_es"],
	"compatibility": ["gl_compatibility", ""],
	"mobile": ["mobile", ""],
	"forward_plus": ["forward_plus", ""],
}

var player_name := ""
var last_address := "127.0.0.1"
## Whether the controls panel is open. Remembered between stations.
var show_help := true

var volume := 0.8
var mouse_sensitivity := 1.0
var invert_pitch := false
## Linux only: whether the trackpad of a laptop also works while keys are held down. See trackpad.gd.
var trackpad := true
## How large the menus are. The control panels of the stations always fill the window. See
## ui/menu_scale.gd.
var menu_scale := 1.0

var screen := Screen.WINDOW
## The monitor that the game is on, or -1 for the one where it opens.
var monitor := -1
var vsync: int = DisplayServer.VSYNC_ENABLED
## Frames per second at most, or 0 for as many as possible.
var fps_limit := 0
## The same while the player is doing something else. A host still sends as often as before.
var background_fps := 30
## How much the Pilot sees at once, from top to bottom in degrees.
var brightness := 1.0
var show_fps := false
## One of RENDERERS. It is only used from the next start on, and if it does not work the
## game goes back to the last one that did.
var renderer := "compatibility"
## Linux only: "default", "x11" or "wayland". Works like `renderer`.
var display_server := "default"

## Size of the 3D picture compared to the window. Panels and letters always stay sharp.
var resolution := 1.0
## One of Viewport's SCALING_3D_MODE_…, for when the 3D picture is smaller than the window.
var upscaling: int = Viewport.SCALING_3D_MODE_BILINEAR
var smoothing := Smoothing.MSAA_4X
var shadows := HIGH
var fog := HIGH
var glow := true
var detail := HIGH
var effects := HIGH
## The share of the dust in space that is there.
var dust := 1.0
## How often the small screens and the instruments are drawn again, in times per second, or
## 0 for every frame.
var screen_rate := 30

## The renderer or display server that was tried at the last start but did not work.
var failed := ""

## What each setting is before anything has been loaded.
var _defaults := {}
## What has been passed on to the window and the renderer.
var _applied := {}
var _in_front := true
var _headless := DisplayServer.get_name() == "headless"
var _counter: FrameCounter


func _ready() -> void:
	for key in KEYS:
		_defaults[key] = get(key)
	var file := ConfigFile.new()
	if file.load(PATH) == OK:
		for key in KEYS:
			set(key, file.get_value("player", key, get(key)))
		if file.get_value("player", "fullscreen", false) and not file.has_section_key("player", "screen"):
			screen = Screen.FULLSCREEN  # from before there was a choice
	elif is_software():
		use_quality(LOW)
		resolution = 0.5
	if player_name.is_empty():
		player_name = OS.get_environment("USERNAME") if OS.has_environment("USERNAME") else OS.get_environment("USER")
		player_name = player_name.capitalize().left(14)
	if not is_headless():
		_check_renderer(file)
		_drop_unsupported()
	apply()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_in_front = what == NOTIFICATION_APPLICATION_FOCUS_IN
		_limit_frames()


func save() -> void:
	_write(false)


## What a setting is until the player changes it.
func default_of(setting: StringName) -> Variant:
	return _defaults[setting]


## Which of QUALITIES the settings are at the moment, or CUSTOM.
func quality() -> int:
	for level: int in QUALITIES:
		var wanted: Dictionary = QUALITIES[level]
		if wanted.keys().all(func(setting: StringName) -> bool: return is_same(wanted[setting], get(setting))):
			return level
	return CUSTOM


## Whether two values of a setting mean the same. Sliders are not always exact.
func is_same(a: Variant, b: Variant) -> bool:
	return is_equal_approx(a, b) if a is float else a == b


func use_quality(level: int) -> void:
	for setting: StringName in QUALITIES[level]:
		set(setting, QUALITIES[level][setting])


## Runs without a window, for example as a server.
func is_headless() -> bool:
	return _headless


## Whether the processor has to draw everything, because no graphics card can be used.
func is_software() -> bool:
	var card := RenderingServer.get_video_adapter_name().to_lower()
	return "llvmpipe" in card or "softpipe" in card or "swiftshader" in card


## Whether the game is being drawn with OpenGL, which is the lightest way but has fewer options.
func is_compatibility() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


# ------------------------------------------------------------ passing it on

func apply() -> void:
	if _is_new(&"volume"):
		AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
		AudioServer.set_bus_mute(0, volume <= 0.001)
	_limit_frames()
	if not is_headless():
		_set_up_window()
		_set_up_shadows()
		var window := get_tree().root
		set_up(window)
		window.scaling_3d_scale = resolution
		if RenderingServer.get_current_rendering_method() == "forward_plus":
			window.scaling_3d_mode = upscaling as Viewport.Scaling3DMode
		if show_fps and not _counter:
			_counter = FrameCounter.new()
			add_child(_counter)
		elif not show_fps and _counter:
			_counter.queue_free()
			_counter = null
	changed.emit()


## Tells a viewport how good its 3D picture should be. The window gets this here, smaller
## views have to ask for it.
func set_up(view: Viewport) -> void:
	match smoothing:
		Smoothing.MSAA_2X:
			view.msaa_3d = Viewport.MSAA_2X
		Smoothing.MSAA_4X:
			view.msaa_3d = Viewport.MSAA_4X
		Smoothing.MSAA_8X:
			view.msaa_3d = Viewport.MSAA_8X
		_:
			view.msaa_3d = Viewport.MSAA_DISABLED
	if not is_compatibility():
		view.screen_space_aa = {Smoothing.FXAA: 1, Smoothing.SMAA: 2}.get(smoothing, 0)
	# How many pixels a simpler version of a model may be off.
	view.mesh_lod_threshold = {LOW: 5.0, MEDIUM: 2.0, HIGH: 1.0}.get(detail, 0.0)


func _set_up_window() -> void:
	var moves := _is_new(&"monitor") and monitor >= 0 and monitor < DisplayServer.get_screen_count()
	if _is_new(&"screen") or moves:
		var full := [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
		var was_full := DisplayServer.window_get_mode() in full
		if was_full:
			# Even if it only moves, or it would forget how large it was before.
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		if moves and was_full:
			DisplayServer.window_set_position(DisplayServer.screen_get_position(monitor) + Vector2i(DisplayServer.screen_get_size(monitor) * 0.25))
		elif moves:
			DisplayServer.window_set_current_screen(monitor)
		if screen != Screen.WINDOW:
			DisplayServer.window_set_mode(full[0] if screen == Screen.FULLSCREEN else full[1])
	if _is_new(&"vsync"):
		DisplayServer.window_set_vsync_mode(vsync as DisplayServer.VSyncMode)


## The sun is the only thing that casts shadows. See world/sun.gd for the rest of it.
func _set_up_shadows() -> void:
	if _is_new(&"shadows"):
		RenderingServer.directional_shadow_atlas_set_size({LOW: 1024, ULTRA: 4096}.get(shadows, 2048), true)
		var softness := {HIGH: RenderingServer.SHADOW_QUALITY_SOFT_LOW, ULTRA: RenderingServer.SHADOW_QUALITY_SOFT_HIGH}
		RenderingServer.directional_soft_shadow_filter_set_quality(softness.get(shadows, RenderingServer.SHADOW_QUALITY_HARD))


func _limit_frames() -> void:
	if is_headless():
		Engine.max_fps = Engine.physics_ticks_per_second  # nobody sees more than that
	elif _in_front or background_fps == 0:
		Engine.max_fps = fps_limit
	else:
		Engine.max_fps = background_fps if fps_limit == 0 else mini(background_fps, fps_limit)


## Whether a setting is not what it was when this was asked last.
func _is_new(setting: StringName) -> bool:
	if _applied.get(setting) == get(setting):
		return false
	_applied[setting] = get(setting)
	return true


# ------------------------------------------------------------- the renderer
# Godot picks the renderer before the game runs, so another one needs a new start. It is
# only written to RENDERER_PATH once it has worked. If a driver crashes, the game simply
# starts the old way again the next time.

## Whether the game has to be started again to be drawn the way the player wants.
func needs_restart() -> bool:
	return not is_headless() and not _is_running(renderer, display_server)


func restart() -> void:
	if _write(true) != OK:
		return  # it could go on forever
	if EngineDebugger.is_active():
		_keep_renderer()  # the editor does not let a game start itself again
	else:
		var arguments: Array[String] = ["--rendering-method", RENDERERS[renderer][0]]
		if RENDERERS[renderer][1]:
			arguments.append_array(["--rendering-driver", RENDERERS[renderer][1]])
		if display_server != "default":
			arguments.append_array(["--display-driver", display_server])
		if not OS.has_feature("template"):
			arguments.append_array(["--path", ProjectSettings.globalize_path("res://")])
		if not OS.get_cmdline_user_args().is_empty():
			arguments.append("--")
			arguments.append_array(OS.get_cmdline_user_args())
		OS.set_restart_on_exit(true, PackedStringArray(arguments))
	get_tree().quit()


## Called once at the start.
func _check_renderer(file: ConfigFile) -> void:
	if not RENDERERS.has(renderer):
		renderer = _defaults.renderer
	var kept: Array = [ProjectSettings.get_setting(KEPT_RENDERER, _defaults.renderer), ProjectSettings.get_setting(KEPT_DISPLAY_SERVER, _defaults.display_server)]
	if file.get_value("player", "trying", false):
		if needs_restart():
			# It does not work here, so stay with what does.
			failed = display_server if _is_running(renderer, "default") else renderer
			for other: String in RENDERERS:
				if _is_running(other, "default"):
					renderer = other
			display_server = "default"
		_keep_renderer()
		_write(false)
	elif kept != [renderer, display_server]:
		restart.call_deferred()  # changed in the settings, but then the game was closed by hand


func _is_running(wanted: String, server: String) -> bool:
	var driver: String = RENDERERS[wanted][1]
	return (RenderingServer.get_current_rendering_method() == RENDERERS[wanted][0]
			and (driver.is_empty() or RenderingServer.get_current_rendering_driver_name() == driver)
			and (server == "default" or DisplayServer.get_name().to_lower() == server))


## Lets Godot start this way from now on.
func _keep_renderer() -> void:
	if renderer == _defaults.renderer and display_server == _defaults.display_server:
		if FileAccess.file_exists(RENDERER_PATH):
			DirAccess.remove_absolute(RENDERER_PATH)
		return
	var file := ConfigFile.new()
	file.set_value(KEPT_RENDERER.get_slice("/", 0), KEPT_RENDERER.get_slice("/", 1), renderer)
	file.set_value(KEPT_DISPLAY_SERVER.get_slice("/", 0), KEPT_DISPLAY_SERVER.get_slice("/", 1), display_server)
	file.set_value("rendering", "renderer/rendering_method", RENDERERS[renderer][0])
	if RENDERERS[renderer][1]:
		file.set_value("rendering", "gl_compatibility/driver", RENDERERS[renderer][1])
		file.set_value("rendering", "gl_compatibility/driver.linuxbsd", RENDERERS[renderer][1])
	if renderer == "forward_plus":
		# The project does without this, because with Compatibility it can make surfaces flicker, and it is
		# no faster. Forward+ is made for it.
		file.set_value("rendering", "driver/depth_prepass/enable", true)
	if display_server != "default":
		file.set_value("display", "display_server/driver", display_server)
		file.set_value("display", "display_server/driver.linuxbsd", display_server)
	file.save(RENDERER_PATH)


## Some things need a certain renderer, which may be another one now than when they were chosen.
func _drop_unsupported() -> void:
	if is_compatibility():
		if smoothing == Smoothing.FXAA or smoothing == Smoothing.SMAA:
			smoothing = Smoothing.MSAA_2X
		if vsync == DisplayServer.VSYNC_MAILBOX:
			vsync = DisplayServer.VSYNC_ENABLED


func _write(trying: bool) -> Error:
	var file := ConfigFile.new()
	for key in KEYS:
		file.set_value("player", key, get(key))
	if trying:
		file.set_value("player", "trying", true)
	return file.save(PATH)
