class_name Torpedo
extends CharacterBody3D
## A guided torpedo. Used by both sides; hostile ones can be shot down.
##
## Ours are the clever ones. They leave in the direction the turret was aimed,
## steer around asteroids, look for a hostile target if they have none, and catch
## every ship that is close when they go off.

@export var hostile := false

## What it can do, see config.gd.
var speed := 0.0
var turn_rate := 0.0
var damage := 0.0
var lifetime := 0.0

const SHIP := 1
const HOSTILES := 2
const ASTEROIDS := 4
const LIMBS := 8  # the arms of the kraken
## Ours go off when they get close to their target, hurt whoever else is near, and can find a target by themselves. See
## config.gd for how close, how near and how far away.
const FUSE := Config.TORPEDO_FUSE
const BLAST_RADIUS := Config.TORPEDO_BLAST_RADIUS
const SEEKER_RANGE := Config.TORPEDO_SEEKER_RANGE
const SEEKER_DEGREES := Config.TORPEDO_SEEKER_DEGREES
## How far ahead ours look for asteroids.
const FEELER_LENGTH := 110.0

var _target: Contact
var _path := PhysicsRayQueryParameters3D.new()
var _feeler := PhysicsRayQueryParameters3D.new()

@onready var contact: Contact = $Contact


func _ready() -> void:
	speed = Config.HOSTILE_TORPEDO_SPEED if hostile else Config.TORPEDO_SPEED
	turn_rate = Config.HOSTILE_TORPEDO_TURN_RATE if hostile else Config.TORPEDO_TURN_RATE
	damage = Config.HOSTILE_TORPEDO_DAMAGE if hostile else Config.TORPEDO_DAMAGE
	lifetime = Config.HOSTILE_TORPEDO_LIFETIME if hostile else Config.TORPEDO_LIFETIME
	set_physics_process(multiplayer.is_server())
	velocity = -global_basis.z * speed * 0.5
	_path.collision_mask = (SHIP if hostile else HOSTILES | LIMBS) | ASTEROIDS
	_path.exclude = [get_rid()]
	_path.hit_from_inside = true
	_feeler.collision_mask = ASTEROIDS
	if not hostile:
		_target = Game.current.contact(contact.setup.get("target", 0))
		velocity += Game.current.ship.velocity


func _physics_process(delta: float) -> void:
	lifetime -= delta
	if lifetime <= 0.0:
		_explode(null)
		return
	var heading := _choose_heading()
	var forward := -global_basis.z
	var axis := forward.cross(heading)
	if axis.length_squared() > 0.000001:
		var angle := minf(forward.angle_to(heading), turn_rate * delta)
		global_basis = global_basis.rotated(axis.normalized(), angle).orthonormalized()
	# Ours slow down in a tight turn, or they would circle a close target forever.
	var pace := speed if hostile else speed * clampf(forward.dot(heading), 0.3, 1.0)
	velocity = velocity.lerp(-global_basis.z * pace, 1.0 - exp(-3.0 * delta))

	var next := global_position + velocity * delta
	_path.from = global_position
	_path.to = next - global_basis.z * 2.0
	var hit := get_world_3d().direct_space_state.intersect_ray(_path)
	global_position = next
	var struck: Object = hit.get("collider")
	if struck is Torpedo and not (is_instance_valid(_target) and _target.body == struck):
		struck = null  # torpedoes heading the other way fly past each other
	if struck == null and is_instance_valid(_target) and global_position.distance_to(_target.position) < FUSE:
		struck = _target.body
	if struck:
		_explode(struck, hit.get("shape", 0))


## Called when a laser hits it.
func take_damage(_amount: float) -> void:
	Game.current.despawn(contact, true)


# -------------------------------------------------------------- guidance

func _choose_heading() -> Vector3:
	if hostile:
		return global_position.direction_to(Game.current.ship.global_position)
	if not is_instance_valid(_target):
		# It never picks a fight with somebody by itself.
		_target = Weapons.closest_of(Game.current.hostiles(), global_position, -global_basis.z, deg_to_rad(SEEKER_DEGREES), SEEKER_RANGE)
	if _target == null:
		return -global_basis.z
	var goal := Weapons.lead_point(global_position, _target.position, _target.velocity(), speed)
	return _around_asteroids(global_position.direction_to(goal), global_position.distance_to(goal))


func _around_asteroids(heading: Vector3, distance: float) -> Vector3:
	var reach := minf(FEELER_LENGTH, distance)
	_feeler.from = global_position
	_feeler.to = global_position + heading * reach
	var hit := get_world_3d().direct_space_state.intersect_ray(_feeler)
	if hit.is_empty() or hit.collider == _target.body or (hit.collider is DroneNest.Part and hit.collider.nest == _target.body):
		return heading
	# Slide past on the side that is closest.
	var is_rock := hit.collider is Asteroid or hit.collider is AsteroidCluster.Chunk
	var away: Vector3 = hit.position - (hit.collider.call(&"middle_of", hit.shape) if is_rock else hit.collider.global_position)
	var sideways := away - heading * away.dot(heading)
	if sideways.length_squared() < 0.01:
		sideways = global_basis.x
	var urgency := 1.0 - global_position.distance_to(hit.position) / FEELER_LENGTH
	return (heading + sideways.normalized() * lerpf(0.5, 2.0, urgency)).normalized()


# ------------------------------------------------------------- explosion

## `struck` is whatever it ran into, or null, and `shape` the number of the part of it.
func _explode(struck: Object, shape := 0) -> void:
	if struck is DroneNest.Part:
		struck = (struck as DroneNest.Part).nest
	if struck is PlayerShip:
		(struck as PlayerShip).take_damage(damage, global_position)
	elif struck is Asteroid or struck is AsteroidCluster.Chunk:
		struck.call(&"hit", shape, damage * Asteroid.BLASTING, global_position)
	elif struck is Kraken or struck is Kraken.Limb:
		struck.call(&"take_damage", damage * Weapons.SCANNED_BONUS)
	elif struck is Titan:
		(struck as Titan).take_damage(damage, not hostile)
	if not hostile:
		for other in Game.current.targets():
			if other.body is Kraken:
				continue  # it only feels a direct hit
			var distance := global_position.distance_to(other.position)
			var share := 1.0 if other.body == struck else clampf(1.25 - distance / BLAST_RADIUS, 0.0, 1.0)
			if share > 0.0 and other.body.has_method(&"take_damage"):
				other.body.call(&"take_damage", damage * share * Weapons.bonus_against(other))
	Game.current.despawn(contact, true)
