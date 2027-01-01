class_name Encounters
extends Node
## Who lives out here, and who comes by. Only the host needs this.
##
## Titans and krakens belong to the world: the seed says where each of them starts, see
## Universe.giants_in(). As long as the ship is within hearing distance, they are there. When it gets too
## far away they fall asleep, and this remembers where they were and how they were doing. So
## nobody ever disappears just because the crew has looked the other way.
##
## Patrols of other ships are different. They come by from time to time, and nobody ever sees them
## again. They start so far away that nobody can see or hear them yet.
##
## None of them wants anything from the crew. What becomes of it is up to those who meet, see
## Titan, Kraken and Enemy.

## Titans and krakens are awake while they are closer than this, in meters, and fall asleep at the other
## distance. The sensors hear something huge from 12,200 m away at best.
const WAKES_WITHIN := 12800.0
const SLEEPS_BEYOND := 14500.0
## Seconds between two looks at who is around, and how many regions are looked at in each physics step
## then. To find out who lives in one takes a moment.
const LOOK_EVERY := 1.0
const REGIONS_AT_ONCE := 6
## How fast titans are, in meters per second, and for how many seconds their way has to be free from
## where they start. They keep this far away from gates and stations.
const TITAN_SPEED := Vector2(9.0, 15.0)
const TITAN_ROOM := 700.0
const TITAN_FREE_FOR := 1800.0
## How far a kraken wants to keep away from gates and stations.
const KRAKEN_ROOM := 250.0
## For testing, see Net.meet: a titan that passes the ship at this distance and still has so far to go
## until then, and a kraken that comes by at this distance.
const VISITING_TITAN := Vector2(620.0, 1050.0)
const VISITING_TITAN_AT := Vector2(2700.0, 3600.0)
const VISITING_KRAKEN := Vector2(520.0, 800.0)
const VISITING_KRAKEN_AT := 3000.0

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
## crews meet fewer of them. If the job of the ship is about one type, every patrol has at least one of it.
const PATROLS: Array[Array] = [
	["drone", "drone", "drone"],
	["drone", "drone", "raider"],
	["raider", "raider", "drone", "drone"],
	["gunship", "raider", "drone", "drone"],
]
## The first one flies ahead, and the others beside and behind it, this far apart in meters.
const APART := Vector3(46.0, 9.0, 38.0)

var _patrol_in := 0.0
var _patrols := 0
var _look_timer := 0.0
## The regions around the ship that still have to be looked at this time.
var _to_look: Array[Vector3i] = []
## Titans and krakens that are here right now: their key -> the id of their contact.
var _awake := {}
## All that have been here before: their key -> where they are and how they are doing. See
## _put_to_sleep(). It is empty for those that are dead.
var _known := {}
## How the drone nests are doing that the crew has been close to: their key -> how many drones are
## missing, and how damaged they are. See DroneNest.
var nests := {}


## The ship is somewhere else now. Before that, everyone that was around has been left behind.
func start_over() -> void:
	_patrol_in = 0.0 if Net.meet.has("patrol") else randf_range(PATROL_SOON.x, PATROL_SOON.y)
	if Net.meet.has("storm") and not Game.current.storms.is_inside():
		Game.current.storms.spawn(-IonStorms.RADIUS * 0.5, 0.0)
	if Net.meet.has("titan"):
		spawn_titan()
	if Net.meet.has("kraken"):
		spawn_kraken()
	_look_for_giants()
	while not _to_look.is_empty():
		_look_into(_to_look.pop_back())
	_look_timer = LOOK_EVERY


## The ship is about to be somewhere else, and does not take anybody along.
func leave_behind() -> void:
	for key: String in _awake.keys():
		_put_to_sleep(key)


## Called every physics step.
func simulate(delta: float) -> void:
	_look_timer -= delta
	if _look_timer <= 0.0:
		_look_timer = LOOK_EVERY
		_forget_patrols()
		_look_for_giants()
	for i in mini(REGIONS_AT_ONCE, _to_look.size()):
		_look_into(_to_look.pop_back())
	if Game.current.mission.phase != Mission.Phase.FLY:
		return
	# As soon as one is there, the pause until the next one is set. But it only goes by while there are
	# not too many. If there is no room for one here, there may be some in a moment.
	if not is_hunted() and _count_patrols() < MOST_PATROLS:  # nobody comes close to an angry kraken
		_patrol_in -= delta
		if _patrol_in <= 0.0:
			_patrol_in = randf_range(PATROL_PAUSE.x, PATROL_PAUSE.y) if spawn_patrol() else 5.0


## Patrols that are far away by now are not coming back. The drones of a nest are up to that nest, as
## long as it is there.
func _forget_patrols() -> void:
	for contact in Game.current.contacts():
		if contact.body is Enemy and contact.distance_to_ship() > PATROL_LEFT_BEHIND and Game.current.contact(contact.setup.get("nest", 0)) == null:
			Game.current.despawn(contact, false)


# ------------------------------------------------------- titans and krakens

## Puts those to sleep that are too far away, wakes the ones that are close again, and starts to look
## around for others.
func _look_for_giants() -> void:
	var game := Game.current
	for key: String in _awake.keys():
		var contact := game.contact(_awake[key])
		if contact == null:
			_awake.erase(key)
			_known[key] = {}  # somebody has killed it
		elif contact.distance_to_ship() > SLEEPS_BEYOND:
			_put_to_sleep(key)
	var here := game.universe.place_of(game.ship.global_position)
	for key: String in _known:
		if not _awake.has(key) and not _known[key].is_empty():
			_wake_if_close(key, here)
	if _to_look.is_empty():
		var reach := Vector3.ONE * (WAKES_WITHIN + Universe.KRAKEN_LIVES_AT.y)
		var low := (Vector3(here.moved(-reach).cell) / Universe.REGION).floor()
		var high := (Vector3(here.moved(reach).cell) / Universe.REGION).floor()
		for x in range(int(low.x), int(high.x) + 1):
			for y in range(int(low.y), int(high.y) + 1):
				for z in range(int(low.z), int(high.z) + 1):
					_to_look.append(Vector3i(x, y, z))


## Creates the ones that start in a region, if the ship is close to that place for the first time.
func _look_into(region: Vector3i) -> void:
	var game := Game.current
	var here := game.universe.place_of(game.ship.global_position)
	for giant: Universe.Site in game.universe.giants_in(region):
		if not _known.has(giant.key) and here.to(giant.place).length() < WAKES_WITHIN:
			_create(giant.key, giant.scene, giant.place, giant.facing, giant.extra)


func _create(key: String, scene: String, place: Place, facing: Basis, extra: Dictionary) -> Contact:
	var game := Game.current
	extra = extra.duplicate()
	if scene == "titan":
		extra.merge({"cell": place.cell, "inside": place.inside, "since": game.now()}, true)
	var contact := game.spawn(scene, Transform3D(facing, game.universe.to_scene(place)), extra)
	_known[key] = {"scene": scene, "extra": extra, "scanned": false}
	_awake[key] = contact.id
	return contact


## Remembers everything about one of them, and takes it out of the scene.
func _put_to_sleep(key: String) -> void:
	var game := Game.current
	var contact := game.contact(_awake[key])
	_awake.erase(key)
	if contact == null or (contact.body is Kraken and (contact.body as Kraken).mood == Kraken.Mood.DYING):
		_known[key] = {}
		return
	var known: Dictionary = _known[key]
	known.scanned = game.ship.sensors.is_identified(contact)
	known.place = game.universe.place_of(contact.position)
	known.facing = contact.body.global_basis
	known.time = game.now()
	if contact.body is Kraken:
		known.extra.health = (contact.body as Kraken).health
	else:  # a titan may have stopped in front of something
		known.extra.course = contact.setup.course
	game.despawn(contact, false)


## Where one of them has got to in the meantime. If that is close to the ship, it is back.
func _wake_if_close(key: String, here: Place) -> void:
	var game := Game.current
	var known: Dictionary = _known[key]
	var seconds: float = game.now() - known.time
	var place: Place = known.place
	var facing: Basis = known.facing
	if known.scene == "titan":
		place = place.after(known.extra.course, seconds)
		# If there is something in its way it waits until that is behind it.
		if here.to(place).length() < WAKES_WITHIN and not game.universe.is_way_clear(place, -facing.z * Titan.LENGTH + known.extra.course * 60.0, TITAN_ROOM * 0.6):
			return
	else:
		var found := Kraken.after_a_while(place, known.extra.home, seconds)
		place = found[0]
		facing = found[1]
	if here.to(place).length() < WAKES_WITHIN:
		var was_scanned: bool = known.scanned
		if known.extra.has("health"):
			known.extra.health += seconds * Kraken.HEALS
		var contact := _create(key, known.scene, place, facing, known.extra)
		if was_scanned:
			game.ship.sensors.recognize(contact)


func _count_patrols() -> int:
	var found := {}
	for contact in Game.current.contacts():
		if contact.body is Enemy:
			found[contact.setup.get("patrol")] = true
	return found.size()


## Whether a kraken is after the ship.
func is_hunted() -> bool:
	return Game.current.hostiles().any(func(c: Contact) -> bool: return c.body is Kraken)


## Whether something that is this wide can fly from a place all along `way` without getting
## close to a gate, a station or a titan.
func is_way_free(from: Place, way: Vector3, radius: float) -> bool:
	var start := Game.current.universe.to_scene(from)
	for contact in Game.current.contacts():
		if contact.body is Titan and contact.gap_to_ship() < 8000.0:
			for i in 13:
				if not (contact.body as Titan).is_clear_of(start + way * i / 12.0, radius + 250.0):
					return false
	return Game.current.universe.is_way_clear(from, way, radius)


# ------------------------------------------------------------------- visitors

## For testing: a titan turns up somewhere in the fog, on a course that leads past the ship. Returns
## false if there are gates or stations in the way.
func spawn_titan() -> bool:
	var game := Game.current
	var here := game.universe.place_of(game.ship.global_position)
	for attempt in 12:
		var way := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
		way.y = randf_range(-0.15, 0.15)
		way = way.normalized()
		var facing := Basis.looking_at(way)
		var aside := facing.y.rotated(way, randf() * TAU) * randf_range(VISITING_TITAN.x, VISITING_TITAN.y)
		var course := way * randf_range(TITAN_SPEED.x, TITAN_SPEED.y)
		# Its place is where its hangar opens, which is below the stern.
		var stern := here.moved(aside - way * (randf_range(VISITING_TITAN_AT.x, VISITING_TITAN_AT.y) + Titan.LENGTH))
		if game.universe.is_way_clear(stern, course * TITAN_FREE_FOR + way * Titan.LENGTH, TITAN_ROOM):
			_create("titan %d" % randi(), "titan", stern.moved(-facing.y * Titan.MIDDLE.y), facing, {"course": course, "look": randi()})
			return true
	return false


## The same for a kraken. It lives close to the ship, on a circle that leads past it. Returns false if
## there is no room for it at all.
func spawn_kraken() -> bool:
	var course := _find_course(Kraken.CALM_SPEED, VISITING_KRAKEN_AT, VISITING_KRAKEN, KRAKEN_ROOM)
	if course.is_empty():
		return false
	var way: Vector3 = course[1]
	var universe := Game.current.universe
	# So large that it is almost a straight line.
	var aside := way.cross(Vector3.UP if absf(way.y) < 0.8 else Vector3.RIGHT).normalized() * 6000.0
	var home := universe.place_of(course[0] + aside)
	_create("kraken %d" % randi(), "kraken", universe.place_of(course[0]), Basis.looking_at(-way), {"home": [home.cell, home.inside, way.cross(aside)]})
	return true


## A few ships come by on their way to somewhere else. Returns false if there is no room for them.
func spawn_patrol() -> bool:
	var game := Game.current
	var types: Array = PATROLS[mini(game.mission.jumps, PATROLS.size() - 1)].duplicate()
	var count := maxi(1, roundi(types.size() * game.mission.threat()))
	var wanted := game.mission.wanted()
	if wanted and not types.slice(0, count).has(wanted):
		types[0] = wanted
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
		game.spawn(types[i], Transform3D(facing, course[0] + facing * place), {"way": way * pace, "patrol": "patrol %d" % _patrols})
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
