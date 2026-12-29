extends DirectionalLight3D
## Sunlight. How good its shadows are is up to the settings.


func _ready() -> void:
	Settings.changed.connect(_follow_settings)
	_follow_settings()


func _follow_settings() -> void:
	shadow_enabled = Settings.shadows > Settings.OFF
	# Two shadow maps, a fine one for what is close and a coarse one for the rest. Or just one.
	directional_shadow_mode = SHADOW_ORTHOGONAL if Settings.shadows == Settings.LOW else SHADOW_PARALLEL_2_SPLITS
