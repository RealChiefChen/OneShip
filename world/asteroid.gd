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

## The cubic kilometer it belongs to, and its number there. The same for every player.
var cell := Vector3i.ZERO
var number := 0
var radius := 10.0
var health := 0.0


## `look` is a random number that decides its shape.
func setup(new_cell: Vector3i, new_number: int, new_radius: float, look: int) -> void:
	cell = new_cell
	number = new_number
	radius = (floorf(new_radius * STEPS) - 0.5) / STEPS  # never larger, and safely between two steps
	health = radius * 6.0
	var dice := RandomNumberGenerator.new()
	dice.seed = look
	$Mesh.mesh = MESHES[dice.randi() % MESHES.size()]
	$Mesh.scale = Vector3.ONE * radius
	$Mesh.rotation = Vector3(dice.randf() * TAU, dice.randf() * TAU, dice.randf() * TAU)
	var shape := SphereShape3D.new()
	shape.radius = radius * 1.06
	$Shape.shape = shape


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
