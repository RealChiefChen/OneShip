class_name Hud
extends CanvasLayer
## The parts of the screen that every station shares: the objective, station
## tabs, warnings, the ship's condition, the intercom and the pause menu.

const TAB := preload("res://ui/station_tab.tscn")
## The most messages shown at once. Fewer if they do not fit.
const LOG_MESSAGES := 8
const MAX_ALERTS := 5

var _alert_timer := 0.0
var _alert_labels: Array[Label] = []
var _swap_role := Roles.NONE
var _banner_time := 0.0
var _flash_tween: Tween
var _log_area: Control
var _station: Station
## Width and height that the messages have.
var _log_room := Vector2(300, 80)

@onready var _game: Game = get_parent()


## Called by Game once everything else is ready.
func setup() -> void:
	for role in Roles.COUNT:
		var tab: StationTab = TAB.instantiate()
		tab.role = role
		%Tabs.add_child(tab)
	for i in MAX_ALERTS:
		var chip := Label.new()
		chip.theme_type_variation = &"Caption"
		%Alerts.add_child(chip)
		_alert_labels.append(chip)
	_game.ship.intercom.received.connect(_on_message)
	_game.ship.was_hit.connect(_on_ship_hit)
	%ChatEntry.text_submitted.connect(_on_chat_submitted)
	%PauseMenu.closed.connect(_update_blocked)


func _process(delta: float) -> void:
	_place_log()
	_alert_timer -= delta
	if _alert_timer <= 0.0:
		_alert_timer = 0.2
		_update_texts()
		_update_alerts()
	if _banner_time > 0.0:
		_banner_time -= delta
		%Banner.modulate.a = minf(1.0, _banner_time * 3.0)
		if _banner_time <= 0.0:
			_hide_banner()


func _input(event: InputEvent) -> void:
	# Caught here because the text box would otherwise keep Esc for itself.
	if %ChatEntry.visible and event.is_action_pressed(&"pause"):
		_close_chat()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		if not _game.mission.is_over():
			%PauseMenu.open()
			_update_blocked()
		get_viewport().set_input_as_handled()
	elif _game.input_blocked:
		return
	elif event.is_action_pressed(&"chat"):
		%ChatEntry.show()
		%ChatEntry.clear()
		%ChatEntry.grab_focus()
		_update_blocked()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"toggle_help"):
		Settings.show_help = not Settings.show_help
		Settings.save()
		_update_keys_visible()
	elif event.is_action_pressed(&"take_power"):
		if is_instance_valid(_station) and not _game.mission.is_over():
			_station.take_power()
	elif event.is_action_pressed(&"accept_swap") and _swap_role != Roles.NONE:
		Net.request_station(_swap_role)
		_hide_banner()
	else:
		for role in Roles.COUNT:
			if event.is_action_pressed(&"station_%d" % (role + 1)):
				Net.request_station(role)


# ------------------------------------------------------- status and alerts

func _update_texts() -> void:
	var ship := _game.ship
	%SectorLabel.text = "Sector %d of %d" % [_game.mission.sector, Mission.SECTORS]
	var objective := _game.mission.objective()
	%ObjectiveLabel.text = objective[1]
	%ObjectiveLabel.add_theme_color_override(&"font_color", Roles.color_of(objective[0]).lerp(Color.WHITE, 0.25))

	# Only the Engineer knows how the hull is doing, and has to tell the others.
	var engineer := Net.my_role() == Roles.ENGINEER
	%HullCaption.visible = engineer
	%HullLabel.visible = engineer
	%Diagram.show_health = engineer
	var weakest := ship.damage_control.weakest()
	var health := ship.damage_control.sections[weakest]
	%HullLabel.text = "%s %d%%" % [PlayerShip.FACING_NAMES[weakest], ceili(health)]
	%HullLabel.add_theme_color_override(&"font_color", ShipDiagram.health_color(health))
	var total := 0.0
	for charge in ship.shields.charge:
		total += charge
	%ShieldLabel.text = "%d%%" % roundi(total / Shields.CAPACITY * 100.0) if ship.shields.raised else "Lowered"


## Everything that needs attention, as [role that can fix it, text]. Worst first.
## Hull damage is only listed for the Engineer.
func _alerts() -> Array:
	var ship := _game.ship
	var found := []
	for side in 4:
		if Net.my_role() == Roles.ENGINEER and ship.damage_control.sections[side] < 35.0:
			found.append([Roles.ENGINEER, "%s critical" % DamageControl.TARGETS[side]])
	if ship.power.scrammed:
		found.append([Roles.POWER, "Reactor down"])
	for role in Roles.COUNT:
		if ship.power.is_tripped(role):
			found.append([Roles.POWER, "%s breaker tripped" % Roles.POWER_FEEDS[role]])
	for role in Roles.COUNT:
		if ship.power.is_off(role):
			found.append([Roles.POWER, "No cooling" if role == Roles.POWER else "%s switched off" % Roles.POWER_FEEDS[role]])
	for engine in 2:
		if not ship.engines.online[engine]:
			found.append([Roles.ENGINEER, "%s out" % Engines.NAMES[engine]])
	for contact in _game.hostiles():
		if contact.scene_key == "hostile_torpedo" and contact.distance_to_ship() < 700.0:
			found.append([Roles.GUNNER, "Torpedo inbound"])
			break
	for side in 4:
		if ship.shields.raised and ship.shields.charge[side] < 12.0:
			found.append([Roles.GUNNER, "%s shield down" % PlayerShip.FACING_NAMES[side]])
	for engine in 2:
		if ship.engines.online[engine] and ship.engines.heat[engine] > 85.0:
			found.append([Roles.ENGINEER, "%s hot" % Engines.NAMES[engine]])
	if not ship.power.scrammed and ship.power.heat > 80.0:
		found.append([Roles.POWER, "Reactor hot"])
	if not ship.power.scrammed and ship.power.coverage() < 0.99:
		found.append([Roles.POWER, "Brownout"])
	if ship.weapons.overheated:
		found.append([Roles.GUNNER, "Guns overheated"])
	return found


func _update_alerts() -> void:
	var found := _alerts()
	for i in MAX_ALERTS:
		var chip := _alert_labels[i]
		chip.visible = i < found.size()
		if not chip.visible or chip.text == found[i][1]:
			continue
		var tint := Roles.color_of(found[i][0])
		var box := StyleBoxFlat.new()
		box.bg_color = Color(tint.darkened(0.72), 0.94)
		box.border_width_left = 3
		box.border_color = tint
		box.content_margin_left = 9
		box.content_margin_right = 9
		box.content_margin_top = 2
		box.content_margin_bottom = 2
		chip.text = found[i][1]
		chip.add_theme_stylebox_override(&"normal", box)
		chip.add_theme_color_override(&"font_color", tint.lerp(Color.WHITE, 0.35))


func _on_ship_hit(_facing: int, shielded: bool, amount: float) -> void:
	if not shielded:
		flash(Color(1.0, 0.22, 0.12), 0.35, clampf(amount * 0.03, 0.10, 0.4))


# --------------------------------------------------------------- intercom

func _on_message(message: Dictionary) -> void:
	_draw_log()
	if message.kind == "chat":
		Sfx.play("message", -8.0)


## Keeps the messages where the station has room for them. In the lower half of
## the screen the newest is at the bottom edge, in the upper half they start at
## the top.
func _place_log() -> void:
	if not is_instance_valid(_log_area):
		return
	var area := _log_area.get_global_rect()
	var low: bool = area.get_center().y > %Root.size.y / 2.0
	%LogBox.alignment = BoxContainer.ALIGNMENT_END if low else BoxContainer.ALIGNMENT_BEGIN
	%LogBox.position = area.position
	%LogBox.size = area.size
	var typing: float = %ChatEntry.size.y + 6.0 if %ChatEntry.visible else 0.0
	var room := Vector2(%Log.size.x, area.size.y - typing)
	if not room.is_equal_approx(_log_room):
		_log_room = room
		_draw_log()


## Shows the latest messages for this station, as many as there is room for.
func _draw_log() -> void:
	var role := Net.my_role()
	var mine := _game.ship.intercom.history.filter(func(m: Dictionary) -> bool: return not m.private or m.role == role)
	var lines: Array = mine.slice(-LOG_MESSAGES).map(_format)
	while true:
		%Log.text = "\n".join(lines)
		if lines.size() < 2 or %Log.get_content_height() <= _log_room.y + 3.0:
			break
		lines.pop_front()


func _format(message: Dictionary) -> String:
	var tint: String = "#" + Roles.color_of(message.role).to_html(false)
	var text: String = message.text.replace("[", "[lb]")
	var from: String = message.from.replace("[", "[lb]")
	if message.kind == "notice":
		return "[color=%s]•[/color] [color=#a9b8c6]%s[/color]" % [tint, text]
	return "[color=%s][b]%s:[/b][/color] %s" % [tint, from, text]


func _on_chat_submitted(text: String) -> void:
	_game.ship.intercom.say(text)
	_close_chat()


func _close_chat() -> void:
	%ChatEntry.hide()
	_update_blocked()


func _update_blocked() -> void:
	_game.input_blocked = %ChatEntry.visible or %PauseMenu.visible or %ResultScreen.visible


# ------------------------------------------------- banners, keys, flashes

## Called by a station when it opens.
func introduce(station: Station) -> void:
	_station = station
	_log_area = station.messages
	_update_texts()
	_update_alerts()
	_draw_log()
	var tint := "#" + Roles.COLORS[station.role].to_html(false)
	var parts := PackedStringArray()
	var keys := station.keys()
	if station.role != Roles.POWER:
		keys.append(["G", "Take power"])
	for item: Array in keys + [["Enter", "Talk"], ["H", "Hide keys"]]:
		parts.append("[color=%s]%s[/color] %s" % [tint, item[0], item[1]])
	%Keys.text = "[font_size=13]%s[/font_size]" % "    ".join(parts)
	_update_keys_visible()
	_hide_banner()


func show_swap_offer(from_id: int) -> void:
	_swap_role = Net.role_of(from_id)
	_show_banner("%s wants to swap stations" % Net.name_of(from_id), "Take over %s?" % Roles.name_of(_swap_role), "Press V to swap", _swap_role, 9.0)
	Sfx.play("attention", -6.0)


## Tells the player who asked that their question has been sent.
func show_swap_request(role: int) -> void:
	_hide_banner()
	_show_banner("You asked to swap", "Waiting for %s" % Net.name_of(Net.holder_of(role)), "They press V to accept", role, 5.0)


## True while the holder of this station is waiting for our answer to a swap.
func is_offered(role: int) -> bool:
	return _swap_role == role


func _show_banner(caption: String, text: String, hint: String, role: int, seconds: float) -> void:
	%BannerCaption.text = caption
	%BannerText.text = text
	%BannerText.add_theme_color_override(&"font_color", Roles.color_of(role))
	%BannerHint.text = hint
	%Banner.modulate.a = 1.0
	%Banner.show()
	_banner_time = seconds
	# Shrink to fit, once the text has been wrapped to its final width.
	await get_tree().process_frame
	%Banner.reset_size()


func _hide_banner() -> void:
	%Banner.hide()
	_banner_time = 0.0
	_swap_role = Roles.NONE


func _update_keys_visible() -> void:
	%Keys.visible = Settings.show_help


## Called by Game when time stops or starts again.
func show_frozen(on: bool) -> void:
	%PauseMenu.show_frozen(on)


## Hides everything until the next flash() fades it back in.
func cover() -> void:
	_start_flash(Color(0.015, 0.025, 0.05), 1.0)
	_flash_tween.kill()


## Fills the screen with a color that fades away.
func flash(tint: Color, seconds: float, strength := 1.0) -> void:
	_start_flash(tint, strength)
	_flash_tween.tween_property(%Flash, "color:a", 0.0, seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_flash_tween.tween_callback(%Flash.hide)


## Builds up to white while the ship jumps.
func charge_flash(seconds: float) -> void:
	_start_flash(Color(0.75, 0.9, 1.0), 0.0)
	_flash_tween.tween_property(%Flash, "color:a", 1.0, seconds).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_EXPO)


func _start_flash(tint: Color, strength: float) -> void:
	if _flash_tween:
		_flash_tween.kill()
	%Flash.color = Color(tint, strength)
	%Flash.show()
	_flash_tween = create_tween()


func show_result(won: bool) -> void:
	%Flash.hide()
	%PauseMenu.hide()
	%ChatEntry.hide()
	%ResultScreen.open(won, _game)
	_update_blocked()
