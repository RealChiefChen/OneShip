@tool
class_name PipBar
extends Control
## A row (or column) of cells showing how many power pips a role has.

@export var count := 8:
	set(new_count):
		count = new_count
		queue_redraw()
@export var filled := 4:
	set(new_filled):
		if new_filled != filled:
			filled = new_filled
			queue_redraw()
@export var color := Color(0.36, 0.78, 0.98):
	set(new_color):
		if new_color != color:
			color = new_color
			queue_redraw()
@export var vertical := false
@export var gap := 2.0
## Cells from this one on are the ones that strain the breaker.
@export var overload_from := 6
## Writes on every cell how many percent a role gets with that much power.
@export var show_scale := false

## Filled cells that are not really powered, because of a brownout.
var starved := 0.0:
	set(new_starved):
		new_starved = snappedf(new_starved, 0.02)
		if new_starved != starved:
			starved = new_starved
			queue_redraw()
var tripped := false:
	set(new_tripped):
		if new_tripped != tripped:
			tripped = new_tripped
			queue_redraw()

var _ink := Ink.new()


## Every cell is a block of glass with a lamp inside.
func build(module: PanelModule) -> void:
	if vertical:
		module.add_cells(_places(module.area_of(self).position), -9.0, 1.5)


func _places(corner: Vector2) -> Array[Rect2]:
	var places: Array[Rect2] = []
	for i in count:
		var place := _cell(i)
		places.append(Rect2(corner + place.position, place.size))
	return places


## The same for one that lies on the cap of a button. See StationTab.
func add_to(shape: Solid, corner: Vector2, low: float, high: float) -> void:
	shape.cells(_places(corner), low, high, Color(0.03, 0.035, 0.045), Solid.GLOSS, 0.6)


func _draw() -> void:
	if _ink.is_outdated([size, count, gap, vertical, overload_from, filled, color, starved, tripped]):
		for i in count:
			var tint := _tint_of(i)
			if i >= filled:
				tint.a = 0.13
			elif tripped:
				tint = Color(0.55, 0.60, 0.66, 0.35)
			else:
				tint.a = lerpf(0.28, 1.0, clampf(filled - starved - i, 0.0, 1.0))
			_ink.rect(_cell(i), tint)
	_ink.put_on(self)
	if show_scale:
		var font := get_theme_default_font()
		for i in count:
			var rect := _cell(i)
			var ink := Color(0.02, 0.03, 0.05, 0.85) if i < filled and not tripped else Color(_tint_of(i).lightened(0.35), 0.55)
			var percent := roundi(PowerGrid.share_of(i + 1) * 100.0)
			draw_string(font, Vector2(rect.position.x, rect.get_center().y + 4.0), str(percent), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 11, ink)


func _tint_of(i: int) -> Color:
	return Color(1.0, 0.45, 0.25) if i >= overload_from else color


func _cell(i: int) -> Rect2:
	var length := ((size.y if vertical else size.x) - gap * (count - 1)) / count
	var at := i * (length + gap)
	return Rect2(0, size.y - at - length, size.x, length) if vertical else Rect2(at, 0, length, size.y)
