class_name DockingView
extends Node3D
## What everyone sees while a space station or a titan has the ship: first how it goes in,
## then the whole thing from outside until everybody has pressed Space, then how it comes out
## again. Game shows this instead of the crew's own stations. Whoever presses Enter goes to the space
## bar in the meantime, see ShoreLeave.
##
## Camera positions are measured from the dock: the opening is at the origin and +Z points
## out of it. Where the camera goes around it is up to the dock itself.

## Next to the opening, close enough to see the ship go through the barrier.
const BESIDE := Vector3(66, 24, 92)
## In front of it and below, where the ship comes out and flies past.
const AHEAD := Vector3(-52, -20, 196)
## The camera drifts towards the opening for as long as this. Then it waits there, until the doors have slid
## shut and push forward, and after that it backs away.
const DRIFTS := 3.9
const BACK_AWAY := 6.2

@onready var _camera: Camera3D = $Camera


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
	var dock := contact.body as Dock
	var time := mission.shown_clock
	var ship := dock.to_local(game.ship.shown().origin)
	var at := BESIDE
	var look := ship
	match mission.phase:
		Mission.Phase.DOCKING:
			# Stays beside the opening for a moment, then backs away to start on its way around.
			var share := smoothstep(BACK_AWAY, Dock.DOCK_TIME, time)
			at = (BESIDE + Vector3(0, 0, -4.0) * minf(time, DRIFTS)).lerp(dock.camera_at(time - Dock.DOCK_TIME), share)
			# First it follows the ship, then it looks at the doors.
			look = ship.lerp(Vector3(0, 0, -4), smoothstep(Dock.DOORS_CLOSE, Dock.DOORS_CLOSE + Dock.DOORS_TIME, time))
			look = look.lerp(dock.camera_target(time - Dock.DOCK_TIME), share)
		Mission.Phase.LEAVING:
			at = AHEAD
			look = ship.lerp(Vector3.ZERO, 0.25)
		_:
			at = dock.camera_at(time)
			look = dock.camera_target(time)
	_camera.look_at_from_position(dock.to_global(at), dock.to_global(look))
	%Name.text = contact.display_name
	%Hints.visible = mission.phase == Mission.Phase.DOCKED and time > Mission.SHORTEST_STAY
	%Hints.modulate.a = 0.70 + 0.30 * sin(time * 3.0)
	%Hint.text = "Press Space to undock" if Net.crew.size() == 1 else "Press Space to stay a little longer" if game.shore_leave.am_queued() else "Press Space to queue for undocking"
	%Away.text = game.shore_leave.waiting_for() if mission.phase == Mission.Phase.DOCKED else ""
	if %Away.text.is_empty():
		var away := game.shore_leave.others()
		%Away.text = "" if away.is_empty() else "%s %s in the bar" % [" and ".join(away) if away.size() < 3 else "%d of the crew" % away.size(), "is" if away.size() == 1 else "are"]
	%Job.text = "" if mission.job.is_empty() else "Our job: %s" % mission.job_line()
