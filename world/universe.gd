class_name Universe
extends Node3D
## Space. It has no end, and it is the same for everyone who uses the same world seed.
##
## Everything that has a place of its own gets it from the seed: asteroids, jump
## gates, space stations, drone nests and supply pods, but also the color of the fog and where
## the sun is. So nothing about the world has to be stored or sent. Every player builds
## the asteroids around the ship from the same numbers. The host does the same with
## the gates, stations, nests and pods and shares them like other objects, because they can
## be scanned, marked and used up. Titans and krakens do not stay where they are, but the seed says
## where each of them starts. See Encounters for what becomes of them.
##
## Far from the middle of a 3D scene positions get too coarse, and things start to
## flicker and shake. That is why the ship never gets there: as soon as it has moved
## a little, everything is moved back towards the middle. `origin` is the place in the
## world that is at the middle of the scene right now. Every player does this for
## themselves, so a position that is sent to someone else needs the origin it was
## measured from. See Game.

const ASTEROID := preload("res://world/asteroid.tscn")
## The fog drawn over everything far away. See space_fog.gdshader.
const FOG: ShaderMaterial = preload("res://world/space_fog_material.tres")
const BLURRY_FOG := "res://assets/shaders/space_fog.gdshader"
const SIMPLE_FOG := "res://assets/shaders/space_fog_simple.gdshader"

## Fog and sunlight colors. They blend into each other on the way through space.
const PALETTES: Array[Dictionary] = [
	{"near": Color(0.27, 0.36, 0.60), "far": Color(0.16, 0.44, 0.50), "sun": Color(1.0, 0.95, 0.88)},
	{"near": Color(0.60, 0.29, 0.44), "far": Color(0.31, 0.27, 0.58), "sun": Color(1.0, 0.84, 0.70)},
	{"near": Color(0.22, 0.48, 0.43), "far": Color(0.44, 0.46, 0.26), "sun": Color(0.96, 1.0, 0.86)},
	{"near": Color(0.60, 0.41, 0.26), "far": Color(0.50, 0.25, 0.32), "sun": Color(1.0, 0.78, 0.58)},
]

## The colors of the fog in an ion storm, and how much of them there is besides the usual ones.
const STORM := {"near": Color(0.50, 0.36, 0.86), "far": Color(0.12, 0.44, 0.62), "sun": Color(0.52, 0.56, 0.80)}
const STORM_SHARE := 0.85
## A station that has the ship can be seen from outside even in a storm. This is how far one
## can see then, as a share of what is normal.
const DOCKED_VISIBILITY := 0.6

## Clusters of asteroids are four to five kilometers across. Every cube of so many kilometers can have
## one, and this is the chance that it does: in the emptiest and in the busiest parts of space. What is
## in one is up to AsteroidCluster.
const CLUSTER_FIELD := 7
const CLUSTER_CHANCE := Vector2(0.3, 0.85)
## A cluster keeps this far away from the edge of its cube, in meters. Two of them can never meet,
## and no loose rock from next door reaches into one.
const CLUSTER_MARGIN := 100.0
## The most loose rocks in a cubic kilometer: in the emptiest and the busiest parts.
const LOOSE_ROCKS := Vector2i(1, 2)

## The world is divided into regions, cubes of this many kilometers. Each one has a
## jump gate, and most have a space station. Some also have a drone nest, a titan or a kraken. The
## region where the crew starts has all of them.
const REGION := 10
const STATION_CHANCE := 0.7
const NEST_CHANCE := 0.4
const TITAN_CHANCE := 0.25
const KRAKEN_CHANCE := 0.2
## A nest keeps this far away from the gate and the station of its region, and from the edge of it, in
## meters. Gates and stations stay 500 m away from the edge, so those next door are far away as well.
const NEST_ROOM := 1900.0
const NEST_MARGIN := 1500.0
## The first one that the crew can meet is no farther away from the station than this.
const NEST_NEAR_START := 4500.0
## How many drones a nest has.
const SWARM_SIZE := Vector2i(2, 10)
## A titan starts close to a gate or a station and is going to pass it at this distance, or has just done
## so: how far it still is until then, in meters. See Encounters for how much room it needs.
const TITAN_PASSES_AT := Vector2(1000.0, 2500.0)
const TITAN_STILL_HAS := Vector2(-1000.0, 3000.0)
## It can break asteroids, but a cluster in front of it should be at least this many meters away, if possible.
const TITAN_OPEN_WAY := 9000.0
## A kraken circles around its home. That is this far away from a gate or a station, and the circle has
## a radius between the other two numbers. It stays out of the way of everything else, if it can.
const KRAKEN_LIVES_AT := Vector2(2800.0, 5200.0)
const KRAKEN_CIRCLE := Vector2(1000.0, 1600.0)
const KRAKEN_ROOM := 1000.0
## Supply pods: this many in every cube of so many kilometers.
const PODS := 4
const POD_FIELD := 4

## How far the Pilot can see at best, in meters. The same as FOG_END in fog.gdshaderinc.
const FOG_END := 2000.0
## Nothing that is farther away than this can be seen through the fog, not even the far end
## of a space station, which is 500 m long. So nobody has to move it.
const SIGHT := 2550.0
## Asteroids are built when they are this close to the ship, in meters, and taken
## down again when they are this far. For a cluster, its edge counts. The fog hides everything
## from 2000 m on.
const BUILD_WITHIN := 2100.0
const DROP_BEYOND := 2700.0
## How long building may take in each frame, in microseconds. In a cluster there is a lot more to do.
const BUILD_TIME := 1500
const CLUSTER_TIME := 2500
## When the ship appears somewhere, everything in a cluster is there at once that is this close. The rest
## follows while it is still hidden in the fog.
const AT_ONCE_WITHIN := 1100.0
## After a jump, the ship is at least this far away from a cluster, and has so much room around it, in meters.
const OUTSIDE_OF_CLUSTER := 260.0
const ROOM_TO_ARRIVE := 160.0
## A rock that is larger than this, in meters, loses pieces twice before it breaks.
const LOSES_PIECES_FROM := 15.0
## Something huge breaks no more than this many asteroids at once. The rest has to wait for a moment.
const MOST_CRUSHED := 24
## How close the beacons of gates and stations have to be to be picked up. The
## closest ones always are.
const BEACON_RANGE := 8000.0
## Pods are there when they are this close. That is as far as the sensors ever reach.
const POD_RANGE := 3100.0
## How far the ship gets from the middle of the scene before everything is moved back,
## and by which steps.
const LEASH := 250.0
const STEP := 50.0
## The ship starts this far in front of a space station.
const START_DISTANCE := 650.0
## Nothing is in the way of a ship for this many meters in front of a space station.
const LANE := 1300.0

## What a set of random numbers is for, so that they have nothing to do with each other.
enum { GATE, BEYOND, STATION, POD, ROCKS, CROWDED, HAZE, SUN_TURN, SUN_HEIGHT, CLUSTER, SWARM, NEST, TITAN, KRAKEN }

var world_seed := 0:
	set(new_seed):
		world_seed = new_seed
		_started_in = Vector3i.MIN
## The place that is at the middle of the scene right now.
var origin := Place.new()
## Asteroids that have been shot to pieces: cell -> their numbers. For everyone, and
## for players who join late.
var broken := {}

## Loose asteroids that are built: cell -> a Block with all of them, or null if it is empty.
var _blocks := {}
## Clusters that are close: field -> an AsteroidCluster, which takes care of what is built in there.
var _clusters := {}
## A ball around every loose rock.
var _rock_balls := PackedVector4Array()
var _to_build: Array[Vector3i] = []
var _looked_from: Place
## See start_region().
var _started_in := Vector3i.MIN
## Gates, stations, nests and supply pods that have been worked out: region or field -> sites. The
## same for titans and krakens. And where clusters are: field -> an AsteroidCluster.Plan, or null if it has none.
var _regions := {}
var _giants := {}
var _fields := {}
var _cluster_places := {}
var _painted_at: Place
var _clouds_at: Place
## The colors that the background has now. See _paint().
var _background: Array[Color] = []
## How far the Pilot can see right now, as a share of what is normal. See fog.gdshaderinc.
var visibility := 1.0
## The same for the view that is open on this screen. This is what the shaders know.
var _shown_visibility := 1.0
## How much of a storm is in the colors, how bright the lightning is, how many times it still
## flickers and when it does so next.
var _painted_storm := 0.0
var _flash := 0.0
var _flashes_left := 0
var _next_flash := 1.0

## Host only: gates, stations and pods that are there for the crew, site key -> contact id.
var _standing := {}
## Host only: sites that have been scanned, and pods that have been collected.
var _scanned := {}
var _taken := {}
var _site_timer := 0.0

@onready var _environment: WorldEnvironment = $WorldEnvironment
@onready var sun: Sun = $Sun


## Something that stands at a fixed place in the world.
class Site:
	## Tells it apart from every other site in this world.
	var key := ""
	## What it is. See Game.ENTITY_SCENES.
	var scene := ""
	var place: Place
	var facing := Basis.IDENTITY
	## Passed along to the object as contact.setup.
	var extra := {}


## The loose asteroids of a cubic kilometer.
class Block:
	extends Node3D
	## The ones that are left: number -> Asteroid.
	var asteroids := {}


func _ready() -> void:
	Settings.changed.connect(_follow_settings)
	_follow_settings()


func _exit_tree() -> void:
	# These belong to all missions, and the next one does not begin in a storm.
	RenderingServer.global_shader_parameter_set(&"visibility", 1.0)
	FOG.set_shader_parameter(&"flash", 0.0)


func _follow_settings() -> void:
	var blur := Settings.fog > Settings.LOW
	var fog := FOG
	fog.shader = load(BLURRY_FOG if blur else SIMPLE_FOG)
	fog.set_shader_parameter(&"points", 40 if Settings.fog == Settings.HIGH else 24)
	# Godot 4.4's Compatibility renderer cannot do glow and the fog's blur at once.
	var old := Engine.get_version_info().hex as int < 0x040500 and Settings.is_compatibility()
	_environment.environment.glow_enabled = Settings.glow and not (old and blur)
	_environment.environment.tonemap_exposure = Settings.brightness


func _process(delta: float) -> void:
	if _looked_from == null:
		return
	var here := place_of(Game.current.ship.global_position)
	if _looked_from.to(here).length() > 150.0:
		_look_around(here)
	var started := Time.get_ticks_usec()
	while not _to_build.is_empty() and Time.get_ticks_usec() - started < BUILD_TIME:
		_build(_to_build.pop_back())
	_tend_clusters(started + CLUSTER_TIME)
	if _painted_at.to(here).length() > 400.0:
		_paint(here)
	if _clouds_at.to(here).length() > 3.0:  # less than that is impossible to see
		_move_clouds(here)
	_follow_storm(here, delta)
	_turn_asteroids()


# ------------------------------------------------------------ finding the way

## Where a place is in the 3D scene.
func to_scene(place: Place) -> Vector3:
	return origin.to(place)


## Which place in the world a point in the 3D scene is.
func place_of(point: Vector3) -> Place:
	return origin.moved(point)


## What to add to a position that was measured from another origin.
func offset_from(cell: Vector3i, inside: Vector3) -> Vector3:
	return origin.to(Place.new(cell, inside))


## Moves the middle of the scene closer to a point, if that is needed. Returns how far
## everything else has to be moved back, which is only the asteroids here.
func recenter(around: Vector3) -> Vector3:
	var farthest := maxf(absf(around.x), maxf(absf(around.y), absf(around.z)))
	if farthest < LEASH:
		return Vector3.ZERO
	var by := (around / STEP).round() * STEP
	origin = origin.moved(by)
	_rock_balls.clear()
	for cell: Vector3i in _blocks:
		if _blocks[cell]:
			_blocks[cell].position = to_scene(Place.new(cell))
			for asteroid: Asteroid in _blocks[cell].asteroids.values():
				asteroid.force_update_transform()
	for cluster: AsteroidCluster in _clusters.values():
		cluster.position = to_scene(cluster.plan.middle)
		cluster.update_bodies()
	return by


## Godot only tells the physics engine at the end of a step that something has moved.
## Until then a ship could run into the place where it was, so this does it at once.
static func update_physics(body: Node3D) -> void:
	body.force_update_transform()
	for part: Node3D in body.find_children("*", "CollisionObject3D", true, false):
		part.force_update_transform()


# ----------------------------------------------------------- numbers from the seed

## A set of random numbers that is always the same for the same place in this world.
func _dice(what: int, at: Vector3i) -> RandomNumberGenerator:
	var dice := RandomNumberGenerator.new()
	dice.seed = _stir(_stir(_stir(_stir(_stir(world_seed) + what) + at.x) + at.y) + at.z)
	return dice


## Scrambles a number, so that neighbors have nothing in common. This is SplitMix64.
## The multiplications are meant to overflow.
static func _stir(n: int) -> int:
	n = (n ^ ((n >> 30) & 0x3FFFFFFFF)) * -4658895280553007687
	n = (n ^ ((n >> 27) & 0x1FFFFFFFFF)) * -7723592293110705685
	return n ^ ((n >> 31) & 0x1FFFFFFFF)


## A value from 0 to 1 that changes smoothly from place to place, over `size` km.
func _drift(what: int, place: Place, size: int) -> float:
	var corner := _divide(place.cell, size)
	var t := (Vector3(place.cell - corner * size) + place.inside / Place.KILOMETER) / size
	t = t * t * (Vector3.ONE * 3.0 - t * 2.0)
	var values := PackedFloat32Array()
	for i in 8:
		values.append(_dice(what, corner + Vector3i(i & 1, (i >> 1) & 1, i >> 2)).randf())
	return lerpf(
		lerpf(lerpf(values[0], values[1], t.x), lerpf(values[2], values[3], t.x), t.y),
		lerpf(lerpf(values[4], values[5], t.x), lerpf(values[6], values[7], t.x), t.y),
		t.z)


## Divides a cell and rounds down, below zero as well.
static func _divide(cell: Vector3i, by: int) -> Vector3i:
	return Vector3i(floori(cell.x / float(by)), floori(cell.y / float(by)), floori(cell.z / float(by)))


# ----------------------------------------------------------- gates and stations

## Everything in a region that stays where it is: its jump gate, and its space station and its
## drone nest if it has them. Gates stand in the west of their region and stations in the east, so
## that they are never in each other's way.
func _sites_of(region: Vector3i) -> Array:
	if _regions.has(region):
		return _regions[region]
	var sites := [gate_in(region)]
	for other: Site in [station_in(region), nest_in(region)]:
		if other:
			sites.append(other)
	if _regions.size() > 600:
		_regions.clear()
	_regions[region] = sites
	return sites


## Null if there is none.
func station_in(region: Vector3i) -> Site:
	var dice := _dice(STATION, region)
	if dice.randf() >= STATION_CHANCE:
		return null
	var station := Site.new()
	station.key = "station %s" % region
	station.scene = "space_station"
	station.place = Place.new(region * REGION, Vector3(dice.randf_range(6000, 9000), dice.randf_range(500, 9500), dice.randf_range(500, 9500)))
	station.facing = Basis(Vector3.UP, dice.randf() * TAU)
	station.extra = {"look": dice.randi()}
	return station


func gate_in(region: Vector3i) -> Site:
	var dice := _dice(GATE, region)
	var gate := Site.new()
	gate.key = "gate %s" % region
	gate.scene = "jump_gate"
	gate.place = Place.new(region * REGION, Vector3(dice.randf_range(500, 4000), dice.randf_range(500, 9500), dice.randf_range(500, 9500)))
	gate.facing = Basis(Vector3.UP, dice.randf() * TAU)
	gate.extra = {"region": region, "name": "%s-%d" % ["ABCDEFGHJKLMNPRSTUVWXYZ"[dice.randi() % 23], dice.randi_range(10, 99)]}
	return gate


## The gate at the other end of the one in this region, between 320 and 3900 km away.
## It leads back to the first.
func gate_beyond(region: Vector3i) -> Site:
	# Two regions belong together if they only differ in these bits. Both then throw
	# the same dice, and flipping the same bits twice changes nothing.
	const BITS := 0b11100000
	var dice := _dice(BEYOND, Vector3i(region.x & ~BITS, region.y & ~BITS, region.z & ~BITS))
	var flip := Vector3i(dice.randi_range(1, 7), dice.randi_range(0, 7), dice.randi_range(0, 7)) * 32
	return gate_in(Vector3i(region.x ^ flip.x, region.y ^ flip.y, region.z ^ flip.z))


## Null if there is none, or no room for one.
func nest_in(region: Vector3i) -> Site:
	var dice := _dice(NEST, region)
	if dice.randf() >= NEST_CHANCE and region != start_region():
		return null
	var gate := gate_in(region)
	var station := station_in(region)
	var farthest := NEST_NEAR_START if region == start_region() else INF
	for attempt in 60:
		var place := Place.new(region * REGION, Vector3(dice.randf(), dice.randf(), dice.randf()) * (REGION * Place.KILOMETER - 2.0 * NEST_MARGIN) + Vector3.ONE * NEST_MARGIN)
		var away := place.to(station.place).length() if station else NEST_ROOM + 1.0
		if place.to(gate.place).length() > NEST_ROOM and away > NEST_ROOM and away < farthest:
			var nest := Site.new()
			nest.key = "nest %s" % region
			nest.scene = "drone_nest"
			nest.place = place
			nest.facing = Basis.from_euler(Vector3(dice.randf(), dice.randf(), dice.randf()) * TAU)
			nest.extra = {"look": dice.randi(), "swarm": dice.randi_range(SWARM_SIZE.x, SWARM_SIZE.y)}
			return nest
	return null


## The gate of a region, and its station if it has one. Titans and krakens start close to one of them.
## Where the crew starts that is the station, so that they are not far away.
func _landmarks_in(region: Vector3i) -> Array:
	if region == start_region():
		return [station_in(region)]
	return [gate_in(region), station_in(region)].filter(func(site: Site) -> bool: return site != null)


## The titan and the kraken that start in a region, if it has them.
func giants_in(region: Vector3i) -> Array:
	if not _giants.has(region):
		if _giants.size() > 600:
			_giants.clear()
		_giants[region] = [_titan_in(region), _kraken_in(region)].filter(func(giant: Site) -> bool: return giant != null)
	return _giants[region]


## A titan flies straight on, so its course has to be free for a long time.
func _titan_in(region: Vector3i) -> Site:
	var dice := _dice(TITAN, region)
	if dice.randf() >= TITAN_CHANCE and region != start_region():
		return null
	var landmarks := _landmarks_in(region)
	for attempt in 30:
		var landmark: Site = landmarks[dice.randi() % landmarks.size()]
		var way := Vector3.FORWARD.rotated(Vector3.UP, dice.randf() * TAU)
		way.y = dice.randf_range(-0.15, 0.15)
		var facing := Basis.looking_at(way.normalized())
		way = -facing.z
		var aside := facing.y.rotated(way, dice.randf() * TAU) * dice.randf_range(TITAN_PASSES_AT.x, TITAN_PASSES_AT.y)
		var course := way * dice.randf_range(Encounters.TITAN_SPEED.x, Encounters.TITAN_SPEED.y)
		var stern := landmark.place.moved(aside - way * (dice.randf_range(TITAN_STILL_HAS.x, TITAN_STILL_HAS.y) + Titan.LENGTH))
		if is_way_clear(stern, course * Encounters.TITAN_FREE_FOR + way * Titan.LENGTH, Encounters.TITAN_ROOM):
			if attempt < 20 and not is_way_open(stern, way * (Titan.LENGTH + TITAN_OPEN_WAY), 300.0):
				continue
			var titan := Site.new()
			titan.key = "titan %s" % region
			titan.scene = "titan"
			titan.place = stern.moved(-facing.y * Titan.MIDDLE.y)
			titan.facing = facing
			titan.extra = {"course": course, "look": dice.randi()}
			return titan
	return null


func _kraken_in(region: Vector3i) -> Site:
	var dice := _dice(KRAKEN, region)
	if dice.randf() >= KRAKEN_CHANCE and region != start_region():
		return null
	var landmarks := _landmarks_in(region)
	for attempt in 40:
		var landmark: Site = landmarks[dice.randi() % landmarks.size()]
		var way := Vector3(dice.randfn(), dice.randfn() * 0.6, dice.randfn()).normalized()
		var home := landmark.place.moved(way * dice.randf_range(KRAKEN_LIVES_AT.x, KRAKEN_LIVES_AT.y))
		var axis := Vector3.UP.rotated(Vector3.FORWARD, dice.randf_range(-0.6, 0.6)).rotated(Vector3.RIGHT, dice.randf_range(-0.6, 0.6))
		var ring := axis * dice.randf_range(KRAKEN_CIRCLE.x, KRAKEN_CIRCLE.y)
		var from := axis.cross(Vector3.FORWARD.rotated(Vector3.UP, dice.randf() * TAU)).normalized()
		var room := ring.length() + KRAKEN_ROOM
		if not _sites_around(home, ceili(room / Place.KILOMETER)).all(func(site: Site) -> bool: return home.to(site.place).length() > room):
			continue
		# It breaks asteroids, so it would be a pity about a cluster. But where they are everywhere, that
		# cannot be helped.
		if attempt < 25 and not _clusters_around(home, ring.length() + 200.0).is_empty():
			continue
		var kraken := Site.new()
		kraken.key = "kraken %s" % region
		kraken.scene = "kraken"
		kraken.place = home.moved(from * ring.length())
		kraken.facing = Basis.looking_at(-axis.cross(from))  # it swims tail first
		kraken.extra = {"home": [home.cell, home.inside, ring]}
		return kraken
	return null


func _pods_of(field: Vector3i) -> Array:
	if _fields.has(field):
		return _fields[field]
	var pods := []
	var dice := _dice(POD, field)
	for i in PODS:
		var pod := Site.new()
		pod.key = "pod %s %d" % [field, i]
		pod.scene = "supply_pod"
		pod.place = _outside_of_clusters(Place.new(field * POD_FIELD, Vector3(dice.randf(), dice.randf(), dice.randf()) * POD_FIELD * Place.KILOMETER))
		pod.extra = {"contents": dice.randi_range(0, 2)}
		pods.append(pod)
	if _fields.size() > 100:
		_fields.clear()
	_fields[field] = pods
	return pods


## In a cluster, a pod would be in the middle of a rock more often than not.
func _outside_of_clusters(place: Place) -> Place:
	var cluster := cluster_in(_divide(place.cell, CLUSTER_FIELD))
	return cluster.outside(place, 80.0) if cluster else place


## Every gate and station in the regions around a place.
func _sites_around(place: Place, reach: int) -> Array:
	var sites := []
	var from := _divide(place.cell - Vector3i.ONE * reach, REGION)
	var to := _divide(place.cell + Vector3i.ONE * reach, REGION)
	for x in range(from.x, to.x + 1):
		for y in range(from.y, to.y + 1):
			for z in range(from.z, to.z + 1):
				sites.append_array(_sites_of(Vector3i(x, y, z)))
	return sites


## Whether something that is this wide can fly from a place all along `way` without getting
## close to a gate, a station or a nest.
func is_way_clear(from: Place, way: Vector3, radius: float) -> bool:
	const STEP_KM := 5
	var steps := ceili(way.length() / (STEP_KM * Place.KILOMETER))
	for i in steps + 1:
		for site: Site in _sites_around(from.moved(way * i / steps), STEP_KM):
			var at := from.to(site.place)
			var room: float = radius + {"space_station": 700.0, "drone_nest": 350.0}.get(site.scene, 150.0)
			if Geometry3D.get_closest_point_to_segment(at, Vector3.ZERO, way).distance_to(at) < room:
				return false
	return true


## Whether there is no cluster of asteroids in the way.
func is_way_open(from: Place, way: Vector3, radius: float) -> bool:
	const STEPS := 7
	for i in STEPS + 1:
		if not _clusters_around(from.moved(way * i / STEPS), radius + way.length() / STEPS / 2.0).is_empty():
			return false
	return true


## The first region with a space station.
func start_region() -> Vector3i:
	if _started_in == Vector3i.MIN:
		_started_in = Vector3i.ZERO
		while station_in(_started_in) == null:
			_started_in.x += 1
	return _started_in


## Where a new crew starts, as a place and which way the ship is facing: in front of a
## space station, looking at its hangar.
func start() -> Array:
	var station := station_in(start_region())
	return [station.place.moved(station.facing.z * START_DISTANCE), station.facing]


# ---------------------------------------------- host: what is there for the crew

## Creates the gates, stations, nests and pods that the ship gets close to and removes the
## ones that it leaves behind. Called every physics tick.
func simulate(delta: float) -> void:
	_site_timer -= delta
	if _site_timer <= 0.0:
		_site_timer = 0.5
		_update_sites()


func _update_sites() -> void:
	var here := place_of(Game.current.ship.global_position)
	var wanted := {}
	var closest := {}
	for site: Site in _sites_around(here, REGION):
		var away := here.to(site.place).length()
		if _taken.has(site.key):
			continue  # a nest that has been destroyed
		if away < BEACON_RANGE:
			wanted[site.key] = site
		if site.scene != "drone_nest" and (not closest.has(site.scene) or away < closest[site.scene][0]):
			closest[site.scene] = [away, site]
	for found: Array in closest.values():
		wanted[found[1].key] = found[1]
	var from := _divide(here.moved(-Vector3.ONE * POD_RANGE).cell, POD_FIELD)
	var to := _divide(here.moved(Vector3.ONE * POD_RANGE).cell, POD_FIELD)
	for x in range(from.x, to.x + 1):
		for y in range(from.y, to.y + 1):
			for z in range(from.z, to.z + 1):
				for pod: Site in _pods_of(Vector3i(x, y, z)):
					if here.to(pod.place).length() < POD_RANGE and not _taken.has(pod.key):
						wanted[pod.key] = pod

	var game := Game.current
	for key: String in _standing.keys():
		var contact := game.contact(_standing[key])
		if contact == null:
			_standing.erase(key)
		elif not wanted.has(key) and _is_left_behind(contact):
			_standing.erase(key)
			game.despawn(contact, false)
	for key: String in wanted:
		if not _standing.has(key):
			_standing[key] = _build_site(wanted[key]).id


func _build_site(site: Site) -> Contact:
	var extra := site.extra.duplicate()
	extra.merge({"site": site.key, "cell": site.place.cell, "inside": site.place.inside})
	var contact := Game.current.spawn(site.scene, Transform3D(site.facing, to_scene(site.place)), extra)
	if _scanned.has(site.key):
		Game.current.ship.sensors.recognize(contact)
	return contact


## Whatever the crew is interested in stays a little longer.
func _is_left_behind(contact: Contact) -> bool:
	var away := contact.distance_to_ship()
	if contact.kind == Contact.Kind.SUPPLY:
		return away > POD_RANGE * 1.15
	var sensors := Game.current.ship.sensors
	if contact.id == sensors.scan_target or sensors.nav_targets.has(contact.id):
		return false
	return away > BEACON_RANGE * (3.0 if sensors.is_identified(contact) else 1.15)


## The crew knows what this is now, and will recognize it when they come back.
func remember_scan(contact: Contact) -> void:
	if contact.setup.has("site"):
		_scanned[contact.setup.site] = true


## A supply pod is used up, or a nest has been destroyed. It does not come back.
func take(contact: Contact) -> void:
	if contact.setup.has("site"):
		_taken[contact.setup.site] = true
		Game.current.chart.forget(contact.setup.site)


# ------------------------------------------------------------------- asteroids

## Everything about the loose asteroids of one cubic kilometer, as [number, position in it,
## radius, a number for how it looks]. The ones that would be in the way of a gate, a station, a
## nest or a cluster are left out.
func rocks_in(cell: Vector3i) -> Array:
	var dice := _dice(ROCKS, cell)
	var rocks := []
	for i in dice.randi_range(0, roundi(lerpf(LOOSE_ROCKS.x, LOOSE_ROCKS.y, _crowd_in(cell)))):
		var at := Vector3(dice.randf(), dice.randf(), dice.randf()) * Place.KILOMETER
		rocks.append([i, at, pow(dice.randf(), 1.6) * 60.0 + 8.0, dice.randi()])
	if rocks.is_empty():
		return rocks
	var cluster := cluster_in(_divide(cell, CLUSTER_FIELD))
	return rocks.filter(func(rock: Array) -> bool:
		var place := Place.new(cell, rock[1])
		var in_cluster: bool = cluster != null and cluster.distance_to(place) < rock[2] * Asteroid.BUMP
		return not in_cluster and _is_clear_of_sites(place, rock[2]))


## Where the cluster in a field is and what its shape is like, or null if it has none. It never reaches into
## the next field, and there are no gates, stations or nests in it.
func cluster_in(field: Vector3i) -> AsteroidCluster.Plan:
	if _cluster_places.has(field):
		return _cluster_places[field]
	var dice := _dice(CLUSTER, field)
	var found: AsteroidCluster.Plan = null
	var size := CLUSTER_FIELD * Place.KILOMETER
	if dice.randf() < lerpf(CLUSTER_CHANCE.x, CLUSTER_CHANCE.y, _crowd_in(field * CLUSTER_FIELD + Vector3i.ONE * 3)):
		# Everything that could be in the way is looked up only once.
		var sites := _sites_around(Place.new(field * CLUSTER_FIELD, Vector3.ONE * size * 0.5), CLUSTER_FIELD)
		found = AsteroidCluster.find_plan(field, size, CLUSTER_MARGIN, dice, func(place: Place, radius: float) -> bool:
			return sites.all(func(site: Site) -> bool: return _is_clear_of(site, place, radius)))
	if _cluster_places.size() > 300:
		_cluster_places.clear()
	_cluster_places[field] = found
	return found


## Every cluster that a ball around a place touches.
func _clusters_around(place: Place, radius: float) -> Array[AsteroidCluster.Plan]:
	var found: Array[AsteroidCluster.Plan] = []
	var low := _divide(place.moved(-Vector3.ONE * radius).cell, CLUSTER_FIELD)
	var high := _divide(place.moved(Vector3.ONE * radius).cell, CLUSTER_FIELD)
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			for z in range(low.z, high.z + 1):
				var cluster := cluster_in(Vector3i(x, y, z))
				if cluster and cluster.distance_to(place) < radius:
					found.append(cluster)
	return found


## Every cluster that is close.
func clusters() -> Array[AsteroidCluster.Plan]:
	var found: Array[AsteroidCluster.Plan] = []
	for cluster: AsteroidCluster in _clusters.values():
		found.append(cluster.plan)
	return found


## How busy space is in a cubic kilometer, 0 to 1.
func _crowd_in(cell: Vector3i) -> float:
	return smoothstep(0.35, 0.75, _drift(CROWDED, Place.new(cell, Vector3.ONE * 500.0), 7))


func _is_clear_of_sites(place: Place, radius: float) -> bool:
	var reach := ceili((LANE + 150.0 + radius) / Place.KILOMETER)
	return _sites_around(place, reach).all(func(site: Site) -> bool: return _is_clear_of(site, place, radius))


## Whether something of this size is out of the way of a gate, a station or a nest. In front of
## a station there is a long lane that has to stay free as well.
func _is_clear_of(site: Site, place: Place, radius: float) -> bool:
	var at := site.place.to(place) * site.facing  # as seen from the site
	if site.scene == "jump_gate":
		return at.length() > 240.0 + radius
	if site.scene == "drone_nest":
		return at.length() > DroneNest.SWARM_REACH + radius
	var lane := Vector3(at.x, at.y, at.z - clampf(at.z, 0.0, LANE))
	return at.distance_to(Vector3(0, 0, -200)) > 680.0 + radius and lane.length() > 150.0 + radius


## The closest place where a ship can arrive without running into anything.
func room_near(place: Place) -> Place:
	for cluster in _clusters_around(place, OUTSIDE_OF_CLUSTER):
		place = cluster.outside(place, OUTSIDE_OF_CLUSTER)
	for i in 60:
		var spot := place.moved(Vector3.UP * 60.0 * i)
		if _has_room(spot, ROOM_TO_ARRIVE):
			return spot
	return place


## For testing, see Net.meet: in front of the closest cluster, as a place and which way the ship is facing.
func start_at_cluster() -> Array:
	var from: Place = start()[0]
	var closest: AsteroidCluster.Plan = null
	for reach in range(1, 8):
		for cluster in _clusters_around(from, reach * CLUSTER_FIELD * Place.KILOMETER):
			if closest == null or cluster.distance_to(from) < closest.distance_to(from):
				closest = cluster
		if closest:
			break
	if closest == null:
		return start()
	var place := room_near(closest.middle.moved(closest.middle.to(from).normalized() * (closest.radius + OUTSIDE_OF_CLUSTER)))
	return [place, Basis.looking_at(place.to(closest.middle).normalized())]


func _has_room(place: Place, room: float) -> bool:
	if not _is_clear_of_sites(place, room) or not _clusters_around(place, room).is_empty():
		return false
	var low := place.moved(-Vector3.ONE * (room + 100.0)).cell
	var high := place.moved(Vector3.ONE * (room + 100.0)).cell
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			for z in range(low.z, high.z + 1):
				var cell := Vector3i(x, y, z)
				for rock: Array in rocks_in(cell):
					if place.to(Place.new(cell, rock[1])).length() < room + rock[2]:
						return false
	return true


## Host only, in a physics step: breaks the asteroids that something huge runs into. `parts` are the shapes that it
## is made of and where they are, as [shape, transform].
func crush(giant: CollisionObject3D, parts: Array[Array]) -> void:
	var space := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = 4
	query.exclude = [giant.get_rid()]
	var crushed := {}
	for part in parts:
		query.shape = part[0]
		query.transform = part[1]
		for found in space.intersect_shape(query, MOST_CRUSHED):
			if crushed.size() < MOST_CRUSHED and (found.collider is Asteroid or found.collider is AsteroidCluster.Chunk):
				crushed[found.collider.call(&"name_of", found.shape)] = true
	for asteroid: Array in crushed:
		Game.current.broadcast(self, &"break_asteroid", asteroid)


## Host only: an asteroid has been hit at this point. Returns how much more it can take. See Asteroid.hit().
func wear_down(cell: Vector3i, number: int, radius: float, health: float, amount: float, at: Vector3) -> float:
	var left := health - amount
	if left <= 0.0:
		Game.current.broadcast(self, &"break_asteroid", [cell, number])
	elif radius > LOSES_PIECES_FROM:
		var third := Asteroid.health_of(radius) / 3.0
		if ceili(left / third) < ceili(health / third):
			var place := place_of(at)
			Game.current.broadcast(self, &"chip_asteroid", [place.cell, place.inside, radius])
	return left


## Everyone: a few pieces break off a large asteroid, so that one can see that it does not last much longer.
@rpc("authority", "reliable")
func chip_asteroid(cell: Vector3i, inside: Vector3, radius: float) -> void:
	var at := to_scene(Place.new(cell, inside))
	Game.current.effects.show_breaking(at, clampf(radius * 0.22, 4.0, 18.0))
	Game.current.effects.show_rubble(at, clampf(radius * 0.35, 6.0, 30.0))


## Everyone: an asteroid has been shot to pieces.
@rpc("authority", "reliable")
func break_asteroid(cell: Vector3i, number: int) -> void:
	if not broken.has(cell):
		broken[cell] = PackedInt32Array()
	broken[cell].append(number)
	if number >= AsteroidCluster.FIRST:
		var cluster: AsteroidCluster = _clusters.get(_divide(cell, CLUSTER_FIELD))
		var found := cluster.take_out(number) if cluster else []
		if not found.is_empty():
			_show_breaking(found[0], found[1])
	elif _blocks.get(cell) and _blocks[cell].asteroids.has(number):
		var asteroid: Asteroid = _blocks[cell].asteroids[number]
		_blocks[cell].asteroids.erase(number)
		_rock_balls.clear()
		_show_breaking(asteroid.global_position, asteroid.radius)
		asteroid.queue_free()


## Large asteroids break up in several places at once.
func _show_breaking(at: Vector3, radius: float) -> void:
	var places := clampi(ceili(radius / 12.0), 1, 7)
	for i in places:
		var aside := Vector3(randfn(0.0, 1.0), randfn(0.0, 1.0), randfn(0.0, 1.0)).normalized() * radius * 0.6 if places > 1 else Vector3.ZERO
		Game.current.effects.show_breaking(at + aside, clampf(radius * 0.45, minf(radius * 0.9, 15.0), 45.0))
	Game.current.effects.show_rubble(at, radius)


## Goes somewhere else at once: forgets everything here and builds what is there.
func go_to(place: Place) -> void:
	for group: Variant in _blocks.values() + _clusters.values():
		if group:
			group.queue_free()
	_blocks.clear()
	_clusters.clear()
	_rock_balls.clear()
	_standing.clear()
	_site_timer = 0.0
	origin = Place.new(place.cell, (place.inside / STEP).round() * STEP)
	_background.clear()
	_look_around(place)
	while not _to_build.is_empty():
		_build(_to_build.pop_back())
	for cluster: AsteroidCluster in _clusters.values():
		cluster.build_around(to_scene(place), AT_ONCE_WITHIN, multiplayer.is_server())
	_paint(place)


## Works out which asteroids have to be built or can be taken down.
func _look_around(here: Place) -> void:
	_looked_from = here
	for cell: Vector3i in _blocks.keys():
		if _gap(here.to(Place.new(cell))) > DROP_BEYOND:
			if _blocks[cell]:
				_blocks[cell].queue_free()
			_blocks.erase(cell)
			_rock_balls.clear()
	for field: Vector3i in _clusters.keys():
		if _clusters[field].plan.distance_to(here) > DROP_BEYOND:
			_clusters[field].queue_free()
			_clusters.erase(field)
	for plan in _clusters_around(here, BUILD_WITHIN):
		_start_cluster(plan)
	_to_build.clear()
	var found := []
	var reach := ceili(BUILD_WITHIN / Place.KILOMETER)
	for x in range(-reach, reach + 1):
		for y in range(-reach, reach + 1):
			for z in range(-reach, reach + 1):
				var cell := here.cell + Vector3i(x, y, z)
				if not _blocks.has(cell):
					var away := _gap(Vector3(x, y, z) * Place.KILOMETER - here.inside)
					if away < BUILD_WITHIN:
						found.append([away, cell])
	# The closest ones come last, because they are taken from the end.
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for item: Array in found:
		_to_build.append(item[1])


## How far away the closest point of a cubic kilometer is, if this is the way to the
## corner where its coordinates start.
func _gap(corner: Vector3) -> float:
	return corner.max(-corner - Vector3.ONE * Place.KILOMETER).max(Vector3.ZERO).length()


func _build(cell: Vector3i) -> void:
	_blocks[cell] = null
	var rocks := rocks_in(cell)
	if rocks.is_empty():
		return
	var block := Block.new()
	block.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	block.position = to_scene(Place.new(cell))
	for rock: Array in rocks:
		if not (broken.has(cell) and broken[cell].has(rock[0])):
			var asteroid: Asteroid = ASTEROID.instantiate()
			asteroid.setup(cell, rock[0], rock[2], rock[3], multiplayer.is_server())
			asteroid.position = rock[1]
			block.asteroids[rock[0]] = asteroid
			block.add_child(asteroid)
	add_child(block)
	_blocks[cell] = block
	_rock_balls.clear()


func _start_cluster(plan: AsteroidCluster.Plan) -> void:
	if _clusters.has(plan.field):
		return
	var cluster := AsteroidCluster.new(plan, _dice(SWARM, plan.field).seed, broken.get(plan.middle.cell, PackedInt32Array()))
	cluster.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cluster.position = to_scene(plan.middle)
	add_child(cluster)
	_clusters[plan.field] = cluster


## Takes care of what is in the clusters, and builds more of them until the clock shows this many microseconds. What
## is closest comes first, whichever cluster it is in.
func _tend_clusters(until: int) -> void:
	var ship := Game.current.ship.global_position
	var solid := multiplayer.is_server()
	for cluster: AsteroidCluster in _clusters.values():
		cluster.update(ship, solid)
	while Time.get_ticks_usec() < until:
		var next: AsteroidCluster = null
		for cluster: AsteroidCluster in _clusters.values():
			if cluster.next_away() < (next.next_away() if next else INF):
				next = cluster
		if next == null:
			return
		next.build_next(ship, solid)


## Lets large loose asteroids turn. From far away nobody can tell whether they do that in every frame.
func _turn_asteroids() -> void:
	var ship := Game.current.ship.global_position
	var time := Game.current.shown_time()
	var turn := Engine.get_process_frames()
	for block: Block in _blocks.values():
		if block:
			for asteroid: Asteroid in block.asteroids.values():
				turn += 1
				if asteroid.is_large() and (turn % 4 == 0 or asteroid.global_position.distance_to(ship) < 600.0):
					asteroid.turn_to(time)


## A ball around each loose rock that is built, and one around each cluster, as its middle and its radius.
## The fog needs this, see SpaceFog.
func rock_balls() -> PackedVector4Array:
	if _rock_balls.is_empty():
		for block: Block in _blocks.values():
			if block:
				for asteroid: Asteroid in block.asteroids.values():
					var at := block.position + asteroid.position
					_rock_balls.append(Vector4(at.x, at.y, at.z, asteroid.radius * Asteroid.BUMP))
	var balls := _rock_balls.duplicate()
	for cluster: AsteroidCluster in _clusters.values():
		balls.append(Vector4(cluster.position.x, cluster.position.y, cluster.position.z, cluster.plan.radius))
	return balls


# --------------------------------------------------------------- fog and light

## The colors of the fog and the sunlight at a place, and where the sun is.
func _paint(here: Place) -> void:
	_painted_at = here
	var blend := _drift(HAZE, here, 30) * 1.6 * PALETTES.size()
	var one := PALETTES[floori(blend) % PALETTES.size()]
	var other := PALETTES[(floori(blend) + 1) % PALETTES.size()]
	var share := smoothstep(0.25, 0.75, fposmod(blend, 1.0))
	# The sun is far away. Its direction only changes over thousands of kilometers.
	var to_sun := Vector3.FORWARD.rotated(Vector3.UP, _drift(SUN_TURN, here, 6000) * TAU * 2.0)
	to_sun.y = lerpf(0.35, 0.65, _drift(SUN_HEIGHT, here, 6000))
	to_sun = to_sun.normalized()
	var sunlight: Color = one.sun.lerp(other.sun, share)
	_painted_storm = Game.current.storms.thickness
	var stormy := _painted_storm * STORM_SHARE
	sunlight = sunlight.lerp(STORM.sun, stormy)
	var colors: Array[Color] = [one.near.lerp(other.near, share).lerp(STORM.near, stormy), one.far.lerp(other.far, share).lerp(STORM.far, stormy), sunlight]
	sun.basis = Basis.looking_at(-to_sun)
	sun.light_color = sunlight
	_mix(FOG, colors, to_sun)
	_move_clouds(here)
	# The background behind the fog only shows as light and reflections. Every change
	# makes the graphics card work it out again, so small ones are skipped.
	var change := 1.0 if _background.is_empty() else 0.0
	for i in _background.size():
		var off := colors[i] - _background[i]
		change = maxf(change, maxf(absf(off.r), maxf(absf(off.g), absf(off.b))))
	if change > 0.04:
		_background = colors
		_mix(_environment.environment.sky.sky_material, colors, to_sun)


func _mix(material: ShaderMaterial, colors: Array[Color], to_sun: Vector3) -> void:
	material.set_shader_parameter(&"near_color", colors[0])
	material.set_shader_parameter(&"far_color", colors[1])
	material.set_shader_parameter(&"sun_color", colors[2])
	material.set_shader_parameter(&"sun_direction", to_sun)


## Tells all shaders how far one can see in the view that is open. Whatever happens to the
## Pilot's visibility, the Gunner's is always the same part of it. See OutlineView.
func show_visibility() -> void:
	var shown := visibility * (OutlineView.REACH if OutlineView.camera else 1.0)
	if shown != _shown_visibility:
		_shown_visibility = shown
		RenderingServer.global_shader_parameter_set(&"visibility", shown)


## How far one can see in the view that is open, in meters.
func sight() -> float:
	return FOG_END * _shown_visibility


## In an ion storm the fog closes in, changes its colors and is full of lightning.
func _follow_storm(here: Place, delta: float) -> void:
	var game := Game.current
	var storm := game.storms.thickness
	var clear := lerpf(1.0, IonStorms.VISIBILITY, storm)
	if game.mission.is_docked():
		clear = maxf(clear, DOCKED_VISIBILITY)
	visibility = clear
	show_visibility()
	if absf(storm - _painted_storm) > 0.03 or (storm != _painted_storm and storm == roundf(storm)):
		_paint(here)

	if storm > 0.0 and not Settings.is_headless():
		_next_flash -= delta
		if _next_flash <= 0.0:
			if _flashes_left == 0:
				_flashes_left = randi_range(2, 5)
				FOG.set_shader_parameter(&"flash_direction", Vector3(randfn(0.0, 1.0), randfn(0.0, 0.5), randfn(0.0, 1.0)).normalized())
				Sfx.play("thunder", randf_range(-17.0, -8.0), randf_range(0.75, 1.2))
			_flashes_left -= 1
			_flash = randf_range(0.25, 0.75) * storm
			_next_flash = randf_range(0.05, 0.17) if _flashes_left > 0 else randf_range(2.0, 8.0)
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * maxf(_flash, 0.15) * 7.0)
		FOG.set_shader_parameter(&"flash", _flash)


## The clouds change slowly on the way. Their pattern starts over every 512 steps of
## 24 kilometers.
func _move_clouds(here: Place) -> void:
	_clouds_at = here
	var steps := Vector3(posmod(here.cell.x, 512 * 24), posmod(here.cell.y, 512 * 24), posmod(here.cell.z, 512 * 24)) + here.inside / Place.KILOMETER
	FOG.set_shader_parameter(&"offset", steps / 24.0)
