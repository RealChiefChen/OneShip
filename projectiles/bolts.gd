class_name Bolts
extends MultiMeshInstance3D
## Every shot in the game. Shots are plain data drawn in one go, because there
## can be a lot of them. The host decides what they hit; everyone else just draws
## them flying. News about them travel with the movement updates. See Game.

enum Kind {
	TURRET,   ## The Gunner's lasers.
	MINIGUN,  ## The Pilot's gun: smaller.
	HOSTILE,
	TITAN,    ## The guns of a titan. They shoot at whoever has shot at it.
}

const LIFETIME := Config.SHOT_LIFETIME
const MAX_BOLTS := 255
const SHIP := 1
const HOSTILES := 2
const ASTEROIDS := 4
const LIMBS := 8  # the arms of the kraken
## In the Gunner's window, shots start this far below the gun, in meters, and are
## on course after TRACER_RISE. Seen from right behind the gun, they would look like
## dots otherwise.
const TRACER_DROP := 1.1
const TRACER_RISE := 120.0
## For each kind: its color, and how thick and long it looks.
const COLORS: Array[Color] = [Color(0.35, 0.85, 1.0), Color(1.0, 0.86, 0.45), Color(1.0, 0.32, 0.16), Color(0.22, 1.0, 0.34)]
const SIZES: Array[Vector3] = [Vector3.ONE, Vector3(0.5, 0.5, 0.6), Vector3.ONE, Vector3(5.0, 5.0, 4.5)]

## What a shot has hit, and the color of the sparks.
enum Spark { HULL, SHIELD, ROCK, FLESH }
const SPARKS: Array[Color] = [Color(1.0, 0.7, 0.35), Color(0.4, 0.8, 1.0), Color(0.75, 0.68, 0.6), Color(0.35, 1.0, 0.75)]

class Bolt:
	var id: int
	var position: Vector3
	var velocity: Vector3
	var kind: Kind
	var damage: float
	## Host only: whether it is meant for our ship.
	var at_ship := false
	var age := 0.0
	## Which way it points, with the thickness and length for its kind.
	var shape: Basis

var _bolts: Array[Bolt] = []
var _next_id := 1
var _query := PhysicsRayQueryParameters3D.new()
## Host only, what the others have not heard of yet: shots as [id, kind, place, velocity]
## and hits as [id, spark, place].
var _new_shots: Array[Array] = []
var _new_hits: Array[Array] = []
## Host only: what was in the last message, and how many physics steps ago that was. It is
## told once more, because a message can get lost.
var _told_shots: Array[Array] = []
var _told_hits: Array[Array] = []
var _steps_ago := 0
## Everyone else: the last shot that they have heard of.
var _newest := -1
## Whether there are other shots than the last time they were drawn.
var _changed := true


func _ready() -> void:
	set_physics_process(multiplayer.is_server())
	set_process(not multiplayer.is_server() or not Settings.is_headless())
	multimesh.instance_count = MAX_BOLTS
	multimesh.visible_instance_count = 0


## Host only. `at_ship` is for shots of titans, which can be meant for anybody.
func fire(from: Vector3, bolt_velocity: Vector3, kind: Kind, damage: float, at_ship := false) -> void:
	_next_id = (_next_id + 1) & 0xFFFF
	if _add(_next_id, from, bolt_velocity, kind, damage):
		_bolts[-1].at_ship = at_ship or kind == Kind.HOSTILE
		_new_shots.append([_next_id, kind, Game.current.universe.place_of(from), bolt_velocity])


func clear() -> void:
	_bolts.clear()
	forget_news()
	_changed = true


## The middle of the scene has moved. See Universe.
func shift(by: Vector3) -> void:
	for bolt in _bolts:
		bolt.position -= by


## Returns false if there are too many already.
func _add(id: int, from: Vector3, bolt_velocity: Vector3, kind: Kind, damage: float) -> bool:
	if _bolts.size() >= MAX_BOLTS:
		return false
	var bolt := Bolt.new()
	bolt.id = id
	bolt.position = from
	bolt.velocity = bolt_velocity
	bolt.kind = kind
	bolt.damage = damage
	var up := Vector3.UP if absf(bolt_velocity.normalized().y) < 0.99 else Vector3.RIGHT
	bolt.shape = Basis.looking_at(bolt_velocity, up) * Basis.from_scale(SIZES[kind])
	_bolts.append(bolt)
	_changed = true
	match kind:
		Kind.HOSTILE:
			Sfx.play_at("enemy_laser", from.distance_to(Game.current.ship.global_position), -7.0)
		Kind.MINIGUN:
			Sfx.play("minigun", -14.0)
			Game.current.ship.visuals.flash_minigun()
		Kind.TITAN:
			# These can be heard from much farther away.
			Sfx.play_at("cannon", from.distance_to(Game.current.ship.global_position) * 0.5, -3.0)
		_:
			Sfx.play("laser", -11.0)
	return true


## Does nothing if that shot is not flying any more.
func _hit(id: int, at: Vector3, spark: Spark) -> void:
	for i in _bolts.size():
		if _bolts[i].id == id:
			_bolts.remove_at(i)
			_changed = true
			Game.current.effects.show_spark(at, SPARKS[spark])
			return


# --------------------------------------------------------------------- network

func has_news() -> bool:
	return not (_new_shots.is_empty() and _new_hits.is_empty() and _told_shots.is_empty() and _told_hits.is_empty())


func forget_news() -> void:
	_new_shots = []
	_new_hits = []
	_told_shots = []
	_told_hits = []


## Host only: adds the shots and hits since the last message, after the ones that were in it.
func write_news(news: Message) -> void:
	news.put_u8(int(has_news()))
	if has_news():
		news.put_u8(mini(_steps_ago, 255))
		for shots: Array[Array] in [_told_shots, _new_shots]:
			news.put_u8(shots.size())
			for shot in shots:
				news.put_u16(shot[0])
				news.put_u8(shot[1])
				news.put_rough_place(shot[2])
				news.put_vector(shot[3])
		for hits: Array[Array] in [_told_hits, _new_hits]:
			news.put_u8(hits.size())
			for hit in hits:
				news.put_u16(hit[0])
				news.put_u8(hit[1])
				news.put_rough_place(hit[2])
	_told_shots = _new_shots
	_told_hits = _new_hits
	_new_shots = []
	_new_hits = []
	_steps_ago = 0


## Everyone else.
func read_news(news: Message) -> void:
	if news.get_u8() == 0:
		return
	var universe := Game.current.universe
	# The shots from last time have already been flying for a moment.
	for late: float in [news.get_u8() / float(Engine.physics_ticks_per_second), 0.0]:
		for i in news.get_u8():
			var id := news.get_u16()
			var kind := news.get_u8() as Kind
			var from := universe.to_scene(news.get_rough_place(universe.origin))
			var bolt_velocity := news.get_vector()
			if _is_unknown(id):
				_newest = id
				if _add(id, from + bolt_velocity * late, bolt_velocity, kind, 0.0):
					_bolts[-1].age = late
	for twice in 2:
		for i in news.get_u8():
			var id := news.get_u16()
			var spark := news.get_u8() as Spark
			_hit(id, universe.to_scene(news.get_rough_place(universe.origin)), spark)


## Every shot has the next number, and after 65535 they start over.
func _is_unknown(id: int) -> bool:
	var ahead := (id - _newest) & 0xFFFF
	return _newest < 0 or (ahead > 0 and ahead < 0x8000)


# ------------------------------------------------------------------ every frame

## Host only: moves every bolt and checks what it ran into.
func _physics_process(delta: float) -> void:
	_steps_ago += 1
	if _bolts.is_empty():
		return
	var space := get_world_3d().direct_space_state
	for bolt: Bolt in _bolts.duplicate():
		var next := bolt.position + bolt.velocity * delta
		_query.from = bolt.position
		_query.to = next
		_query.collision_mask = (SHIP if bolt.at_ship else HOSTILES | LIMBS) | ASTEROIDS
		var hit := space.intersect_ray(_query)
		bolt.position = next
		if not hit.is_empty():
			_strike(bolt, hit.collider, hit.position, hit.shape)
	_age(delta)


func _process(delta: float) -> void:
	# The host moves bolts in steps, so draw them part of the way to the next one.
	var offset := 0.0
	if multiplayer.is_server():
		offset = (Engine.get_physics_interpolation_fraction() - 1.0) * get_physics_process_delta_time()
	else:
		for bolt in _bolts:
			bolt.position += bolt.velocity * delta
		_age(delta)
	if _bolts.is_empty() and not _changed:
		return
	if _changed:
		_changed = false
		multimesh.visible_instance_count = _bolts.size()
		for i in _bolts.size():
			multimesh.set_instance_color(i, COLORS[_bolts[i].kind])
	# In the Gunner's window, where everything is a drawing, shots are thin lines.
	var window := OutlineView.camera
	var slim := Basis.from_scale(Vector3(0.3, 0.3, 1.0))
	for i in _bolts.size():
		var bolt := _bolts[i]
		var at := bolt.position + bolt.velocity * offset
		if window and bolt.kind == Kind.TURRET:
			at -= window.global_basis.y * TRACER_DROP * maxf(0.0, 1.0 - at.distance_to(window.global_position) / TRACER_RISE)
		multimesh.set_instance_transform(i, Transform3D(bolt.shape * slim if window else bolt.shape, at))


func _age(delta: float) -> void:
	for i in range(_bolts.size() - 1, -1, -1):
		_bolts[i].age += delta
		if _bolts[i].age > LIFETIME:
			_bolts.remove_at(i)
			_changed = true


func _strike(bolt: Bolt, collider: Object, at: Vector3, shape: int) -> void:
	var spark := Spark.HULL
	if collider is PlayerShip:
		var ship := collider as PlayerShip
		var facing := ship.facing_towards(at)
		if ship.shields.raised and ship.shields.charge[facing] >= bolt.damage:
			spark = Spark.SHIELD
		ship.take_damage(bolt.damage, at)
	elif collider is Enemy:
		var enemy := collider as Enemy
		if bolt.kind == Kind.TITAN:
			enemy.take_damage(bolt.damage, false)
		else:
			enemy.take_damage(bolt.damage * Weapons.bonus_against(enemy.contact))
	elif collider is Kraken or collider is Kraken.Limb:
		var from_us := bolt.kind != Kind.TITAN
		collider.call(&"take_damage", bolt.damage * (Weapons.SCANNED_BONUS if from_us else 1.0), from_us)
		spark = Spark.FLESH
	elif collider is Torpedo:
		(collider as Torpedo).take_damage(bolt.damage)
	elif collider is Titan:
		if bolt.kind != Kind.TITAN:
			(collider as Titan).take_damage(bolt.damage, bolt.kind != Kind.HOSTILE)
	elif collider is DroneNest or collider is DroneNest.Part:
		collider.call(&"take_damage", bolt.damage, bolt.kind != Kind.HOSTILE and bolt.kind != Kind.TITAN)
	elif collider is Asteroid or collider is AsteroidCluster.Chunk:
		collider.call(&"hit", shape, bolt.damage, at)
		spark = Spark.ROCK
	_hit(bolt.id, at, spark)
	if _new_hits.size() < MAX_BOLTS:
		_new_hits.append([bolt.id, spark, Game.current.universe.place_of(at)])
