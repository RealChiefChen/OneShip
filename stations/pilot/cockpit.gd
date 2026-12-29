class_name Cockpit
extends Node3D
## The Pilot's cabin, built like a fighter jet's. Its dials, warning plates,
## attitude ball, screens and hand controls show the real state of the ship. The
## small lamps and lit keys are only for show, and just a few of them blink.
##
## The model is made by tools/build_cockpit.py. The green lines on the glass in
## front are drawn by flight_display.gd.

const BLUE := Color(0.36, 0.78, 0.98)
const YELLOW := Color(1.0, 0.76, 0.30)
const GREEN := Color(0.42, 0.90, 0.60)
const RED := Color(1.0, 0.20, 0.12)
const AMBER := Color(1.0, 0.56, 0.12)
const WHITE := Color(0.90, 0.95, 1.0)

## Every dial, in the order that tools/build_cockpit.py put them in the model.
## For each one: the reading at each end of the scale, the readings below and above which it is red, and the needle's color.
const DIALS := {
	"Hull": [0.0, 100.0, 35.0, INF, GREEN],
	"Shields": [0.0, 100.0, 20.0, INF, BLUE],
	"Speed": [0.0, 150.0, -INF, INF, WHITE],
	"Throttle": [-100.0, 100.0, -INF, INF, WHITE],
	"HelmPower": [0.0, 150.0, 40.0, INF, BLUE],
	"Coolant": [0.0, 100.0, 15.0, INF, BLUE],
	"PortEngine": [0.0, 100.0, 35.0, INF, GREEN],
	"PortHeat": [0.0, 100.0, -INF, 80.0, YELLOW],
	"StarboardHeat": [0.0, 100.0, -INF, 80.0, YELLOW],
	"Thrust": [0.0, 100.0, 40.0, INF, GREEN],
	"ReactorHeat": [0.0, 100.0, -INF, 75.0, YELLOW],
	"StarboardEngine": [0.0, 100.0, 35.0, INF, GREEN],
}
const PLATES := 9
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
@onready var _ball: ShaderMaterial = $Model/Ball.material_override
@onready var _plates: ShaderMaterial = $Model/Plates.material_override
@onready var _screens: ShaderMaterial = $Model/Screens.material_override
## Everything that dims when the helm loses power.
@onready var _powered: Array[ShaderMaterial] = [_dials, _ball, _plates, _screens, $Model/Lamps.material_override, $Model/Halos.material_override]


func _ready() -> void:
	var limits := PackedVector2Array()
	var colors := PackedColorArray()
	for dial: Array in DIALS.values():
		limits.append(Vector2(inverse_lerp(dial[0], dial[1], maxf(dial[2], dial[0] - 1.0)), inverse_lerp(dial[0], dial[1], minf(dial[3], dial[1] + 1.0))))
		colors.append(dial[4])
	_dials.set_shader_parameter(&"limits", limits)
	_dials.set_shader_parameter(&"colors", colors)
	_screens.set_shader_parameter(&"radar_page", $RadarPage.get_texture())
	_screens.set_shader_parameter(&"systems_page", $SystemsPage.get_texture())
	_needles.resize(DIALS.size())
	_states.resize(PLATES)
	_plate_colors.resize(PLATES)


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

	_screens.set_shader_parameter(&"effort", absf(throttle) * ship.engines.thrust() * (1.6 if ship.helm.boosting else 1.0))
	_screens.set_shader_parameter(&"heats", Vector2(ship.engines.heat[0], ship.engines.heat[1]) / 100.0)

	var body := ship.get_global_transform_interpolated().basis.orthonormalized()
	_ball.set_shader_parameter(&"heading", body)
	var target := Game.current.contact(ship.sensors.nav_target)
	_ball.set_shader_parameter(&"course", body.inverse() * ship.global_position.direction_to(target.screen_position()) if target else Vector3.ZERO)

	_text_timer -= delta
	if _text_timer <= 0.0:
		_text_timer = TEXT_INTERVAL
		_update_plates(ship)
		_update_numbers(readings)
		for material in _powered:
			material.set_shader_parameter(&"power", ship.power.level(Roles.PILOT))


func _read(ship: PlayerShip) -> Dictionary:
	var total := 0.0
	for charge in ship.shields.charge:
		total += charge
	return {
		"Speed": ship.velocity.length(),
		"Throttle": throttle * 100.0,
		"HelmPower": ship.power.level(Roles.PILOT) * 100.0,
		"Hull": ship.damage_control.sections[ship.damage_control.weakest()],
		"Shields": total / Shields.CAPACITY * 100.0 if ship.shields.raised else 0.0,
		"PortHeat": ship.engines.heat[0],
		"StarboardHeat": ship.engines.heat[1],
		"Thrust": ship.engines.thrust() * 100.0,
		"PortEngine": ship.engines.condition[0],
		"StarboardEngine": ship.engines.condition[1],
		"Coolant": ship.engines.coolant,
		"ReactorHeat": ship.power.heat,
	}


func _update_numbers(readings: Dictionary) -> void:
	var ship := Game.current.ship
	for dial_name: String in ["Speed", "Throttle", "HelmPower", "Coolant", "PortHeat", "StarboardHeat", "Thrust", "ReactorHeat"]:
		var text := str(roundi(readings[dial_name]))
		if dial_name == "PortHeat" and ship.engines.online[0] == 0 or dial_name == "StarboardHeat" and ship.engines.online[1] == 0:
			text = "OUT"
		_write(dial_name + "Value", text)
	# The three readouts on the keypad.
	_write("Readout0", "SECT %d/%d" % [Game.current.mission.sector, Mission.SECTORS])
	_write("Readout1", "TORP %d" % ship.weapons.torpedoes)
	_write("Readout2", "GUN %s" % ("FIRE" if ship.minigun.firing else "RDY"))


## Changes a piece of lettering, but only if it says something else already.
func _write(label: String, text: String) -> void:
	if _numbers.get(label) != text:
		_numbers[label] = text
		(get_node("Labels/" + label) as Label3D).text = text


## Lights the nine warning plates: hull, shields and helm power on the left, the
## engines and the reactor on the right, torpedo, boost and course by the keypad.
func _update_plates(ship: PlayerShip) -> void:
	var hull := ship.damage_control.sections[ship.damage_control.weakest()]
	_set_plate(0, hull < 60.0, hull < 35.0)
	var down := false
	for charge in ship.shields.charge:
		down = down or charge < 12.0
	_set_plate(1, not ship.shields.raised, down)
	_set_plate(2, ship.power.level(Roles.PILOT) < 0.5, ship.power.is_tripped(Roles.PILOT))
	for engine in 2:
		_set_plate(3 + engine, ship.engines.heat[engine] > 80.0 or ship.engines.condition[engine] < 35.0, ship.engines.online[engine] == 0)
	_set_plate(5, ship.power.heat > 75.0, ship.power.scrammed)
	var inbound := false
	for contact in Game.current.hostiles():
		inbound = inbound or contact.scene_key == "hostile_torpedo" and contact.distance_to_ship() < 700.0
	_set_plate(6, false, inbound)
	_set_plate(7, ship.helm.boosting, false, BLUE)
	_set_plate(8, ship.sensors.nav_target != 0, false, GREEN)
	_plates.set_shader_parameter(&"states", _states)
	_plates.set_shader_parameter(&"colors", _plate_colors)

	var alarm := 0.0
	for i in 7:
		alarm = maxf(alarm, 1.0 if _states[i] > 1.5 else 0.0)
	for material in _powered:
		material.set_shader_parameter(&"alarm", alarm)
	$Labels.visible = ship.power.level(Roles.PILOT) > 0.0  # all the lettering is backlit


func _set_plate(plate: int, warning: bool, danger: bool, color := AMBER) -> void:
	_states[plate] = 2.0 if danger else 1.0 if warning else 0.0
	_plate_colors[plate] = RED if danger else color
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
