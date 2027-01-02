class_name DroneNest
extends StaticBody3D
## A drone nest: a ball of machines around a glowing core, with a swarm of drones around it. Where it
## is and how large its swarm is come from the world seed. The model comes from tools/build_nest.py.
##
## Its drones are the same as everywhere else, see Enemy. They circle around the nest and leave
## everybody alone. When the crew shoots at one of them, or at the nest, all of them attack. The nest
## goes on building new ones until there are as many as before. Once it has been destroyed, it does not
## come back.

## How tough it is, how soon it has built another drone, and how soon it calms down. See config.gd.
const MAX_HEALTH := Config.NEST_HEALTH
const BUILD_TIME := Config.NEST_BUILD_TIME
const FORGETS_AFTER := Config.NEST_FORGETS_AFTER
## No drone gets farther away from the middle than this while it is calm. Nothing else is there.
const SWARM_REACH := Config.NEST_RINGS.y + 45.0
## The drones are out while the ship is closer than this, and gone when it is farther away than the
## other distance. Nobody can tell from there.
const OUT_WITHIN := Universe.NOTICED_WITHIN + 350.0
const IN_BEYOND := Universe.NOTICED_WITHIN + 1250.0
## Host only: how often it looks after its swarm, in seconds.
const LOOK_EVERY := 0.5
## A ball around all of it that ships and shots cannot go through, except for the rings.
const SOLID_RADIUS := 32.0
## How fast the rings turn, in radians per second, and how much faster when it is angry.
const RING_SPEED := Vector2(0.11, 0.17)
const CALM_LIGHT := Color(0.25, 0.80, 1.0)
const ANGRY_LIGHT := Color(1.0, 0.34, 0.10)

static var _paints := {}

var health := MAX_HEALTH
## How many drones there are when none is missing.
var swarm := 0

## Host only: the contact ids of the drones that are out, how many are missing, and how long until there
## is one more.
var _drones: Array[int] = []
var _missing := 0
var _build_timer := BUILD_TIME
var _look_timer := 0.0
var _is_out := false
var _since_hit := INF
## How angry it looks, 0 to 1.
var _rage := 0.0

@onready var contact: Contact = $Contact
@onready var _core: MeshInstance3D = $Core
@onready var _light: OmniLight3D = $Light
@onready var _ring_a: MeshInstance3D = $Model/RingA
@onready var _ring_b: MeshInstance3D = $Model/RingB


## A ring that turns needs a body of its own. Shots at it are shots at the nest.
class Part:
	extends StaticBody3D
	var nest: DroneNest

	func take_damage(amount: float, by_crew := true) -> void:
		nest.take_damage(amount, by_crew)


func _ready() -> void:
	swarm = contact.setup.get("swarm", 5)
	contact.setup.patrol = contact.setup.get("site", "Nest %d" % contact.id)
	contact.description = "Drone nest, It holds %d drones. Only attacks when provoked." % swarm
	_ring_b.reparent(_ring_a)  # the inner ring carries the outer one
	var core: ShaderMaterial = _core.material_override.duplicate()  # it can be angry while others are calm
	_core.material_override = core
	for part: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		part.visibility_range_end = Universe.SIGHT + 50.0  # the fog hides it long before
	set_physics_process(multiplayer.is_server())
	if multiplayer.is_server():
		_make_solid()
		var known: Dictionary = Game.current.encounters.nests.get(contact.setup.patrol, {})
		_missing = known.get("missing", 0)
		health = known.get("health", MAX_HEALTH)
	_show_angry(contact.setup.get("angry", false))
	_rage = float(is_angry())
	_paint()


func _exit_tree() -> void:
	if not Settings.is_headless():
		Sfx.loop("nest", false)


func _make_solid() -> void:
	var ball := SphereShape3D.new()
	ball.radius = SOLID_RADIUS
	var shape := CollisionShape3D.new()
	shape.shape = ball
	add_child(shape)
	for ring in [_ring_a, _ring_b]:
		var part := Part.new()
		part.nest = self
		part.collision_layer = collision_layer
		part.collision_mask = 0
		var solid := CollisionShape3D.new()
		solid.shape = ring.mesh.create_trimesh_shape()
		part.add_child(solid)
		ring.add_child(part)


# ------------------------------------------------------------------ temper

func is_angry() -> bool:
	return contact.kind == Contact.Kind.HOSTILE


## Host only. Only what the crew does to it counts.
func take_damage(amount: float, by_crew := true) -> void:
	if health <= 0.0 or not by_crew:
		return
	_since_hit = 0.0
	Enemy.raise_alarm(contact)
	health -= amount
	if health <= 0.0:
		Game.current.mission.count_kill(contact)
		Game.current.broadcast(self, &"_fall_apart", [])
		Game.current.universe.take(contact)
		Game.current.despawn(contact, true)


## Everyone: small explosions all over it, before the large one.
@rpc("authority", "reliable")
func _fall_apart() -> void:
	for i in 9:
		var out := Vector3(randfn(0.0, 1.0), randfn(0.0, 1.0), randfn(0.0, 1.0)).normalized()
		Game.current.effects.show_explosion(global_position + out * randf_range(18.0, 50.0), randf_range(12.0, 26.0), Color(1.0, 0.62, 0.28))


@rpc("authority", "reliable")
func _show_angry(angry: bool) -> void:
	contact.setup.angry = angry  # for players who join later
	if angry != is_angry():
		contact.kind = Contact.Kind.HOSTILE if angry else Contact.Kind.NEST
		Game.current.update_lists()


# ------------------------------------------------------------------- swarm

func _physics_process(delta: float) -> void:
	_since_hit += delta
	_look_timer -= delta
	if _look_timer <= 0.0 and not is_queued_for_deletion():
		_look_timer = LOOK_EVERY
		_look_after_swarm()


## Lets the drones out when the ship comes closer, takes them in when it is gone, and builds new ones.
func _look_after_swarm() -> void:
	var game := Game.current
	var away := contact.distance_to_ship()
	var is_somebody_angry := false
	for id: int in _drones.duplicate():
		var drone := game.contact(id)
		if drone == null:
			_drones.erase(id)
			_missing += 1
		elif drone.distance_to_ship() > IN_BEYOND and away > IN_BEYOND:
			_drones.erase(id)
			game.despawn(drone, false)
		else:
			is_somebody_angry = is_somebody_angry or drone.kind == Contact.Kind.HOSTILE
	if not _is_out and away < OUT_WITHIN:
		_is_out = true
		for i in swarm - _missing:
			_let_out(i, false)
	elif _is_out and away > IN_BEYOND and _drones.is_empty():
		_is_out = false
	if _missing > 0:
		_build_timer -= LOOK_EVERY
		if _build_timer <= 0.0:
			_build_timer = BUILD_TIME
			_missing -= 1
			if _is_out:
				_let_out(randi() % swarm, true)
	if is_angry() and not is_somebody_angry and _since_hit > FORGETS_AFTER:
		game.broadcast(self, &"_show_angry", [false])
	game.encounters.nests[contact.setup.patrol] = {"missing": _missing, "health": health}


## One more drone. It is somewhere on its way around the nest, or comes out of one of the ports.
func _let_out(seat: int, is_new: bool) -> void:
	var out := Vector3(randfn(0.0, 1.0), randfn(0.0, 1.0), randfn(0.0, 1.0)).normalized()
	var ring := Enemy.ring_of(contact.setup.get("look", 0), seat)
	var at := out * 24.0 if is_new else Orbit.outwards(out * 100.0, ring.normalized()) * ring.length()
	var way := out if is_new else ring.normalized().cross(at).normalized()
	var facing := Basis.looking_at(way, Vector3.UP if absf(way.y) < 0.95 else Vector3.RIGHT)
	var drone := Game.current.spawn("drone", Transform3D(facing, global_position + at), {
		"way": way * 20.0, "patrol": contact.setup.patrol, "nest": contact.id, "ring": ring, "angry": is_angry()})
	_drones.append(drone.id)


# ------------------------------------------------------------------- looks

func _process(delta: float) -> void:
	if not contact.is_in_sight():
		if not Settings.is_headless():
			Sfx.loop("nest", false)
		return
	# Ships and shots can hit the rings, so they have to be in the same place for everyone.
	var time := Game.current.shown_time()
	_ring_a.rotation.x = fposmod(time * RING_SPEED.x, TAU)
	_ring_b.rotation.y = fposmod(time * RING_SPEED.y, TAU)
	var was := _rage
	_rage = move_toward(_rage, float(is_angry()), delta * 1.2)
	if (was > 0.5) != (_rage > 0.5):
		_paint()
	(_core.material_override as ShaderMaterial).set_shader_parameter(&"rage", _rage)
	_light.light_color = CALM_LIGHT.lerp(ANGRY_LIGHT, _rage)
	_light.light_energy = 5.0 + sin(time * lerpf(1.8, 9.0, _rage)) * lerpf(0.5, 1.6, _rage)
	if not Settings.is_headless():
		var near := contact.distance_to_ship()
		Sfx.loop("nest", near < 900.0 and not Game.current.mission.is_docked(), -14.0 - near / 28.0, 1.0 + 0.25 * _rage)


## The strips of light have another color when it is angry. All nests share the paint.
func _paint() -> void:
	var tint := ANGRY_LIGHT if _rage > 0.5 else CALM_LIGHT
	if not _paints.has(tint):
		_paints[tint] = Paint.tinted($Model/Shell.mesh.surface_get_material(0), {"glow": tint})
	for part: MeshInstance3D in [$Model/Shell, _ring_a, _ring_b]:
		part.material_override = _paints[tint]
