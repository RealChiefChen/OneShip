class_name Hud
extends CanvasLayer
## What is drawn on top of every station: news, questions about swapping, flashes and the
## menus. The keys for the stations and the list of keys are on the panels of the stations
## themselves. See crew_panel.gd and key_plate.gd.

var _swap_role := Roles.NONE
var _banner_time := 0.0
## The last news that came in while there was a question on the banner, as arguments for announce().
var _news := []
var _flash_tween: Tween
var _station: Station

@onready var _game: Game = get_parent()


## Called by Game once everything else is ready.
func setup() -> void:
	_game.ship.was_hit.connect(_on_ship_hit)
	%PauseMenu.closed.connect(_update_blocked)


func _process(delta: float) -> void:
	if _banner_time > 0.0:
		_banner_time -= delta
		%Banner.modulate.a = minf(1.0, _banner_time * 3.0)
		if _banner_time <= 0.0:
			_hide_banner()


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
	elif event.is_action_pressed(&"accept_swap") and _swap_role != Roles.NONE:
		Net.request_station(_swap_role)
		_hide_banner()
	else:
		for role in Roles.COUNT:
			if event.is_action_pressed(&"station_%d" % (role + 1)):
				Net.request_station(role)


func _on_ship_hit(_facing: int, shielded: bool, amount: float) -> void:
	if not shielded:
		flash(Color(1.0, 0.22, 0.12), 0.35, clampf(amount * 0.03, 0.10, 0.4))


func _update_blocked() -> void:
	_game.input_blocked = %PauseMenu.visible or %ResultScreen.visible


# ------------------------------------------------------- banners and flashes

## Called by a station when it opens.
func introduce(station: Station) -> void:
	_station = station
	var keys := station.keys()
	if station.role != Roles.POWER:
		keys.append(["G", "Take power"])
	keys.append(["H", "Hide keys"])
	station.panel.show_keys(keys, Roles.COLORS[station.role])
	_update_keys_visible()
	_hide_banner()


func show_swap_offer(from_id: int) -> void:
	_swap_role = Net.role_of(from_id)
	_show_banner("%s wants to swap stations" % Net.name_of(from_id), "Take over %s?" % Roles.name_of(_swap_role), "Press V to swap", Roles.color_of(_swap_role), 9.0)
	Sfx.play("attention", -6.0)


## Tells the player who asked that their question has been sent.
func show_swap_request(role: int) -> void:
	_hide_banner()
	_show_banner("You asked to swap", "Waiting for %s" % Net.name_of(Net.holder_of(role)), "They press V to accept", Roles.color_of(role), 5.0)


## Tells the player about something that is going on outside. Newer news take the place of older
## ones, but a question about swapping stations stays until it is answered.
func announce(caption: String, text: String, hint: String, tint: Color) -> void:
	if _swap_role != Roles.NONE:
		_news = [caption, text, hint, tint]
		return
	_show_banner(caption, text, hint, tint, 5.0)
	Sfx.play("attention", -8.0)


## Shows for a moment how far the crew is with its job, without a sound. That is never more important than a
## question about swapping stations.
func show_progress(text: String, progress: String) -> void:
	if _swap_role == Roles.NONE:
		_show_banner("Our job", text, progress, Job.COLOR, 2.5)


## True while the holder of this station is waiting for our answer to a swap.
func is_offered(role: int) -> bool:
	return _swap_role == role


func _show_banner(caption: String, text: String, hint: String, tint: Color, seconds: float) -> void:
	%BannerCaption.text = caption
	%BannerText.text = text
	%BannerText.add_theme_color_override(&"font_color", tint)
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
	if not _news.is_empty():
		var news := _news
		_news = []
		announce.callv(news)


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


## Builds up to white while the ship jumps.
func charge_flash(seconds: float) -> void:
	_start_flash(Color(0.75, 0.9, 1.0), 0.0)
	_flash_tween.tween_property(%Flash, "color:a", 1.0, seconds).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_EXPO)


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
