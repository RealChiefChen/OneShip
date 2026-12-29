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
		if not is_equal_approx(new_starved, starved):
			starved = new_starved
			queue_redraw()
var tripped := false:
	set(new_tripped):
		if new_tripped != tripped:
			tripped = new_tripped
			queue_redraw()


func _draw() -> void:
	var length := (size.y if vertical else size.x) - gap * (count - 1)
	var cell := length / count
	for i in count:
		var at := i * (cell + gap)
		var rect := Rect2(0, size.y - at - cell, size.x, cell) if vertical else Rect2(at, 0, cell, size.y)
		var tint := Color(1.0, 0.45, 0.25) if i >= overload_from else color
		if i >= filled:
			draw_rect(rect, Color(tint, 0.13))
		elif tripped:
			draw_rect(rect, Color(0.55, 0.60, 0.66, 0.35))
		else:
			var powered := clampf(filled - starved - i, 0.0, 1.0)
			draw_rect(rect, Color(tint, lerpf(0.28, 1.0, powered)))
		if show_scale:
			var ink := Color(0.02, 0.03, 0.05, 0.85) if i < filled and not tripped else Color(tint.lightened(0.35), 0.55)
			var percent := roundi(PowerGrid.share_of(i + 1) * 100.0)
			draw_string(get_theme_default_font(), Vector2(rect.position.x, rect.get_center().y + 4.0), str(percent), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 11, ink)
