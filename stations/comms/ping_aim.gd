class_name PingAim
extends RefCounted
## Points at a place in space on one of the maps of Comms with the right mouse button. The button goes
## down on the plane that the map has in its middle. To set a place above or below that, move the mouse up
## or down before letting go: the place follows it on a line that goes straight up.

## How far the mouse may move before that counts, in pixels.
const SLACK := 5.0

var is_active := false
## Where the button went down on the screen, where that is on the plane of the map, and how high above it the
## place is now. The last two are in the units of the map.
var pressed_at := Vector2.ZERO
var foot := Vector3.ZERO
var height := 0.0

var _plane := 0.0
var _has_moved := false


## The place that it points at.
func point() -> Vector3:
	return foot + Vector3.UP * height


## Returns true when the button has been let go. That is the moment to ping. `plane` is how high the
## plane is above the middle of the map.
func handle(event: InputEvent, map: SpaceMap, plane := 0.0) -> bool:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		var was_active := is_active
		is_active = event.pressed
		if event.pressed:
			pressed_at = event.position
			_plane = plane
			_has_moved = false
			var at := map.plane_point(pressed_at, plane)
			# Seen from the side, there is only a line of that plane. So it can be above or below it at once.
			foot = Vector3(at.x, plane, at.z)
			height = at.y - plane if absf(at.y - plane) > 0.0001 else 0.0
		return was_active and not event.pressed
	if event is InputEventMouseMotion and is_active:
		_has_moved = _has_moved or absf(pressed_at.y - event.position.y) > SLACK
		if _has_moved:
			height = map.height_above(foot, event.position)
	return false


## Shows the place on the map while the button is held, and what is written next to it. `plane` is the
## same as in handle().
func draw_on(canvas: Control, map: SpaceMap, plane: float, text: String) -> void:
	var tip := map.spot_of(point())
	map.draw_stalk(canvas, point(), plane, TargetMarkers.PING, 0.035)
	draw_mark(canvas, tip, 0, 1.0)
	canvas.draw_string(map.get_theme_default_font(), tip + Vector2(14, 5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)


## A ping as it looks on every display: a dot with two arcs above and below it, and its number.
static func draw_mark(canvas: Control, at: Vector2, number: int, strength := 1.0) -> void:
	var tint := Color(TargetMarkers.PING, strength)
	Console.dot(canvas, at, 3.0, tint)
	for reach: float in [6.5, 10.5]:
		for side: float in [-1.0, 1.0]:
			canvas.draw_arc(at, reach, side * PI / 2.0 - 0.75, side * PI / 2.0 + 0.75, 10, tint, 1.5, true)
	if number > 0:
		canvas.draw_string(canvas.get_theme_default_font(), at + Vector2(9, 4), str(number), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, tint.lightened(0.3))
