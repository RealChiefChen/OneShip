@tool
class_name ConsoleBackdrop
extends ColorRect
## Fills the screen with the brushed metal behind a control panel. The pattern is drawn
## once into a small picture, and again only if the panel changes its size.

## The brush strokes are long, so the picture does not have to be as wide as the panel.
const NARROWER := 8.0


func _ready() -> void:
	(material as ShaderMaterial).set_shader_parameter(&"grain", $Grain.get_texture())
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	$Grain.size = Vector2i((size / Vector2(NARROWER, 1.0)).ceil()).max(Vector2i.ONE * 2)
	$Grain/Pattern.size = $Grain.size
	($Grain/Pattern.material as ShaderMaterial).set_shader_parameter(&"panel_size", size)
	$Grain.render_target_update_mode = SubViewport.UPDATE_ONCE
