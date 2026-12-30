class_name IonStorms
extends SyncedNode
## Ion storms. Each of them is a ball with a radius of 10,000 km. Whoever is inside cannot
## see farther than 300 m, and scans take twice as long.
##
## They come up somewhere around the ship and blow over after a few minutes. The host
## decides when and where that happens. All that the others have to know is where the middle
## of each storm is, because the rest follows from where the ship is. What a storm looks
## like is up to Universe, which takes care of the fog.

## How far a storm reaches, and how far from the ship its middle can be when it comes up,
## both in kilometers.
const RADIUS := 10000.0
const SPAWN_WITHIN := 15000.0
## How far one can see inside, as a share of what is normal: 300 m instead of 2 km.
const VISIBILITY := 0.15
## Every scan takes this many times as long inside.
const SCAN_SLOWDOWN := 2.0
## Seconds until the first storm comes up, and from one to the next.
const FIRST := Vector2(60.0, 240.0)
const PAUSE := Vector2(240.0, 600.0)
## Seconds that a storm lasts.
const DURATION := Vector2(120.0, 240.0)
const MOST := 3
## A storm is forgotten when the ship is this many kilometers away from its middle.
const LEFT_BEHIND := 40000.0
## Seconds until the fog has closed in on the ship, or lifted again.
const CLOSE_IN := 8.0
const TINT := Color(0.74, 0.68, 1.0)

## The middle of every storm: which cubic kilometer that is, three numbers for each.
var middles := PackedInt32Array()

## How much of a storm the crew sees, 0 to 1. It follows is_inside() slowly.
var thickness := 0.0

## Host only: how many seconds each storm still lasts, and when the next one comes up.
var _seconds_left := PackedFloat32Array()
var _next := randf_range(FIRST.x, FIRST.y)
var _was_inside := false


func synced() -> Array[StringName]:
	return [&"middles"]


# ------------------------------------------------------- reading the state

## Whether the ship is in a storm right now.
func is_inside() -> bool:
	return edge_distance() < 0.0


## How many kilometers it is to the edge of the closest storm. Below zero the ship is
## inside, and without any storm this is infinite.
func edge_distance() -> float:
	var game := Game.current
	var here := game.universe.place_of(game.ship.global_position).cell
	var closest := INF
	for i in range(0, middles.size(), 3):
		closest = minf(closest, Vector3(_middle(i) - here).length() - RADIUS)
	return closest


func _middle(i: int) -> Vector3i:
	return Vector3i(middles[i], middles[i + 1], middles[i + 2])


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
	var here := Game.current.universe.place_of(Game.current.ship.global_position).cell
	for i in range(_seconds_left.size() - 1, -1, -1):
		_seconds_left[i] -= delta
		if _seconds_left[i] <= 0.0 or Vector3(_middle(i * 3) - here).length() > LEFT_BEHIND:
			_seconds_left.remove_at(i)
			for axis in 3:
				middles.remove_at(i * 3)
	_next -= delta
	if _next <= 0.0:
		_next = randf_range(PAUSE.x, PAUSE.y)
		if _seconds_left.size() < MOST:
			spawn(randf() * SPAWN_WITHIN)


## A storm comes up. Its middle is this many kilometers away from the ship.
func spawn(distance: float) -> void:
	var direction := Vector3(randfn(0.0, 1.0), randfn(0.0, 1.0), randfn(0.0, 1.0)).normalized()
	var middle := Game.current.universe.place_of(Game.current.ship.global_position).cell + Vector3i(direction * minf(distance, SPAWN_WITHIN))
	middles.append_array([middle.x, middle.y, middle.z])
	_seconds_left.append(randf_range(DURATION.x, DURATION.y))
