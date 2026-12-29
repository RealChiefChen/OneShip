extends Node3D
## Our own ship in the Gunner's window, as a solid white shape. The gun cannot aim
## at it: FiringArc works out from the same model where the turrets have to stop.

const WHITE := preload("res://stations/gunner/ship_shape_material.tres")


func _ready() -> void:
	for part: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		part.material_override = WHITE
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _process(_delta: float) -> void:
	global_transform = Game.current.ship.get_global_transform_interpolated()
