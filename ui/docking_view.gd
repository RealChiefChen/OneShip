class_name DockingView
extends Node3D
## What everyone sees while a space station or a titan has the ship: first how it goes in,
## then the whole thing from outside until everybody has pressed Space, then how it comes out
## again. Game shows this instead of the crew's own stations. Whoever presses Enter goes to the space
## bar in the meantime, see ShoreLeave.
##
## Where the camera goes around the dock is up to the dock itself. These positions here are measured
## from the docking bay that has the ship: the opening is at the origin and +Z points out of it.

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
	_camera.far = Universe.SIGHT + 50.0
	Game.current.universe.sun.sharp_until = INF  # everything here is equally far away
	_process(0.0)


func _process(_delta: float) -> void:
	var game := Game.current
	var mission := game.mission
	var bay := mission.docking_bay()
	if bay == null:
		return
	# Everything from here on is as seen from the dock.
	var dock := bay.dock
	var time := mission.shown_clock
	var ship := dock.to_local(game.ship.shown().origin)
	var at: Vector3
	var look: Vector3
	match mission.phase:
		Mission.Phase.DOCKING:
			# Stays beside the opening for a moment, then backs away to start on its way around.
			var share := smoothstep(BACK_AWAY, Bay.DOCK_TIME, time)
			at = (bay.transform * (BESIDE + Vector3(0, 0, -4.0) * minf(time, DRIFTS))).lerp(dock.camera_at(bay, time - Bay.DOCK_TIME), share)
			# First it follows the ship, then it looks at the doors.
			look = ship.lerp(bay.transform * Vector3(0, 0, -4), smoothstep(Bay.DOORS_CLOSE, Bay.DOORS_CLOSE + Bay.DOORS_TIME, time))
			look = look.lerp(dock.camera_target(bay, time - Bay.DOCK_TIME), share)
		Mission.Phase.LEAVING:
			at = bay.transform * AHEAD
			look = ship.lerp(bay.position, 0.25)
		_:
			at = dock.camera_at(bay, time)
			look = dock.camera_target(bay, time)
	_camera.look_at_from_position(dock.to_global(at), dock.to_global(look))
	%Name.text = dock.contact.display_name
	%Hints.visible = mission.phase == Mission.Phase.DOCKED and time > Mission.SHORTEST_STAY
	%Hints.modulate.a = 0.70 + 0.30 * sin(time * 3.0)
	%Hint.text = "Press Space to undock" if Net.crew.size() == 1 else "Press Space to stay a little longer" if game.shore_leave.am_queued() else "Press Space to queue for undocking"
	%Switch.text = game.hud.switch_hint()
	%Switch.visible = not %Switch.text.is_empty()
	%Away.text = game.shore_leave.waiting_for() if mission.phase == Mission.Phase.DOCKED else ""
	if %Away.text.is_empty():
		var away := game.shore_leave.others()
		%Away.text = "" if away.is_empty() else "%s %s in the bar" % [" and ".join(away) if away.size() < 3 else "%d of the crew" % away.size(), "is" if away.size() == 1 else "are"]
	%Job.text = "" if mission.job.is_empty() else "Our job: %s" % mission.job_line()
