class_name Sun
extends DirectionalLight3D
## Sunlight. How good its shadows are is up to the settings.

## Shadows are sharp up to this distance from the camera, in meters. Every view chooses it so
## that it just reaches around what is close: the smaller it is, the sharper they are, and
## that costs nothing.
@export var sharp_until := 60.0:
	set(value):
		sharp_until = value
		if is_node_ready():
			_follow_settings()

## There are no shadows farther away than this. It is chosen in the scene, as Max Distance.
@onready var _farthest := directional_shadow_max_distance


func _ready() -> void:
	Settings.changed.connect(_follow_settings)
	_follow_settings()


func _follow_settings() -> void:
	shadow_enabled = Settings.shadows > Settings.OFF
	# There is a fine shadow map for what is close and a coarse one for the rest. One is
	# enough if it reaches around everything, or if there are only shadows close by.
	var reach := minf(sharp_until, _farthest)
	var one := reach == _farthest or Settings.shadows == Settings.LOW
	directional_shadow_mode = SHADOW_ORTHOGONAL if one else SHADOW_PARALLEL_2_SPLITS
	directional_shadow_max_distance = reach if one else _farthest
	directional_shadow_split_1 = reach / _farthest
