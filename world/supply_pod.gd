class_name SupplyPod
extends Node3D
## A drifting container. The Pilot collects it by flying close.

const PICKUP_DISTANCE := 42.0
const CONTENTS: Array[String] = ["torpedoes", "hull foam", "coolant"]

@onready var contact: Contact = $Contact
@onready var _model: Node3D = $Model


func _ready() -> void:
	set_physics_process(multiplayer.is_server())
	contact.description = "Contains %s. Fly close to collect it." % CONTENTS[_contents()]


func _process(delta: float) -> void:
	if contact.is_in_sight():
		_model.rotate_y(delta * 0.35)
		_model.rotate_x(delta * 0.12)


func _physics_process(_delta: float) -> void:
	if contact.distance_to_ship() < PICKUP_DISTANCE and not Game.current.ship.destroyed:
		_collect(Game.current.ship)
		Game.current.mission.count(Job.Task.PODS)
		Game.current.universe.take(contact)
		Game.current.despawn(contact, false)


func _contents() -> int:
	return contact.setup.get("contents", 0)


func _collect(ship: PlayerShip) -> void:
	match _contents():
		0:
			ship.weapons.torpedoes = mini(Weapons.TORPEDO_MAX, ship.weapons.torpedoes + 3)
		1:
			for section in 4:
				ship.damage_control.repair(section, 25.0)
		2:
			ship.engines.coolant = 100.0
			for engine in 2:
				ship.engines.heat[engine] = maxf(0.0, ship.engines.heat[engine] - 50.0)
			ship.power.heat = maxf(0.0, ship.power.heat - 50.0)
	Game.current.broadcast(Game.current, &"play_sound", ["pickup"])
