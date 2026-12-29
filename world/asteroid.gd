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

## Rocks bigger than this shrug off gunfire.
const BREAKABLE_RADIUS := 11.0

## The cubic kilometer it belongs to, and its number there. The same for every player.
var cell := Vector3i.ZERO
var number := 0
var radius := 10.0
var health := 0.0
var spin_axis := Vector3.UP
var spin_speed := 0.0

@onready var _mesh: MeshInstance3D = $Mesh


## `look` is a random number that decides its shape and how it turns.
func setup(new_cell: Vector3i, new_number: int, new_radius: float, look: int) -> void:
	cell = new_cell
	number = new_number
	radius = new_radius
	health = radius * 6.0
	var dice := RandomNumberGenerator.new()
	dice.seed = look
	spin_axis = Vector3(dice.randfn(), dice.randfn(), dice.randfn()).normalized()
	spin_speed = dice.randf_range(0.02, 0.35) * 10.0 / maxf(radius, 6.0)
	$Mesh.mesh = MESHES[dice.randi() % MESHES.size()]
	$Mesh.scale = Vector3.ONE * radius
	$Mesh.rotation = Vector3(dice.randf() * TAU, dice.randf() * TAU, dice.randf() * TAU)
	var shape := SphereShape3D.new()
	shape.radius = radius * 1.06
	$Shape.shape = shape


func _process(delta: float) -> void:
	_mesh.global_rotate(spin_axis, spin_speed * delta)


## Host only.
func take_damage(amount: float) -> void:
	if radius > BREAKABLE_RADIUS or health <= 0.0:
		return
	health -= amount
	if health <= 0.0:
		Game.current.broadcast(Game.current.universe, &"break_asteroid", [cell, number])
