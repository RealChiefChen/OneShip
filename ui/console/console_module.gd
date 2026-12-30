@tool
class_name ConsoleModule
extends MarginContainer
## A piece of a control panel that is a thing of its own: a plate with controls on it. In the
## editor it is a part of a flat layout. In the game, Panel3D makes a solid plate out of it and
## bends it towards the player.

## How far the plate is bent, in degrees: x around its left or right edge, and y around its upper or
## lower edge. Above zero, the left and the lower edge come closer to the player. Below zero it is
## the right and the upper edge. The opposite edge stays where it is, next to its neighbor.
@export var bend := Vector2.ZERO:
	set(new_bend):
		bend = new_bend
		update_configuration_warnings()
## How far it stands out in front of the rest of the panel, in pixels.
@export var lift := 0.0
## Its lights stay on when the station has no power.
@export var has_battery := false


## Adds everything solid about the plate itself. Whatever is on it adds its own part before that.
func build(module: PanelModule) -> void:
	module.add_plate(Console.PLATE)
