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


func _get_minimum_size() -> Vector2:
	return Vector2(84, 84)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		turned.emit((event.relative.x - event.relative.y) / TRAVEL)


func _draw() -> void:
	var middle := size / 2.0
	var reach := minf(size.x, size.y) / 2.0 - 1.0
	for i in TICKS:
		var share := i / (TICKS - 1.0)
		var out := Vector2.from_angle(FROM + SWEEP * share)
		var long := i % 5 == 0
		var ink := tint if absf(share - value) < 0.6 / TICKS else Color(Console.ENGRAVED, 0.75 if long else 0.35)
		draw_line(middle + out * reach, middle + out * reach * (0.84 if long else 0.90), ink, 2.0 if long else 1.0, true)

	# The knob: a dark skirt, a ribbed edge and a cap that is lit from above.
	var radius := reach * 0.72
	draw_circle(middle + Vector2(0, 3), radius + 1.5, Color(0, 0, 0, 0.50), true, -1.0, true)
	draw_circle(middle, radius, Color(0.10, 0.115, 0.14), true, -1.0, true)
	var angle := FROM + SWEEP * value
	for i in 28:
		var rib := Vector2.from_angle(angle + TAU * i / 28.0)
		draw_line(middle + rib * radius * 0.84, middle + rib * radius * 0.98, Color(0.62, 0.70, 0.80, 0.30 - 0.22 * rib.y), 1.5, true)
	draw_circle(middle, radius * 0.80, Console.CAP.darkened(0.12), true, -1.0, true)
	draw_arc(middle, radius * 0.80, PI * 1.08, PI * 1.92, 32, Console.EDGE_LIGHT, 1.5, true)
	draw_circle(middle + Vector2(0, radius * 0.04), radius * 0.62, Console.CAP.lightened(0.05), true, -1.0, true)
	var hand := Vector2.from_angle(angle)
	draw_line(middle + hand * radius * 0.28, middle + hand * radius * 0.76, Color(0, 0, 0, 0.5), 6.0, true)
	draw_line(middle + hand * radius * 0.30, middle + hand * radius * 0.74, tint.lightened(0.25), 3.0, true)
