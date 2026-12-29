@tool
class_name ConsolePlate
extends MarginContainer
## A metal plate that holds one group of controls, with a title and screws.

@export var title := "":
	set(new_title):
		title = new_title
		_fit()
@export var accent := Color(0.36, 0.78, 0.98):
	set(new_accent):
		accent = new_accent
		queue_redraw()
@export var padding := 12:
	set(new_padding):
		padding = new_padding
		_fit()

var _ink := Ink.new()


func _ready() -> void:
	_fit()


func _fit() -> void:
	add_theme_constant_override(&"margin_left", padding)
	add_theme_constant_override(&"margin_right", padding)
	add_theme_constant_override(&"margin_bottom", padding)
	add_theme_constant_override(&"margin_top", padding if title.is_empty() else 31)
	queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	if _ink.is_outdated([size, title, accent]):
		Console.plate(_ink, Rect2(Vector2.ZERO, size), 9.0)
		if not title.is_empty():
			_ink.rect(Rect2(22, 9, 3, 12), accent)
			var from := 42.0 + font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
			_ink.bar(Vector2(from, 15), Vector2(size.x - 24, 15), Color(0, 0, 0, 0.45))
			_ink.bar(Vector2(from, 16), Vector2(size.x - 24, 16), Color(Console.EDGE_LIGHT, 0.16))
		for i in 4:
			var corner := Vector2(size.x - 9 if i % 2 else 9.0, size.y - 9 if i > 1 else 9.0)
			Console.screw(_ink, corner, 0.6 + i * 1.3)
	_ink.put_on(self)
	draw_string(font, Vector2(32, 20), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Console.ENGRAVED)
