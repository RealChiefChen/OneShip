class_name IonStorms
extends SyncedNode
## Ion storms. Each of them is a ball with a radius of 10,000 km that drifts through space.
## Whoever is inside cannot see farther than 300 m, and scans take twice as long.
##
## They come up somewhere around the ship and drift past it, or right over it. A few minutes
## later they are gone. The space around a storm is ionized as well, and twice as much with every
## 1000 km that it gets closer. So Comms can see one coming, see stations/comms/ion_map.gd.
##
## The host decides when and where a storm comes up. All that the others have to know is where that
## was and how it drifts, because the rest follows from where the ship is. What a storm looks
## like is up to Universe, which takes care of the fog, and to StormParticles.

## How far a storm reaches in kilometers.
const RADIUS := 10000.0
## How fast storms drift, in kilometers per second.
const SPEED := Vector2(80.0, 130.0)
## When a storm comes up, its edge is this many kilometers away from the ship.
const COMES_UP_AT := Vector2(5000.0, 10000.0)
## Its middle passes the ship at up to this distance in kilometers. If that is less than the
## radius, the ship gets into the storm.
const PASSES_AT := 14000.0
## It is forgotten when it drifts away and its edge is this many kilometers behind.
const LEFT_BEHIND := 14000.0
## Space is ionized twice as much for every so many kilometers that the edge of a storm is closer.
const DOUBLES_EVERY := 1000.0
## How far the Pilot can see inside, as a share of what is normal: 300 m instead of 2 km.
const VISIBILITY := 0.15
## Every scan takes this many times as long inside.
const SCAN_SLOWDOWN := 2.0
## Seconds until the first storm comes up, and from one to the next.
const FIRST := Vector2(60.0, 240.0)
const PAUSE := Vector2(240.0, 600.0)
const MOST := 3
## Seconds until the fog has closed in on the ship, or lifted again.
const CLOSE_IN := 8.0
const TINT := Color(0.74, 0.68, 1.0)

## Where the middle of every storm was when it came up: which cubic kilometer that is, three
## numbers for each.
var middles := PackedInt32Array()
## How every storm drifts: three numbers in kilometers per second, and since when.
var drifts := PackedFloat32Array()

## How much of a storm the crew sees, 0 to 1. It follows is_inside() slowly.
var thickness := 0.0

## Host only: when the next one comes up.
var _next := randf_range(FIRST.x, FIRST.y)
var _was_inside := false


func synced() -> Array[StringName]:
	return [&"middles", &"drifts"]


# ------------------------------------------------------- reading the state

## Whether the ship is in a storm right now.
func is_inside() -> bool:
	return edge_distance() < 0.0


## How many kilometers it is to the edge of the closest storm. Below zero the ship is
## inside, and without any storm this is infinite.
func edge_distance() -> float:
	return _edge_from(_here())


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
		found.append(_way_to(i, _here()))
	return found


func count() -> int:
	return floori(minf(middles.size() / 3.0, drifts.size() / 4.0))


## How a storm drifts, in kilometers per second.
func drift(i: int) -> Vector3:
	return Vector3(drifts[i * 4], drifts[i * 4 + 1], drifts[i * 4 + 2])


## Seconds until the ship gets into a storm, or out of all of them if it is in one. Infinite if no
## storm is on its way to the ship.
func seconds_to_border() -> float:
	var inside := is_inside()
	var found := 0.0 if inside else INF
	var all := ways()
	for i in all.size():
		# When is its middle as far away from the ship as its edge?
		var speed := drift(i)
		var a := speed.length_squared()
		var b := all[i].dot(speed)
		var root := b * b - a * (all[i].length_squared() - RADIUS * RADIUS)
		if a <= 0.0 or root <= 0.0:
			continue
		var enters := (-b - sqrt(root)) / a
		var leaves := (-b + sqrt(root)) / a
		if inside and enters <= 0.0 and leaves > 0.0:
			found = maxf(found, leaves)
		elif not inside and enters > 0.0:
			found = minf(found, enters)
	return found


## How the closest storm drifts. There has to be one.
func closest_drift() -> Vector3:
	var all := ways()
	var closest := 0
	for i in all.size():
		if all[i].length() < all[closest].length():
			closest = i
	return drift(closest)


func _here() -> Vector3i:
	var game := Game.current
	return game.universe.place_of(game.ship.global_position).cell


func _way_to(i: int, from: Vector3i) -> Vector3:
	var start := Vector3i(middles[i * 3], middles[i * 3 + 1], middles[i * 3 + 2])
	return Vector3(start - from) + drift(i) * (Game.current.now() - drifts[i * 4 + 3])


func _edge_from(cell: Vector3i) -> float:
	var closest := INF
	for i in count():
		closest = minf(closest, _way_to(i, cell).length() - RADIUS)
	return closest


func _process(delta: float) -> void:
	var inside := is_inside()
	thickness = move_toward(thickness, float(inside), delta / CLOSE_IN)
	if inside != _was_inside and Game.current.prepared:
		_was_inside = inside
		if inside:
			Game.current.hud.announce("Ion storm", "Visibility is down to 300 m", "Scans take twice as long in here", TINT)
		else:
			Game.current.hud.announce("Ion storm", "The ship is out of the storm", "The sensors are back to normal", TINT)


## Everyone: the ship is somewhere else all of a sudden, so there is no time for the fog to
## close in slowly.
func settle() -> void:
	thickness = float(is_inside())


# ------------------------------------------------------------------- the host

## Called every physics step.
func simulate(delta: float) -> void:
	var here := _here()
	for i in range(count() - 1, -1, -1):
		var way := _way_to(i, here)
		if way.length() > RADIUS + LEFT_BEHIND and way.dot(drift(i)) > 0.0:
			for k in 3:
				middles.remove_at(i * 3)
			for k in 4:
				drifts.remove_at(i * 4)
	_next -= delta
	if _next <= 0.0:
		_next = randf_range(PAUSE.x, PAUSE.y)
		if count() < MOST:
			spawn(randf_range(COMES_UP_AT.x, COMES_UP_AT.y), randf() * PASSES_AT)


## A storm comes up and drifts towards the ship. Its edge is this many kilometers away, or the
## ship is already inside if that is below zero. Its middle is going to pass the ship at a
## distance of `aside` kilometers.
func spawn(edge: float, aside: float) -> void:
	var way := Vector3(randfn(0.0, 1.0), randfn(0.0, 1.0), randfn(0.0, 1.0)).normalized()
	var across := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized().rotated(way, randf() * TAU) * aside
	var distance := maxf(RADIUS + edge, aside)
	var middle := _here() + Vector3i(across - way * sqrt(distance * distance - aside * aside))
	var speed := way * randf_range(SPEED.x, SPEED.y)
	middles.append_array([middle.x, middle.y, middle.z])
	drifts.append_array([speed.x, speed.y, speed.z, Game.current.now()])
