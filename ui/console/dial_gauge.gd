@tool
class_name DialGauge
extends Control
## A round gauge with a needle, its reading underneath and an optional red zone.

@export var label := "Label":
	set(new_label):
		label = new_label
		queue_redraw()
@export var suffix := "%"
@export var value := 50.0
@export var min_value := 0.0
@export var max_value := 100.0
@export var danger_above := 100000.0
@export var danger_below := -100000.0
@export var color := Color(0.36, 0.78, 0.98)
## How many numbers are written round the dial. Zero for none.
@export var numbers := 0

## Replaces the reading, for example with "OUT".
var override_text := ""

const FROM := deg_to_rad(140.0)
const SWEEP := deg_to_rad(260.0)
const LABEL_HEIGHT := 20.0

var _shown := 0.0
var _text := ""
var _tint := Color.WHITE
var _face := Ink.new()
## Drawn once, pointing to the right, and then only turned.
var _needle := Node2D.new()
## The needle of a dial on a solid panel, and what it is painted with.
var _hand: Node3D
var _hand_paint: StandardMaterial3D

@onready var _reading := Layer.add_to(self, _draw_reading)


func _ready() -> void:
	_shown = value
	_needle.draw.connect(_draw_needle)
	add_child(_needle, false, Node.INTERNAL_MODE_FRONT)
	resized.connect(_needle.queue_redraw)


func _process(delta: float) -> void:
	_shown = lerpf(_shown, value, 1.0 - exp(-9.0 * delta))
	_needle.position = _center()
	_needle.rotation = _angle_of(_shown)
	if is_instance_valid(_hand):
		_hand.rotation.z = -_needle.rotation
	var text := override_text if not override_text.is_empty() else "%d%s" % [roundi(value), suffix]
	var tint := Console.reading_color(value, color, danger_above, danger_below)
	if text != _text or tint != _tint:
		_text = text
		_tint = tint
		_reading.queue_redraw()
		_needle.queue_redraw()
		_paint_hand()


func _get_minimum_size() -> Vector2:
	return Vector2(84, 84 + LABEL_HEIGHT)


func _angle_of(reading: float) -> float:
	return FROM + SWEEP * clampf(inverse_lerp(min_value, max_value, reading), 0.0, 1.0)


func _radius() -> float:
	return minf(size.x, size.y - LABEL_HEIGHT) / 2.0 - 2.0


func _center() -> Vector2:
	return Vector2(size.x / 2.0, _radius() + 2.0)


## A dark face behind a dome of glass, with a ring of polished metal around it and a needle that
## throws a shadow.
func build(module: PanelModule) -> void:
	var radius := _radius()
	var at := module.area_of(self).position + _center()
	var chrome := Color(0.62, 0.68, 0.76)
	module.solid.drawn = 0.0
	module.solid.turned(at, PackedVector2Array([Vector2(radius + 2.0, 0), Vector2(radius + 1.4, 5.0), Vector2(radius - 1.5, 9.0), Vector2(radius * 0.93, 9.5), Vector2(radius * 0.90, 7.5), Vector2(radius * 0.885, 1.0)]),
			48, [chrome.darkened(0.45), chrome, chrome.lightened(0.15), chrome.darkened(0.25), Color(0.07, 0.08, 0.10)])
	module.solid.drawn = 1.0
	module.solid.disc(at, radius * 0.89, 1.0, 48, Console.GLASS, Solid.PLASTIC)
	module.shade.round_shadow(at, radius + 1.8, 8.0, 0.25, 0.5)
	module.glass.turned(at, PackedVector2Array([Vector2(radius * 0.90, 7.5), Vector2(radius * 0.62, 10.0), Vector2(radius * 0.32, 11.4), Vector2(0.0, 11.9)]), 36, Color.WHITE)

	var pivot := Vector3(at.x, at.y, 4.0)
	var shape := module.new_part(pivot)
	var side := maxf(1.7, radius * 0.042)
	var tip := at + Vector2(radius * 0.76, 0)
	var back := at - Vector2(radius * 0.18, 0)
	shape.drawn = 0.0
	# Two slopes that meet in a ridge along the middle.
	for way: float in [-1.0, 1.0]:
		shape.face([Vector3(tip.x, tip.y, 4.0), Vector3(back.x, back.y, 5.6), Vector3(back.x, back.y + side * way, 4.0)], Vector3(0, way, 0.8).normalized(), Color.WHITE)
	_hand_paint = StandardMaterial3D.new()
	_hand_paint.roughness = 0.5
	_hand_paint.emission_enabled = true
	_hand_paint.emission_energy_multiplier = 0.75
	_paint_hand()
	_hand = module.add_part(shape, pivot, _hand_paint)
	_hand.rotation.z = -_angle_of(_shown)
	module.solid.drawn = 0.0
	module.solid.turned(at, PackedVector2Array([Vector2(radius * 0.13, 1.0), Vector2(radius * 0.12, 6.6), Vector2(radius * 0.09, 7.4), Vector2(0.0, 7.5)]), 20, Color(0.42, 0.47, 0.54))
	module.solid.drawn = 1.0


func _paint_hand() -> void:
	if _hand_paint:
		_hand_paint.albedo_color = _tint
		_hand_paint.emission = _tint


func _draw() -> void:
	var font := get_theme_default_font()
	var radius := _radius()
	var center := _center()
	var solid := Console.is_solid(self)
	_needle.visible = not solid
	if _face.is_outdated([size, solid]):
		if not solid:
			_face.circle(center + Vector2(0, 2), radius + 1.0, Color(0, 0, 0, 0.45))
			_face.circle(center, radius, Color(0.30, 0.34, 0.40))
			_face.arc(center, radius - 1.0, PI * 1.05, PI * 1.95, 40, Color(0.72, 0.79, 0.88, 0.65), 1.5)
			_face.circle(center, radius * 0.90, Color(0.05, 0.06, 0.08))
			_face.circle(center, radius * 0.87, Console.GLASS)
		if danger_above < max_value:
			_face.arc(center, radius * 0.79, _angle_of(danger_above), FROM + SWEEP, 24, Color(Console.DANGER, 0.85), radius * 0.075)
		if danger_below > min_value:
			_face.arc(center, radius * 0.79, FROM, _angle_of(danger_below), 24, Color(Console.DANGER, 0.85), radius * 0.075)
		for i in 31:
			var major := i % 5 == 0
			var out := Vector2.from_angle(FROM + SWEEP * i / 30.0)
			_face.line(center + out * radius * 0.83, center + out * radius * (0.70 if major else 0.77), Color(0.85, 0.91, 0.97, 0.90 if major else 0.40), 1.5 if major else 1.0)
	_face.put_on(self)
	for i in numbers:
		var share := float(i) / (numbers - 1)
		var at := center + Vector2.from_angle(FROM + SWEEP * share) * radius * 0.56
		draw_string(font, at + Vector2(-16, 4), "%d" % roundi(lerpf(min_value, max_value, share)), HORIZONTAL_ALIGNMENT_CENTER, 32, 12, Console.FAINT)
	draw_string(font, Vector2(0, size.y - 4), label, HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, Console.ENGRAVED)


func _draw_reading(layer: Layer) -> void:
	var radius := _radius()
	layer.draw_string(get_theme_default_font(), _center() + Vector2(-radius, radius * 0.76), _text, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, clampi(int(radius * 0.30), 13, 24), _tint if _tint == Console.DANGER else Console.BRIGHT)


func _draw_needle() -> void:
	var radius := _radius()
	var side := maxf(1.8, radius * 0.045)
	var shape := PackedVector2Array([Vector2(radius * 0.74, 0), Vector2(-radius * 0.16, -side), Vector2(-radius * 0.16, side), Vector2(radius * 0.74, 0)])
	var ink := Ink.new()
	ink.shape(shape.slice(0, 3), _tint)
	ink.path(shape, _tint)
	ink.circle(Vector2.ZERO, radius * 0.115, Color(0.42, 0.47, 0.54))
	ink.circle(Vector2.ZERO, radius * 0.055, Color(0.10, 0.12, 0.15))
	ink.put_on(_needle)
