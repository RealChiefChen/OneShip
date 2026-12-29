class_name Bolts
extends MultiMeshInstance3D
## Every shot in the game. Shots are plain data drawn in one go, because there
## can be a lot of them. The host decides what they hit; everyone else just draws
## them flying.

enum Kind {
	TURRET,   ## The Gunner's lasers.
	MINIGUN,  ## The Pilot's gun: smaller.
	HOSTILE,
}

const LIFETIME := 2.2
const MAX_BOLTS := 256
const SHIP := 1
const HOSTILES := 2
const ASTEROIDS := 4
## In the Gunner's window, shots start this far below the gun, in meters, and are
## on course after TRACER_RISE. Seen from right behind the gun, they would look like
## dots otherwise.
const TRACER_DROP := 1.1
const TRACER_RISE := 120.0
## For each kind: its color, and how thick and long it looks.
const COLORS: Array[Color] = [Color(0.35, 0.85, 1.0), Color(1.0, 0.86, 0.45), Color(1.0, 0.32, 0.16)]
const SIZES: Array[Vector3] = [Vector3.ONE, Vector3(0.5, 0.5, 0.6), Vector3.ONE]

class Bolt:
	var id: int
	var position: Vector3
	var velocity: Vector3
	var kind: Kind
	var damage: float
	var age := 0.0
	## Which way it points, with the thickness and length for its kind.
	var shape: Basis

var _bolts: Array[Bolt] = []
var _next_id := 1
var _query := PhysicsRayQueryParameters3D.new()
## Whether there are other shots than the last time they were drawn.
var _changed := true


func _ready() -> void:
	set_physics_process(multiplayer.is_server())
	set_process(not multiplayer.is_server() or not Settings.is_headless())
	multimesh.instance_count = MAX_BOLTS
	multimesh.visible_instance_count = 0


## Host only.
func fire(from: Vector3, bolt_velocity: Vector3, kind: Kind, damage: float) -> void:
	_next_id += 1
	var origin := Game.current.universe.origin
	Game.current.broadcast(self, &"_add", [_next_id, origin.cell, origin.inside, from, bolt_velocity, kind, damage])


func clear() -> void:
	_bolts.clear()
	_changed = true


## The middle of the scene has moved. See Universe.
func shift(by: Vector3) -> void:
	for bolt in _bolts:
		bolt.position -= by


## `cell` and `inside` are the origin that the position was measured from.
@rpc("authority", "reliable")
func _add(id: int, cell: Vector3i, inside: Vector3, from: Vector3, bolt_velocity: Vector3, kind: Kind, damage: float) -> void:
	if _bolts.size() >= MAX_BOLTS:
		return
	var bolt := Bolt.new()
	bolt.id = id
	from += Game.current.universe.offset_from(cell, inside)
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
		_:
			Sfx.play("laser", -11.0)


@rpc("authority", "reliable")
func _remove(id: int, cell: Vector3i, inside: Vector3, at: Vector3, spark: Color) -> void:
	for i in _bolts.size():
		if _bolts[i].id == id:
			_bolts.remove_at(i)
			_changed = true
			break
	Game.current.effects.show_spark(at + Game.current.universe.offset_from(cell, inside), spark)


## Host only: moves every bolt and checks what it ran into.
func _physics_process(delta: float) -> void:
	if _bolts.is_empty():
		return
	var space := get_world_3d().direct_space_state
	for bolt: Bolt in _bolts.duplicate():
		var next := bolt.position + bolt.velocity * delta
		_query.from = bolt.position
		_query.to = next
		_query.collision_mask = (SHIP if bolt.kind == Kind.HOSTILE else HOSTILES) | ASTEROIDS
		var hit := space.intersect_ray(_query)
		bolt.position = next
		if not hit.is_empty():
			_strike(bolt, hit.collider, hit.position)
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


func _strike(bolt: Bolt, collider: Object, at: Vector3) -> void:
	var spark := Color(1.0, 0.7, 0.35)
	if collider is PlayerShip:
		var ship := collider as PlayerShip
		var facing := ship.facing_towards(at)
		if ship.shields.raised and ship.shields.charge[facing] >= bolt.damage:
			spark = Color(0.4, 0.8, 1.0)
		ship.take_damage(bolt.damage, at)
	elif collider is Enemy:
		var enemy := collider as Enemy
		enemy.take_damage(bolt.damage * Weapons.bonus_against(enemy.contact))
	elif collider is Torpedo:
		(collider as Torpedo).take_damage(bolt.damage)
	elif collider is Asteroid:
		(collider as Asteroid).take_damage(bolt.damage)
		spark = Color(0.75, 0.68, 0.6)
	var origin := Game.current.universe.origin
	Game.current.broadcast(self, &"_remove", [bolt.id, origin.cell, origin.inside, at, spark])
