@tool
class_name ConsoleBackdrop
extends ColorRect
## Fills the screen with the brushed metal behind a control panel.


func _ready() -> void:
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	(material as ShaderMaterial).set_shader_parameter(&"panel_size", size)
