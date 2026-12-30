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
			_turn_knob()

const FROM := deg_to_rad(135.0)
const SWEEP := deg_to_rad(270.0)
const TICKS := 31
## How many pixels to drag to turn it all the way.
const TRAVEL := 260.0

var _cap := Ink.new()
## The knob on a solid panel.
var _knob: Node3D


func _ready() -> void:
	Layer.add_to(self, _draw_scale, true)


func _get_minimum_size() -> Vector2:
	return Vector2(84, 84)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		turned.emit((event.relative.x - event.relative.y) / TRAVEL)


## A knob to get hold of: a skirt, a grip with ribs, and a cap with a line that glows.
func build(module: PanelModule) -> void:
	var at := module.area_of(self).get_center()
	var radius := _reach() * 0.74
	module.shade.round_shadow(at, radius, 12.0, 0.25, 0.6)
	var pivot := Vector3(at.x, at.y, 0.0)
	var shape := module.new_part(pivot)
	shape.drawn = 0.0
	var dark := Color(0.13, 0.145, 0.17)
	shape.turned(at, PackedVector2Array([Vector2(radius, 0.0), Vector2(radius, 3.0), Vector2(radius * 0.94, 5.5), Vector2(radius * 0.80, 6.5)]), 40, dark, Solid.PLASTIC)
	var grip := radius * 0.78
	shape.turned(at, PackedVector2Array([Vector2(grip, 6.0), Vector2(grip * 0.95, 23.0), Vector2(grip * 0.86, 26.0), Vector2(grip * 0.80, 26.4)]), 40, dark.lightened(0.06), Solid.PLASTIC)
	for i in 20:
		var out := Vector2.from_angle(TAU * i / 20.0)
		var along := out.orthogonal() * grip * 0.055
		var corners := PackedVector3Array()
		for corner: Array in [[1.03, 6.5, 1.0], [1.03, 6.5, -1.0], [0.985, 23.5, -1.0], [0.985, 23.5, 1.0]]:
			var place: Vector2 = at + out * grip * corner[0] + along * corner[2]
			corners.append(Vector3(place.x, place.y, corner[1]))
		shape.face(corners, Vector3(out.x, out.y, 0.05).normalized(), dark.lightened(0.22), Solid.PLASTIC)
	shape.turned(at, PackedVector2Array([Vector2(grip * 0.80, 26.4), Vector2(grip * 0.74, 25.0), Vector2(0.0, 25.6)]), 40, [Color(0.55, 0.60, 0.68), Color(0.36, 0.40, 0.46)])
	_knob = module.add_part(shape, pivot)
	# The line points to the right, like everything that starts at an angle of zero.
	var line := module.new_part(pivot)
	line.drawn = 0.0
	line.block(Rect2(at.x + grip * 0.22, at.y - 1.6, grip * 0.56, 3.2), 25.0, 27.4, Color.WHITE, Solid.GLOSS, 0.8)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = tint
	glow.emission_enabled = true
	glow.emission = tint.lightened(0.2)
	var hand := module.add_part(line, pivot, glow)
	hand.reparent(_knob, false)
	hand.position = Vector3.ZERO
	_turn_knob()


func _turn_knob() -> void:
	if is_instance_valid(_knob):
		_knob.rotation.z = -(FROM + SWEEP * value)


## Everything that does not turn: the marks around the knob and its dark skirt.
func _draw_scale(layer: Layer) -> void:
	var middle := size / 2.0
	var reach := _reach()
	var ink := Ink.new()
	for i in TICKS:
		var long := i % 5 == 0
		_mark(ink, i, Color(Console.ENGRAVED, 0.75 if long else 0.35))
	if not Console.is_solid(self):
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
	var solid := Console.is_solid(self)
	if _cap.is_outdated([size, value, tint, solid]):
		var middle := size / 2.0
		var radius := _reach() * 0.72
		var angle := FROM + SWEEP * value
		var nearest := roundi(value * (TICKS - 1))
		_mark(_cap, nearest, tint)
		if solid:
			_cap.put_on(self)
			return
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
