class_name SpaceStation
extends StaticBody3D
## A space station that the ship can dock at. Where it stands, what it is called and
## what it looks like all come from the world seed.
##
## The middle of its opening is at the origin, and +Z points out of it. A barrier of
## energy hangs in the opening. As soon as the ship touches it, the station takes over
## and brings the ship in. Mission keeps the time, this knows the way, and
## ui/docking_view.gd shows it to the crew. The model comes from
## tools/build_station.py.

## Half the width and height of the opening, less the space that a ship needs.
const OPENING := Vector2(46.0, 26.0)
## The nose of the ship touches the barrier when its middle is this far in front of it.
const NOSE := 15.0
## Where the ship comes to rest, and where it is let go again.
const BERTH := Vector3(0, -9, -100)
const EXIT := Vector3(0, 0, 200)
const EXIT_SPEED := 45.0
## Seconds that it takes the ship to get from the barrier to its berth, and for the
## whole way in, until the crew may leave again.
const GLIDE_IN := 5.0
const DOCK_TIME := 8.4
## When the doors start to close behind the ship, and how long they take.
const DOORS_CLOSE := 3.5
const DOORS_TIME := 1.7
## On the way out the ship starts to move when the doors are almost open.
const GLIDE_OUT_FROM := 1.1
const LEAVE_TIME := 6.2

## Things that not every station has, and the chance that this one does.
const EXTRAS := {"Ring": 0.85, "Tower": 0.75, "Tanks": 0.6, "Solar": 0.7}
## Parts that a ship can run into, apart from those.
const ALWAYS_SOLID: Array[String] = ["Hangar", "Core"]
## Parts that do not move, so the light of the lamps in the hangar can be a part of their paint.
const UNDER_LAMPS: Array[String] = ["Hangar", "Core", "Tower", "Tanks", "Solar"]
## Paint and light for each kind of station.
const LIVERIES: Array[Array] = [
	[Color(0.94, 0.48, 0.14), Color(0.25, 0.80, 1.00)],
	[Color(0.90, 0.22, 0.20), Color(0.40, 0.95, 0.85)],
	[Color(0.22, 0.62, 0.90), Color(0.62, 0.70, 1.00)],
	[Color(0.95, 0.76, 0.20), Color(0.35, 0.95, 0.60)],
	[Color(0.60, 0.40, 0.90), Color(0.95, 0.60, 1.00)],
]
const NAMES: Array[String] = [
	"Kestrel", "Haven", "Meridian", "Lantern", "Osprey", "Harbor", "Solace", "Ironwood", "Tidewater", "Beacon Hill", "Halcyon",
	"Juniper", "Northlight", "Quarry", "Saltmarsh", "Verity", "Windmill", "Ember", "Farpoint", "Gossamer", "Larkspur", "Mirador",
]

## Collision shapes are the same for every station, so they are only made once.
static var _shapes := {}
static var _paints := {}

var _doors := 0.0
var _ripple := 100.0
var _ship_was := 0.0
var _turn_speed := 0.03
## Whether the doors have already been heard in this phase.
var _heard := false
var _phase := Mission.Phase.FLY

@onready var contact: Contact = $Contact
@onready var _barrier: MeshInstance3D = $Model/Barrier
@onready var _ring: MeshInstance3D = $Model/Ring


func _ready() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = contact.setup.get("look", 0)
	contact.display_name = "%s Station" % NAMES[dice.randi() % NAMES.size()]
	contact.description = "A place to dock. Fly through the barrier to go in."
	_turn_speed = dice.randf_range(0.02, 0.05) * (1.0 if dice.randf() < 0.5 else -1.0)
	_paint(LIVERIES[dice.randi() % LIVERIES.size()])
	var solid := ALWAYS_SOLID.duplicate()
	for part: String in EXTRAS:
		var has_it: bool = dice.randf() < EXTRAS[part]
		$Model.get_node(part).visible = has_it
		if has_it:
			solid.append(part)
	if multiplayer.is_server():
		_make_solid(solid)
	for part: MeshInstance3D in $Model.get_children():
		part.visibility_range_end = 2600.0  # the fog hides it long before
	_ship_was = to_local(Game.current.ship.global_position).z
	_move_doors(0.0)


func _process(delta: float) -> void:
	if contact.distance_to_ship() > Universe.SIGHT:
		_ship_was = INF
		return
	# Ships and shots can hit the ring, so it has to be in the same place for everyone.
	_ring.rotation.z = fposmod(_turn_speed * Game.current.shown_time(), TAU)
	var mission := Game.current.mission
	var time := mission.shown_clock
	var here := mission.dock_id == contact.id
	var shut := 0.0
	if here and mission.phase == Mission.Phase.DOCKING:
		shut = smoothstep(0.0, 1.0, (time - DOORS_CLOSE) / DOORS_TIME)
	elif here and mission.phase == Mission.Phase.DOCKED:
		shut = 1.0
	elif here and mission.phase == Mission.Phase.LEAVING:
		shut = 1.0 - smoothstep(0.0, 1.0, time / DOORS_TIME)
	if shut != _doors:
		_move_doors(shut)
	if here and mission.phase != _phase:
		_heard = false
	_phase = mission.phase if here else Mission.Phase.FLY
	if not _heard and (_phase == Mission.Phase.LEAVING or (_phase == Mission.Phase.DOCKING and time > DOORS_CLOSE)):
		_heard = true
		Sfx.play("doors", -4.0)

	# Rings spread from wherever the ship goes through the barrier.
	_ripple += delta
	var ship := to_local(Game.current.ship.shown().origin)
	var side := ship.z + (-NOSE if ship.z < _ship_was else NOSE)  # its nose, going either way
	var was := _ship_was + (-NOSE if ship.z < _ship_was else NOSE)
	if side * was <= 0.0 and side != was and absf(ship.x) < 54.0 and absf(ship.y) < 30.0 and absf(ship.z - _ship_was) < 100.0:
		_ripple = 0.0
		_barrier.set_instance_shader_parameter(&"ripple_middle", Vector2(ship.x, ship.y))
		Sfx.play_at("barrier", Game.current.ship.global_position.distance_to(to_global(Vector3(ship.x, ship.y, 0))), -3.0)
	_ship_was = ship.z
	_barrier.set_instance_shader_parameter(&"ripple_age", _ripple)


# --------------------------------------------------------- the way in and out

## Whether the ship has just touched the barrier, coming from outside.
func is_entered_by(ship: PlayerShip, delta: float) -> bool:
	var now := to_local(ship.global_position)
	var before := to_local(ship.global_position - ship.velocity * delta)
	if before.z <= NOSE or now.z > NOSE:
		return false
	var at := before.lerp(now, inverse_lerp(before.z, now.z, NOSE))
	return absf(at.x) < OPENING.x and absf(at.y) < OPENING.y


## Where the ship is this long after it touched the barrier. `from` and `velocity` are
## how it came in, as seen from the station.
func way_in(from: Transform3D, velocity: Vector3, time: float) -> Transform3D:
	# The station catches fast ships and pulls slow ones along.
	var start := Vector3(clampf(velocity.x, -8.0, 8.0), clampf(velocity.y, -8.0, 8.0), clampf(velocity.z, -40.0, -22.0))
	var share := clampf(time / GLIDE_IN, 0.0, 1.0)
	var at := _curve(from.origin, start * GLIDE_IN, BERTH, Vector3.ZERO, share)
	# It may come in backwards as well.
	var straight := Basis.IDENTITY if from.basis.z.z > 0.0 else Basis(Vector3.UP, PI)
	var turned := from.basis.get_rotation_quaternion().slerp(straight.get_rotation_quaternion(), smoothstep(0.0, 0.75, share))
	return global_transform * Transform3D(Basis(turned), at)


## The ship at its berth, already turned around.
func berth() -> Transform3D:
	return global_transform * Transform3D(Basis(Vector3.UP, PI), BERTH)


func way_out(time: float) -> Transform3D:
	var seconds := LEAVE_TIME - GLIDE_OUT_FROM
	var share := clampf((time - GLIDE_OUT_FROM) / seconds, 0.0, 1.0)
	return global_transform * Transform3D(Basis(Vector3.UP, PI), _curve(BERTH, Vector3.ZERO, EXIT, Vector3.BACK * EXIT_SPEED * seconds, share))


## A smooth line from one point to another that starts and ends in given directions.
static func _curve(from: Vector3, start: Vector3, to: Vector3, end: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return from * (2.0 * t3 - 3.0 * t2 + 1.0) + start * (t3 - 2.0 * t2 + t) + to * (3.0 * t2 - 2.0 * t3) + end * (t3 - t2)


# ----------------------------------------------------------------------- looks

## Three leaves on each side slide out from behind the wall, one behind the other.
func _move_doors(shut: float) -> void:
	_doors = shut
	for k in 3:
		var x := lerpf(63.5, 9.4 + 18.0 * k, shut)
		$Model.get_node("DoorStarboard%d" % k).position = Vector3(x, 0, -6.0 - 3.5 * k)
		$Model.get_node("DoorPort%d" % k).position = Vector3(-x, 0, -6.0 - 3.5 * k)


## Gives the station its own colors. Stations with the same ones share the paint.
func _paint(livery: Array) -> void:
	if not _paints.has(livery):
		var plain := Paint.tinted($Model/Hangar.mesh.surface_get_material(0), {"accent": livery[0], "glow": livery[1]})
		var barrier := ShaderMaterial.new()
		barrier.shader = preload("res://assets/shaders/barrier.gdshader")
		barrier.set_shader_parameter(&"color", livery[1])
		var buoys := ShaderMaterial.new()
		buoys.shader = preload("res://assets/shaders/buoys.gdshader")
		buoys.set_shader_parameter(&"color", livery[1])
		_paints[livery] = {"": plain, "lamps": Paint.with_lamps(plain, [$FrontLight, $BackLight]), "Barrier": barrier, "Buoys": buoys}
	var paints: Dictionary = _paints[livery]
	for part: MeshInstance3D in $Model.get_children():
		if part.name in UNDER_LAMPS:
			part.material_override = paints.lamps
			part.layers = Paint.LAMPS_LAYER
		else:
			part.material_override = paints.get(String(part.name), paints[""])
	for part: MeshInstance3D in [$Model/Barrier, $Model/Buoys]:
		part.layers = OutlineView.HIDDEN_LAYER
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Host only: ships and shots cannot go through the walls.
func _make_solid(parts: Array) -> void:
	for part: String in parts:
		if not _shapes.has(part):
			_shapes[part] = $Model.get_node(part).mesh.create_trimesh_shape()
		var shape := CollisionShape3D.new()
		shape.shape = _shapes[part]
		if part == "Ring":  # it turns, so it needs a body of its own
			var body := StaticBody3D.new()
			body.collision_layer = collision_layer
			body.collision_mask = 0
			body.add_child(shape)
			_ring.add_child(body)
		else:
			add_child(shape)
