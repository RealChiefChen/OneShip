class_name Cockpit
extends Node3D
## The Pilot's cabin, built like a fighter jet's. Its dials, warning plates, screens,
## station keys and hand controls show how the ship is flying and what Comms has sent. How the
## other systems are doing is for the rest of the crew to call out. The small lamps and lit
## keys are only for show, and just a few of them blink.
##
## The model is made by tools/build_cockpit.py. The green lines on the glass in
## front are drawn by flight_display.gd.

const BLUE := Color(0.36, 0.78, 0.98)
const GREEN := Color(0.42, 0.90, 0.60)
const RED := Color(1.0, 0.20, 0.12)
const AMBER := Color(1.0, 0.56, 0.12)
const WHITE := Color(0.90, 0.95, 1.0)

## Every dial, in the order that tools/build_cockpit.py put them in the model.
## For each one: the reading at each end of the scale, the readings below and above which it is red, and the needle's color.
const DIALS := {
	"Speed": [0.0, 300.0, -INF, INF, WHITE],
	"Throttle": [-100.0, 100.0, -INF, INF, WHITE],
	"HelmPower": [0.0, 150.0, 40.0, INF, BLUE],
}
## The warning plates, in the order of WARNINGS in tools/build_cockpit.py.
enum Plate { LOW_POWER, PING, TORPEDO, BOOST, COURSE }
## The plate for a ping blinks this many seconds after it has come in.
const PING_IS_NEW := 6.0
## Seconds between updates of the numbers and warning plates.
const TEXT_INTERVAL := 0.12
## How far the cabin moves around the pilot's head, in meters.
const SWAY := 0.012

## What the pilot's hands are doing. Set by pilot_station.gd.
var turn := Vector3.ZERO
var throttle := 0.0

var _needles := PackedFloat32Array()
var _states := PackedFloat32Array()
var _plate_colors := PackedColorArray()
var _numbers := {}
var _text_timer := 0.0

@onready var _dials: ShaderMaterial = $Model/Dials.material_override
@onready var _plates: ShaderMaterial = $Model/Plates.material_override
@onready var _screens: ShaderMaterial = $Model/Screens.material_override
## Everything that dims when the helm loses power.
@onready var _powered: Array[ShaderMaterial] = [_dials, _plates, _screens, $Model/Lamps.material_override, $Model/Halos.material_override]


func _ready() -> void:
	var limits := PackedVector2Array()
	var colors := PackedColorArray()
	for dial: Array in DIALS.values():
		limits.append(Vector2(inverse_lerp(dial[0], dial[1], maxf(dial[2], dial[0] - 1.0)), inverse_lerp(dial[0], dial[1], minf(dial[3], dial[1] + 1.0))))
		colors.append(dial[4])
	_dials.set_shader_parameter(&"limits", limits)
	_dials.set_shader_parameter(&"colors", colors)
	_screens.set_shader_parameter(&"radar_page", $RadarPage.get_texture())
	_screens.set_shader_parameter(&"nav_page", $NavPage.get_texture())
	_screens.set_shader_parameter(&"crew_page", $CrewPage.get_texture())
	_needles.resize(DIALS.size())
	_states.resize(Plate.size())
	_plate_colors.resize(Plate.size())


## Only what can be seen has to be kept up to date.
func set_shown(on: bool) -> void:
	visible = on
	for part: Node in [self, $RadarPage, $NavPage, $CrewPage]:
		part.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


func _process(delta: float) -> void:
	var ship := Game.current.ship
	_move_controls(delta)

	var readings := _read(ship)
	var easing := 1.0 - exp(-9.0 * delta)
	var i := 0
	for dial_name: String in DIALS:
		var dial: Array = DIALS[dial_name]
		_needles[i] = lerpf(_needles[i], clampf(inverse_lerp(dial[0], dial[1], readings[dial_name]), 0.0, 1.0), easing)
		i += 1
	_dials.set_shader_parameter(&"needles", _needles)

	_text_timer -= delta
	if _text_timer <= 0.0:
		_text_timer = TEXT_INTERVAL
		_update_plates(ship)
		_update_numbers(readings)
		for material in _powered:
			material.set_shader_parameter(&"power", ship.power.level(Roles.PILOT))


func _read(ship: PlayerShip) -> Dictionary:
	return {
		"Speed": ship.velocity.length(),
		"Throttle": throttle * 100.0,
		"HelmPower": ship.power.level(Roles.PILOT) * 100.0,
	}


func _update_numbers(readings: Dictionary) -> void:
	var ship := Game.current.ship
	for dial_name: String in DIALS:
		_write(dial_name + "Value", str(roundi(readings[dial_name])))
	# The two readouts on the keypad: how many places Comms has sent, and the mini gun.
	_write("Readout0", "NAV %d" % (ship.sensors.nav_targets.size() + ship.sensors.pings.size()))
	_write("Readout1", "GUN %s" % ("FIRE" if ship.minigun.firing else "RDY"))


## Changes a piece of lettering, but only if it says something else already.
func _write(label: String, text: String) -> void:
	if _numbers.get(label) != text:
		_numbers[label] = text
		(get_node("Labels/" + label) as Label3D).text = text


## Lights the warning plates: helm power and pings over the two screens, and torpedo, boost and
## course by the keypad.
func _update_plates(ship: PlayerShip) -> void:
	_set_plate(Plate.LOW_POWER, ship.power.level(Roles.PILOT) < 0.5, ship.power.is_tripped(Roles.PILOT))
	var inbound := false
	for contact in Game.current.hostiles():
		inbound = inbound or contact.scene_key == "hostile_torpedo" and contact.distance_to_ship() < 700.0
	_set_plate(Plate.TORPEDO, false, inbound)
	_set_plate(Plate.BOOST, ship.helm.boosting, false, BLUE)
	_set_plate(Plate.COURSE, not ship.sensors.nav_targets.is_empty(), false, GREEN)
	var pings := ship.sensors.pings
	var is_new := pings.keys().any(func(number: int) -> bool: return ship.sensors.ping_age(number) < PING_IS_NEW)
	_set_plate(Plate.PING, not pings.is_empty(), is_new, TargetMarkers.PING, TargetMarkers.PING)
	_plates.set_shader_parameter(&"states", _states)
	_plates.set_shader_parameter(&"colors", _plate_colors)

	var alarm := 1.0 if _states[Plate.LOW_POWER] > 1.5 or _states[Plate.TORPEDO] > 1.5 else 0.0
	for material in _powered:
		material.set_shader_parameter(&"alarm", alarm)
	$Labels.visible = ship.power.level(Roles.PILOT) > 0.0  # all the lettering is backlit


## A plate is lit when it warns, and it blinks when it is urgent.
func _set_plate(plate: Plate, warning: bool, urgent: bool, color := AMBER, urgent_color := RED) -> void:
	_states[plate] = 2.0 if urgent else 1.0 if warning else 0.0
	_plate_colors[plate] = urgent_color if urgent else color
	var text: Label3D = get_node("Labels/Warning%d" % plate)
	text.modulate = Color(0.42, 0.48, 0.55) if _states[plate] == 0.0 else Color.WHITE


## The stick and the throttle lever follow the pilot's hands, and the cabin
## swings a little against each turn.
func _move_controls(delta: float) -> void:
	var easing := 1.0 - exp(-10.0 * delta)
	var stick: Node3D = $Model/Stick
	stick.rotation = stick.rotation.lerp(Vector3(turn.x * 0.32, turn.y * 0.25, clampf(turn.z + turn.y * 0.6, -1.0, 1.0) * 0.32), easing)
	var lever: Node3D = $Model/ThrottleLever
	lever.rotation.x = lerpf(lever.rotation.x, -throttle * 0.30, easing)
	var boost := 1.0 if Game.current.ship.helm.boosting else 0.0
	var lean := Vector3(-turn.y, turn.x, -1.6 * boost) * SWAY
	$Model.position = $Model.position.lerp(lean + Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0) * 0.0012 * boost, 1.0 - exp(-4.0 * delta))
	$Labels.position = $Model.position
