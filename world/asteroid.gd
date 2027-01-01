class_name Asteroid
extends StaticBody3D
## A rock. Every player builds the same ones from the world seed, so only the news
## that one was destroyed has to be sent. All of them can be shot to pieces, but large ones take a lot more.
##
## The ones in a cluster are not one of these, because there are too many of them. See AsteroidCluster.

const MESHES: Array[Mesh] = [
	preload("res://assets/models/asteroid_1.obj"),
	preload("res://assets/models/asteroid_2.obj"),
	preload("res://assets/models/asteroid_3.obj"),
	preload("res://assets/models/asteroid_4.obj"),
	preload("res://assets/models/asteroid_5.obj"),
]
const PAINT: ShaderMaterial = preload("res://world/asteroid_material.tres")
## How far the highest bump of all of them sticks out, for a radius of one.
const BUMP := 1.46

## Sizes come in steps of one divided by this, in meters. The shader works out from the size how
## an asteroid turns, so it has to be certain which step that is.
const STEPS := 64.0

## How much damage a small rock takes for every meter of its radius. From the second number on, in meters, it is
## more, and the last one says how much more. A bolt of the Gunner does 9.
const TOUGHNESS := 6.0
const TOUGHER_FROM := 22.0
const TOUGHER := 0.45
## A torpedo that hits a rock does this many times as much damage as to a ship.
const BLASTING := 3.0
## Small ones count as balls. On those that are larger than this, in meters, one can tell the
## difference, so ships and shots run into exactly what can be seen. The shader has the same
## number, because it does not turn these: they have to be where the shape is.
const EXACT_RADIUS := 25.0

## The exact shape of each of the MESHES. Making one takes a moment, so all asteroids that look the
## same share it.
static var _shapes := {}
## The same for small ones: a radius in whole meters -> a ball.
static var _balls := {}

## The cubic kilometer it belongs to, and its number there. The same for every player.
var cell := Vector3i.ZERO
var number := 0
var radius := 10.0
var health := 0.0

## What a large one turns around, and by how many radians per second.
var _axis := Vector3.UP
var _spin := 0.0


## `look` is a random number that decides its shape. Only the host has to know what is `solid`.
func setup(new_cell: Vector3i, new_number: int, new_radius: float, look: int, solid := true) -> void:
	cell = new_cell
	number = new_number
	radius = exact_size(new_radius)
	health = health_of(radius)
	var dice := RandomNumberGenerator.new()
	dice.seed = look
	var mesh: MeshInstance3D = $Mesh
	mesh.mesh = MESHES[dice.randi() % MESHES.size()]
	mesh.scale = Vector3.ONE * radius
	mesh.rotation = Vector3(dice.randf() * TAU, dice.randf() * TAU, dice.randf() * TAU)
	mesh.visibility_range_end = Universe.FOG_END + radius * BUMP
	_axis = Vector3(dice.randfn(), dice.randfn(), dice.randfn()).normalized()
	_spin = dice.randf_range(0.02, 0.35) * 10.0 / radius
	if not solid:
		$Shape.free()
		process_mode = Node.PROCESS_MODE_DISABLED
	elif is_large():
		$Shape.shape = shape_of(mesh.mesh)
		$Shape.transform = mesh.transform
	else:
		$Shape.shape = ball_of(radius)


func is_large() -> bool:
	return radius > EXACT_RADIUS


## The closest size that is safely between two steps. It is never larger.
static func exact_size(size: float) -> float:
	return (floorf(size * STEPS) - 0.5) / STEPS


static func health_of(size: float) -> float:
	return size * TOUGHNESS * maxf(1.0, pow(size / TOUGHER_FROM, TOUGHER))


## A ball that is as large as a small rock, or up to half a meter larger or smaller.
static func ball_of(size: float) -> SphereShape3D:
	var whole := roundi(size * 1.06)
	if not _balls.has(whole):
		var ball := SphereShape3D.new()
		ball.radius = whole
		_balls[whole] = ball
	return _balls[whole]


static func shape_of(mesh: Mesh) -> ConcavePolygonShape3D:
	if not _shapes.has(mesh):
		_shapes[mesh] = mesh.create_trimesh_shape()
	return _shapes[mesh]


## Everyone: turns a large one to where it is at this time of the mission. The shader turns small ones.
func turn_to(time: float) -> void:
	basis = Basis(_axis, fposmod(_spin * time, TAU))


## Where the rock is that a ray has hit, and what Universe.break_asteroid() needs to know to break it. A chunk of a
## cluster has the same functions, see AsteroidCluster.
func middle_of(_shape: int) -> Vector3:
	return global_position


func name_of(_shape: int) -> Array:
	return [cell, number]


## Host only: something has hit it at this point. A chunk of a cluster has the same function.
func hit(_shape: int, amount: float, at: Vector3) -> void:
	if health > 0.0:
		health = Game.current.universe.wear_down(cell, number, radius, health, amount, at)
