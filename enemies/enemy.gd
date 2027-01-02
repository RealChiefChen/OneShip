class_name Enemy
extends CharacterBody3D
## A ship that is not ours. It is out here with its patrol, or lives in a nest with other drones, and
## minds its own business. As soon as somebody in the crew shoots at one of them, all of them turn on
## the ship.
##
## All types share this script; what makes them different is the tactic in each scene, and their numbers in
## config.gd. Only the host runs the thinking part. See Encounters and DroneNest for where they come from.

enum Tactic {
	STRAFE,  ## Dives at the ship, breaks away, comes back.
	ORBIT,   ## Circles at a distance and fires sideways.
	SIEGE,   ## Hangs back and launches torpedoes.
}

@export var tactic := Tactic.STRAFE

## What it can do. All of that comes from Config.OTHER_SHIPS, which explains it.
var max_health := 0.0
var speed := 0.0
var turn_rate := 0.0
var gets_close := 0.0
var comes_back_from := 0.0
var fire_range := 0.0
var bolt_speed := 0.0
var bolt_damage := 0.0
var burst_size := 0
var burst_gap := 0.0
var reload_time := 0.0
var spread := 0.0
var torpedo_reload := 0.0
var torpedo_range := 0.0

## How they behave, and how drones circle around their nest. config.gd explains these as well.
const MAKES_ROOM := Config.OTHERS_MAKE_ROOM
const GIVES_UP_AFTER := Config.OTHERS_GIVE_UP_AFTER
const RINGS := Config.NEST_RINGS
const SWARM_PACE := Config.NEST_DRONE_PACE
const ELBOW_ROOM := Config.NEST_ELBOW_ROOM
const FEELER_LENGTH := 80.0
## They look for asteroids this often, in physics steps, and not all at once.
const FEEL_EVERY := 4
const ASTEROIDS := 4  # physics layer 3

var health := 0.0

## Host only: how it flies while it is calm, in meters per second, and where it would be by now
## if it had never had to get out of the way of anything.
var _way := Vector3.ZERO
var _slot: Place
## The same for a drone that lives in a nest: its circle around it, see Orbit. And a number that makes it
## fly a little differently than the others.
var _ring := Vector3.ZERO
var _own := randf() * 100.0
## Points away from another drone that is too close.
var _elbow := Vector3.ZERO
var _unseen := 0.0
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
	var numbers: Dictionary = Config.OTHER_SHIPS[contact.scene_key]
	for number: String in numbers:
		assert(number in self, "Nobody knows what \"%s\" is in Config.OTHER_SHIPS." % number)
		set(number, numbers[number])
	health = max_health
	_feeler.collision_mask = ASTEROIDS
	set_physics_process(multiplayer.is_server())
	_way = contact.setup.get("way", -global_basis.z * speed * 0.5)
	_slot = Game.current.universe.place_of(global_position)
	_ring = contact.setup.get("ring", Vector3.ZERO)
	_show_angry(contact.setup.get("angry", false))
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
	if not is_angry():
		var nest := Game.current.contact(contact.setup.get("nest", 0))
		if nest:
			_swarm(nest, to_ship, delta)
		else:
			_fly_by(to_ship, delta)
		return
	# A ship inside a space station is out of reach, so they fly away and give up after a while.
	var hidden := Game.current.mission.is_docked()
	_unseen = _unseen + delta if hidden else 0.0
	if _unseen > GIVES_UP_AFTER:
		_calm_down(-to_ship.normalized())
		return
	var heading := _avoid_asteroids(-to_ship.normalized() if hidden else _choose_heading(to_ship))
	var pace := speed
	if tactic == Tactic.SIEGE and to_ship.length() < gets_close + 40.0 and not hidden:
		pace *= 0.35
	_fly(heading, pace, delta)
	if not hidden:
		_shoot(delta, ship, to_ship)


## The crew gets the credit for it, unless somebody else has done it. A ship that has only been
## rammed, and not shot at, does not hold that against anybody.
func take_damage(amount: float, by_crew := true, has_been_shot := true) -> void:
	if health <= 0.0:
		return
	if by_crew and has_been_shot and not is_angry():
		raise_alarm(contact)
	health -= amount
	if health <= 0.0:
		if by_crew:
			Game.current.mission.count_kill(contact)
		Game.current.despawn(contact, true)


# ------------------------------------------------------------------ temper

func is_angry() -> bool:
	return contact.kind == Contact.Kind.HOSTILE


## Host only: now all that belong together are after the ship: a patrol, or a nest and its drones.
static func raise_alarm(who: Contact) -> void:
	for other in Game.current.contacts():
		if other == who or (who.setup.has("patrol") and is_same(other.setup.get("patrol"), who.setup.patrol)):
			if not other.setup.get("angry", false):
				Game.current.broadcast(other.body, &"_show_angry", [true])


## Host only: flies on in this direction as if nothing had happened.
func _calm_down(way: Vector3) -> void:
	_way = way * speed * 0.8
	_slot = Game.current.universe.place_of(global_position)
	_unseen = 0.0
	Game.current.broadcast(self, &"_show_angry", [false])


@rpc("authority", "reliable")
func _show_angry(angry: bool) -> void:
	contact.setup.angry = angry  # for players who join later
	if angry != is_angry():
		contact.kind = Contact.Kind.HOSTILE if angry else Contact.Kind.NEUTRAL
		Game.current.update_lists()


# --------------------------------------------------------------- movement

func _fly(heading: Vector3, pace: float, delta: float) -> void:
	_turn_towards(heading, delta)
	velocity = velocity.lerp(-global_basis.z * pace, 1.0 - exp(-2.5 * delta))
	global_position += velocity * delta


## Goes its way, next to the others of its patrol. It flies around asteroids and around our ship, and
## then back to its place.
func _fly_by(to_ship: Vector3, delta: float) -> void:
	_slot = _slot.moved(_way * delta)
	var ahead := _way.normalized()
	var off := Game.current.universe.to_scene(_slot) - global_position
	var heading := (ahead * 80.0 + off.limit_length(70.0)).normalized()
	var distance := to_ship.length()
	if distance < MAKES_ROOM and to_ship.dot(ahead) > 0.0:
		# On the side where it already is.
		var aside := ahead * to_ship.dot(ahead) - to_ship
		if aside.length() < 1.0:
			aside = global_basis.x
		heading = (heading + aside.normalized() * 3.0 * (1.0 - distance / MAKES_ROOM)).normalized()
	_fly(_avoid_asteroids(heading), clampf(_way.length() + off.dot(ahead) * 0.3, speed * 0.3, speed), delta)


## Around the nest and never quite straight, like insects around a lamp.
func _swarm(nest: Contact, to_ship: Vector3, delta: float) -> void:
	_own += delta
	# The circle itself tips over slowly, and gets wider and smaller.
	var ring := _ring.rotated(Vector3.UP, sin(_own * 0.11) * 0.7).rotated(Vector3.RIGHT, sin(_own * 0.07) * 0.6) * (1.0 + 0.16 * sin(_own * 0.23))
	var heading := Orbit.way(nest.position, ring, global_position)
	heading += Vector3(sin(_own * 1.7), sin(_own * 2.3 + 1.0), sin(_own * 1.3 + 2.0)) * 0.32
	if (Engine.get_physics_frames() + contact.id) % FEEL_EVERY == 0:
		_elbow = Vector3.ZERO
		for other in Game.current.contacts():
			if other != contact and other.setup.get("nest", -1) == nest.id:
				var off := global_position - other.position
				var away := off.length()
				if away < ELBOW_ROOM and away > 0.01:
					_elbow += off / away * (1.0 - away / ELBOW_ROOM)
	heading += _elbow * 3.5
	var distance := to_ship.length()
	if distance < MAKES_ROOM * 0.4:
		heading -= to_ship / maxf(distance, 0.1) * 2.0 * (1.0 - distance / (MAKES_ROOM * 0.4))
	var pace := speed * lerpf(SWARM_PACE.x, SWARM_PACE.y, 0.5 + 0.5 * sin(_own * 0.4))
	_fly(_avoid_asteroids(heading.normalized()), pace, delta)


## The circle of one of the drones of a nest. `look` is the number of that nest.
static func ring_of(look: int, seat: int) -> Vector3:
	var dice := RandomNumberGenerator.new()
	dice.seed = look * 31 + seat
	var axis := Vector3(dice.randfn(), dice.randfn(), dice.randfn()).normalized()
	return axis * maxf(lerpf(RINGS.x, RINGS.y, fposmod(seat * 0.382 + dice.randf() * 0.2, 1.0)), 1.0)


func _choose_heading(to_ship: Vector3) -> Vector3:
	var distance := to_ship.length()
	var direct := to_ship / maxf(distance, 0.001)
	match tactic:
		Tactic.STRAFE:
			if _attacking and distance < gets_close:
				_attacking = false
				var sideways := direct.cross(Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5)).normalized()
				_escape = (sideways * 1.4 - direct * 0.4).normalized()
			elif not _attacking and distance > comes_back_from:
				_attacking = true
			return direct if _attacking else _escape
		Tactic.ORBIT:
			var along := _orbit_axis.cross(direct).normalized()
			return (along + direct * clampf((distance - gets_close) / 90.0, -1.0, 2.0)).normalized()
		_:
			return direct if distance > gets_close or distance < 1.0 else (direct + _orbit_axis.cross(direct) * 0.25).normalized()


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
		if _torpedo_timer <= 0.0 and distance < torpedo_range:
			_torpedo_timer = torpedo_reload * randf_range(0.85, 1.15)
			var from := global_position - global_basis.z * 14.0
			Game.current.spawn("hostile_torpedo", Transform3D(global_basis, from))


func _fire_bolt(ship: PlayerShip) -> void:
	var muzzle := global_position - global_basis.z * 5.0
	var point := Weapons.lead_point(muzzle, ship.global_position, ship.velocity, bolt_speed)
	var direction := muzzle.direction_to(point)
	var error := deg_to_rad(spread)
	direction = direction.rotated(global_basis.x, randfn(0.0, error)).rotated(global_basis.y, randfn(0.0, error))
	Game.current.bolts.fire(muzzle, direction * bolt_speed, Bolts.Kind.HOSTILE, bolt_damage)
