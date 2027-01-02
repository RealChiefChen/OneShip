class_name Weapons
extends ShipSystem
## GUNNER STATION, part 2: two laser turrets and the torpedo tubes.
##
## One turret is on top of the ship and one underneath, and the Gunner switches
## between them, because neither can aim through the ship. Lasers build up heat.
## A torpedo leaves from the turret in use, in the direction it is aimed, and hunts
## down whatever was closest to the crosshair.

enum { TOP, BOTTOM }

## What the turrets can do. config.gd explains all of these. Everything else that the ship shoots with gets the
## bonus for scanned targets as well.
const FIRE_INTERVAL := Config.GUN_INTERVAL
const BOLT_SPEED := Config.GUN_SHOT_SPEED
const BOLT_DAMAGE := Config.GUN_DAMAGE
const HEAT_PER_SHOT := Config.GUN_HEAT
const COOLING := Config.GUN_COOLING
const COOL_ENOUGH := Config.GUN_COOL_ENOUGH
const ASSIST_DEGREES := Config.GUN_ASSIST
const SCANNED_BONUS := Config.SCANNED_BONUS
## The points that the guns turn around. The Gunner looks out from there as well.
const TURRETS: Array[Vector3] = [Vector3(0, 4.15, 2.2), Vector3(0, -3.75, 2.2)]
const TURRET_NAMES: Array[String] = ["Top", "Bottom"]

## The same for the torpedo tubes. What a torpedo does after that is up to itself, see Torpedo.
const TORPEDO_MAX := Config.TORPEDOES_MOST
const TORPEDO_RELOAD := maxf(Config.TORPEDO_RELOAD, 0.001)
const TORPEDO_RANGE := Config.TORPEDO_LOCK_RANGE
const LOCK_DEGREES := Config.TORPEDO_LOCK_DEGREES
const TUBES: Array[Vector3] = [Vector3(0, 4.4, -1.0), Vector3(0, -3.4, -4.0)]

## The turret in use: TOP or BOTTOM.
var turret: int = TOP
## Which way the turret points, as seen from the ship: -Z is ahead and +Y is up. So it turns
## with the ship, and it stays like this while nobody is at the guns.
var aim := Vector3.FORWARD
var firing := false
## 0 to 100.
var heat := 0.0
var overheated := false
var torpedoes := Config.TORPEDOES_AT_START
var torpedo_reload := 0.0

var _cooldown := 0.0
var _barrel := 0
var _since_heard := 0.0
## Where each turret can aim. See firing_arc().
var _arcs: Array[FiringArc] = []


func synced() -> Array[StringName]:
	return [&"turret", &"aim", &"firing", &"heat", &"overheated", &"torpedoes", &"torpedo_reload"]


func known_here() -> Array[StringName]:
	return [&"turret", &"aim"] if Net.my_role() == Roles.GUNNER else []


# ------------------------------------------------------- reading the state

func has_power() -> bool:
	return not ship.power.is_off(Roles.GUNNER)


## Where a turret can aim without hitting the ship.
func firing_arc(which: int) -> FiringArc:
	if _arcs.is_empty():
		for side in 2:
			_arcs.append(FiringArc.new(ship, ship.visuals.get_node("Model"), TURRETS[side], 1.0 if side == TOP else -1.0))
	return _arcs[which]


## Which way the turret points in space.
func aim_in_space() -> Vector3:
	return (ship.global_basis * aim).normalized()


## True if our own ship is between the turret in use and a point in space.
func is_behind_ship(point: Vector3) -> bool:
	return firing_arc(turret).is_blocked(ship.to_global(TURRETS[turret]).direction_to(point) * ship.global_basis)


## True when the ship keeps the turret from turning any further.
func is_held_back() -> bool:
	return firing_arc(turret).is_at_ship(aim)


func can_launch() -> bool:
	return torpedoes > 0 and torpedo_reload <= 0.0 and has_power()


## What a torpedo launched now would chase: the ship closest to the crosshair, whoever that is,
## or the closest one that Comms has marked if there is none. Null means that it would fly
## straight ahead and look for something hostile by itself.
func torpedo_target() -> Contact:
	var from := ship.to_global(TURRETS[turret])
	var way := aim_in_space()
	var best := closest_of(Game.current.targets(), from, way, deg_to_rad(LOCK_DEGREES), TORPEDO_RANGE)
	if best == null:
		best = ship.sensors.fire_target_near(from, way, TORPEDO_RANGE)
	return best


## Which of them is closest to a line of sight. Torpedoes only count when there is no
## ship to be found.
static func closest_of(contacts: Array[Contact], from: Vector3, direction: Vector3, widest: float, reach: float) -> Contact:
	var best: Contact = null
	var best_angle := widest
	var best_is_ship := false
	for contact in contacts:
		var angle := direction.angle_to(contact.position - from)
		var is_ship := not contact.body is Torpedo
		if angle > widest or from.distance_to(contact.position) > reach or (best_is_ship and not is_ship):
			continue
		if angle < best_angle or (is_ship and not best_is_ship):
			best = contact
			best_angle = angle
			best_is_ship = is_ship
	return best


## Everything does more damage to targets that Comms has scanned.
static func bonus_against(contact: Contact) -> float:
	return SCANNED_BONUS if Game.current.ship.sensors.is_identified(contact) else 1.0


## Where to shoot to hit something that is moving. `delay` is extra time before
## the shot leaves the gun, to make up for network lag.
static func lead_point(from: Vector3, target: Vector3, target_velocity: Vector3, speed: float, delay := 0.0) -> Vector3:
	var time := delay + from.distance_to(target) / speed
	for i in 3:
		time = delay + from.distance_to(target + target_velocity * time) / speed
	return target + target_velocity * time


## Nudges a shot onto a scanned target if the aim was nearly right. Shots keep the
## speed of the ship they leave, so everything is measured from the moving ship.
func assisted(from: Vector3, direction: Vector3, speed: float, degrees: float) -> Vector3:
	var best := direction
	var best_angle := deg_to_rad(degrees)
	for contact in Game.current.targets():
		if not ship.sensors.is_identified(contact) or contact.distance_to_ship() > Config.GUN_ASSIST_RANGE:
			continue
		var corrected := from.direction_to(lead_point(from, contact.position, contact.velocity() - ship.velocity, speed))
		var angle := corrected.angle_to(direction)
		if angle < best_angle:
			best_angle = angle
			best = corrected
	return best


# --------------------------------------------------------------- requests

## Sends the turret in use, the gunner's aim as seen from the ship, and the trigger. Called
## up to 30 times a second.
func set_aim(which: int, direction: Vector3, trigger: bool) -> void:
	_set_aim.rpc_id(1, which, direction, trigger)


func launch_torpedo() -> void:
	_launch_torpedo.rpc_id(1, turret, aim)


@rpc("any_peer", "call_local", "unreliable_ordered", 1)
func _set_aim(which: int, direction: Vector3, trigger: bool) -> void:
	if from_station(Roles.GUNNER) and _point(which, direction):
		firing = trigger
		_since_heard = 0.0


## The aim comes along, so that the torpedo goes where the Gunner was looking
## when the button was pressed.
@rpc("any_peer", "call_local", "reliable")
func _launch_torpedo(which: int, direction: Vector3) -> void:
	if not from_station(Roles.GUNNER) or not can_launch() or not _point(which, direction):
		return
	torpedoes -= 1
	torpedo_reload = TORPEDO_RELOAD
	var target := torpedo_target()
	var up := ship.global_basis.y if absf(aim.y) < 0.95 else ship.global_basis.z
	Game.current.spawn("torpedo", Transform3D(Basis.looking_at(aim_in_space(), up), ship.to_global(TUBES[turret])), {"target": target.id if target else 0})
	Game.current.broadcast(Game.current, &"play_sound", ["torpedo"])
	changed()


## Host only: aims a turret, if the values that arrived make sense.
func _point(which: int, direction: Vector3) -> bool:
	if which not in [TOP, BOTTOM] or not direction.is_finite() or direction.length_squared() < 0.01:
		return false
	turret = which
	aim = firing_arc(which).nearest_clear(direction.normalized())
	return true


func on_vacated(role: int) -> void:
	if role == Roles.GUNNER:
		firing = false


func on_docked() -> void:
	heat = 0.0
	overheated = false
	torpedo_reload = 0.0
	_cooldown = 0.0


# ------------------------------------------------------------- simulation

func simulate(delta: float) -> void:
	var level := ship.power.level(Roles.GUNNER)
	_since_heard += delta
	if _since_heard > SILENCE or not has_power():
		firing = false
	_cooldown -= delta
	torpedo_reload = maxf(0.0, torpedo_reload - delta * level)
	heat = maxf(0.0, heat - COOLING * level * delta)
	if overheated and heat < COOL_ENOUGH:
		overheated = false
	if firing and not overheated and _cooldown <= 0.0:
		_fire(level)


func _fire(level: float) -> void:
	var rate := level if ship.shields.raised else level * Config.GUN_RATE_LOWERED
	_cooldown = FIRE_INTERVAL / maxf(rate, 0.3)
	heat += HEAT_PER_SHOT
	if heat >= 100.0:
		heat = 100.0
		overheated = true
	var from := ship.to_global(TURRETS[turret])
	var direction := assisted(from, aim_in_space(), BOLT_SPEED, ASSIST_DEGREES)
	if firing_arc(turret).is_blocked(direction * ship.global_basis):
		direction = aim_in_space()
	_barrel = 1 - _barrel
	var side := direction.cross(ship.global_basis.y).normalized() * (0.42 if _barrel else -0.42)
	Game.current.bolts.fire(from + side + direction * 3.4, ship.velocity + direction * BOLT_SPEED, Bolts.Kind.TURRET, BOLT_DAMAGE)
