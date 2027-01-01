class_name TitanGuns
extends Node3D
## The guns on the hull of a titan. They rest until somebody has shot at the titan. Then each of them
## aims at the closest of those that it can see from where it stands, and fires as soon as it points
## there. See Titan.take_damage().
##
## What the guns aim at only depends on where everything is, so every player works that out
## alone. The shots come from the host like all others.

## How far they shoot, in meters, and how fast their shots are.
const RANGE := 1250.0
const BOLT_SPEED := 600.0
const DAMAGE := 34.0
## The same for a shot that hits our ship. A few seconds of that are more than it can take.
const DAMAGE_TO_SHIP := 14.0
## Seconds between two shots of the same gun.
const RELOAD := Vector2(2.4, 3.8)
## How fast they turn, in radians per second.
const TURN_SPEED := 0.9
## Aiming error in degrees.
const SPREAD := 0.35
## They fire when they are no more than this far off, in radians.
const AIMED := 0.03
## How far down they can point, in radians. Below is the hull.
const LOWEST := -0.04
## Seconds until a gun looks for a new target.
const LOOK_EVERY := 0.6
## In the model of a gun: the point that its barrels turn around, how long they are, and how
## far each one is from the middle.
const PIVOT := Vector3(0, 9, -14)
const BARREL := 65.0
const ASIDE := 7.5
const OBSTACLES := 4  # physics layer 3


class Gun:
	## Where it stands on the ship, how it is turned there and how large it is.
	var mount: Transform3D
	var size := 1.0
	## Our own ship, or somebody else's.
	var target: Node3D
	var has_target := false
	var yaw := 0.0
	var pitch := 0.0
	## Whether it points at its target, and where its next shot comes out.
	var is_aimed := false
	var barrel := 1.0
	var look_in := 0.0
	var reload := 0.0

	func turned() -> Transform3D:
		return mount * Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO)

	func barrels() -> Transform3D:
		return turned() * Transform3D(Basis(Vector3.RIGHT, pitch), PIVOT * size)


var _guns: Array[Gun] = []
var _houses: MultiMesh
var _barrels: MultiMesh
var _sight := PhysicsRayQueryParameters3D.new()

@onready var _titan: Titan = get_parent()


## Puts a gun on every mount in the model.
func set_up(model: Node3D, paint: Material) -> void:
	for mount: Node3D in model.find_children("Mount*", "Node3D"):
		var gun := Gun.new()
		gun.size = mount.scale.x
		gun.mount = Transform3D(mount.basis.orthonormalized(), mount.position)
		gun.look_in = randf() * LOOK_EVERY
		gun.reload = randf() * RELOAD.x
		_guns.append(gun)
	_houses = _draw_many(model.get_node("House"), paint)
	_barrels = _draw_many(model.get_node("Barrels"), paint)
	for i in _guns.size():
		_place(i)


## All of them are drawn in one go.
func _draw_many(sample: MeshInstance3D, paint: Material) -> MultiMesh:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = sample.mesh
	many.instance_count = _guns.size()
	var all := MultiMeshInstance3D.new()
	all.multimesh = many
	all.material_override = paint
	all.layers = Paint.LAMPS_LAYER
	all.custom_aabb = AABB(Vector3(-420, -120, -2900), Vector3(840, 620, 2950))
	add_child(all)
	sample.free()
	return many


func _ready() -> void:
	set_physics_process(multiplayer.is_server())
	_sight.collision_mask = OBSTACLES


func _process(delta: float) -> void:
	if not _titan.contact.is_in_sight():
		return
	for i in _guns.size():
		if _aim(_guns[i], delta):
			_place(i)


func _place(i: int) -> void:
	var size := Basis.from_scale(Vector3.ONE * _guns[i].size)
	_houses.set_instance_transform(i, _guns[i].turned() * Transform3D(size, Vector3.ZERO))
	_barrels.set_instance_transform(i, _guns[i].barrels() * Transform3D(size, Vector3.ZERO))


# --------------------------------------------------------------------- aiming

## Turns a gun towards its target, or back to where it points when nothing is going on.
## Returns whether it has moved.
func _aim(gun: Gun, delta: float) -> bool:
	gun.look_in -= delta
	if gun.look_in <= 0.0 or (gun.has_target and not is_instance_valid(gun.target)):
		gun.look_in = LOOK_EVERY
		gun.target = _closest_enemy(gun)
		gun.has_target = gun.target != null
	var yaw := 0.0
	var pitch := 0.0
	if gun.has_target:
		var way := _way_to(gun, gun.target)
		yaw = atan2(-way.x, -way.z)
		pitch = maxf(asin(clampf(way.y, -1.0, 1.0)), LOWEST)
	elif gun.yaw == 0.0 and gun.pitch == 0.0:
		gun.is_aimed = false
		return false
	var off := angle_difference(gun.yaw, yaw)
	gun.is_aimed = gun.has_target and absf(off) < AIMED and absf(pitch - gun.pitch) < AIMED
	gun.yaw = wrapf(gun.yaw + clampf(off, -TURN_SPEED * delta, TURN_SPEED * delta), -PI, PI) if absf(off) > 0.0001 else yaw
	gun.pitch = move_toward(gun.pitch, pitch, TURN_SPEED * delta)
	return true


## Which way a gun has to shoot to hit something that is moving, as seen from its mount.
func _way_to(gun: Gun, enemy: Node3D) -> Vector3:
	var from := _titan.global_transform * gun.mount * (PIVOT * gun.size)
	return (_titan.global_basis * gun.mount.basis).inverse() * from.direction_to(_lead(from, enemy))


## Where to shoot from here to hit it.
func _lead(from: Vector3, enemy: Node3D) -> Vector3:
	var speed: Vector3 = (enemy as PlayerShip).velocity if enemy is PlayerShip else (enemy.get_node("Contact") as Contact).velocity()
	return Weapons.lead_point(from, enemy.global_position, speed - _titan.contact.velocity(), BOLT_SPEED)


## Everybody who has it coming.
func _enemies() -> Array[Node3D]:
	var found: Array[Node3D] = []
	var ship := Game.current.ship
	if _titan.is_angry() and not ship.destroyed and not Game.current.mission.is_safe():
		found.append(ship)
	if _titan.contact.setup.get("shoots_at_others", false):
		for contact in Game.current.hostiles():
			if not contact.body is Titan:
				found.append(contact.body)
	return found


## The closest enemy that is not behind the hull. Torpedoes only count when there is no ship.
func _closest_enemy(gun: Gun) -> Node3D:
	var from := _titan.global_transform * gun.mount.origin
	var up := _titan.global_basis * gun.mount.basis.y
	var best: Node3D = null
	var best_distance := RANGE
	var best_is_torpedo := true
	for enemy in _enemies():
		var away := enemy.global_position - from
		var distance := away.length()
		var is_torpedo := enemy is Torpedo
		if distance > RANGE or away.dot(up) < distance * LOWEST or (is_torpedo and not best_is_torpedo):
			continue
		if distance < best_distance or (best_is_torpedo and not is_torpedo):
			best = enemy
			best_distance = distance
			best_is_torpedo = is_torpedo
	return best


# -------------------------------------------------------------------- firing

## Host only.
func _physics_process(delta: float) -> void:
	if not _titan.contact.setup.get("shoots_at_ship", false) and not _titan.contact.setup.get("shoots_at_others", false):
		return
	for gun in _guns:
		gun.reload -= delta
		if gun.reload <= 0.0 and gun.is_aimed and is_instance_valid(gun.target):
			_fire(gun)


func _fire(gun: Gun) -> void:
	var at_ship := gun.target is PlayerShip
	if at_ship and Net.difficulty == Net.PEACEFUL:
		return
	var barrels := _titan.global_transform * gun.barrels()
	var muzzle := barrels * (Vector3(ASIDE * gun.barrel, 0, -BARREL) * gun.size)
	_sight.from = muzzle
	_sight.to = gun.target.global_position
	var hit := get_world_3d().direct_space_state.intersect_ray(_sight)
	if not hit.is_empty():  # an asteroid or a part of the ship is in the way
		gun.reload = 0.4
		gun.look_in = 0.0
		return
	gun.reload = randf_range(RELOAD.x, RELOAD.y)
	gun.barrel = -gun.barrel
	var error := deg_to_rad(SPREAD)
	var direction := muzzle.direction_to(_lead(muzzle, gun.target)).rotated(barrels.basis.x, randfn(0.0, error)).rotated(barrels.basis.y, randfn(0.0, error))
	Game.current.bolts.fire(muzzle, _titan.contact.velocity() + direction * BOLT_SPEED, Bolts.Kind.TITAN, DAMAGE_TO_SHIP if at_ship else DAMAGE, at_ship)
