extends Station
## The Gunner's control panel. The only view outside is a small square window
## in the middle; everything around it is instruments and buttons.
##
## The window shows a drawing instead of the real thing: outlines only, with
## whatever Comms has scanned filled in and named. See outline_view.gd. Our own
## ship is a solid white shape, and the guns stop where it begins.
##
## The mouse either aims the turret or works the buttons. Tab switches between
## the two, and clicking the window goes back to aiming. Every button also has a
## key, so there is no need to let go of the guns in a fight.
##
## The turret is bolted to the ship, so up is always where the ship's back is. When the Pilot
## turns, the guns turn along and the world moves past the window, not the ship. Whoever sits
## down here goes on where the last Gunner was aiming.

## How much there is to see in the window, and how the turret follows the mouse. See config.gd.
const WIDE_FOV := Config.GUNNER_VIEW
const ZOOM_FOV := Config.GUNNER_VIEW_ZOOMED
const AIM_SPEED := Config.GUNNER_AIM_SPEED
const SHIELD_ACTIONS: Array[StringName] = [&"shield_fore", &"shield_aft", &"shield_port", &"shield_starboard"]

## False while the cursor is free to work the buttons.
var aiming := true

var _yaw := 0.0
var _pitch := 0.0
var _turret: int = Weapons.TOP
var _controls := ControlSender.new()
var _fire_key_held := false

@onready var _window: ViewWindow = %Window
@onready var _shield_buttons: Array[ConsoleButton] = [%Fore, %Aft, %Port, %Starboard]


func setup() -> void:
	camera.fov = WIDE_FOV
	camera.far = Universe.FOG_END * OutlineView.REACH + 100.0
	_turret = ship.weapons.turret
	_look_along(ship.weapons.aim)
	for facing in 4:
		_shield_buttons[facing].pressed.connect(_strengthen.bind(facing))
	%Balance.pressed.connect(_balance)
	%Toggle.pressed.connect(_toggle_shields)
	%Torpedo.pressed.connect(_launch_torpedo)
	%Mount.pressed.connect(_switch_turret)
	%UsePanel.pressed.connect(func() -> void: aiming = true)
	_window.gui_input.connect(_on_window_input)


func keys() -> Array:
	return [["Mouse", "Aim"], ["Left click", "Fire"], ["Right click", "Torpedo"], ["Q", "Switch turret"], ["Shift", "Zoom"], ["W A S D", "Shields"], ["X", "Balance"], ["R", "Raise or lower"], ["Tab", "Free the cursor"]]


# --------------------------------------------------------------- controls

## While aiming, the mouse belongs to the guns, so its events are taken here
## before any button can react to them.
func _input(event: InputEvent) -> void:
	if not aiming or not is_active():
		return
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var speed := AIM_SPEED * Settings.mouse_sensitivity * camera.fov / WIDE_FOV
			_yaw = wrapf(_yaw - event.screen_relative.x * speed, -PI, PI)
			_pitch = clampf(_pitch - event.screen_relative.y * speed * (-1.0 if Settings.invert_pitch else 1.0), -1.54, 1.54)
	elif event is InputEventMouseButton:
		if event.is_action_pressed(&"fire_torpedo"):
			_launch_torpedo()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.is_action(&"fire"):
		_fire_key_held = event.is_pressed()
	if not is_active() or event.is_echo():
		return
	if event.is_action_pressed(&"use_panel"):
		aiming = not aiming
		Sfx.play("click")
	elif event.is_action_pressed(&"switch_turret"):
		_switch_turret()
	elif event is InputEventKey and event.is_action_pressed(&"fire_torpedo"):
		_launch_torpedo()
	elif event.is_action_pressed(&"shield_balance"):
		_balance()
	elif event.is_action_pressed(&"shield_toggle"):
		_toggle_shields()
	else:
		for facing in 4:
			if event.is_action_pressed(SHIELD_ACTIONS[facing]):
				_strengthen(facing)


func _on_window_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		aiming = true


func _is_firing() -> bool:
	if aiming:
		return Input.is_action_pressed(&"fire")
	# With the cursor free, a click may be meant for a button.
	return _fire_key_held or %Fire.is_pressed()


## The other turret takes over in the same direction, or as close to it as the
## ship allows.
func _switch_turret() -> void:
	_turret = Weapons.BOTTOM if _turret == Weapons.TOP else Weapons.TOP
	_look_along(ship.weapons.firing_arc(_turret).lifted_clear(_wanted()))
	Sfx.play("turret", -3.0)


func _strengthen(facing: int) -> void:
	ship.shields.strengthen(facing)
	Sfx.play("click")


func _balance() -> void:
	ship.shields.balance()
	Sfx.play("click")


func _toggle_shields() -> void:
	ship.shields.toggle()
	Sfx.play("click")


func _launch_torpedo() -> void:
	if ship.weapons.can_launch():
		ship.weapons.launch_torpedo()
	else:
		Sfx.play("deny", -8.0)


## Where the mouse is asking the turret to point. Like everything about its aim, this is seen
## from the ship.
func _wanted() -> Vector3:
	return Basis.from_euler(Vector3(_pitch, _yaw, 0.0)) * Vector3.FORWARD


func _look_along(direction: Vector3) -> void:
	_yaw = atan2(-direction.x, -direction.z)
	_pitch = asin(clampf(direction.y, -1.0, 1.0))


func update(delta: float, active: bool) -> void:
	captures_mouse = aiming
	var wanted := _wanted()
	var direction := ship.weapons.firing_arc(_turret).nearest_clear(wanted)
	if direction != wanted:
		_look_along(direction)  # pushed along by the ship
	var firing := active and _is_firing()
	ship.weapons.turret = _turret
	ship.weapons.aim = direction
	if _controls.is_due([_turret, direction, firing], delta):
		ship.weapons.set_aim(_turret, direction, firing)

	var zoomed: bool = active and (Input.is_action_pressed(&"zoom") or %Zoom.button_pressed)
	camera.fov = lerpf(camera.fov, ZOOM_FOV if zoomed else WIDE_FOV, 1.0 - exp(-14.0 * delta))
	var body := ship.shown()
	camera.global_transform = body * Transform3D(Basis.from_euler(Vector3(_pitch, _yaw, 0.0)), Weapons.TURRETS[_turret])

	%Fire.lit = firing and not ship.weapons.overheated
	%Zoom.lit = zoomed


# ------------------------------------------------------------ instruments

func read_instruments() -> void:
	var shields := ship.shields
	var weapons := ship.weapons
	for facing in 4:
		var button := _shield_buttons[facing]
		button.level = shields.charge[facing] / (Shields.CAPACITY * 0.4)
		button.level_color = Console.reading_color(shields.charge[facing], ShipDiagram.SHIELD, INF, Shields.CAPACITY * 0.05)
		button.reading = str(roundi(shields.charge[facing]))
	%Raised.on = shields.raised
	%Lowered.on = not shields.raised
	%Lowered.blinking = true
	%Toggle.caption = "Lower shields" if shields.raised else "Raise shields"
	%Toggle.lit = not shields.raised

	%HeatColumn.value = weapons.heat
	%GunHeat.value = weapons.heat
	%GunHeat.override_text = "COOLING" if weapons.overheated else ""
	%WeaponPower.value = ship.power.level(Roles.GUNNER) * 100.0
	%LoadColumn.value = 100.0 * (1.0 - weapons.torpedo_reload / Weapons.TORPEDO_RELOAD) if weapons.torpedoes > 0 else 0.0
	%Rack.loaded = weapons.torpedoes

	var lock := weapons.torpedo_target()
	%Ready.on = not weapons.overheated
	%Overheated.on = weapons.overheated
	%Loaded.on = weapons.can_launch()
	%Lock.on = lock != null
	%Torpedo.lit = weapons.can_launch()
	%Torpedo.caption = "No torpedoes" if weapons.torpedoes == 0 else "Reloading" if weapons.torpedo_reload > 0.0 else "Torpedo"
	%UsePanel.caption = "Free the cursor" if aiming else "Back to aiming"
	%UsePanel.lit = not aiming

	# Where the turret points, measured from the ship's nose.
	%Bearing.text = "%03d°" % posmod(roundi(rad_to_deg(atan2(weapons.aim.x, -weapons.aim.z))), 360)
	%Elevation.text = "%+d°" % roundi(rad_to_deg(asin(clampf(weapons.aim.y, -1.0, 1.0))))
	%Mount.caption = "%s turret" % Weapons.TURRET_NAMES[_turret]
	%Mount.lit = _turret == Weapons.BOTTOM
	var target := _in_the_sights()
	%Target.text = ship.sensors.label_of(target) if target else "None"
	%Target.color = OutlineView.color_of(target) if target else Console.BRIGHT
	%Distance.text = "%d m" % roundi(target.distance_to_ship()) if target else "-"
	%Chasing.text = "No lock" if lock == null else ship.sensors.label_of(lock) if ship.sensors.is_identified(lock) else "Unknown"


## The scanned ship closest to the middle of the window, if one is in view.
func _in_the_sights() -> Contact:
	var direction := -camera.global_basis.z
	var best: Contact = null
	var best_angle := deg_to_rad(camera.fov * 0.6)
	for contact in game.targets():
		if ship.sensors.on_tracker(contact):
			var angle := direction.angle_to(contact.screen_position() - camera.global_position)
			if angle < best_angle:
				best = contact
				best_angle = angle
	return best
