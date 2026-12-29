extends Node3D
## The ship drifting past behind the main menu and lobby.

@onready var _ship: Node3D = $Ship
@onready var _pivot: Node3D = $CameraPivot

var _time := 0.0


func _ready() -> void:
	# Put the planet in view behind the ship.
	var camera: Camera3D = $CameraPivot/Camera
	var sky: ShaderMaterial = $WorldEnvironment.environment.sky.sky_material
	var ahead := -camera.global_basis.z
	sky.set_shader_parameter(&"planet_direction", ahead.rotated(Vector3.UP, -0.30).rotated(camera.global_basis.x, 0.10))
	sky.set_shader_parameter(&"planet_size", 0.21)
	Settings.changed.connect(_follow_settings)
	_follow_settings()


func _follow_settings() -> void:
	var environment: Environment = $WorldEnvironment.environment
	environment.glow_enabled = Settings.glow
	environment.tonemap_exposure = Settings.brightness


func _process(delta: float) -> void:
	_time += delta
	_pivot.rotate_y(delta * 0.035)
	_ship.rotation = Vector3(sin(_time * 0.31) * 0.035, 0.0, sin(_time * 0.23) * 0.07)
	_ship.position.y = sin(_time * 0.4) * 0.6
