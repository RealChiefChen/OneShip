class_name Asteroid
extends StaticBody3D
## A rock. Every player builds the same ones from the world seed, so only the news
## that one was destroyed has to be sent. Small ones can be shot to pieces.

const MESHES: Array[Mesh] = [
	preload("res://assets/models/asteroid_1.obj"),
	preload("res://assets/models/asteroid_2.obj"),
	preload("res://assets/models/asteroid_3.obj"),
	preload("res://assets/models/asteroid_4.obj"),
	preload("res://assets/models/asteroid_5.obj"),
]
## How far the highest bump of all of them sticks out, for a radius of one.
const BUMP := 1.46

## Sizes come in steps of one divided by this, in meters. The shader works out from the size how
## an asteroid turns, so it has to be certain which step that is.
const STEPS := 64.0

## Rocks bigger than this shrug off gunfire.
const BREAKABLE_RADIUS := 11.0
## Small ones count as balls. On those that are larger than this, in meters, one can tell the
## difference, so ships and shots run into exactly what can be seen. The shader has the same
## number, because it does not turn these: they have to be where the shape is.
const EXACT_RADIUS := 25.0

## The corners of each of the MESHES. Reading them takes a moment, so that is only done once.
static var _corners := {}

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
	radius = (floorf(new_radius * STEPS) - 0.5) / STEPS  # never larger, and safely between two steps
	health = radius * 6.0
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
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(mesh.transform * _corners_of(mesh.mesh))
		$Shape.shape = shape
	else:
		var shape := SphereShape3D.new()
		shape.radius = radius * 1.06
		$Shape.shape = shape


func is_large() -> bool:
	return radius > EXACT_RADIUS


static func _corners_of(mesh: Mesh) -> PackedVector3Array:
	if not _corners.has(mesh):
		_corners[mesh] = mesh.get_faces()
	return _corners[mesh]


## Everyone: turns a large one to where it is at this time of the mission. Those in a cluster turn
## with it instead.
func turn_to(time: float) -> void:
	basis = Basis(_axis, fposmod(_spin * time, TAU))


## How fast it is flying. Only those in a cluster do.
func velocity() -> Vector3:
	var shell := get_parent() as AsteroidCluster.Shell
	return (shell.axis * shell.speed).cross(global_position - shell.global_position) if shell else Vector3.ZERO


## Host only.
func take_damage(amount: float) -> void:
	if radius > BREAKABLE_RADIUS or health <= 0.0:
		return
	health -= amount
	if health <= 0.0:
		Game.current.broadcast(Game.current.universe, &"break_asteroid", [cell, number])
