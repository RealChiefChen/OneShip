class_name Universe
extends Node3D
## Space. It has no end, and it is the same for everyone who uses the same world seed.
##
## Everything that has a place of its own gets it from the seed: asteroids, jump
## gates, space stations and supply pods, but also the color of the fog and where the
## sun is. So nothing about the world has to be stored or sent. Every player builds
## the asteroids around the ship from the same numbers. The host does the same with
## the gates, stations and pods and shares them like other objects, because they can
## be scanned, marked and used up.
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

## The chance that a cubic kilometer has a cluster of asteroids: in the emptiest and
## in the busiest parts of space.
const CLUSTER_CHANCE := Vector2(0.03, 0.17)
## Rocks in a cluster, and how far they are spread around its middle in meters.
const CLUSTER_ROCKS := Vector2i(8, 12)
const CLUSTER_SIZE := 170.0
## The most loose rocks in a cubic kilometer: in the emptiest and the busiest parts.
const LOOSE_ROCKS := Vector2i(1, 2)

## The world is divided into regions, cubes of this many kilometers. Each one has a
## jump gate, and most have a space station.
const REGION := 10
const STATION_CHANCE := 0.7
## Supply pods: this many in every cube of so many kilometers.
const PODS := 4
const POD_FIELD := 4

## Nothing that is farther away than this can be seen through the fog, not even the far end
## of a space station, which is 500 m long. So nobody has to move it.
const SIGHT := 2550.0
## Asteroids are built when they are this close to the ship, in meters, and taken
## down again when they are this far. The fog hides everything from 2000 m on.
const BUILD_WITHIN := 2100.0
const DROP_BEYOND := 2700.0
## How long building may take in each frame, in microseconds.
const BUILD_TIME := 1500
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

## What a set of random numbers is for, so that they have nothing to do with each other.
enum { GATE, BEYOND, STATION, POD, ROCKS, CROWDED, HAZE, SUN_TURN, SUN_HEIGHT }

var world_seed := 0
## The place that is at the middle of the scene right now.
var origin := Place.new()
## Asteroids that have been shot to pieces: cell -> their numbers. For everyone, and
## for players who join late.
var broken := {}

## Asteroids that are built: cell -> a Block with all of them, or null if it is empty.
var _blocks := {}
var _rock_balls := PackedVector4Array()
var _to_build: Array[Vector3i] = []
var _looked_from: Place
## Gates, stations and supply pods that have been worked out: region or field -> sites.
var _regions := {}
var _fields := {}
var _painted_at: Place
var _clouds_at: Place
## The colors that the background has now. See _paint().
var _background: Array[Color] = []

## Host only: gates, stations and pods that are there for the crew, site key -> contact id.
var _standing := {}
## Host only: sites that have been scanned, and pods that have been collected.
var _scanned := {}
var _taken := {}
var _site_timer := 0.0

@onready var _environment: WorldEnvironment = $WorldEnvironment
@onready var _sun: DirectionalLight3D = $Sun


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


## The asteroids of a cubic kilometer.
class Block:
	extends Node3D
	## A ball around each loose rock and each cluster: its middle in here -> its radius.
	var balls := {}


func _ready() -> void:
	Settings.changed.connect(_follow_settings)
	_follow_settings()


func _follow_settings() -> void:
	var blur := Settings.fog > Settings.LOW
	var fog := FOG
	fog.shader = load(BLURRY_FOG if blur else SIMPLE_FOG)
	fog.set_shader_parameter(&"points", 36 if Settings.fog == Settings.HIGH else 18)
	# Godot 4.4's Compatibility renderer cannot do glow and the fog's blur at once.
	var old := Engine.get_version_info().hex as int < 0x040500 and Settings.is_compatibility()
	_environment.environment.glow_enabled = Settings.glow and not (old and blur)
	_environment.environment.tonemap_exposure = Settings.brightness


func _process(_delta: float) -> void:
	if _looked_from == null:
		return
	var here := place_of(Game.current.ship.global_position)
	if _looked_from.to(here).length() > 150.0:
		_look_around(here)
	var started := Time.get_ticks_usec()
	while not _to_build.is_empty() and Time.get_ticks_usec() - started < BUILD_TIME:
		_build(_to_build.pop_back())
	if _painted_at.to(here).length() > 400.0:
		_paint(here)
	if _clouds_at.to(here).length() > 3.0:  # less than that is impossible to see
		_move_clouds(here)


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
			for asteroid: Asteroid in _blocks[cell].get_children():
				asteroid.force_update_transform()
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

## The jump gate of a region, and its space station if it has one. Gates stand in the
## west of their region and stations in the east, so that they are never in each
## other's way.
func _sites_of(region: Vector3i) -> Array:
	if _regions.has(region):
		return _regions[region]
	var sites := [_gate_of(region)]
	var dice := _dice(STATION, region)
	if dice.randf() < STATION_CHANCE:
		var station := Site.new()
		station.key = "station %s" % region
		station.scene = "space_station"
		station.place = Place.new(region * REGION, Vector3(dice.randf_range(6000, 9000), dice.randf_range(500, 9500), dice.randf_range(500, 9500)))
		station.facing = Basis(Vector3.UP, dice.randf() * TAU)
		station.extra = {"look": dice.randi()}
		sites.append(station)
	if _regions.size() > 300:
		_regions.clear()
	_regions[region] = sites
	return sites


func _gate_of(region: Vector3i) -> Site:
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
	return _gate_of(Vector3i(region.x ^ flip.x, region.y ^ flip.y, region.z ^ flip.z))


func _pods_of(field: Vector3i) -> Array:
	if _fields.has(field):
		return _fields[field]
	var pods := []
	var dice := _dice(POD, field)
	for i in PODS:
		var pod := Site.new()
		pod.key = "pod %s %d" % [field, i]
		pod.scene = "supply_pod"
		pod.place = Place.new(field * POD_FIELD, Vector3(dice.randf(), dice.randf(), dice.randf()) * POD_FIELD * Place.KILOMETER)
		pod.extra = {"contents": dice.randi_range(0, 2)}
		pods.append(pod)
	if _fields.size() > 100:
		_fields.clear()
	_fields[field] = pods
	return pods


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


## Where a new crew starts, as a place and which way the ship is facing: in front of a
## space station, looking at its hangar.
func start() -> Array:
	var region := Vector3i.ZERO
	while _sites_of(region).size() < 2:
		region.x += 1
	var station: Site = _sites_of(region)[1]
	return [station.place.moved(station.facing.z * START_DISTANCE), station.facing]


# ---------------------------------------------- host: what is there for the crew

## Creates the gates, stations and pods that the ship gets close to and removes the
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
		if away < BEACON_RANGE:
			wanted[site.key] = site
		if not closest.has(site.scene) or away < closest[site.scene][0]:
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


## A supply pod is used up. It does not come back.
func take(contact: Contact) -> void:
	if contact.setup.has("site"):
		_taken[contact.setup.site] = true


# ------------------------------------------------------------------- asteroids

## Everything about the asteroids of one cubic kilometer, as [number, position in it,
## radius, a number for how it looks, the middle of its cluster]. The ones that would be in
## the way of a gate or a station are left out.
func rocks_in(cell: Vector3i) -> Array:
	var middle := Place.new(cell, Vector3.ONE * 500.0)
	var crowded := smoothstep(0.35, 0.75, _drift(CROWDED, middle, 7))
	var dice := _dice(ROCKS, cell)
	var rocks := []
	for i in dice.randi_range(0, roundi(lerpf(LOOSE_ROCKS.x, LOOSE_ROCKS.y, crowded))):
		var at := Vector3(dice.randf(), dice.randf(), dice.randf()) * Place.KILOMETER
		rocks.append([rocks.size(), at, pow(dice.randf(), 1.6) * 60.0 + 8.0, dice.randi(), at])
	if dice.randf() < lerpf(CLUSTER_CHANCE.x, CLUSTER_CHANCE.y, crowded):
		var center := Vector3(dice.randf(), dice.randf(), dice.randf()) * Place.KILOMETER
		for i in dice.randi_range(CLUSTER_ROCKS.x, CLUSTER_ROCKS.y):
			var direction := Vector3(dice.randfn(), dice.randfn() * 0.55, dice.randfn()).normalized()
			rocks.append([rocks.size(), center + direction * dice.randf() * CLUSTER_SIZE, pow(dice.randf(), 2.2) * 34.0 + 5.0, dice.randi(), center])
	if rocks.is_empty():
		return rocks
	var near := _sites_around(middle, 2).filter(func(site: Site) -> bool: return middle.to(site.place).length() < 2600.0)
	return rocks.filter(func(rock: Array) -> bool:
		return near.all(func(site: Site) -> bool: return _is_clear_of(site, Place.new(cell, rock[1]), rock[2])))


## Whether something of this size is out of the way of a gate or a station. In front of
## a station there is a long lane that has to stay free as well.
func _is_clear_of(site: Site, place: Place, radius: float) -> bool:
	var at := site.place.to(place) * site.facing  # as seen from the site
	if site.scene == "jump_gate":
		return at.length() > 240.0 + radius
	var lane := Vector3(at.x, at.y, at.z - clampf(at.z, 0.0, 1300.0))
	return at.distance_to(Vector3(0, 0, -200)) > 680.0 + radius and lane.length() > 150.0 + radius


## The closest place where a ship can arrive without running into anything.
func room_near(place: Place) -> Place:
	for i in 60:
		var spot := place.moved(Vector3.UP * 60.0 * i)
		if _has_room(spot, 160.0):
			return spot
	return place


func _has_room(place: Place, room: float) -> bool:
	for site: Site in _sites_around(place, 2):
		if not _is_clear_of(site, place, room):
			return false
	var low := place.moved(-Vector3.ONE * 420.0).cell
	var high := place.moved(Vector3.ONE * 420.0).cell
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			for z in range(low.z, high.z + 1):
				for rock: Array in rocks_in(Vector3i(x, y, z)):
					if place.to(Place.new(Vector3i(x, y, z), rock[1])).length() < room + rock[2]:
						return false
	return true


## Everyone: an asteroid has been shot to pieces.
@rpc("authority", "reliable")
func break_asteroid(cell: Vector3i, number: int) -> void:
	if not broken.has(cell):
		broken[cell] = PackedInt32Array()
	broken[cell].append(number)
	var block: Node3D = _blocks.get(cell)
	if block == null:
		return
	for asteroid: Asteroid in block.get_children():
		if asteroid.number == number and not asteroid.is_queued_for_deletion():
			Game.current.effects.show_explosion(asteroid.global_position, asteroid.radius * 0.9, Color(0.8, 0.7, 0.6))
			asteroid.queue_free()


## Goes somewhere else at once: forgets everything here and builds what is there.
func go_to(place: Place) -> void:
	for block: Node3D in _blocks.values():
		if block:
			block.queue_free()
	_blocks.clear()
	_rock_balls.clear()
	_standing.clear()
	_site_timer = 0.0
	origin = Place.new(place.cell, (place.inside / STEP).round() * STEP)
	_background.clear()
	_look_around(place)
	while not _to_build.is_empty():
		_build(_to_build.pop_back())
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
	var gone: PackedInt32Array = broken.get(cell, PackedInt32Array())
	var block: Block = null
	for rock: Array in rocks_in(cell):
		if gone.has(rock[0]):
			continue
		if block == null:
			block = Block.new()
			block.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			block.position = to_scene(Place.new(cell))
		var asteroid: Asteroid = ASTEROID.instantiate()
		asteroid.setup(cell, rock[0], rock[2], rock[3])
		asteroid.position = rock[1]
		block.add_child(asteroid)
		var reach: float = rock[1].distance_to(rock[4]) + rock[2] * Asteroid.BUMP
		block.balls[rock[4]] = maxf(block.balls.get(rock[4], 0.0), reach)
	if block:
		add_child(block)
		_rock_balls.clear()
	_blocks[cell] = block


## A ball around each rock that is built, as its middle and its radius. All the rocks of
## a cluster have one together. The fog needs this, see SpaceFog.
func rock_balls() -> PackedVector4Array:
	if _rock_balls.is_empty():
		for block: Block in _blocks.values():
			if block:
				for middle: Vector3 in block.balls:
					var at := block.position + middle
					_rock_balls.append(Vector4(at.x, at.y, at.z, block.balls[middle]))
	return _rock_balls.duplicate()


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
	_sun.basis = Basis.looking_at(-to_sun)
	_sun.light_color = sunlight

	var colors: Array[Color] = [one.near.lerp(other.near, share), one.far.lerp(other.far, share), sunlight]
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


## The clouds change slowly on the way. Their pattern starts over every 512 steps of
## 24 kilometers.
func _move_clouds(here: Place) -> void:
	_clouds_at = here
	var steps := Vector3(posmod(here.cell.x, 512 * 24), posmod(here.cell.y, 512 * 24), posmod(here.cell.z, 512 * 24)) + here.inside / Place.KILOMETER
	FOG.set_shader_parameter(&"offset", steps / 24.0)
