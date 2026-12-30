class_name DockingView
extends Node3D
## What everyone sees while a space station has the ship: first how it goes in, then
## the station from outside until somebody presses a key, then how it comes out again.
## Game shows this instead of the crew's own stations.
##
## Camera positions are measured from the station: the opening is at the origin and +Z
## points out of it.

## Next to the opening, close enough to see the ship go through the barrier.
const BESIDE := Vector3(66, 24, 92)
## In front of it and below, where the ship comes out and flies past.
const AHEAD := Vector3(-52, -20, 196)
## The middle of the station, and the circle around it that the camera follows.
const MIDDLE := Vector3(0, 12, -205)
const CIRCLE := 455.0
const HEIGHT := 125.0
const START_ANGLE := 0.72
const TURN_SPEED := 0.045
## When the camera starts to back away from the opening.
const BACK_AWAY := 3.9

@onready var _camera: Camera3D = $Camera
@onready var _hint: Label = %Hint


func _ready() -> void:
	_camera.make_current()
	Game.current.universe.sun.sharp_until = INF  # everything here is equally far away
	_process(0.0)


func _process(_delta: float) -> void:
	var game := Game.current
	var mission := game.mission
	var contact := game.contact(mission.dock_id)
	if contact == null:
		return
	var station := contact.body
	var time := mission.shown_clock
	var ship := station.to_local(game.ship.shown().origin)
	var at := BESIDE
	var look := ship
	match mission.phase:
		Mission.Phase.DOCKING:
			# Stays beside the opening for a moment, then backs away onto the circle.
			var share := smoothstep(BACK_AWAY, SpaceStation.DOCK_TIME, time)
			at = (BESIDE + Vector3(0, 0, -4.0) * minf(time, BACK_AWAY)).lerp(_on_circle(time - SpaceStation.DOCK_TIME), share)
			look = ship.lerp(MIDDLE, share)
		Mission.Phase.LEAVING:
			at = AHEAD
			look = ship.lerp(Vector3.ZERO, 0.25)
		_:
			at = _on_circle(time)
			look = MIDDLE
	_camera.look_at_from_position(station.to_global(at), station.to_global(look))
	%Name.text = contact.display_name
	_hint.visible = mission.phase == Mission.Phase.DOCKED and time > Mission.SHORTEST_STAY
	_hint.modulate.a = 0.70 + 0.30 * sin(time * 3.0)


func _on_circle(time: float) -> Vector3:
	var angle := START_ANGLE + time * TURN_SPEED
	return MIDDLE + Vector3(sin(angle) * CIRCLE, HEIGHT, cos(angle) * CIRCLE)
