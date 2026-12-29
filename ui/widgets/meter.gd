@tool
class_name Meter
extends Control
## A labelled bar: name on the left, value on the right, bar underneath.

@export var label := "Label":
	set(new_label):
		label = new_label
		queue_redraw()
@export var suffix := "%":
	set(new_suffix):
		suffix = new_suffix
		queue_redraw()
@export var value := 50.0:
	set(new_value):
		if not is_equal_approx(new_value, value):
			value = new_value
			queue_redraw()
@export var max_value := 100.0
@export var color := Color(0.36, 0.78, 0.98)
## The bar turns red past this value. Use the second one for things that are bad when low.
@export var danger_above := 1000.0
@export var danger_below := -1.0

const DANGER := Color(1.0, 0.36, 0.28)
const DIM := Color(0.60, 0.69, 0.78)
const BAR_HEIGHT := 7.0

## Replaces the number, for example with "OFF".
var override_text := "":
	set(new_text):
		if new_text != override_text:
			override_text = new_text
			queue_redraw()


func _get_minimum_size() -> Vector2:
	return Vector2(90, 30)


func in_danger() -> bool:
	return value > danger_above or value < danger_below


func _draw() -> void:
	var font := get_theme_default_font()
	var tint := DANGER if in_danger() else color
	draw_string(font, Vector2(0, 14), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, DIM)
	var text := override_text if not override_text.is_empty() else "%d%s" % [roundi(value), suffix]
	draw_string(font, Vector2(0, 14), text, HORIZONTAL_ALIGNMENT_RIGHT, size.x, 15, tint if in_danger() else Color(0.93, 0.97, 1.0))
	var bar := Rect2(0, 20, size.x, BAR_HEIGHT)
	draw_rect(bar, Color(tint, 0.16))
	bar.size.x *= clampf(value / max_value, 0.0, 1.0)
	draw_rect(bar, tint)
