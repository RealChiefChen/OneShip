class_name PingAim
extends RefCounted
## Points at a place on one of the displays of Comms with the right mouse button. Every display is
## flat, so the height comes from moving the mouse up or down before the button is let go.

## How far the mouse may move before that counts, in pixels.
const SLACK := 5.0

var is_active := false
## Where the button went down, and how far the mouse has moved up since then, in pixels.
var foot := Vector2.ZERO
var rise := 0.0


## Returns true when the button has been let go. That is the moment to ping.
func handle(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		var was_active := is_active
		is_active = event.pressed
		if event.pressed:
			foot = event.position
			rise = 0.0
		return was_active and not event.pressed
	if event is InputEventMouseMotion and is_active:
		var up: float = foot.y - event.position.y
		rise = signf(up) * maxf(absf(up) - SLACK, 0.0)
	return false


## Shows the place on the display while the button is held: a stalk from the ground up to it, and
## what is written next to it.
func draw_on(canvas: Control, text: String) -> void:
	var tip := foot - Vector2(0, rise)
	canvas.draw_line(foot, tip, Color(TargetMarkers.PING, 0.8), 1.5, true)
	Console.ring(canvas, foot, 5.0, Color(TargetMarkers.PING, 0.8))
	draw_mark(canvas, tip, 0, 1.0)
	canvas.draw_string(canvas.get_theme_default_font(), tip + Vector2(14, 5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)


## A ping as it looks on every display: a dot with two arcs above and below it, and its number.
static func draw_mark(canvas: Control, at: Vector2, number: int, strength := 1.0) -> void:
	var tint := Color(TargetMarkers.PING, strength)
	Console.dot(canvas, at, 3.0, tint)
	for reach: float in [6.5, 10.5]:
		for side: float in [-1.0, 1.0]:
			canvas.draw_arc(at, reach, side * PI / 2.0 - 0.75, side * PI / 2.0 + 0.75, 10, tint, 1.5, true)
	if number > 0:
		canvas.draw_string(canvas.get_theme_default_font(), at + Vector2(9, 4), str(number), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, tint.lightened(0.3))
