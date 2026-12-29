class_name JumpGate
extends Node3D
## The way out of a sector. The ship jumps once it is inside the ring; Mission
## takes care of that.

## How close to the middle of the ring counts as inside.
const RADIUS := 62.0

@onready var contact: Contact = $Contact
@onready var _vortex: MeshInstance3D = $Vortex


func _process(delta: float) -> void:
	$Model.rotate_z(delta * 0.05)
	var charge := Game.current.mission.charge
	_vortex.set_instance_shader_parameter(&"power", 0.25 + 0.75 * charge)
