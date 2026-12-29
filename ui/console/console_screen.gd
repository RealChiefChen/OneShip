@tool
class_name ConsoleScreen
extends MarginContainer
## A dark display set into the panel. Whatever is inside shows on it.

@export var tint := Color(0.42, 0.60, 0.76):
	set(new_tint):
		tint = new_tint
		queue_redraw()
@export var padding := 8:
	set(new_padding):
		padding = new_padding
		_fit()
## Small text in the corner of the display.
@export var caption := "":
	set(new_caption):
		caption = new_caption
		queue_redraw()


func _ready() -> void:
	_fit()


func _fit() -> void:
	for side: StringName in [&"margin_left", &"margin_right", &"margin_top", &"margin_bottom"]:
		add_theme_constant_override(side, padding)
	queue_redraw()


func _draw() -> void:
	Console.glass(self, Rect2(Vector2.ZERO, size).grow(-2.0), tint)
	if not caption.is_empty():
		draw_string(get_theme_default_font(), Vector2(10, 18), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Console.FAINT)
