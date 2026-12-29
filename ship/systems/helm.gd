class_name Helm
extends ShipSystem
## PILOT STATION, part 1: steering, throttle and how the ship flies.
##
## The ship turns for as long as the stick is held over, and its course follows
## the nose without losing speed. With the helm switched off it just drifts.

const MAX_SPEED := 74.0
const BOOST_FACTOR := 1.9
const REVERSE_FACTOR := 0.35
const ACCELERATION := 26.0
## Fastest pitch, yaw and roll, in radians per second.
const TURN_SPEED := Vector3(0.95, 0.85, 1.4)
## Higher is snappier.
const TURN_RESPONSE := 2.8
## How quickly the ship's course swings round to where the nose points.
const GRIP := 3.0
## Where the pilot's eyes are, seen from the middle of the ship.
const EYES := Vector3(0, 2.95, -7.7)
## Damage per meter-per-second when hitting an asteroid.
const CRASH_DAMAGE := 0.5

## -1 (full reverse) to 1 (full ahead). Stays where the pilot left it.
var throttle := 0.0
var boosting := false
## Stick position: x pitches up, y yaws to port, z rolls to port. Each -1 to 1.
var turn := Vector3.ZERO

var _boost_wanted := false
var _spin := Vector3.ZERO
var _crash_cooldown := 0.0
var _since_heard := 0.0


func synced() -> Array[StringName]:
	return [&"throttle", &"boosting", &"turn"]


func has_power() -> bool:
	return not ship.power.is_off(Roles.PILOT)


## What the engines are being asked for, -1 to 1.
func push() -> float:
	return throttle if has_power() else 0.0


## Speed at full throttle right now, given power and engine condition.
func top_speed() -> float:
	var speed := MAX_SPEED * lerpf(0.35, 1.0, ship.power.level(Roles.PILOT)) * ship.engines.thrust()
	return speed * BOOST_FACTOR if boosting else speed


## Sends the pilot's controls. Called about 30 times a second.
func steer(new_turn: Vector3, new_throttle: float, boost: bool) -> void:
	_steer.rpc_id(1, new_turn, new_throttle, boost)


@rpc("any_peer", "call_local", "unreliable_ordered", 1)
func _steer(new_turn: Vector3, new_throttle: float, boost: bool) -> void:
	if from_station(Roles.PILOT) and new_turn.is_finite() and is_finite(new_throttle):
		turn = new_turn.clamp(-Vector3.ONE, Vector3.ONE)
		throttle = clampf(new_throttle, -1.0, 1.0)
		_boost_wanted = boost
		_since_heard = 0.0


func on_vacated(role: int) -> void:
	# The ship keeps its speed but stops turning when nobody is at the helm.
	if role == Roles.PILOT:
		turn = Vector3.ZERO
		_boost_wanted = false


func on_new_sector() -> void:
	_spin = Vector3.ZERO
	ship.velocity = Vector3.ZERO


func simulate(delta: float) -> void:
	_since_heard += delta
	if _since_heard > SILENCE:
		turn = Vector3.ZERO
		_boost_wanted = false
	if not has_power():
		turn = Vector3.ZERO
	boosting = _boost_wanted and push() > 0.0 and ship.engines.can_boost()
	_turn_nose(delta)
	if has_power():
		_follow_nose(delta)

	_crash_cooldown -= delta
	var collision := ship.move_and_collide(ship.velocity * delta)
	if collision:
		_crash(collision)


func _turn_nose(delta: float) -> void:
	var agility := lerpf(0.45, 1.0, ship.power.level(Roles.PILOT))
	var wanted_spin := turn * TURN_SPEED * agility
	# With one engine weaker than the other, the ship pulls towards the weak side.
	wanted_spin.y += ship.engines.imbalance() * 0.12 * absf(push())
	_spin = _spin.lerp(wanted_spin, 1.0 - exp(-TURN_RESPONSE * delta))
	ship.global_basis = (ship.global_basis * Basis.from_euler(_spin * delta)).orthonormalized()


func _follow_nose(delta: float) -> void:
	var nose := -ship.global_basis.z
	var ahead := ship.velocity.dot(nose)
	var sideways := ship.velocity - nose * ahead
	# Whatever is taken off the sideways drift goes into moving ahead, so a turn
	# changes the ship's course but never its speed.
	var drift := sideways * exp(-GRIP * delta)
	var along := sqrt(ahead * ahead + sideways.length_squared() - drift.length_squared())
	ahead = along if ahead >= 0.0 else -along
	var thrust := throttle if throttle >= 0.0 else throttle * REVERSE_FACTOR
	ahead = move_toward(ahead, top_speed() * thrust, ACCELERATION * delta)
	ship.velocity = nose * ahead + drift


func _crash(collision: KinematicCollision3D) -> void:
	var normal := collision.get_normal()
	var impact := -ship.velocity.dot(normal)
	ship.velocity = ship.velocity.bounce(normal) * 0.5 + normal * 6.0
	if impact < 6.0 or _crash_cooldown > 0.0:
		return
	_crash_cooldown = 0.6
	ship.take_damage(impact * CRASH_DAMAGE, collision.get_position())
	var other := collision.get_collider()
	if other is Enemy:
		(other as Enemy).take_damage(impact * 2.0)
