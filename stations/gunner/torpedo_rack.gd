class_name TorpedoRack
extends Control
## The torpedo store: one lit outline for each torpedo on board.

var loaded := 0:
	set(new_loaded):
		if new_loaded != loaded:
			loaded = new_loaded
			queue_redraw()

var _ink := Ink.new()


func _get_minimum_size() -> Vector2:
	return Vector2(200, 34)


func build(module: PanelModule) -> void:
	module.add_screen(module.area_of(self).grow(-3.0), 7.0)


func _draw() -> void:
	var solid := Console.is_solid(self)
	if _ink.is_outdated([size, loaded, solid]):
		if not solid:
			Console.glass(_ink, Rect2(Vector2.ZERO, size).grow(-2.0))
		var step := (size.x - 16.0) / Weapons.TORPEDO_MAX
		for i in Weapons.TORPEDO_MAX:
			var center := Vector2(8.0 + step * (i + 0.5), size.y / 2.0)
			var tint := Color(0.45, 0.85, 1.0) if i < loaded else Color(0.45, 0.85, 1.0, 0.16)
			_ink.shape(PackedVector2Array([center + Vector2(0, -11), center + Vector2(4, -4), center + Vector2(4, 7), center + Vector2(-4, 7), center + Vector2(-4, -4)]), tint)
			_ink.shape(PackedVector2Array([center + Vector2(4, 7), center + Vector2(7, 11), center + Vector2(-7, 11), center + Vector2(-4, 7)]), tint)
	_ink.put_on(self)
