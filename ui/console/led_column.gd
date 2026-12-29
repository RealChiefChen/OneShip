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


func _draw() -> void:
	if _ink.is_outdated([size, value]):
		var well := Rect2(size.x / 2.0 - 10.0, 2, 20, size.y - 24)
		Console.glass(_ink, well)
		var count := maxi(1, floori((well.size.y - 4.0) / 8.0))
		var step := (well.size.y - 4.0) / count
		for i in count:
			var share := float(i) / count
			var tint := Console.DANGER if share * max_value >= danger_above else color
			var part := clampf(value / max_value * count - i, 0.0, 1.0)
			_ink.rect(Rect2(well.position.x + 3, well.end.y - 2.0 - (i + 1) * step + 2.0, well.size.x - 6, step - 2.0), Color(tint, lerpf(0.13, 1.0, part)))
	_ink.put_on(self)
	draw_string(get_theme_default_font(), Vector2(0, size.y - 5), label, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, Console.ENGRAVED)
