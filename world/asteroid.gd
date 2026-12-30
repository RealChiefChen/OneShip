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

## Rocks bigger than this shrug off gunfire.
const BREAKABLE_RADIUS := 11.0

## The cubic kilometer it belongs to, and its number there. The same for every player.
var cell := Vector3i.ZERO
var number := 0
var radius := 10.0
var health := 0.0


## `look` is a random number that decides its shape and how it turns.
func setup(new_cell: Vector3i, new_number: int, new_radius: float, look: int) -> void:
	cell = new_cell
	number = new_number
	radius = new_radius
	health = radius * 6.0
	var dice := RandomNumberGenerator.new()
	dice.seed = look
	var axis := Vector3(dice.randfn(), dice.randfn(), dice.randfn()).normalized()
	var speed := dice.randf_range(0.02, 0.35) * 10.0 / maxf(radius, 6.0)
	# The shader's clock starts over every hour. Whole turns in that time hide it.
	speed = maxf(roundf(speed * 3600.0 / TAU), 1.0) * TAU / 3600.0
	$Mesh.set_instance_shader_parameter(&"spin", Vector4(axis.x, axis.y, axis.z, speed))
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
