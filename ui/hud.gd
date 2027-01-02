class_name Hud
extends CanvasLayer
## What is drawn on top of every station: flashes and the menus. It also takes the keys that work everywhere.
## The stations, who wants to switch and the list of keys are on the panels of the stations themselves. See
## crew_panel.gd and key_plate.gd.

## For how many seconds V has to be held down to switch with somebody who has not answered. See config.gd.
const FORCE_TIME := maxf(Config.SWITCH_FORCE_TIME, 0.001)
## If V is let go within this many seconds, it was only pressed and not held down.
const PRESS_TIME := 0.4

## For how long V has been held down to get the station that we have asked for.
var _held := 0.0
## Whoever wanted to switch with us the last time we looked, or 0.
var _asked_by := 0
var _flash_tween: Tween
var _station: Station

@onready var _game: Game = get_parent()


## Called by Game once everything else is ready.
func setup() -> void:
	_game.ship.was_hit.connect(_on_ship_hit)
	%PauseMenu.closed.connect(_update_blocked)
	Net.crew_changed.connect(_on_crew_changed)


func _process(delta: float) -> void:
	_hold_to_switch(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		if not _game.mission.is_over():
			%PauseMenu.open()
			_update_blocked()
		get_viewport().set_input_as_handled()
	elif _game.input_blocked:
		return
	elif _game.mission.phase == Mission.Phase.DOCKED and event.is_action_pressed(&"visit_bar"):
		_game.shore_leave.go(not _game.shore_leave.am_inside())
	elif _game.mission.phase == Mission.Phase.DOCKED and event.is_action_pressed(&"undock") and not _game.shore_leave.am_inside():
		_game.shore_leave.queue_up(not _game.shore_leave.am_queued())
		Sfx.play("click")
	elif event.is_action_pressed(&"toggle_help"):
		Settings.show_help = not Settings.show_help
		Settings.save()
		_update_keys_visible()
	elif event.is_action_pressed(&"take_power"):
		if is_instance_valid(_station) and not _game.mission.is_over():
			_station.take_power()
	elif event.is_action_pressed(&"switch_station"):
		if Net.asked_for() == Roles.NONE:  # or we may hold it down, see _hold_to_switch()
			_accept_switch()
	else:
		for role in Roles.COUNT:
			if event.is_action_pressed(&"station_%d" % (role + 1)):
				Net.request_station(role)


func _on_ship_hit(_facing: int, shielded: bool, amount: float) -> void:
	if not shielded:
		flash(Color(1.0, 0.22, 0.12), 0.35, clampf(amount * 0.03, 0.10, 0.4))


func _update_blocked() -> void:
	_game.input_blocked = %PauseMenu.visible or %ResultScreen.visible


# -------------------------------------------------------- switching stations

func _on_crew_changed() -> void:
	var id := Net.asked_by()
	if id != 0 and id != _asked_by:
		Sfx.play("attention", -6.0)
	_asked_by = id


func _accept_switch() -> void:
	if Net.asked_by() != 0:
		Net.request_station(Net.role_of(Net.asked_by()))


## Whoever has asked for a station can hold V down instead of waiting for an answer. If somebody wants to switch with
## them as well, a short press still says yes to that.
func _hold_to_switch(delta: float) -> void:
	var is_waiting := Net.asked_for() != Roles.NONE and not _game.input_blocked
	if is_waiting and Input.is_action_pressed(&"switch_station"):
		if _held == 0.0:
			Net.request_station(Net.asked_for())  # once more, so that it does not run out in the meantime
		_held += delta
		if _held >= FORCE_TIME and _held - delta < FORCE_TIME:
			Net.force_station()
	else:
		if is_waiting and _held > 0.0 and _held < PRESS_TIME:
			_accept_switch()
		_held = 0.0


## How far we are with holding V down, from 0 to 1.
func force_share() -> float:
	return minf(_held / FORCE_TIME, 1.0)


## What V does about a station, for its box along the top: whoever is there wants to switch with us, or we with
## them. Nothing if neither is the case.
func switch_label(role: int) -> String:
	if role == Net.role_of(Net.asked_by()):
		return "Press V to switch"
	return "Hold V to force" if role == Net.asked_for() else ""


## The same in a whole sentence, for where there are no boxes: while the ship is docked, and in the bar.
func switch_hint() -> String:
	var wanted := Net.asked_for()
	if wanted != Roles.NONE and (_held > PRESS_TIME or Net.asked_by() == 0):
		var left := ":  %d" % maxi(ceili(FORCE_TIME - _held), 0) if _held > 0.0 else ""
		return "Hold V to force the switch to %s%s" % [Roles.name_of(wanted), left]
	return "Press V to switch stations with %s" % Net.name_of(Net.asked_by()) if Net.asked_by() != 0 else ""


# ---------------------------------------------------------- keys and flashes

## Called by a station when it opens.
func introduce(station: Station) -> void:
	_station = station
	var keys := station.keys()
	if station.role != Roles.POWER:
		keys.append(["G", "Take power"])
	keys.append(["H", "Hide keys"])
	station.panel.show_keys(keys, Roles.COLORS[station.role])
	_update_keys_visible()


func _update_keys_visible() -> void:
	if is_instance_valid(_station):
		_station.panel.set_keys_shown(Settings.show_help)


## Called by Game when the view from outside replaces the station, and when it ends.
func change_scene() -> void:
	flash(Color(0.01, 0.015, 0.03), 0.35)


## Called by Game when time stops or starts again.
func show_frozen(on: bool) -> void:
	%PauseMenu.show_frozen(on)


## Hides everything until the next flash() fades it back in. The text says what is going on.
func cover(text := "") -> void:
	_start_flash(Color(0.015, 0.025, 0.05), 1.0)
	_flash_tween.kill()
	%Waiting.text = text


## Fills the screen with a color that fades away.
func flash(tint: Color, seconds: float, strength := 1.0) -> void:
	_start_flash(tint, strength)
	_flash_tween.tween_property(%Flash, "color:a", 0.0, seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_flash_tween.tween_callback(%Flash.hide)


func _start_flash(tint: Color, strength: float) -> void:
	if _flash_tween:
		_flash_tween.kill()
	%Flash.color = Color(tint, strength)
	%Flash.show()
	%Waiting.text = ""
	_flash_tween = create_tween()


func show_result() -> void:
	%Flash.hide()
	%PauseMenu.hide()
	%ResultScreen.open(_game)
	_update_blocked()
