class_name ReactorView
extends Node3D
## The reactor chamber behind the window on the Power panel. The orb glows
## hotter with more heat. The more power it makes, the faster the rings spin and
## the more lightning there is. It goes dark when it shuts down.

var _shown_output := 1.0
var _shown_heat := 0.2
var _flash := 0.0

@onready var _core: MeshInstance3D = $Core
@onready var _rings: Array[Node3D] = [$RingA, $RingB, $RingC]
@onready var _light: OmniLight3D = $CoreLight
@onready var _camera: Camera3D = $Camera
@onready var _camera_place := _camera.transform
@onready var _lightning: Lightning = $Lightning


func _process(delta: float) -> void:
	var power := Game.current.ship.power
	var output := 0.12 if power.scrammed else power.output / 100.0
	_shown_output = lerpf(_shown_output, output, 1.0 - exp(-2.0 * delta))
	_shown_heat = lerpf(_shown_heat, power.heat / 100.0, 1.0 - exp(-3.0 * delta))
	_lightning.intensity = clampf(inverse_lerp(PowerGrid.OUTPUT_MIN / 100.0 - 0.04, PowerGrid.OUTPUT_MAX / 100.0, _shown_output), 0.0, 1.0)

	var core: ShaderMaterial = _core.material_override
	core.set_shader_parameter(&"heat", _shown_heat)
	core.set_shader_parameter(&"output", _shown_output)
	_core.scale = Vector3.ONE * (0.82 + 0.22 * _shown_output)
	var bolts: ShaderMaterial = _lightning.material_override
	bolts.set_shader_parameter(&"heat", smoothstep(0.55, 1.0, _shown_heat))

	# The whole chamber flickers with the lightning.
	_flash = lerpf(_flash, minf(_lightning.glow(), 5.0), 1.0 - exp(-22.0 * delta))
	_light.light_color = Color(0.35, 0.72, 1.0).lerp(Color(1.0, 0.45, 0.16), smoothstep(0.45, 0.95, _shown_heat))
	_light.light_energy = 3.2 * _shown_output + 1.5 * _flash

	_rings[0].rotate_object_local(Vector3.RIGHT, delta * 0.9 * _shown_output)
	_rings[1].rotate_object_local(Vector3.BACK, delta * 1.3 * _shown_output)
	_rings[2].rotate_object_local(Vector3.RIGHT, -delta * 1.8 * _shown_output)
	var wobble := maxf(0.0, _shown_heat - 0.8) * 0.12 + maxf(0.0, _shown_output - 1.25) * 0.05
	_camera.transform = _camera_place.translated_local(Vector3(randf_range(-wobble, wobble), randf_range(-wobble, wobble), 0.0))
	(get_viewport().get_parent() as ViewWindow).look_through(_camera, _camera_place.origin.z)
