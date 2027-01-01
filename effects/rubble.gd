class_name Rubble
extends MultiMeshInstance3D
## Pieces of an asteroid. They fly apart, turn over and get smaller, until there is nothing left of them. Nobody
## can run into them.

## How many there are: for no effects, which is not a choice, then low, medium and high.
const PIECES: Array[int] = [0, 7, 14, 24]
## How large they are compared to the radius of the asteroid, how fast they fly in meters per second, and for
## how many seconds.
const SHARE := Vector2(0.07, 0.30)
const SPEED := Vector2(4.0, 26.0)
const LIFE := Vector2(2.4, 4.6)
const PAINT := preload("res://effects/rubble_material.tres")


class Piece:
	var from := Vector3.ZERO
	var velocity := Vector3.ZERO
	var size := 1.0
	var turned := Basis.IDENTITY
	var axis := Vector3.UP
	var spin := 0.0
	var life := 3.0


## The radius of what has broken.
var radius := 10.0

var _pieces: Array[Piece] = []
var _age := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	material_override = PAINT
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = AsteroidCluster.meshes()[randi() % Asteroid.MESHES.size()][2]
	multimesh.instance_count = PIECES[Settings.effects]
	lod_bias = radius * SHARE.y  # Godot does not know how large they are
	var farthest := 0.0
	for i in multimesh.instance_count:
		var piece := Piece.new()
		var way := Vector3(randfn(0.0, 1.0), randfn(0.0, 1.0), randfn(0.0, 1.0)).normalized()
		piece.from = way * radius * randf_range(0.1, 0.7)
		piece.velocity = way.rotated(Vector3.UP, randf_range(-0.4, 0.4)) * randf_range(SPEED.x, SPEED.y) * (0.7 + radius / 60.0)
		piece.size = radius * lerpf(SHARE.x, SHARE.y, pow(randf(), 2.0))
		piece.turned = Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU)
		piece.axis = way.cross(Vector3(randf(), randf(), randf()) + Vector3.ONE * 0.1).normalized()
		piece.spin = randf_range(-4.0, 4.0)
		piece.life = randf_range(LIFE.x, LIFE.y)
		farthest = maxf(farthest, radius + piece.velocity.length() * piece.life)
		_pieces.append(piece)
	custom_aabb = AABB(-Vector3.ONE * farthest, Vector3.ONE * farthest * 2.0)
	_process(0.0)


func _process(delta: float) -> void:
	_age += delta
	if _age > LIFE.y:
		queue_free()
		return
	for i in _pieces.size():
		var piece := _pieces[i]
		var left := 1.0 - smoothstep(0.45, 1.0, _age / piece.life)
		var facing := piece.turned.rotated(piece.axis, piece.spin * _age)
		multimesh.set_instance_transform(i, Transform3D(facing.scaled(Vector3.ONE * maxf(piece.size * left, 0.0001)), piece.from + piece.velocity * _age))
