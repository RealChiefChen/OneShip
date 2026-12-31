class_name Dock
extends StaticBody3D
## Something that the ship can dock at: a space station or a titan.
##
## The middle of its opening is at the origin, and +Z points out of it. A barrier of
## energy hangs in the opening. As soon as the ship touches it, the dock takes over and
## brings the ship in. Mission keeps the time, this knows the way, and ui/docking_view.gd
## shows it to the crew.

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

## Collision shapes are the same for everything with the same model, so they are only made once.
static var _shapes := {}

var _doors := 0.0
var _ripple := 100.0
var _ship_was := 0.0
## Whether the doors have already been heard in this phase.
var _heard := false
var _phase := Mission.Phase.FLY

@onready var contact: Contact = $Contact
@onready var _barrier: MeshInstance3D = $Model/Barrier


func _ready() -> void:
	_ship_was = to_local(Game.current.ship.global_position).z
	_move_doors(0.0)


func _process(delta: float) -> void:
	if not contact.is_in_sight():
		_ship_was = INF
		return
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


## What tells it apart from all others. It is the same whenever the ship comes back.
func key() -> String:
	return contact.setup.get("site", "titan %d" % contact.setup.get("look", 0))


# ----------------------------------------------- for each kind of dock to fill in

## Whether a point in space is at least this many meters away from it. Roughly.
func is_clear_of(_point: Vector3, _room: float) -> bool:
	return true


## Where the camera is while the ship is docked, this long after it has come to rest, and
## what it looks at. Both are measured from the opening.
func camera_at(_time: float) -> Vector3:
	return Vector3.ZERO


func camera_target(_time: float) -> Vector3:
	return Vector3.FORWARD


# --------------------------------------------------------- the way in and out

## Whether the ship has just touched the barrier, coming from outside.
func is_entered_by(ship: PlayerShip, delta: float) -> bool:
	var now := to_local(ship.global_position)
	var before := to_local(ship.global_position - (ship.velocity - contact.velocity()) * delta)
	if before.z <= NOSE or now.z > NOSE:
		return false
	var at := before.lerp(now, inverse_lerp(before.z, now.z, NOSE))
	return absf(at.x) < OPENING.x and absf(at.y) < OPENING.y


## Where the ship is this long after it touched the barrier. `from` and `velocity` are
## how it came in, as seen from the dock.
func way_in(from: Transform3D, velocity: Vector3, time: float) -> Transform3D:
	# Fast ships are caught and slow ones are pulled along.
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


## The barrier and the lights that lead to it, all in one color.
static func _light_paints(color: Color) -> Dictionary:
	var barrier := ShaderMaterial.new()
	barrier.shader = preload("res://assets/shaders/barrier.gdshader")
	barrier.set_shader_parameter(&"color", color)
	var buoys := ShaderMaterial.new()
	buoys.shader = preload("res://assets/shaders/buoys.gdshader")
	buoys.set_shader_parameter(&"color", color)
	return {"Barrier": barrier, "Buoys": buoys}


## The barrier and the lights are not solid, and the Gunner does not see them.
func _set_up_lights() -> void:
	for part: MeshInstance3D in [$Model/Barrier, $Model/Buoys]:
		part.layers = OutlineView.HIDDEN_LAYER
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Host only: the shape of a part, so that ships and shots cannot go through its walls.
func _solid(part: String) -> CollisionShape3D:
	var mesh: Mesh = $Model.get_node(part).mesh
	if not _shapes.has(mesh):
		_shapes[mesh] = mesh.create_trimesh_shape()
	var shape := CollisionShape3D.new()
	shape.shape = _shapes[mesh]
	return shape
