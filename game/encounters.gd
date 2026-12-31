class_name Encounters
extends Node
## Who comes by while the ship is somewhere: titans, the kraken and patrols of other ships. They
## all start so far away that nobody can see or hear them yet. Only the host needs this.
##
## None of them wants anything from the crew. What becomes of it is up to those who meet, see
## Titan, Kraken and Enemy.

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

## And for patrols. The sensors reach 3050 m at best, so they come from farther away than that.
const PATROL_SOON := Vector2(5.0, 40.0)
const PATROL_PAUSE := Vector2(40.0, 120.0)
## There are never more patrols than this around the ship.
const MOST_PATROLS := 2
const PATROL_PASSES_AT := Vector2(350.0, 1100.0)
const PATROL_FROM := 3400.0
const PATROL_ROOM := 200.0
const PATROL_LEFT_BEHIND := 4300.0
## Who flies together, one line for every jump that the ship has made, up to the last one. Small
## crews meet fewer of them.
const PATROLS: Array[Array] = [
	["drone", "drone", "drone"],
	["drone", "drone", "raider"],
	["raider", "raider", "drone", "drone"],
	["gunship", "raider", "drone", "drone"],
]
## The first one flies ahead, and the others beside and behind it, this far apart in meters.
const APART := Vector3(46.0, 9.0, 38.0)

var _titan_in := 0.0
var _kraken_in := 0.0
var _patrol_in := 0.0
var _patrols := 0
var _look_timer := 0.0


## The ship is somewhere else now, and everyone that was around has been left behind.
func start_over() -> void:
	_titan_in = 0.0 if Net.meet.has("titan") else randf_range(TITAN_SOON.x, TITAN_SOON.y)
	_kraken_in = 0.0 if Net.meet.has("kraken") else randf_range(KRAKEN_SOON.x, KRAKEN_SOON.y)
	_patrol_in = 0.0 if Net.meet.has("patrol") else randf_range(PATROL_SOON.x, PATROL_SOON.y)
	if Net.meet.has("storm") and not Game.current.storms.is_inside():
		Game.current.storms.spawn(-IonStorms.RADIUS * 0.5, 0.0)


## Called every physics step.
func simulate(delta: float) -> void:
	_look_timer -= delta
	if _look_timer <= 0.0:
		_look_timer = 1.0
		_forget_who_is_gone()
	if Game.current.mission.phase != Mission.Phase.FLY:
		return
	# As soon as one is there, the pause until the next one is set. But it only goes by while
	# there is none, no matter how the last one went away. If there is no room for one here,
	# there may be some in a moment.
	var titan := _find_scene("titan")
	if titan == null:
		_titan_in -= delta
		if _titan_in <= 0.0:
			_titan_in = randf_range(TITAN_PAUSE.x, TITAN_PAUSE.y) if spawn_titan() else 5.0
	var kraken := _find_scene("kraken")
	if kraken == null:
		_kraken_in -= delta
		if _kraken_in <= 0.0:
			_kraken_in = randf_range(KRAKEN_PAUSE.x, KRAKEN_PAUSE.y) if spawn_kraken() else 5.0
	if not is_hunted() and _count_patrols() < MOST_PATROLS:  # nobody comes close to an angry kraken
		_patrol_in -= delta
		if _patrol_in <= 0.0:
			_patrol_in = randf_range(PATROL_PAUSE.x, PATROL_PAUSE.y) if spawn_patrol() else 5.0


## Whoever is far away by now is not coming back.
func _forget_who_is_gone() -> void:
	for contact in Game.current.contacts():
		var limit := INF
		if contact.body is Enemy:
			limit = PATROL_LEFT_BEHIND
		elif contact.body is Kraken:
			limit = KRAKEN_LEFT_BEHIND
		elif contact.body is Titan and not _is_wanted(contact):
			limit = TITAN_LEFT_BEHIND
		if contact.distance_to_ship() > limit:
			Game.current.despawn(contact, false)


func _count_patrols() -> int:
	var found := {}
	for contact in Game.current.contacts():
		if contact.body is Enemy:
			found[contact.setup.get("patrol")] = true
	return found.size()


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
	var titan := _find_scene("titan")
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


## The kraken turns up somewhere in the fog and swims past the ship. Returns false if there is no
## room for it at all.
func spawn_kraken() -> bool:
	var course := _find_course(Kraken.CALM_SPEED, KRAKEN_FROM, KRAKEN_PASSES_AT, KRAKEN_ROOM)
	if course.is_empty():
		return false
	Game.current.spawn("kraken", Transform3D(Basis.looking_at(-course[1]), course[0]), {"way": course[1]})
	return true


## A few ships come by on their way to somewhere else. Returns false if there is no room for them.
func spawn_patrol() -> bool:
	var game := Game.current
	var types: Array = PATROLS[mini(game.mission.jumps, PATROLS.size() - 1)]
	var count := maxi(1, roundi(types.size() * game.mission.threat()))
	# The slowest one decides how fast they are, and that is 80% of what it can do.
	var pace := INF
	for i in count:
		pace = minf(pace, _speed_of(types[i]) * 0.8)
	var course := _find_course(pace, PATROL_FROM, PATROL_PASSES_AT, PATROL_ROOM, true)
	if course.is_empty():
		return false
	_patrols += 1
	var way: Vector3 = course[1]
	var facing := Basis.looking_at(way)
	for i in count:
		var row := ceilf(i / 2.0)
		var place := Vector3(row if i % 2 else -row, randf_range(-1.0, 1.0), row) * APART
		game.spawn(types[i], Transform3D(facing, course[0] + facing * place), {"way": way * pace, "patrol": _patrols})
	return true


func _speed_of(key: String) -> float:
	var sample: Enemy = Game.current.scene_of(key).instantiate()
	var speed := sample.speed
	sample.free()
	return speed


## Looks for a course for somebody who flies this fast, starts this far away from the ship and passes
## it at a distance between the two numbers. That is roughly in front of the ship, as long as it
## goes on like now and there is nothing in the way. Asteroids only count for those who cannot break
## them. Returns [where to start, which way], or nothing.
func _find_course(speed: float, far: float, passes_at: Vector2, room: float, around_asteroids := false) -> Array:
	var game := Game.current
	var ship := game.ship
	for attempt in 40:
		var way := Vector3(randfn(0.0, 1.0), randfn(0.0, 0.25), randfn(0.0, 1.0)).normalized()
		# Everything from here on is as seen from the ship, which may be moving as well.
		var passing := way * speed - ship.velocity
		if passing.length() < 12.0:
			continue
		passing = passing.normalized()
		var ahead := Vector3(randfn(0.0, 0.5), randfn(0.0, 0.35), randfn(0.0, 0.5))
		if attempt < 12:
			ahead -= ship.global_basis.z
		var aside := (ahead - passing * ahead.dot(passing)).normalized() * randf_range(passes_at.x, passes_at.y)
		var from := ship.global_position + aside - passing * sqrt(far * far - aside.length_squared())
		var start := game.universe.place_of(from)
		if is_way_free(start, way * 6000.0, room) and (not around_asteroids or game.universe.is_way_open(start, way * 6000.0, room)):
			return [from, way]
	return []
