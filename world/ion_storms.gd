class_name IonStorms
extends SyncedNode
## Ion storms. Each of them is a cloud that is 100 km wide and drifts through space. Its surface is full of bumps, and
## waves roll over them. Whoever is inside cannot see farther than 300 m, and scans take twice as long.
##
## The fog and the map follow every wave. Whatever the crew can read goes by the calm surface below them, because nobody
## wants to hear twice in ten seconds that the ship is in the storm.
##
## Once in a while, one comes up somewhere around the ship and drifts past it, or right over it. A few minutes later
## it is gone. The space around a storm is ionized as well, and twice as much with every 5 km that it gets closer. So
## Comms can see one coming, see stations/comms/ion_map.gd.
##
## The host decides when and where a storm comes up. All that the others have to know is where that was, how it drifts
## and what makes its shape, because the rest follows from the clock and from where the ship is. What a storm looks
## like from inside is up to Universe, which takes care of the fog, and to StormParticles.

## How far it is from the middle of a storm to its edge, in kilometers. That is the average: with all the bumps and
## waves it is never farther than HIGHEST times as much, and never closer than LOWEST times.
const RADIUS := 100.0
const HIGHEST := 1.31
const LOWEST := 0.72
## The waves on the surface are not higher than this, as a share of RADIUS. What they do to the space around a storm
## is half as much with every so many kilometers.
const WAVES := 0.066
const CALMS_EVERY := 4.0
## How fast storms drift, in kilometers per second.
const SPEED := Vector2(0.3, 0.6)
## When a storm comes up, its edge is about this many kilometers away from the ship.
const COMES_UP_AT := Vector2(30.0, 60.0)
## Its middle passes the ship at up to this distance in kilometers. If that is less than the radius, the ship gets
## into the storm.
const PASSES_AT := 70.0
## It is forgotten when it drifts away and its edge is about this many kilometers behind. Farther away than GONE it
## always is, because then the ship has jumped.
const LEFT_BEHIND := 80.0
const GONE := 400.0
## Space is ionized twice as much for every so many kilometers that the edge of a storm is closer.
const DOUBLES_EVERY := 5.0
## How far the Pilot can see inside, as a share of what is normal: 300 m instead of 2 km.
const VISIBILITY := 0.15
## Every scan takes this many times as long inside.
const SCAN_SLOWDOWN := 2.0
## Seconds until the first storm comes up, and from one to the next.
const FIRST := Vector2(300.0, 900.0)
const PAUSE := Vector2(900.0, 1800.0)
const MOST := 2
## The fog gets thicker from the edge of a storm up to this many kilometers inside, and it takes at least so many
## seconds until it has closed in on the ship, or lifted again.
const WALL := 1.2
const CLOSE_IN := 6.0
## The crew hears that a storm is over when it is this many kilometers away, because then no wave can reach the ship.
const IS_OVER_AT := 3.5
const TINT := Color(0.74, 0.68, 1.0)

## Where the middle of every storm was when it came up: which cubic kilometer that is, three
## numbers for each.
var middles := PackedInt32Array()
## How every storm drifts: three numbers in kilometers per second, and since when.
var drifts := PackedFloat32Array()
## What makes the shape of every storm.
var looks := PackedVector3Array()

## How much of a storm the crew sees, 0 to 1.
var thickness := 0.0

## Host only: when the next one comes up.
var _next := randf_range(FIRST.x, FIRST.y)
var _was_inside := false
## What seconds_to_border() has found, and when that was. It takes a moment, so it is not worked out in every frame.
var _border := INF
var _border_at := -INF


func synced() -> Array[StringName]:
	return [&"middles", &"drifts", &"looks"]


# ------------------------------------------------------------------ the surface

## How far the surface of a storm is away from its middle in a direction, as a share of RADIUS, if there were no waves.
## storm_shape.gdshaderinc is the same for the maps, and explains it.
static func bumps(way: Vector3, look: Vector3) -> float:
	var p := way * 3.3 + look
	p += 0.8 * Vector3(sin(p.y * 1.3 + look.z), sin(p.z * 1.3 + look.x), sin(p.x * 1.3 + look.y))
	var q := way * 7.8 + Vector3(look.y, look.z, look.x) + p * 0.4
	var large := sin(p.x) * cos(p.y) + sin(p.y) * cos(p.z) + sin(p.z) * cos(p.x)
	var small := sin(q.x) * cos(q.y) + sin(q.y) * cos(q.z) + sin(q.z) * cos(q.x)
	return 1.0 + 0.095 * large + 0.062 * small


## How much higher the waves make it there, at a time of the mission.
static func waves(way: Vector3, look: Vector3, time: float) -> float:
	var course := (Vector3(sin(look.z * 3.0), sin(look.x * 3.0), sin(look.y * 3.0)) + Vector3(0.011, 0.023, 0.017)).normalized()
	var bend := 0.9 * sin(way.dot(Vector3(3.1, -4.3, 2.7)) + look.y)
	return (0.042 * _crest(way.dot(course) * 19.0 + bend - time * 0.70)
			+ 0.014 * _crest(way.dot(Vector3(course.y, course.z, course.x)) * 15.0 - bend - time * 0.52)
			+ 0.010 * _crest(way.dot(Vector3(course.z, course.x, course.y)) * 24.0 - time * 0.88))


static func _crest(phase: float) -> float:
	return (exp(sin(phase)) - 1.2661) / 1.4522


## How many kilometers it is from a point to the edge of a storm, if this is the way from its middle to that point.
## Below zero the point is inside.
static func calm_gap(from_middle: Vector3, look: Vector3) -> float:
	var away := from_middle.length()
	return away - RADIUS * bumps(from_middle / away if away > 0.0 else Vector3.UP, look)


## The same with the waves. Far away from the storm, nobody can tell that there are any.
static func gap(from_middle: Vector3, look: Vector3, time: float) -> float:
	var calm := calm_gap(from_middle, look)
	return calm - RADIUS * waves(from_middle.normalized(), look, time) * pow(2.0, -maxf(calm - RADIUS * WAVES, 0.0) / CALMS_EVERY)


# ------------------------------------------------------- reading the state

## Whether the ship is in a storm right now.
func is_inside() -> bool:
	return edge_distance() < 0.0


## How many kilometers it is to the edge of the closest storm. Below zero the ship is
## inside, and without any storm this is infinite.
func edge_distance() -> float:
	var closest := INF
	for i in count():
		closest = minf(closest, calm_gap(-_way_to(i), looks[i]))
	return closest


## The same with all the waves, for a point that is `away` from the ship, in kilometers.
func edge_from(away: Vector3) -> float:
	var closest := INF
	var time := Game.current.now()
	for i in count():
		closest = minf(closest, gap(away - _way_to(i), looks[i], time))
	return closest


## How much space is ionized where the ship is, 0 to 1.
func ionization() -> float:
	return ionization_at(edge_distance())


## How much space is ionized this many kilometers away from the edge of a storm. It is 1 inside
## of the storm, and outside it halves with every step.
static func ionization_at(distance: float) -> float:
	return pow(2.0, -maxf(distance, 0.0) / DOUBLES_EVERY)


## The way from the ship to the middle of every storm, in kilometers.
func ways() -> PackedVector3Array:
	var found := PackedVector3Array()
	for i in count():
		found.append(_way_to(i))
	return found


func count() -> int:
	return mini(looks.size(), floori(minf(middles.size() / 3.0, drifts.size() / 4.0)))


## How a storm drifts, in kilometers per second.
func drift(i: int) -> Vector3:
	return Vector3(drifts[i * 4], drifts[i * 4 + 1], drifts[i * 4 + 2])


## Seconds until the ship gets into a storm, or out of it if it is in one, as long as both of them go on like now.
## Infinite if no storm is on its way to the ship.
func seconds_to_border() -> float:
	const AGAIN := 0.3
	var now := Game.current.now()
	if absf(now - _border_at) > AGAIN:
		_border_at = now
		_border = _find_border()
	return maxf(0.0, _border - (now - _border_at))


func _find_border() -> float:
	const STEP := 1.0
	var found := INF
	for i in count():
		# It can only be while its middle is closer than its highest bump.
		var from := -_way_to(i)
		var speed := Game.current.ship.velocity / Place.KILOMETER - drift(i)
		var a := speed.length_squared()
		var b := from.dot(speed)
		var root := b * b - a * (from.length_squared() - pow(RADIUS * HIGHEST, 2.0))
		if a <= 0.0 or root <= 0.0:
			continue
		var time := maxf(0.0, (-b - sqrt(root)) / a)
		var end := minf((-b + sqrt(root)) / a, found)
		var was_inside := calm_gap(from + speed * time, looks[i]) < 0.0
		while time < end:
			time += STEP
			if (calm_gap(from + speed * time, looks[i]) < 0.0) != was_inside:
				# Somewhere in the last step.
				var step := STEP
				for k in 5:
					step *= 0.5
					time += -step if (calm_gap(from + speed * time, looks[i]) < 0.0) != was_inside else step
				found = minf(found, time)
				break
	return found


func _here() -> Place:
	return Game.current.universe.place_of(Game.current.ship.global_position)


func _way_to(i: int) -> Vector3:
	var start := Vector3i(middles[i * 3], middles[i * 3 + 1], middles[i * 3 + 2])
	var here := _here()
	return Vector3(start - here.cell) - here.inside / Place.KILOMETER + drift(i) * (Game.current.now() - drifts[i * 4 + 3])


## Whoever is right at the edge feels every wave.
func _process(delta: float) -> void:
	thickness = move_toward(thickness, _thickness_at(edge_from(Vector3.ZERO)), delta / CLOSE_IN)
	if not Game.current.prepared:
		return
	var edge := edge_distance()
	if not _was_inside and edge < 0.0:
		_was_inside = true
		Game.current.hud.announce("Ion storm", "Visibility is down to 300 m", "Scans take twice as long in here", TINT)
	elif _was_inside and edge > IS_OVER_AT:
		_was_inside = false
		Game.current.hud.announce("Ion storm", "The ship is out of the storm", "The sensors are back to normal", TINT)


static func _thickness_at(edge: float) -> float:
	return clampf(-edge / WALL, 0.0, 1.0)


## Everyone: the ship is somewhere else all of a sudden, so there is no time for the fog to
## close in slowly.
func settle() -> void:
	thickness = _thickness_at(edge_from(Vector3.ZERO))
	_border_at = -INF


# ------------------------------------------------------------------- the host

## Called every physics step.
func simulate(delta: float) -> void:
	for i in range(count() - 1, -1, -1):
		var way := _way_to(i)
		if way.length() > GONE or (way.length() > RADIUS + LEFT_BEHIND and way.dot(drift(i)) > 0.0):
			for k in 3:
				middles.remove_at(i * 3)
			for k in 4:
				drifts.remove_at(i * 4)
			looks.remove_at(i)
	_next -= delta
	if _next <= 0.0:
		_next = randf_range(PAUSE.x, PAUSE.y)
		if count() < MOST:
			spawn(randf_range(COMES_UP_AT.x, COMES_UP_AT.y), randf() * PASSES_AT)


## A storm comes up and drifts towards the ship. Its edge is about this many kilometers away, or the
## ship is already inside if that is below zero. Its middle is going to pass the ship at a
## distance of `aside` kilometers.
func spawn(edge: float, aside: float) -> void:
	var way := _any_direction()
	var across := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized().rotated(way, randf() * TAU) * aside
	var distance := maxf(RADIUS + edge, aside)
	var middle := _here().cell + Vector3i((across - way * sqrt(distance * distance - aside * aside)).round())
	var speed := way * randf_range(SPEED.x, SPEED.y)
	middles.append_array([middle.x, middle.y, middle.z])
	drifts.append_array([speed.x, speed.y, speed.z, Game.current.now()])
	looks.append(_any_look())


## Some shapes have more bumps than bays, and the other way round. This looks for one that is about as large as it should
## be all in all.
static func _any_look() -> Vector3:
	var best := Vector3.ZERO
	var least := INF
	for attempt in 12:
		var look := Vector3(randf(), randf(), randf()) * 100.0
		var sum := 0.0
		for k in 60:
			# Spread out evenly in all directions.
			var up := 1.0 - (k + 0.5) / 30.0
			sum += bumps(Vector3(cos(k * 2.399963) * sqrt(1.0 - up * up), up, sin(k * 2.399963) * sqrt(1.0 - up * up)), look)
		var off := absf(sum / 60.0 - 1.0)
		if off < least:
			least = off
			best = look
	return best


static func _any_direction() -> Vector3:
	return Vector3(randfn(0.0, 1.0), randfn(0.0, 1.0), randfn(0.0, 1.0)).normalized()
