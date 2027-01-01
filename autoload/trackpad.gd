extends Node
## Lets the trackpad of a laptop work while keys are held down. Only Linux needs this.
##
## Linux switches a trackpad off for as long as a letter key is down, so that nobody moves the mouse with
## the palm of their hand while writing. That is called "disable while typing". In here one hand holds W, A,
## S or D all the time while the other one steers. So the game turns it off while there is a mission on the
## screen, and back on as soon as the player does something else.
##
## Only the desktop can do that, and each has a tool of its own for it, see the classes at the end. The tools
## take a moment, so they run in a thread. What has been changed is noted in a file. If the game does not get
## to put it back itself, because it crashed or was stopped, a small script does that, or else the next start.

## Seconds until it happens after the window has come to the front. If there is a second copy of the game, that
## has to put its own change back first.
const WAIT := 0.5
## The notes of the game with this process id.
const NOTES := "user://trackpad_%d.cfg"
## Where Linux keeps what it knows about all devices. Those for input have numbers that begin with 13.
const DEVICES := "/run/udev/data"
const FLATPAK := "/.flatpak-info"

## Whether this computer has a trackpad that may need help.
var is_there := false
## Whether the game can do that on this desktop.
var can_help := false

var _ways: Array[Way] = []
var _in_front := true
var _waited := 0.0
var _is_on := false
var _thread: Thread
## The process id of the script that waits for the end of the game.
var _guard := 0

@onready var _notes := NOTES % OS.get_process_id()


func _ready() -> void:
	set_process(false)
	if Settings.is_headless() or not (OS.has_feature("linux") or OS.has_feature("bsd")):
		return
	var knows := DirAccess.dir_exists_absolute(DEVICES)
	var trackpads := _trackpads() if knows else PackedStringArray()
	is_there = not trackpads.is_empty() or not knows
	if is_there:
		_ways = _find_ways(trackpads)
		_thread = Thread.new()
		_thread.start(_begin)
		set_process(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_in_front = what == NOTIFICATION_APPLICATION_FOCUS_IN


func _process(delta: float) -> void:
	if _thread:
		if _thread.is_alive():
			return
		_thread.wait_to_finish()
		_thread = null
	_waited = _waited + delta if can_help and Settings.trackpad and _in_front and Game.current else 0.0
	if (_waited > WAIT) != _is_on:
		_is_on = not _is_on
		_thread = Thread.new()
		_thread.start(_turn_on if _is_on else _put_back.bind(_notes))


func _exit_tree() -> void:
	if _thread:
		_thread.wait_to_finish()
	_put_back(_notes)


# --------------------------------------------------------------- in the thread

## From now on the trackpad works while keys are held down.
func _turn_on() -> void:
	var changed := _look()
	if changed.is_empty():
		return  # it does so already
	var notes := ConfigFile.new()
	notes.set_value("trackpad", "changed", changed)
	notes.save(_notes)
	_post_guard(changed)
	for item: Array in changed:
		Way.run(_way_of(item[0]).switch(item[1], false))
	if not _look().is_empty():
		can_help = false  # it did not work


## Everything that the notes say is as it was before.
func _put_back(path: String) -> void:
	var notes := ConfigFile.new()
	if not FileAccess.file_exists(path) or notes.load(path) != OK:
		return
	for item: Array in notes.get_value("trackpad", "changed", []):
		Way.run(_way_of(item[0]).switch(item[1], true))
	DirAccess.remove_absolute(path)


## Where it is on at the moment, as a tool and what that calls it. Also finds out whether any of the tools
## can tell.
func _look() -> Array:
	var found := []
	for way in _ways:
		for where in way.find():
			found.append([way.tool, where])
	can_help = _ways.any(func(way: Way) -> bool: return way.knows)
	return found


## There may be notes left from a game that came to a sudden end together with the whole desktop.
func _begin() -> void:
	for file in DirAccess.get_files_at("user://"):
		if file.match(NOTES.get_file().replace("%d", "*")) and not DirAccess.dir_exists_absolute("/proc/%d" % file.to_int()):
			_put_back("user://" + file)
	_look()


## Starts a script that waits for the end of the game, however that comes. If the notes are still there by
## then, it does what _put_back() could not do any more.
func _post_guard(changed: Array) -> void:
	var notes := _quoted(ProjectSettings.globalize_path(_notes))
	var lines: PackedStringArray = ["while kill -0 %d 2>/dev/null; do sleep 1; done" % OS.get_process_id(), "[ -e %s ] || exit 0" % notes]
	for item: Array in changed:
		var words := Array(Way.on_host(_way_of(item[0]).switch(item[1], true))).map(_quoted)
		lines.append(" ".join(words) + " >/dev/null 2>&1")
	lines.append("rm -f " + notes)
	if _guard > 0:
		OS.kill(_guard)
	_guard = OS.create_process("/bin/sh", ["-c", "\n".join(lines)])


static func _quoted(text: String) -> String:
	return "'%s'" % text.replace("'", "'\\''")


# ---------------------------------------------------------- what there is here

## The names of all trackpads, like "event5".
static func _trackpads() -> PackedStringArray:
	var found := PackedStringArray()
	for file in DirAccess.get_files_at(DEVICES):
		if file.begins_with("c13:") and "ID_INPUT_TOUCHPAD=1" in FileAccess.get_file_as_string(DEVICES.path_join(file)):
			var number := file.trim_prefix("c13:").to_int()
			found.append("event%d" % (number - 64 if number < 96 else number))
	return found


## What may work on this desktop.
static func _find_ways(trackpads: PackedStringArray) -> Array[Way]:
	var is_wayland := OS.get_environment("XDG_SESSION_TYPE") == "wayland" or OS.has_environment("WAYLAND_DISPLAY")
	var ways: Array[Way] = []
	if OS.has_environment("SWAYSOCK"):
		ways.append(Sway.new())
	elif OS.has_environment("HYPRLAND_INSTANCE_SIGNATURE"):
		ways.append(Hyprland.new())
	elif Gnome.schema():
		ways.append(Gnome.new())
	elif is_wayland:
		ways.append(Kde.new(trackpads))
	if not is_wayland:
		ways.append(X11.new())
	var found: Array[Way] = []
	for way in ways:
		if _has_tool(way.tool):
			found.append(way)
	return found


static func _has_tool(tool: String) -> bool:
	if FileAccess.file_exists(FLATPAK):
		return true  # nobody can tell from in here
	for folder in OS.get_environment("PATH").split(":", false):
		if FileAccess.file_exists(folder.path_join(tool)):
			return true
	return false


static func _way_of(tool: String) -> Way:
	for way: Way in [Gnome.new(), Kde.new([]), X11.new(), Sway.new(), Hyprland.new()]:
		if way.tool == tool:
			return way
	return Way.new()


# --------------------------------------------------------------- the desktops

## One way to turn "disable while typing" on and off.
class Way:
	## The program that it takes.
	var tool := "true"
	## Whether it has given a clear answer, so that it can be trusted on this desktop.
	var knows := false

	## Where it is on at the moment: settings of the desktop, or trackpads.
	func find() -> PackedStringArray:
		return []

	## The command that turns it on or off there.
	func switch(_where: String, _on: bool) -> PackedStringArray:
		return [tool]

	## Runs a tool and returns what it says. None of them gets more than a few seconds. Godot does not
	## protect special characters in here, so only use names that the game knows and numbers.
	static func run(command: PackedStringArray) -> String:
		var output := []
		var error := OS.execute("timeout", PackedStringArray(["4"]) + on_host(command), output, true)
		return output[0] if error == OK and not output.is_empty() else ""

	## A Godot from Flathub lives in a box, and the tools of the desktop are outside.
	static func on_host(command: PackedStringArray) -> PackedStringArray:
		return PackedStringArray(["flatpak-spawn", "--host"]) + command if FileAccess.file_exists(FLATPAK) else command


## GNOME, Cinnamon, MATE and those that are made from one of them have a setting for it.
class Gnome extends Way:
	const SCHEMAS := {
		"cinnamon": "org.cinnamon.desktop.peripherals.touchpad", "mate": "org.mate.peripherals-touchpad",
		"gnome": "org.gnome.desktop.peripherals.touchpad", "unity": "org.gnome.desktop.peripherals.touchpad",
		"budgie": "org.gnome.desktop.peripherals.touchpad", "pantheon": "org.gnome.desktop.peripherals.touchpad",
	}

	func _init() -> void:
		tool = "gsettings"

	## The name for the settings of trackpads on this desktop, or nothing if it is another kind.
	static func schema() -> String:
		var desktop := OS.get_environment("XDG_CURRENT_DESKTOP").to_lower()
		for kind: String in SCHEMAS:
			if kind in desktop:
				return SCHEMAS[kind]
		return ""

	func find() -> PackedStringArray:
		var said := run([tool, "get", schema(), "disable-while-typing"]).strip_edges()
		knows = said == "true" or said == "false"
		return [schema()] if said == "true" else []

	func switch(where: String, on: bool) -> PackedStringArray:
		return [tool, "set", where, "disable-while-typing", str(on)]


## KDE on Wayland. KWin has an object for every device.
class Kde extends Way:
	const SERVICE := "org.kde.KWin"
	const PATH := "/org/kde/KWin/InputDevice/"
	const INTERFACE := "org.kde.KWin.InputDevice"

	var _trackpads: PackedStringArray

	func _init(trackpads: PackedStringArray) -> void:
		tool = "busctl"
		_trackpads = trackpads

	func find() -> PackedStringArray:
		var found := PackedStringArray()
		for where in _trackpads:
			var said := run([tool, "--user", "get-property", SERVICE, PATH + where, INTERFACE, "disableWhileTyping"]).strip_edges()
			knows = knows or said.begins_with("b ")
			if said == "b true":
				found.append(where)
		return found

	func switch(where: String, on: bool) -> PackedStringArray:
		return [tool, "--user", "set-property", SERVICE, PATH + where, INTERFACE, "disableWhileTyping", "b", str(on)]


## Every desktop that runs on X11.
class X11 extends Way:
	const PROPERTY := "libinput Disable While Typing Enabled"

	func _init() -> void:
		tool = "xinput"

	func find() -> PackedStringArray:
		var found := PackedStringArray()
		var value := RegEx.create_from_string(PROPERTY + " \\(\\d+\\):\\s*([01])")
		for where in run([tool, "list", "--id-only"]).split("\n", false):
			var said := value.search(run([tool, "list-props", where])) if where.is_valid_int() else null
			knows = knows or said != null
			if said and said.get_string(1) == "1":
				found.append(where)
		return found

	func switch(where: String, on: bool) -> PackedStringArray:
		return [tool, "set-prop", where, PROPERTY, str(int(on))]


class Sway extends Way:
	func _init() -> void:
		tool = "swaymsg"

	func find() -> PackedStringArray:
		var inputs: Variant = JSON.parse_string(run([tool, "-r", "-t", "get_inputs"]))
		for input: Dictionary in inputs if inputs is Array else []:
			var said: String = input.get("libinput", {}).get("dwt", "") if input.get("type") == "touchpad" else ""
			knows = knows or not said.is_empty()
			if said == "enabled":
				return ["type:touchpad"]
		return []

	func switch(where: String, on: bool) -> PackedStringArray:
		return [tool, "input", where, "dwt", "enabled" if on else "disabled"]


class Hyprland extends Way:
	const OPTION := "input:touchpad:disable_while_typing"

	func _init() -> void:
		tool = "hyprctl"

	func find() -> PackedStringArray:
		var said := RegEx.create_from_string("(int|bool): *(\\w+)").search(run([tool, "getoption", OPTION]))
		knows = said != null
		return [OPTION] if knows and said.get_string(2) in ["1", "true"] else []

	## New versions understand the second one, and old ones the first.
	func switch(where: String, on: bool) -> PackedStringArray:
		return ["sh", "-c", "hyprctl keyword %s %s; hyprctl eval 'hl.config({ input = { touchpad = { disable_while_typing = %s } } })'" % [where, on, on]]
