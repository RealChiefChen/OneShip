class_name Asteroid
extends StaticBody3D
## A rock. Every player builds the same ones from the sector's seed, so only the
## news that one was destroyed has to be sent. Small ones can be shot to pieces.

## Rocks bigger than this shrug off gunfire.
const BREAKABLE_RADIUS := 11.0

## Position in the sector's list. The same for every player.
var index := 0
var radius := 10.0
var health := 0.0
var spin_axis := Vector3.UP
var spin_speed := 0.0

@onready var _mesh: MeshInstance3D = $Mesh


func setup(new_index: int, mesh: Mesh, new_radius: float, rng: RandomNumberGenerator) -> void:
	index = new_index
	radius = new_radius
	health = radius * 6.0
	spin_axis = Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
	spin_speed = rng.randf_range(0.02, 0.35) * 10.0 / maxf(radius, 6.0)
	$Mesh.mesh = mesh
	$Mesh.scale = Vector3.ONE * radius
	$Mesh.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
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
		Game.current.broadcast(Game.current.sector, &"break_asteroid", [index])
