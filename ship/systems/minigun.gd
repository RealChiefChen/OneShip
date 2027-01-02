class_name Minigun
extends ShipSystem
## PILOT STATION, part 2: the mini gun on the port side of the nose.
##
## It only fires straight ahead, so the pilot aims it by flying. It is weak and
## slow next to the turrets, but it never overheats.

## What it can do. config.gd explains all of these.
const FIRE_INTERVAL := Config.MINIGUN_INTERVAL
const BOLT_SPEED := Config.MINIGUN_SHOT_SPEED
const BOLT_DAMAGE := Config.MINIGUN_DAMAGE
const ASSIST_DEGREES := Config.MINIGUN_ASSIST
const RANGE := Config.MINIGUN_RANGE
## Radius of the smallest thing worth shooting at, in meters.
const SMALLEST_TARGET := 3.0
const MUZZLE := Vector3(-1.7, 1.75, -13.0)
## Shots cross the middle of the pilot's view this far out.
const CROSSING := 300.0

var firing := false

var _cooldown := 0.0
var _since_heard := 0.0


func synced() -> Array[StringName]:
	return [&"firing"]


# ------------------------------------------------------- reading the state

## The direction from the muzzle to where the pilot is looking.
func ahead() -> Vector3:
	return ship.to_global(MUZZLE).direction_to(ship.to_global(Helm.EYES + Vector3.FORWARD * CROSSING))


## Whether a shot fired now should hit a scanned target.
func on_target() -> bool:
	var from := ship.to_global(MUZZLE)
	for contact in Game.current.targets():
		if ship.sensors.is_identified(contact) and contact.distance_to_ship() < RANGE:
			var lead := Weapons.lead_point(from, contact.position, contact.velocity() - ship.velocity, BOLT_SPEED)
			# The closer it is, the bigger it looks and the more a miss is forgiven.
			var room := deg_to_rad(ASSIST_DEGREES) + SMALLEST_TARGET / maxf(from.distance_to(lead), 1.0)
			if from.direction_to(lead).angle_to(ahead()) < room:
				return true
	return false


# --------------------------------------------------------------- requests

## Sends the state of the pilot's trigger. Called up to 30 times a second.
func hold_trigger(on: bool) -> void:
	_hold_trigger.rpc_id(1, on)


@rpc("any_peer", "call_local", "unreliable_ordered", 1)
func _hold_trigger(on: bool) -> void:
	if from_station(Roles.PILOT):
		firing = on
		_since_heard = 0.0


func on_vacated(role: int) -> void:
	if role == Roles.PILOT:
		firing = false


func on_docked() -> void:
	_cooldown = 0.0


# ------------------------------------------------------------- simulation

func simulate(delta: float) -> void:
	var level := ship.power.level(Roles.PILOT)
	_since_heard += delta
	if _since_heard > SILENCE or level <= 0.0:
		firing = false
	_cooldown -= delta
	if firing and _cooldown <= 0.0:
		_cooldown = FIRE_INTERVAL / maxf(level, 0.3)
		var from := ship.to_global(MUZZLE)
		var direction := ship.weapons.assisted(from, ahead(), BOLT_SPEED, ASSIST_DEGREES)
		Game.current.bolts.fire(from, ship.velocity + direction * BOLT_SPEED, Bolts.Kind.MINIGUN, BOLT_DAMAGE)
