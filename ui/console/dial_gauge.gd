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


func _ready() -> void:
	_shown = value


func _process(delta: float) -> void:
	_shown = lerpf(_shown, value, 1.0 - exp(-9.0 * delta))
	queue_redraw()


func _get_minimum_size() -> Vector2:
	return Vector2(84, 84 + LABEL_HEIGHT)


func _angle_of(reading: float) -> float:
	return FROM + SWEEP * clampf(inverse_lerp(min_value, max_value, reading), 0.0, 1.0)


func _draw() -> void:
	var font := get_theme_default_font()
	var radius := minf(size.x, size.y - LABEL_HEIGHT) / 2.0 - 2.0
	var center := Vector2(size.x / 2.0, radius + 2.0)
	var tint := Console.reading_color(value, color, danger_above, danger_below)

	draw_circle(center + Vector2(0, 2), radius + 1.0, Color(0, 0, 0, 0.45), true, -1.0, true)
	draw_circle(center, radius, Color(0.30, 0.34, 0.40), true, -1.0, true)
	draw_arc(center, radius - 1.0, PI * 1.05, PI * 1.95, 40, Color(0.72, 0.79, 0.88, 0.65), 1.5, true)
	draw_circle(center, radius * 0.90, Color(0.05, 0.06, 0.08), true, -1.0, true)
	draw_circle(center, radius * 0.87, Console.GLASS, true, -1.0, true)

	var ring := radius * 0.79
	if danger_above < max_value:
		draw_arc(center, ring, _angle_of(danger_above), FROM + SWEEP, 24, Color(Console.DANGER, 0.85), radius * 0.075, true)
	if danger_below > min_value:
		draw_arc(center, ring, FROM, _angle_of(danger_below), 24, Color(Console.DANGER, 0.85), radius * 0.075, true)
	for i in 31:
		var major := i % 5 == 0
		var out := Vector2.from_angle(FROM + SWEEP * i / 30.0)
		draw_line(center + out * radius * 0.83, center + out * radius * (0.70 if major else 0.77), Color(0.85, 0.91, 0.97, 0.90 if major else 0.40), 1.5 if major else 1.0, true)
	for i in numbers:
		var share := float(i) / (numbers - 1)
		var at := center + Vector2.from_angle(FROM + SWEEP * share) * radius * 0.56
		draw_string(font, at + Vector2(-16, 4), "%d" % roundi(lerpf(min_value, max_value, share)), HORIZONTAL_ALIGNMENT_CENTER, 32, 12, Console.FAINT)

	var text := override_text if not override_text.is_empty() else "%d%s" % [roundi(value), suffix]
	draw_string(font, center + Vector2(-radius, radius * 0.76), text, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, clampi(int(radius * 0.30), 13, 24), tint if tint == Console.DANGER else Console.BRIGHT)

	var point := Vector2.from_angle(_angle_of(_shown))
	var side := point.orthogonal() * maxf(1.8, radius * 0.045)
	var needle := PackedVector2Array([center + point * radius * 0.74, center + side - point * radius * 0.16, center - side - point * radius * 0.16])
	draw_colored_polygon(needle, tint)
	draw_polyline(PackedVector2Array([needle[0], needle[1], needle[2], needle[0]]), tint, 1.0, true)
	draw_circle(center, radius * 0.115, Color(0.42, 0.47, 0.54), true, -1.0, true)
	draw_circle(center, radius * 0.055, Color(0.10, 0.12, 0.15), true, -1.0, true)
	draw_string(font, Vector2(0, size.y - 4), label, HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, Console.ENGRAVED)
