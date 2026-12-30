@tool
class_name LedBar
extends Control
## A label, a reading and a row of lights.

@export var label := "Label":
	set(new_label):
		label = new_label
		queue_redraw()
@export var suffix := "%"
@export var value := 50.0:
	set(new_value):
		new_value = snappedf(new_value, 0.25)
		if new_value != value:
			value = new_value
			queue_redraw()
@export var max_value := 100.0
@export var color := Color(0.36, 0.78, 0.98)
@export var danger_above := 100000.0
@export var danger_below := -100000.0

## Replaces the reading, for example with "Empty".
var override_text := "":
	set(new_text):
		if new_text != override_text:
			override_text = new_text
			queue_redraw()

var _ink := Ink.new()


func _get_minimum_size() -> Vector2:
	return Vector2(80, 31)


## Where the lights are.
func _well() -> Rect2:
	return Rect2(0, 18, size.x, 12)


func build(module: PanelModule) -> void:
	var corner := module.area_of(self).position
	var well := _well()
	well.position += corner
	module.hole(well)
	module.solid.well(well, 0.0, -5.0, Color(0.13, 0.15, 0.18), Color(0.012, 0.016, 0.022))
	module.shade.shadow(well, 2.5, 0.2, 0.35)
	module.add_cells(Console.led_places(well.grow(-3.0)), -5.0, -0.8)


func _draw() -> void:
	var font := get_theme_default_font()
	var solid := Console.is_solid(self)
	var tint := Console.reading_color(value, color, danger_above, danger_below)
	var text := override_text if not override_text.is_empty() else "%d%s" % [roundi(value), suffix]
	if _ink.is_outdated([size, value, tint, solid]):
		if not solid:
			_ink.rect(_well(), Color(0, 0, 0, 0.6))
			_ink.bar(Vector2(0, 30.5), Vector2(size.x, 30.5), Color(Console.EDGE_LIGHT, 0.25))
		Console.leds(_ink, _well().grow(-3.0), value / max_value, tint)
	_ink.put_on(self)
	draw_string(font, Vector2(1, 13), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Console.ENGRAVED)
	draw_string(font, Vector2(0, 13), text, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 1.0, 14, tint if tint == Console.DANGER else Console.BRIGHT)
