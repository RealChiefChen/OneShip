class_name Encounters
extends Node
## Who turns up near the ship by chance. Only the host needs this. What becomes of the
## encounter is up to those who turn up, see Titan and Kraken.

## Seconds until a titan turns up after the ship has arrived somewhere, and after the last
## one is gone.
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

## The same for the kraken. It comes from this far away, just out of sight.
const KRAKEN_SOON := Vector2(80.0, 300.0)
const KRAKEN_PAUSE := Vector2(240.0, 600.0)
const KRAKEN_PASSES_AT := Vector2(520.0, 800.0)
const KRAKEN_FROM := 3000.0
const KRAKEN_ROOM := 250.0
const KRAKEN_LEFT_BEHIND := 3650.0

var _titan_in := 0.0
var _kraken_in := 0.0
var _look_timer := 0.0


## The ship is somewhere else now, and everyone that was around has been left behind.
func start_over() -> void:
	_titan_in = 0.0 if Net.meet.has("titan") else randf_range(TITAN_SOON.x, TITAN_SOON.y)
	_kraken_in = 0.0 if Net.meet.has("kraken") else randf_range(KRAKEN_SOON.x, KRAKEN_SOON.y)
	if Net.meet.has("storm") and not Game.current.storms.is_inside():
		Game.current.storms.spawn(-IonStorms.RADIUS * 0.5, 0.0)


## Called every physics step.
func simulate(delta: float) -> void:
	if Game.current.mission.phase != Mission.Phase.FLY:
		return
	# As soon as one is there, the pause until the next one is set. But it only goes by while
	# there is none, no matter how the last one went away. If there is no room for one here,
	# there may be some in a moment.
	var titan := _find(Contact.Kind.TITAN)
	if titan == null:
		_titan_in -= delta
		if _titan_in <= 0.0:
			_titan_in = randf_range(TITAN_PAUSE.x, TITAN_PAUSE.y) if spawn_titan() else 5.0
	var kraken := _find_scene("kraken")
	if kraken == null:
		_kraken_in -= delta
		if _kraken_in <= 0.0:
			_kraken_in = randf_range(KRAKEN_PAUSE.x, KRAKEN_PAUSE.y) if spawn_kraken() else 5.0
	_look_timer -= delta
	if _look_timer <= 0.0:
		_look_timer = 1.0
		if kraken and kraken.distance_to_ship() > KRAKEN_LEFT_BEHIND:
			Game.current.despawn(kraken, false)
		if titan and titan.distance_to_ship() > TITAN_LEFT_BEHIND and not _is_wanted(titan):
			Game.current.despawn(titan, false)


func _find(kind: Contact.Kind) -> Contact:
	for contact in Game.current.contacts():
		if contact.kind == kind:
			return contact
	return null


func _find_scene(key: String) -> Contact:
	for contact in Game.current.contacts():
		if contact.scene_key == key:
			return contact
	return null


## Whether the kraken is after the ship.
func is_hunted() -> bool:
	var kraken := _find_scene("kraken")
	return kraken != null and kraken.kind == Contact.Kind.HOSTILE


## Whether something that is this wide can fly from a place all along `way` without getting
## close to a gate, a station or a titan.
func is_way_free(from: Place, way: Vector3, radius: float) -> bool:
	var titan := _find(Contact.Kind.TITAN)
	if titan:
		var start := Game.current.universe.to_scene(from)
		for i in 13:
			if not (titan.body as Titan).is_clear_of(start + way * i / 12.0, radius + 250.0):
				return false
	return Game.current.universe.is_way_clear(from, way, radius)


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


## The kraken turns up somewhere in the fog and swims past the ship. That is roughly in front of
## it, as long as the ship goes on like now and there is nothing in the way. Returns false if
## there is no room for it at all.
func spawn_kraken() -> bool:
	var game := Game.current
	var ship := game.ship
	for attempt in 40:
		var way := Vector3(randfn(0.0, 1.0), randfn(0.0, 0.25), randfn(0.0, 1.0)).normalized()
		# Everything from here on is as seen from the ship, which may be moving as well.
		var passing := way * Kraken.CALM_SPEED - ship.velocity
		if passing.length() < 12.0:
			continue
		passing = passing.normalized()
		var ahead := Vector3(randfn(0.0, 0.5), randfn(0.0, 0.35), randfn(0.0, 0.5))
		if attempt < 12:
			ahead -= ship.global_basis.z
		var aside := (ahead - passing * ahead.dot(passing)).normalized() * randf_range(KRAKEN_PASSES_AT.x, KRAKEN_PASSES_AT.y)
		var from := ship.global_position + aside - passing * sqrt(KRAKEN_FROM * KRAKEN_FROM - aside.length_squared())
		if is_way_free(game.universe.place_of(from), way * 6000.0, KRAKEN_ROOM):
			game.spawn("kraken", Transform3D(Basis.looking_at(-way), from), {"way": way})
			return true
	return false
