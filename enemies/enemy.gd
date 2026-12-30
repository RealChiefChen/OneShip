class_name Enemy
extends CharacterBody3D
## One hostile ship. All types share this script; what makes them different is
## the numbers in each scene. Only the host runs the thinking part.

enum Tactic {
	STRAFE,  ## Dives at the ship, breaks away, comes back.
	ORBIT,   ## Circles at a distance and fires sideways.
	SIEGE,   ## Hangs back and launches torpedoes.
}

@export var tactic := Tactic.STRAFE
@export var max_health := 40.0
@export var speed := 55.0
@export var turn_rate := 1.7
@export_group("Lasers")
@export var fire_range := 320.0
@export var bolt_damage := 4.0
@export var burst_size := 3
@export var burst_gap := 0.16
@export var reload_time := 2.8
## Aiming error in degrees.
@export var spread := 1.6
@export_group("Torpedoes")
@export var torpedo_reload := 0.0

const BOLT_SPEED := 260.0
const FEELER_LENGTH := 80.0
## They look for asteroids this often, in physics steps, and not all at once.
const FEEL_EVERY := 4
const ASTEROIDS := 4  # physics layer 3

var health := 0.0

var _attacking := true
var _escape := Vector3.ZERO
var _orbit_axis := Vector3.UP
var _shots_left := 0
var _shot_timer := 0.0
var _torpedo_timer := 0.0
var _feeler := PhysicsRayQueryParameters3D.new()
## Points away from the asteroid ahead. Zero if there is none.
var _away := Vector3.ZERO

@onready var contact: Contact = $Contact


func _ready() -> void:
	health = max_health
	_feeler.collision_mask = ASTEROIDS
	set_physics_process(multiplayer.is_server())
	_shot_timer = randf_range(0.5, reload_time)
	_torpedo_timer = randf_range(2.0, 5.0)
	_orbit_axis = Vector3(randf_range(-0.5, 0.5), 1.0, randf_range(-0.5, 0.5)).normalized()
	if randf() < 0.5:
		_orbit_axis = -_orbit_axis


func _physics_process(delta: float) -> void:
	var ship := Game.current.ship
	if ship.destroyed:
		return
	var to_ship := ship.global_position - global_position
	# A ship inside a space station is out of reach, so they give up and fly away.
	var hidden := Game.current.mission.is_docked()
	var heading := _avoid_asteroids(-to_ship.normalized() if hidden else _choose_heading(to_ship))
	_turn_towards(heading, delta)
	var pace := speed
	if tactic == Tactic.SIEGE and to_ship.length() < 420.0 and not hidden:
		pace *= 0.35
	velocity = velocity.lerp(-global_basis.z * pace, 1.0 - exp(-2.5 * delta))
	global_position += velocity * delta
	if not hidden:
		_shoot(delta, ship, to_ship)


## The crew gets the credit for it, unless somebody else has done it.
func take_damage(amount: float, by_crew := true) -> void:
	if health <= 0.0:
		return
	health -= amount
	if health <= 0.0:
		if by_crew:
			Game.current.mission.kills += 1
		Game.current.despawn(contact, true)


# --------------------------------------------------------------- movement

func _choose_heading(to_ship: Vector3) -> Vector3:
	var distance := to_ship.length()
	var direct := to_ship / maxf(distance, 0.001)
	match tactic:
		Tactic.STRAFE:
			if _attacking and distance < 75.0:
				_attacking = false
				var sideways := direct.cross(Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5)).normalized()
				_escape = (sideways * 1.4 - direct * 0.4).normalized()
			elif not _attacking and distance > 260.0:
				_attacking = true
			return direct if _attacking else _escape
		Tactic.ORBIT:
			var along := _orbit_axis.cross(direct).normalized()
			return (along + direct * clampf((distance - 190.0) / 90.0, -1.0, 2.0)).normalized()
		_:
			return direct if distance > 380.0 or distance < 1.0 else (direct + _orbit_axis.cross(direct) * 0.25).normalized()


func _avoid_asteroids(heading: Vector3) -> Vector3:
	if (Engine.get_physics_frames() + contact.id) % FEEL_EVERY == 0:
		_feeler.from = global_position
		_feeler.to = global_position - global_basis.z * FEELER_LENGTH
		var hit := get_world_3d().direct_space_state.intersect_ray(_feeler)
		_away = hit.get("normal", Vector3.ZERO)
	return heading if _away == Vector3.ZERO else (heading + _away * 2.0).normalized()


func _turn_towards(heading: Vector3, delta: float) -> void:
	var forward := -global_basis.z
	var axis := forward.cross(heading)
	if axis.length_squared() < 0.000001:
		return
	var angle := minf(forward.angle_to(heading), turn_rate * delta)
	global_basis = global_basis.rotated(axis.normalized(), angle).orthonormalized()


# ---------------------------------------------------------------- shooting

func _shoot(delta: float, ship: PlayerShip, to_ship: Vector3) -> void:
	if Net.difficulty == Net.PEACEFUL:
		return
	var distance := to_ship.length()
	_shot_timer -= delta
	if burst_size > 0 and _shot_timer <= 0.0 and distance < fire_range:
		# Strafing ships have fixed guns and must face the target; others have turrets.
		var facing_it := (-global_basis.z).dot(to_ship / distance) > 0.94
		if _shots_left > 0 or facing_it or tactic != Tactic.STRAFE:
			if _shots_left <= 0:
				_shots_left = burst_size
			_fire_bolt(ship)
			_shots_left -= 1
			_shot_timer = burst_gap if _shots_left > 0 else reload_time * randf_range(0.8, 1.2)
	if torpedo_reload > 0.0:
		_torpedo_timer -= delta
		if _torpedo_timer <= 0.0 and distance < 700.0:
			_torpedo_timer = torpedo_reload * randf_range(0.85, 1.15)
			var from := global_position - global_basis.z * 14.0
			Game.current.spawn("hostile_torpedo", Transform3D(global_basis, from))


func _fire_bolt(ship: PlayerShip) -> void:
	var muzzle := global_position - global_basis.z * 5.0
	var point := Weapons.lead_point(muzzle, ship.global_position, ship.velocity, BOLT_SPEED)
	var direction := muzzle.direction_to(point)
	var error := deg_to_rad(spread)
	direction = direction.rotated(global_basis.x, randfn(0.0, error)).rotated(global_basis.y, randfn(0.0, error))
	Game.current.bolts.fire(muzzle, direction * BOLT_SPEED, Bolts.Kind.HOSTILE, bolt_damage)
