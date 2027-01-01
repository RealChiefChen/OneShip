class_name Helm
extends ShipSystem
## PILOT STATION, part 1: steering, throttle and how the ship flies.
##
## There is no friction in space. The engines push the ship the way its nose points,
## and it keeps whatever speed and course it has until they push again. Nothing
## limits how fast it can get. The ship turns for as long as the stick is held over.
## With the helm switched off it drifts, and keeps spinning if it was turning.

## Meters per second gained each second at full throttle.
const ACCELERATION := 26.0
const BOOST_FACTOR := 1.9
const REVERSE_FACTOR := 0.35
## Fastest pitch, yaw and roll, in radians per second.
const TURN_SPEED := Vector3(0.95, 0.85, 1.4)
## Higher is snappier.
const TURN_RESPONSE := 2.8
## Where the pilot's eyes are, seen from the middle of the ship.
const EYES := Vector3(0, 2.95, -7.7)
## Damage per meter-per-second when hitting an asteroid.
const CRASH_DAMAGE := 0.5
## A titan takes along whatever is this close to its hull, in meters. The ship gets as fast as the titan by
## this many meters per second each second.
const CARRIED_WITHIN := 1400.0
const CARRIED_UP := 5.0

## -1 (full reverse) to 1 (full ahead). Stays where the pilot left it.
var throttle := 0.0
var boosting := false
## Firing the engines against the way the ship is moving, to stop it.
var braking := false
## Stick position: x pitches up, y yaws to port, z rolls to port. Each -1 to 1.
var turn := Vector3.ZERO
## How fast a titan next to the ship takes it along. That way it is as if the titan stood still, and it is no
## harder to get into one of its docking bays than into a space station.
var carried := Vector3.ZERO

var _boost_wanted := false
var _brake_wanted := false
var _spin := Vector3.ZERO
var _crash_cooldown := 0.0
var _since_heard := 0.0


func synced() -> Array[StringName]:
	return [&"throttle", &"boosting", &"braking", &"turn", &"carried"]


func has_power() -> bool:
	return not ship.power.is_off(Roles.PILOT)


## What the engines are being asked for, -1 to 1.
func push() -> float:
	return throttle if has_power() else 0.0


## How hard the engines are working, 0 to 1. Braking takes all they have.
func effort() -> float:
	return 1.0 if braking else absf(push())


## How fast the ship flies, in meters per second. Being taken along does not count.
func speed() -> float:
	return (ship.velocity - carried).length()


## Acceleration at full throttle right now, given power and engine condition.
func acceleration() -> float:
	var most := ACCELERATION * lerpf(0.35, 1.0, ship.power.level(Roles.PILOT)) * ship.engines.thrust()
	return most * BOOST_FACTOR if boosting else most


## Sends the pilot's controls. Called up to 30 times a second.
func steer(new_turn: Vector3, new_throttle: float, boost: bool, brake: bool) -> void:
	_steer.rpc_id(1, new_turn, new_throttle, boost, brake)


@rpc("any_peer", "call_local", "unreliable_ordered", 1)
func _steer(new_turn: Vector3, new_throttle: float, boost: bool, brake: bool) -> void:
	if from_station(Roles.PILOT) and new_turn.is_finite() and is_finite(new_throttle):
		turn = new_turn.clamp(-Vector3.ONE, Vector3.ONE)
		throttle = clampf(new_throttle, -1.0, 1.0)
		_boost_wanted = boost
		_brake_wanted = brake
		_since_heard = 0.0


func on_vacated(role: int) -> void:
	# The ship keeps its speed but stops turning when nobody is at the helm.
	if role == Roles.PILOT:
		let_go()


func on_arrival() -> void:
	_spin = Vector3.ZERO
	ship.velocity = Vector3.ZERO
	carried = Vector3.ZERO


func simulate(delta: float) -> void:
	_since_heard += delta
	if _since_heard > SILENCE:
		let_go()
	if not has_power():
		turn = Vector3.ZERO
	braking = _brake_wanted and has_power()
	boosting = _boost_wanted and not braking and push() > 0.0 and ship.engines.can_boost()
	_turn_nose(delta)
	_go_along(delta)
	_fire_engines(delta)

	_crash_cooldown -= delta
	# This also notices when something else flies into the ship.
	var collision := ship.move_and_collide(ship.velocity * delta, false, 0.001, true)
	if collision:
		_crash(collision)


func on_docked() -> void:
	_crash_cooldown = 0.0


## Host only: nobody is steering any more. Without this the ship would speed up forever.
func let_go() -> void:
	turn = Vector3.ZERO
	throttle = 0.0
	_boost_wanted = false
	_brake_wanted = false


## Host only: a space station takes over.
func hand_over() -> void:
	let_go()
	_spin = Vector3.ZERO
	boosting = false
	braking = false


func _turn_nose(delta: float) -> void:
	# Stopping a turn takes thrusters as well, so without power it goes on.
	if has_power():
		var agility := lerpf(0.45, 1.0, ship.power.level(Roles.PILOT))
		var wanted_spin := turn * TURN_SPEED * agility
		# With one engine weaker than the other, the ship pulls towards the weak side.
		wanted_spin.y += ship.engines.imbalance() * 0.12 * effort()
		_spin = _spin.lerp(wanted_spin, 1.0 - exp(-TURN_RESPONSE * delta))
	ship.global_basis = (ship.global_basis * Basis.from_euler(_spin * delta)).orthonormalized()


## With the titan that the ship is next to, unless that is shooting at it.
func _go_along(delta: float) -> void:
	var wanted := Vector3.ZERO
	for contact in Game.current.contacts():
		if contact.body is Titan and contact.kind != Contact.Kind.HOSTILE and contact.gap_to_ship() < CARRIED_WITHIN:
			wanted = contact.velocity()
	var change := carried.move_toward(wanted, CARRIED_UP * delta) - carried
	carried += change
	ship.velocity += change


func _fire_engines(delta: float) -> void:
	if braking:
		ship.velocity = ship.velocity.move_toward(carried, acceleration() * delta)
	else:
		var thrust := push() if push() >= 0.0 else push() * REVERSE_FACTOR
		ship.velocity -= ship.global_basis.z * thrust * acceleration() * delta


func _crash(collision: KinematicCollision3D) -> void:
	var normal := collision.get_normal()
	var impact := (_velocity_of(collision.get_collider()) - ship.velocity).dot(normal)
	if impact <= 0.0:
		return  # they are on their way apart already
	# Only the speed into the rock is lost. Scraping along it costs nothing.
	ship.velocity += normal * (impact * 1.5 + 6.0)
	if impact < 6.0 or _crash_cooldown > 0.0:
		return
	_crash_cooldown = 0.6
	ship.take_damage(impact * CRASH_DAMAGE, collision.get_position())
	var other := collision.get_collider()
	if other is Enemy:
		(other as Enemy).take_damage(impact * 2.0, true, false)


## How fast something is that the ship has run into. What stands still, or is as small as an
## enemy, does not count.
func _velocity_of(other: Object) -> Vector3:
	if other is Asteroid:
		return (other as Asteroid).velocity()
	if other is Kraken:
		return (other as Kraken).velocity
	return (other as Dock).contact.velocity() if other is Dock else Vector3.ZERO
