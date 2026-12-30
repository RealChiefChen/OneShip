@tool
class_name LedColumn
extends Control
## A tall gauge made of lights, filling from the bottom, with its name below.

@export var label := "Label":
	set(new_label):
		label = new_label
		queue_redraw()
@export var value := 50.0:
	set(new_value):
		new_value = snappedf(new_value, 0.25)
		if new_value != value:
			value = new_value
			queue_redraw()
@export var max_value := 100.0
@export var color := Color(0.36, 0.78, 0.98)
@export var danger_above := 100000.0

var _ink := Ink.new()


func _get_minimum_size() -> Vector2:
	return Vector2(44, 90)


func _well() -> Rect2:
	return Rect2(size.x / 2.0 - 10.0, 2, 20, size.y - 24)


## Where each of the lights is, from the bottom up.
func _cells(well: Rect2) -> Array[Rect2]:
	var cells: Array[Rect2] = []
	var count := maxi(1, floori((well.size.y - 4.0) / 8.0))
	var step := (well.size.y - 4.0) / count
	for i in count:
		cells.append(Rect2(well.position.x + 3, well.end.y - 2.0 - (i + 1) * step + 2.0, well.size.x - 6, step - 2.0))
	return cells


func build(module: PanelModule) -> void:
	var well := _well()
	well.position += module.area_of(self).position
	module.hole(well)
	module.solid.well(well, 0.0, -8.0, Color(0.13, 0.15, 0.18), Color(0.012, 0.016, 0.022))
	module.solid.drawn = 0.0
	module.solid.frame(well, 2.5, -0.5, 2.0, Color(0.20, 0.23, 0.27), Solid.METAL)
	module.solid.drawn = 1.0
	module.shade.shadow(well.grow(2.5), 4.0, 0.2, 0.4)
	module.add_cells(_cells(well), -8.0, -1.0)


func _draw() -> void:
	var solid := Console.is_solid(self)
	if _ink.is_outdated([size, value, solid]):
		if not solid:
			Console.glass(_ink, _well())
		var cells := _cells(_well())
		for i in cells.size():
			var tint := Console.DANGER if float(i) / cells.size() * max_value >= danger_above else color
			_ink.rect(cells[i], Color(tint, lerpf(0.13, 1.0, clampf(value / max_value * cells.size() - i, 0.0, 1.0))))
	_ink.put_on(self)
	draw_string(get_theme_default_font(), Vector2(0, size.y - 5), label, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, Console.ENGRAVED)
