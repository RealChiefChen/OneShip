class_name CodeDisplay
extends Control
## Shows a reset code as a row of arrows. Arrows already typed light up.

const ARROWS := {"U": "↑", "D": "↓", "L": "←", "R": "→"}
const DONE := Color(0.45, 1.0, 0.65)

var code := "":
	set(new_code):
		if new_code != code:
			code = new_code
			queue_redraw()
var typed := 0:
	set(new_typed):
		if new_typed != typed:
			typed = new_typed
			queue_redraw()
@export var cell := 28.0

var _ink := Ink.new()


func _get_minimum_size() -> Vector2:
	return Vector2(cell * 4, cell)


func _draw() -> void:
	if _ink.is_outdated([size, code, typed]):
		for i in code.length():
			_ink.rect(_box(i), Color(_tint_of(i), 0.30 if i <= typed else 0.10))
			_ink.frame(_box(i), Color(_tint_of(i), 0.9), 1.5 if i == typed else 1.0)
	_ink.put_on(self)
	for i in code.length():
		draw_string(get_theme_default_font(), _box(i).position + Vector2(0, cell * 0.70), ARROWS[code[i]], HORIZONTAL_ALIGNMENT_CENTER, _box(i).size.x, int(cell * 0.68), _tint_of(i))


func _box(i: int) -> Rect2:
	return Rect2((size.x - cell * code.length()) / 2.0 + i * cell + 1.5, 0, cell - 3.0, cell - 3.0)


func _tint_of(i: int) -> Color:
	return DONE if i < typed else Color(1.0, 0.86, 0.52) if i == typed else Color(0.72, 0.79, 0.86)
