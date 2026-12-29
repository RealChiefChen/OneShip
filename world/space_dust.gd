class_name SpaceDust
extends MultiMeshInstance3D
## Specks that drift past the camera to give a feeling of speed. The shader does
## the work; this only scatters them and passes on how fast we are moving.

const COUNT := 420
const BOX := 170.0

@onready var _material: ShaderMaterial = material_override


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	multimesh.instance_count = COUNT
	for i in COUNT:
		var at := Vector3(rng.randf(), rng.randf(), rng.randf()) * BOX
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
	_material.set_shader_parameter(&"box_size", BOX)


func _process(_delta: float) -> void:
	if Game.current:
		_material.set_shader_parameter(&"streak", Game.current.ship.velocity * 0.045)
