@tool
class_name StatusLamp
extends Control
## A small light with a label next to it.

@export var label := "Label":
	set(new_label):
		if new_label != label:
			label = new_label
			queue_redraw()
@export var color := Color(0.42, 0.90, 0.60):
	set(new_color):
		if new_color != color:
			color = new_color
			queue_redraw()

var on := false:
	set(new_on):
		if new_on != on:
			on = new_on
			queue_redraw()
## Flashes instead of staying lit.
var blinking := false

var _phase := 0.0
var _is_dark := false
var _ink := Ink.new()


func _get_minimum_size() -> Vector2:
	return Vector2(26 + get_theme_default_font().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x, 22)


func _process(delta: float) -> void:
	_phase = fmod(_phase + delta * 2.2, 1.0) if on and blinking else 0.0
	if _is_dark != (_phase >= 0.55):
		_is_dark = not _is_dark
		queue_redraw()


func build(module: PanelModule) -> void:
	module.add_lamp(module.area_of(self).position + Vector2(10, size.y / 2.0), 5.0)


func _draw() -> void:
	var glow := 0.0 if not on else 0.12 if _is_dark else 1.0
	var solid := Console.is_solid(self)
	if _ink.is_outdated([size, color, glow, solid]):
		Console.lamp(_ink, Vector2(10, size.y / 2.0), 5.0, color, glow, solid)
	_ink.put_on(self)
	draw_string(get_theme_default_font(), Vector2(23, size.y / 2.0 + 4.5), label, HORIZONTAL_ALIGNMENT_LEFT, size.x - 23, 13, Console.BRIGHT if on else Console.FAINT)
