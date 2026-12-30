class_name Station
extends Control
## Base class for the five station screens. Only the local player's own station
## exists; it is swapped for another when they move.
##
## A station reads the ship's systems to draw itself and calls their public
## methods to act. It never changes the ship directly.
##
## The instruments of a station are on a control panel, see Panel3D. The Pilot has a cockpit instead,
## and only a small panel for the view from outside.
##
## A station that is given no power is switched off: is_active() turns false, the lights of the
## panel go out and the plate in ui/no_power.tscn comes up.

const NO_POWER := preload("res://ui/no_power.tscn")

@export_enum("Pilot", "Gunner", "Engineer", "Comms", "Power") var role := 0
## Hides the cursor and uses mouse movement for steering or aiming.
@export var captures_mouse := false
## The view of space, for stations that have one.
@export var camera: Camera3D

## Seconds until the lights of the panel are out.
const LIGHTS_OUT := 0.35

var game: Game
var ship: PlayerShip

var _shake := 0.0
var _reading_timer := 0.0

@onready var panel: Panel3D = $Panel


func _ready() -> void:
	game = Game.current
	ship = game.ship
	ship.was_hit.connect(_on_ship_hit)
	if camera:
		camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		camera.make_current()
	setup()
	var cover: NoPower = NO_POWER.instantiate()
	cover.station = self
	panel.add_cover(cover)
	game.hud.introduce(self)


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(delta: float) -> void:
	var active := is_active()
	var capture := captures_mouse and active and get_window().has_focus()
	var wanted := Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != wanted:
		Input.mouse_mode = wanted
	update(delta, active)
	_reading_timer -= delta
	if _reading_timer <= 0.0:
		_reading_timer = 1.0 / Settings.screen_rate if Settings.screen_rate else 0.0
		read_instruments()
	panel.light = move_toward(panel.light, float(has_power()), delta / LIGHTS_OUT)
	if is_instance_valid(Kraken.holder):
		_shake = maxf(_shake, 0.22)
	panel.shake(_shake)
	_shake = move_toward(_shake, 0.0, delta * maxf(_shake, 0.3) * 3.5)
	if camera:
		camera.rotate_object_local(Vector3.FORWARD, randf_range(-1.0, 1.0) * _shake * 0.03)
		camera.rotate_object_local(Vector3.RIGHT, randf_range(-1.0, 1.0) * _shake * 0.02)


## False while the game is loading, while a menu is open, while the station has no power,
## while the ship is docked or when the mission is over.
func is_active() -> bool:
	return game.prepared and has_power() and not game.input_blocked and not ship.destroyed and not game.mission.is_over() and not game.mission.is_docked()


## The Power station always works, or nobody could ever hand out power again.
func has_power() -> bool:
	return role == Roles.POWER or not ship.power.is_off(role)


## Moves one bar of power from the Power station's share to this station.
func take_power() -> void:
	if ship.power.can_take(role):
		ship.power.take_pip()
		Sfx.play("pickup", -9.0, 1.2)
	else:
		Sfx.play("deny", -8.0)


# ----------------------------------------------- for each station to fill in

## Called once, when the station opens.
func setup() -> void:
	pass


## Called every frame. Ignore the player's input unless `active` is true.
func update(_delta: float, _active: bool) -> void:
	pass


## Called as often as the settings say. This is where the instruments get their readings,
## because nobody can read them more often than that.
func read_instruments() -> void:
	pass


## The controls listed along the bottom of the screen: [keys, what they do].
func keys() -> Array:
	return []


func _on_ship_hit(_facing: int, shielded: bool, amount: float) -> void:
	_shake = minf(1.0, _shake + amount * (0.02 if shielded else 0.05))
