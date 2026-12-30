class_name Layer
extends Control
## A part of a control that is drawn separately. Whatever never changes, like the scale
## of an instrument, goes on a layer of its own. Then only the rest has to be drawn again
## when something moves.


## Adds a layer that covers all of `parent`, either behind or on top of what the parent
## draws itself. `paint` gets the layer to draw on, whenever it has to be drawn.
static func add_to(parent: Control, paint: Callable, behind := false) -> Layer:
	var layer := Layer.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.show_behind_parent = behind
	layer.draw.connect(paint.bind(layer))
	parent.add_child(layer, false, Node.INTERNAL_MODE_FRONT)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return layer
