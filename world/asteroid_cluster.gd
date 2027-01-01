class_name AsteroidCluster
extends Node3D
## A swarm of asteroids, four to five kilometers across. There are tens of thousands of them in it, from small
## rocks to giants of 300 m, so close to each other that a ship has to find its way through, or shoot its way free.
##
## Nobody could build all of that at once, and nobody has to. Every asteroid can be worked out by itself: there is
## a grid of cells in the cluster, and each cell has room for one. Whether there is one in it, where exactly and how
## large it is comes from the world seed and the number of the cell. That way every player gets the same ones, no
## matter where they have come from. There is a grid for each of the GRADES, from giants to small rocks, and where
## there is a large asteroid, smaller ones stay away.
##
## Only what is around the ship is there, see update() and build_next(). Everything of one size in some part of the
## cluster is a Chunk. It is drawn in one go, with fewer triangles the farther away it is, and for the physics it is a single
## body. Only the host needs that, and only close to the ship.
##
## They stay where they are, apart from small ones turning around themselves.

## The smallest and the largest distance from the middle to the edge, in meters.
const RADIUS := Vector2(2050.0, 2500.0)
## It is not quite round. In some places the edge is closer to the middle by up to this share of the radius.
const LUMPS := 0.16
## So many meters before the edge there begin to be fewer asteroids. This is the share that is left at the edge.
const THINS_OUT := 350.0
const AT_THE_EDGE := 0.35
## Small and medium ones come in clouds with looser parts in between. This is the share that is left there, and
## how many meters it takes from one cloud to the next.
const LOOSE := 0.5
const CLOUDS := 850.0
## The room that there is at least between any two of them, in meters.
const GAP := 4.0
## The host only makes solid what is this close to the ship, in meters. Shots do not get any farther.
const SOLID_WITHIN := 950.0
## A chunk is taken down again when it is this much farther away than where it is built.
const SPARE := 300.0
## How far the ship flies until the cluster looks for something new to build, in meters.
const LOOK_EVERY := 60.0
## It looks after each chunk once in so many frames.
const TURNS := 12
## An asteroid is drawn with 1280, 320 or 80 triangles while it is closer than this many times its own radius, and
## with 20 beyond that. This is for High model detail, see SHARPER for the others. Small ones only get 1280 if it is
## Ultra, because there are too many of them and hardly anybody could tell.
const SHARP := Vector3(7.0, 30.0, 80.0)
## The same as SHARP, compared to High: for the model detail that nobody can choose, Low, Medium, High and Ultra.
const SHARPER: Array[float] = [0.4, 0.4, 0.7, 1.0, 1.7]
## For the same choices: the smallest ones have their full size when they are closer than the first number, and nobody
## draws them beyond the second one, in meters. On the way they grow, so that nobody sees them turn up.
const GROWS: Array[Vector2] = [Vector2(450, 700), Vector2(450, 700), Vector2(700, 1050), Vector2(900, 1300), Vector2(900, 1300)]
const GRAVEL := "res://assets/models/gravel.glb"
## The first number of an asteroid in a cluster. Those below belong to loose ones, see Universe.
const FIRST := 100
## The grades, from the largest asteroids to the smallest: how wide the grid is, how many cells in a row make a
## chunk, how likely there is an asteroid in a cell, the smallest and the largest radius, and how close they have to
## be to the ship. All lengths are in meters. The largest radius has to be less than 0.28 of the grid, because there
## has to be room for all its bumps.
const GRADES: Array[Array] = [
	[1130.0, 1, 0.45, 95.0, 150.0, 2100.0],
	[378.0, 2, 0.88, 30.0, 86.0, 2100.0],
	[151.0, 4, 0.92, 14.0, 25.0, 2100.0],
	[95.0, 4, 0.95, 7.0, 14.0, 1300.0],
]
## From here on they are so small that they come in clouds.
const IN_CLOUDS := 2

static var _grades: Array[Grade] = []
## What they look like: for each of Asteroid.MESHES the same with fewer and fewer triangles.
static var _meshes: Array[Array] = []
## The smallest ones have a material of their own, because they grow. See GROWS.
static var _small_paint: ShaderMaterial


## Asteroids of about the same size. See GRADES.
##
## If their cells were cubes, they would stand in rows, and one could look through between them. So there are two
## floors of cells for every step of the grid, and every other floor is moved by half a cell, like oranges in a box.
## That leaves a ball for each of them, and they can be anywhere in there without ever touching another one.
class Grade:
	## How much room there is around the middle of a cell, compared to the width of the grid.
	const ROOM := 0.4330127
	## A cell reaches so far beyond its own part of the grid.
	const OVER := 0.19

	## How wide the grid is, and how many cells in a row are a chunk.
	var grid: float
	var row: int
	## How likely there is an asteroid in a cell, where they are the densest.
	var chance: float
	## The smallest and the largest radius.
	var least: float
	var most: float
	## How close they have to be to the ship, in meters.
	var seen: float
	## How wide a chunk is, and how far everything in it is away from its middle at most: in each direction, and
	## all in all.
	var wide: float
	var aside: float
	var reach: float
	## The cells are counted from the middle. There are this many on each side of it, and twice as many floors. Their
	## numbers begin at the first one.
	var half: int
	var first: int

	func _init(numbers: Array, first_: int) -> void:
		grid = numbers[0]
		row = numbers[1]
		chance = numbers[2]
		least = numbers[3]
		most = numbers[4]
		seen = numbers[5]
		wide = grid * row
		aside = wide * 0.5 + grid * OVER
		reach = aside * sqrt(3.0)
		half = ceili(RADIUS.y / grid) + 1
		first = first_

	func count() -> int:
		return 16 * half * half * half

	func has(cell: Vector3i) -> bool:
		return cell.x >= -half and cell.x < half and cell.z >= -half and cell.z < half and cell.y >= -2 * half and cell.y < 2 * half

	func number_of(cell: Vector3i) -> int:
		return first + cell.x + half + 2 * half * (cell.z + half + 2 * half * (cell.y + 2 * half))

	func cell_of(number: int) -> Vector3i:
		var left := number - first
		var side := 2 * half
		return Vector3i(left % side - half, floori(left / float(side * side)) - side, floori(left / float(side)) % side - half)

	func middle_of(cell: Vector3i) -> Vector3:
		var step := 0.75 if cell.y & 1 else 0.25
		return Vector3(cell.x + step, cell.y * 0.5 + 0.25, cell.z + step) * grid

	## The chunk that a cell belongs to, and the other way round its first cell and its middle.
	func chunk_of(cell: Vector3i) -> Vector3i:
		return Vector3i((Vector3(cell) / Vector3(row, 2 * row, row)).floor())

	func first_in(key: Vector3i) -> Vector3i:
		return key * Vector3i(row, 2 * row, row)

	func middle_of_chunk(key: Vector3i) -> Vector3:
		return (Vector3(key) + Vector3.ONE * 0.5) * wide

	## How far it is from a point to the closest part of a chunk.
	func gap(key: Vector3i, point: Vector3) -> float:
		var off := (point - middle_of_chunk(key)).abs() - Vector3.ONE * aside
		return off.max(Vector3.ZERO).length()


## Where a cluster is, and its shape. This is known long before any of it is built.
class Plan:
	## The cube of space that it belongs to, see Universe.CLUSTER_FIELD.
	var field := Vector3i.ZERO
	var middle: Place
	## How far it reaches at most.
	var radius := 0.0
	## The lumps are three waves around it.
	var waves: Array[Vector3] = []
	var phases := Vector3.ZERO

	## How far a place is away from the cluster, in meters. Below zero it is inside.
	func distance_to(place: Place) -> float:
		return middle.to(place).length() - radius

	## The closest place to this one that is at least so many meters outside.
	func outside(place: Place, room: float) -> Place:
		var way := middle.to(place)
		if way.length() >= radius + room:
			return place
		return middle.moved((way.normalized() if way != Vector3.ZERO else Vector3.UP) * (radius + room))

	## How far it reaches in a direction.
	func edge(way: Vector3) -> float:
		var lump := sin(way.dot(waves[0]) + phases.x) + sin(way.dot(waves[1]) + phases.y) + sin(way.dot(waves[2]) + phases.z)
		return radius * (1.0 - LUMPS * (0.5 + lump / 6.0))


## All asteroids of a grade in one part of the cluster.
class Chunk:
	extends MultiMeshInstance3D
	var cluster: AsteroidCluster
	## The number of its grade, that grade, and where it is in there.
	var which := 0
	var grade: Grade
	var key := Vector3i.ZERO
	## What is in it: the number of each asteroid, where it is as seen from the middle of the chunk, and how
	## large. Those that are gone have a radius of zero. Only the host has to know how much they can take.
	var numbers := PackedInt32Array()
	var spots := PackedVector3Array()
	var radii := PackedFloat32Array()
	var healths := PackedFloat32Array()
	## Which of the models they have, how each of them is turned, and how sharp they are drawn right now.
	var look := 0
	var turned: Array[Basis] = []
	var sharpness := -1
	## Their body, as long as they are solid. The number of each of its shapes is that of the asteroid.
	var body := RID()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE:
			soften()

	## Where the asteroid is that a ray has hit, and what it takes to break it. See Asteroid.
	func middle_of(shape: int) -> Vector3:
		return global_position + spots[shape]

	func name_of(shape: int) -> Array:
		return [cluster.plan.middle.cell, FIRST + numbers[shape]]

	## Host only. See Asteroid.hit().
	func hit(shape: int, amount: float, at: Vector3) -> void:
		if radii[shape] > 0.0:
			healths[shape] = Game.current.universe.wear_down(cluster.plan.middle.cell, FIRST + numbers[shape], radii[shape], healths[shape], amount, at)

	## Host only: from now on ships and shots can run into them. Small ones count as balls. See Asteroid.
	func harden() -> void:
		body = PhysicsServer3D.body_create()
		PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
		PhysicsServer3D.body_set_collision_layer(body, 4)
		PhysicsServer3D.body_set_collision_mask(body, 0)
		PhysicsServer3D.body_attach_object_instance_id(body, get_instance_id())
		for i in spots.size():
			# Those that are gone need a shape as well, because the shapes are counted, but it does nothing.
			var is_gone := radii[i] <= 0.0
			var shape: Shape3D
			var size := Basis.IDENTITY
			if grade.most > Asteroid.EXACT_RADIUS and not is_gone:
				shape = Asteroid.shape_of(Asteroid.MESHES[look])
				size = turned[i].scaled(Vector3.ONE * radii[i])
			else:
				shape = Asteroid.ball_of(maxf(radii[i], 1.0))
			PhysicsServer3D.body_add_shape(body, shape.get_rid(), Transform3D(size, spots[i]), is_gone)
		follow()
		PhysicsServer3D.body_set_space(body, get_world_3d().space)

	func soften() -> void:
		if body.is_valid():
			PhysicsServer3D.free_rid(body)
			body = RID()

	## The body is where the chunk is. Godot does not take care of that, because it is not a node.
	func follow() -> void:
		if body.is_valid():
			PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis.IDENTITY, cluster.global_position + position))

	## Draws them as sharp as they have to be from this distance.
	func sharpen(away: float) -> void:
		var limits := SHARP * SHARPER[mini(Settings.detail, Settings.ULTRA)] * (grade.least + grade.most) * 0.5
		var wanted := 0 if away < limits.x else 1 if away < limits.y else 2 if away < limits.z else 3
		if grade.most <= Asteroid.EXACT_RADIUS and Settings.detail < Settings.ULTRA:
			wanted = maxi(wanted, 1)
		if wanted != sharpness:
			sharpness = wanted
			multimesh.mesh = AsteroidCluster.meshes()[look][wanted]


var plan: Plan

var _seed := 0
var _all := grades()
## The numbers of all that have been shot to pieces.
var _broken := {}
## What has been built, one list for each grade: key -> Chunk, or null if there is nothing in it.
var _chunks: Array[Dictionary] = [{}, {}, {}, {}]
## The same chunks in a row, and the one whose turn it is. See _look_after().
var _row: Array[Chunk] = []
var _turn := 0
## What still has to be built, as [how far away, grade, key]. The closest ones come last.
var _to_build: Array[Array] = []
## Where the ship was when it looked for something to build, as seen from the middle.
var _looked_from := Vector3.INF
## Asteroids that smaller ones have to stay away from, one list for each grade: number -> its middle and its
## radius, which is zero if there is none.
var _known: Array[Dictionary] = [{}, {}, {}, {}]
var _dice := RandomNumberGenerator.new()


# ------------------------------------------------------------------- planning

## Works out where the cluster of a field is going to be. `is_free` gets a place and a radius, and says whether
## nothing is in the way there. Returns null if there is no room.
static func find_plan(field: Vector3i, size: float, margin: float, dice: RandomNumberGenerator, is_free: Callable) -> Plan:
	var found := Plan.new()
	found.field = field
	found.radius = dice.randf_range(RADIUS.x, RADIUS.y)
	for i in 3:
		found.waves.append(Vector3(dice.randfn(), dice.randfn(), dice.randfn()).normalized() * dice.randf_range(2.5, 5.0))
	found.phases = Vector3(dice.randf(), dice.randf(), dice.randf()) * TAU
	var room := size * 0.5 - margin - found.radius
	for attempt in 12:
		var aside := Vector3(dice.randf(), dice.randf(), dice.randf()) * 2.0 - Vector3.ONE
		found.middle = Place.new(field * roundi(size / Place.KILOMETER), Vector3.ONE * size * 0.5 + aside * room)
		if is_free.call(found.middle, found.radius):
			return found
	return null


func _init(new_plan: Plan, new_seed: int, broken: PackedInt32Array) -> void:
	plan = new_plan
	_seed = new_seed
	for number in broken:
		_broken[number - FIRST] = true
	if _small_paint == null:
		_small_paint = Asteroid.PAINT.duplicate()
	Settings.changed.connect(_follow_settings)
	_follow_settings()


func _follow_settings() -> void:
	_small_paint.set_shader_parameter(&"grows", GROWS[mini(Settings.detail, Settings.ULTRA)])


static func grades() -> Array[Grade]:
	if _grades.is_empty():
		var first := 0
		for numbers in GRADES:
			_grades.append(Grade.new(numbers, first))
			first += _grades[-1].count()
	return _grades


## The asteroid in a cell, as its middle and its radius. Zero if there is none.
func rock_in(which: int, cell: Vector3i) -> Vector4:
	var grade := _all[which]
	if not grade.has(cell):
		return Vector4.ZERO
	var number := grade.number_of(cell)
	var known: Variant = _known[which].get(number)
	if known != null:
		return known
	var rock := _work_out(which, grade, cell, number)
	if which < _all.size() - 1:  # nothing has to stay away from the smallest
		_known[which][number] = rock
	return rock


func _work_out(which: int, grade: Grade, cell: Vector3i, number: int) -> Vector4:
	_dice.seed = Universe._stir(_seed + number)
	var luck := _dice.randf()
	if luck >= grade.chance:
		return Vector4.ZERO
	# Large ones are rare.
	var share := _dice.randf()
	var radius := Asteroid.exact_size(grade.least + (grade.most - grade.least) * share * share)
	var reach := radius * Asteroid.BUMP
	var aside := Vector3(_dice.randf(), _dice.randf(), _dice.randf()) * 2.0 - Vector3.ONE
	var at := grade.middle_of(cell) + aside.limit_length(1.0) * (grade.grid * Grade.ROOM - GAP * 0.5 - reach)
	var away := at.length()
	if away + reach > plan.radius * (1.0 - LUMPS) - THINS_OUT:  # or it is so far inside that it does not matter
		if away + reach > plan.radius:
			return Vector4.ZERO
		var depth := plan.edge(at / away) - away - reach
		if depth < 0.0 or luck >= grade.chance * minf(1.0, AT_THE_EDGE + (1.0 - AT_THE_EDGE) * depth / THINS_OUT):
			return Vector4.ZERO
	if which >= IN_CLOUDS and luck >= grade.chance * (LOOSE + (1.0 - LOOSE) * _cloud_at(at)):
		return Vector4.ZERO
	for larger in which:
		if _is_in_the_way(larger, at, reach):
			return Vector4.ZERO
	return Vector4(at.x, at.y, at.z, radius)


## Whether an asteroid of this grade is where a smaller one wants to be.
func _is_in_the_way(which: int, at: Vector3, reach: float) -> bool:
	# That can only be one whose cell is this close.
	var grid := _all[which].grid
	var far := reach + GAP * 0.5 + grid * Grade.ROOM
	for y in range(ceili((at.y - far) / grid * 2.0 - 0.5), floori((at.y + far) / grid * 2.0 - 0.5) + 1):
		var step := 0.75 if y & 1 else 0.25
		for x in range(ceili((at.x - far) / grid - step), floori((at.x + far) / grid - step) + 1):
			for z in range(ceili((at.z - far) / grid - step), floori((at.z + far) / grid - step) + 1):
				var other := rock_in(which, Vector3i(x, y, z))
				if other.w > 0.0 and at.distance_to(Vector3(other.x, other.y, other.z)) < reach + other.w * Asteroid.BUMP + GAP:
					return true
	return false


## How thick the clouds of smaller asteroids are at a place, from 0 to 1.
func _cloud_at(at: Vector3) -> float:
	var p := at * (TAU / CLOUDS) + plan.phases * 3.0
	return clampf(0.5 + 0.55 * sin(p.x + 1.3 * sin(p.y * 0.7)) * sin(p.y + 1.3 * sin(p.z * 0.7)) + 0.3 * sin(p.z * 0.8 + 1.3 * sin(p.x * 0.6)), 0.0, 1.0)


# ------------------------------------------------------------------- building

## Called every frame: finds out what the ship gets close to, and takes down what it leaves behind. `here` is where
## the ship is, and only the host needs things to be solid.
func update(here: Vector3, solid: bool) -> void:
	here -= global_position
	if here.distance_to(_looked_from) > LOOK_EVERY:
		_look_around(here)
	_look_after(here, solid)


## Builds everything that is this close to the ship, however long that takes.
func build_around(here: Vector3, within: float, solid: bool) -> void:
	_look_around(here - global_position)
	while next_away() < within:
		build_next(here, solid)


## How far away the closest chunk is that still has to be built, or infinite if there is none.
func next_away() -> float:
	return _to_build[-1][0] if not _to_build.is_empty() else INF


func _look_around(here: Vector3) -> void:
	_looked_from = here
	_to_build.clear()
	for which in _all.size():
		var grade := _all[which]
		var low := Vector3i(((here - Vector3.ONE * grade.seen) / grade.wide).floor())
		var high := Vector3i(((here + Vector3.ONE * grade.seen) / grade.wide).floor())
		var chunks := _chunks[which]
		for x in range(low.x, high.x + 1):
			for y in range(low.y, high.y + 1):
				for z in range(low.z, high.z + 1):
					var key := Vector3i(x, y, z)
					if chunks.has(key):
						continue
					if grade.middle_of_chunk(key).length() > plan.radius + grade.reach:
						chunks[key] = null  # it is not a part of the cluster
						continue
					var away := grade.gap(key, here)
					if away < grade.seen:
						_to_build.append([away, which, key])
	_to_build.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])


## Builds that one. There has to be one.
func build_next(here: Vector3, solid: bool) -> void:
	here -= global_position
	var next: Array = _to_build.pop_back()
	var which: int = next[1]
	var key: Vector3i = next[2]
	var grade := _all[which]
	var chunk: Chunk = null
	var middle := grade.middle_of_chunk(key)
	var corner := grade.first_in(key)
	for y in 2 * grade.row:
		for x in grade.row:
			for z in grade.row:
				var cell := corner + Vector3i(x, y, z)
				var rock := rock_in(which, cell)
				if rock.w <= 0.0:
					continue
				var number := grade.number_of(cell)
				if _broken.has(number):
					continue
				if chunk == null:
					chunk = Chunk.new()
				chunk.numbers.append(number)
				chunk.spots.append(Vector3(rock.x, rock.y, rock.z) - middle)
				chunk.radii.append(rock.w)
	_chunks[which][key] = chunk
	if chunk == null:
		return
	chunk.cluster = self
	chunk.which = which
	chunk.grade = grade
	chunk.key = key
	chunk.position = middle
	chunk.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# What they look like must not depend on what is left of them, or it would be different for players who join later.
	_dice.seed = Universe._stir(_seed - 1 - which - 4 * (key.x + 100 * (key.y + 100 * key.z)))
	chunk.look = _dice.randi() % Asteroid.MESHES.size()
	for number in chunk.numbers:
		_dice.seed = Universe._stir(_seed ^ -1 - number)
		chunk.turned.append(Basis.from_euler(Vector3(_dice.randf(), _dice.randf(), _dice.randf()) * TAU))
	var away := grade.gap(key, here)
	if not Settings.is_headless():
		_draw(chunk, away)
	add_child(chunk)
	_row.append(chunk)
	if solid:
		for radius in chunk.radii:
			chunk.healths.append(Asteroid.health_of(radius))
		if away < SOLID_WITHIN:
			chunk.harden()


func _draw(chunk: Chunk, away: float) -> void:
	var grade := chunk.grade
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	# Everything stays in its cell, so nobody has to find out how far they reach.
	many.custom_aabb = AABB(-Vector3.ONE * grade.aside, Vector3.ONE * grade.aside * 2.0)
	many.mesh = meshes()[chunk.look][1]
	many.instance_count = chunk.spots.size()
	for i in chunk.spots.size():
		many.set_instance_transform(i, Transform3D(chunk.turned[i].scaled(Vector3.ONE * chunk.radii[i]), chunk.spots[i]))
	chunk.multimesh = many
	chunk.custom_aabb = many.custom_aabb
	chunk.material_override = Asteroid.PAINT if chunk.which < _all.size() - 1 else _small_paint
	chunk.lod_bias = 1000.0  # which model is the right one is decided here
	if grade.most <= Asteroid.EXACT_RADIUS:
		chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # hardly anybody would notice them
	chunk.sharpen(away)


## Looks after some of the chunks in every frame: whether they are still close enough, how sharp they have to be,
## and whether they are solid.
func _look_after(here: Vector3, solid: bool) -> void:
	# While the ship is docked, the camera is somewhere else.
	var sight := INF if Game.current.mission.is_docked() else Game.current.universe.visibility * Universe.FOG_END
	var small_sight := minf(sight, GROWS[mini(Settings.detail, Settings.ULTRA)].y)
	for i in ceili(_row.size() / float(TURNS)):
		_turn = _turn + 1 if _turn + 1 < _row.size() else 0
		var chunk := _row[_turn]
		var away := chunk.grade.gap(chunk.key, here)
		if away > chunk.grade.seen + SPARE:
			_chunks[chunk.which].erase(chunk.key)
			_row[_turn] = _row[-1]  # the last one takes its place
			_row.pop_back()
			_turn -= 1
			chunk.queue_free()
			continue
		if chunk.multimesh:
			chunk.visible = away < (sight if chunk.which < _all.size() - 1 else small_sight)
			chunk.sharpen(away)
		if solid and not chunk.body.is_valid() and away < SOLID_WITHIN:
			chunk.harden()
		elif chunk.body.is_valid() and away > SOLID_WITHIN + SPARE:
			chunk.soften()


## For each of Asteroid.MESHES: itself, and then the same with 320, 80 and 20 triangles. See tools/build_gravel.py.
static func meshes() -> Array[Array]:
	if _meshes.is_empty():
		var model: Node = (load(GRAVEL) as PackedScene).instantiate()
		for i in Asteroid.MESHES.size():
			var all: Array[Mesh] = [Asteroid.MESHES[i]]
			for triangles: int in [320, 80, 20]:
				all.append((model.get_node("Rock%d_%d" % [i + 1, triangles]) as MeshInstance3D).mesh)
			_meshes.append(all)
		model.free()
	return _meshes


# ------------------------------------------------------------- what becomes of it

## Takes an asteroid out of the cluster, because it breaks. Returns where it was and its radius, or nothing if it
## is not there right now.
func take_out(number: int) -> Array:
	number -= FIRST
	_broken[number] = true
	var which := _all.size() - 1
	while number < _all[which].first:
		which -= 1
	var grade := _all[which]
	var chunk: Chunk = _chunks[which].get(grade.chunk_of(grade.cell_of(number)))
	var i := chunk.numbers.find(number) if chunk else -1
	if i < 0 or chunk.radii[i] <= 0.0:
		return []
	var radius := chunk.radii[i]
	chunk.radii[i] = 0.0
	if chunk.multimesh:
		chunk.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), chunk.spots[i]))
	if chunk.body.is_valid():
		PhysicsServer3D.body_set_shape_disabled(chunk.body, i, true)
	return [chunk.global_position + chunk.spots[i], radius]


## The middle of the scene has moved, and so has this cluster. The physics has to know that at once.
func update_bodies() -> void:
	force_update_transform()
	for chunk in _row:
		chunk.follow()
