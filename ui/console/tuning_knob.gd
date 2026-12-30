@tool
class_name TuningKnob
extends Control
## A big knob with a scale around it. Drag it sideways or up and down to turn it.
## It only says how far it was turned; whoever listens has to set the new value.

signal turned(amount: float)

@export var tint := Color(0.45, 0.89, 0.62):
	set(new_tint):
		tint = new_tint
		queue_redraw()
@export_range(0.0, 1.0) var value := 0.5:
	set(new_value):
		if not is_equal_approx(new_value, value):
			value = new_value
			queue_redraw()

const FROM := deg_to_rad(135.0)
const SWEEP := deg_to_rad(270.0)
const TICKS := 31
## How many pixels to drag to turn it all the way.
const TRAVEL := 260.0

var _cap := Ink.new()


func _ready() -> void:
	Layer.add_to(self, _draw_scale, true)


func _get_minimum_size() -> Vector2:
	return Vector2(84, 84)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		turned.emit((event.relative.x - event.relative.y) / TRAVEL)


## Everything that does not turn: the marks around the knob and its dark skirt.
func _draw_scale(layer: Layer) -> void:
	var middle := size / 2.0
	var reach := _reach()
	var ink := Ink.new()
	for i in TICKS:
		var long := i % 5 == 0
		_mark(ink, i, Color(Console.ENGRAVED, 0.75 if long else 0.35))
	ink.circle(middle + Vector2(0, 3), reach * 0.72 + 1.5, Color(0, 0, 0, 0.50))
	ink.circle(middle, reach * 0.72, Color(0.10, 0.115, 0.14))
	ink.put_on(layer)


func _reach() -> float:
	return minf(size.x, size.y) / 2.0 - 1.0


func _mark(ink: Ink, i: int, color: Color) -> void:
	var out := Vector2.from_angle(FROM + SWEEP * i / (TICKS - 1.0)) * _reach()
	var long := i % 5 == 0
	ink.line(size / 2.0 + out, size / 2.0 + out * (0.84 if long else 0.90), color, 2.0 if long else 1.0)


## The mark that the knob points at, its ribbed edge and a cap that is lit from above.
func _draw() -> void:
	if _cap.is_outdated([size, value, tint]):
		var middle := size / 2.0
		var radius := _reach() * 0.72
		var angle := FROM + SWEEP * value
		var nearest := roundi(value * (TICKS - 1))
		_mark(_cap, nearest, tint)
		for i in 28:
			var rib := Vector2.from_angle(angle + TAU * i / 28.0)
			_cap.line(middle + rib * radius * 0.84, middle + rib * radius * 0.98, Color(0.62, 0.70, 0.80, 0.30 - 0.22 * rib.y), 1.5)
		_cap.circle(middle, radius * 0.80, Console.CAP.darkened(0.12))
		_cap.arc(middle, radius * 0.80, PI * 1.08, PI * 1.92, 32, Console.EDGE_LIGHT, 1.5)
		_cap.circle(middle + Vector2(0, radius * 0.04), radius * 0.62, Console.CAP.lightened(0.05))
		var hand := Vector2.from_angle(angle)
		_cap.line(middle + hand * radius * 0.28, middle + hand * radius * 0.76, Color(0, 0, 0, 0.5), 6.0)
		_cap.line(middle + hand * radius * 0.30, middle + hand * radius * 0.74, tint.lightened(0.25), 3.0)
	_cap.put_on(self)
