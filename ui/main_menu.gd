extends Control
## The first screen: pick a name, then host or join.

const PROBLEM := Color(1.0, 0.55, 0.45)
## How wide the menu has to be to have the settings next to everything else.
const WIDE := 1070.0

## Command-line options are only used once, not every time we come back here.
static var _started := false

const SPLASH_TEXTS = [
	"One Ship! One Trip!",
	"OneShip, TwoShip, RedShip, BlueShip",
	"The only game made with no soul!",
	"This amount of AI would kill a victorian child!",
	"One Trip! One Ship!",
	]

func _ready() -> void:
	%Version.text = "Version %s" % ProjectSettings.get_setting("application/config/version")
	%NameEntry.text = Settings.player_name
	%AddressEntry.text = Settings.last_address
	%Host.pressed.connect(_host)
	%Join.pressed.connect(_join)
	%AddressEntry.text_submitted.connect(func(_text: String) -> void: _join())
	%Options.pressed.connect(_toggle_options)
	%Close.pressed.connect(_toggle_options)
	%Menu.resized.connect(_make_room)
	_make_room()
	%Quit.pressed.connect(get_tree().quit)
	if not Net.last_error.is_empty():
		_show_status(Net.last_error, PROBLEM)
	if not _started:
		_started = true
		Net.run_command_line.call_deferred()
	%SplashText.text = SPLASH_TEXTS[randi_range(0, len(SPLASH_TEXTS)-1)]


func _host() -> void:
	_remember_entries()
	var error := Net.host(%NameEntry.text)
	if error != OK:
		_show_status("Could not open port %d. Is the game already hosting in another window?" % Net.DEFAULT_PORT, PROBLEM)


func _join() -> void:
	# While connecting, the same button cancels.
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		Net.leave()
		return
	_remember_entries()
	var address: String = %AddressEntry.text.strip_edges()
	if address.is_empty():
		_show_status("Type the address shown in the host's lobby.", PROBLEM)
		return
	var error := Net.join(%NameEntry.text, address)
	if error != OK:
		_show_status("\"%s\" is not an address that can be joined." % address, PROBLEM)
		return
	_show_status("Connecting to %s…" % address, Color(0.84, 0.90, 0.95))
	%Host.disabled = true
	%Join.text = "Cancel"


func _toggle_options() -> void:
	%OptionsPanel.visible = not %OptionsPanel.visible
	_make_room()
	if not %OptionsPanel.visible:
		Settings.save()


## If the menu is too large for both, the settings take the place of everything else until they
## are closed.
func _make_room() -> void:
	%Left.visible = not %OptionsPanel.visible or %Menu.size.x >= WIDE
	%Version.visible = %Left.visible and %Menu.size.y >= 600.0


func _remember_entries() -> void:
	Settings.player_name = %NameEntry.text.strip_edges()
	Settings.last_address = %AddressEntry.text.strip_edges()
	Settings.save()


func _show_status(text: String, tint: Color) -> void:
	%Status.text = text
	%Status.add_theme_color_override(&"font_color", tint)
