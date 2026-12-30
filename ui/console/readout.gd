@tool
class_name Readout
extends Control
## A small display with a name and a value, such as "Bearing  042°".

@export var label := "Label":
	set(new_label):
		label = new_label
		queue_redraw()
@export var text := "0":
	set(new_text):
		if new_text != text:
			text = new_text
			queue_redraw()
@export var color := Color(0.95, 0.98, 1.0):
	set(new_color):
		if new_color != color:
			color = new_color
			queue_redraw()

var _ink := Ink.new()


func _get_minimum_size() -> Vector2:
	return Vector2(80, 27)


func build(module: PanelModule) -> void:
	module.add_screen(module.area_of(self).grow(-2.5), 5.0, 2.0, 1.6)


func _draw() -> void:
	var font := get_theme_default_font()
	var solid := Console.is_solid(self)
	if _ink.is_outdated([size, solid]):
		if solid:
			Console.shimmer(_ink, Rect2(Vector2.ZERO, size).grow(-2.5), Color(0.42, 0.60, 0.76))
		else:
			Console.glass(_ink, Rect2(Vector2.ZERO, size).grow(-2.0))
	_ink.put_on(self)
	var baseline := size.y / 2.0 + 5.0
	draw_string(font, Vector2(9, baseline), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Console.FAINT)
	draw_string(font, Vector2(9, baseline), text, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 19, 15, color)
