class_name Encounters
extends Node
## Who turns up near the ship by chance. Only the host needs this. What becomes of the
## encounter is up to those who turn up, see Titan.

## Seconds until a titan turns up after the ship has arrived somewhere, and after the last
## one has been left behind.
const TITAN_SOON := Vector2(20.0, 150.0)
const TITAN_PAUSE := Vector2(150.0, 420.0)
## How fast titans are, in meters per second.
const TITAN_SPEED := Vector2(9.0, 15.0)
## A titan passes the place where the ship is at this distance, measured from the middle of
## its hull. When it turns up, its bow still has this far to go until then.
const TITAN_PASSES_AT := Vector2(620.0, 1050.0)
const TITAN_BOW_AT := Vector2(2700.0, 3600.0)
## It keeps this far away from gates and stations for that many seconds to come.
const TITAN_ROOM := 700.0
const TITAN_FREE_FOR := 3600.0
## A titan is forgotten when it is this far away.
const TITAN_LEFT_BEHIND := 14000.0

var _titan_in := 0.0
var _look_timer := 0.0


## The ship is somewhere else now, and everyone that was around has been left behind.
func start_over() -> void:
	_titan_in = randf_range(TITAN_SOON.x, TITAN_SOON.y)


## Called every physics step.
func simulate(delta: float) -> void:
	if Game.current.mission.phase != Mission.Phase.FLY:
		return
	var titan := _find(Contact.Kind.TITAN)
	if titan == null:
		_titan_in -= delta
		if _titan_in <= 0.0 and not spawn_titan():
			_titan_in = 5.0  # there is no room for one here
	_look_timer -= delta
	if _look_timer <= 0.0:
		_look_timer = 1.0
		if titan and titan.distance_to_ship() > TITAN_LEFT_BEHIND and not _is_wanted(titan):
			_titan_in = randf_range(TITAN_PAUSE.x, TITAN_PAUSE.y)
			Game.current.despawn(titan, false)


func _find(kind: Contact.Kind) -> Contact:
	for contact in Game.current.contacts():
		if contact.kind == kind:
			return contact
	return null


## Whoever the crew is interested in stays a little longer.
func _is_wanted(contact: Contact) -> bool:
	var sensors := Game.current.ship.sensors
	return contact.id == sensors.scan_target or sensors.nav_targets.has(contact.id)


## A titan turns up somewhere in the fog, on a course that leads past the ship. Returns false
## if there are gates or stations in the way.
func spawn_titan() -> bool:
	var game := Game.current
	var here := game.universe.place_of(game.ship.global_position)
	for attempt in 12:
		var way := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
		way.y = randf_range(-0.15, 0.15)
		way = way.normalized()
		var facing := Basis.looking_at(way)
		var aside := facing.y.rotated(way, randf() * TAU) * randf_range(TITAN_PASSES_AT.x, TITAN_PASSES_AT.y)
		var course := way * randf_range(TITAN_SPEED.x, TITAN_SPEED.y)
		# Its place is where its hangar opens, which is below the stern.
		var stern := here.moved(aside - way * (randf_range(TITAN_BOW_AT.x, TITAN_BOW_AT.y) + Titan.LENGTH))
		if game.universe.is_way_clear(stern, course * TITAN_FREE_FOR + way * Titan.LENGTH, TITAN_ROOM):
			var place := stern.moved(-facing.y * Titan.MIDDLE.y)
			game.spawn("titan", Transform3D(facing, game.universe.to_scene(place)), {
				"cell": place.cell, "inside": place.inside, "course": course, "since": game.now(), "look": randi()})
			return true
	return false
