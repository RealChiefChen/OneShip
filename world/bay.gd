class_name Bay
extends Node3D
## One docking bay of a space station or a titan: an opening, the hangar behind it, and its doors.
##
## The middle of the opening is at the origin, and +Z points out of it. A barrier of
## energy hangs in the opening. As soon as the ship touches it, the bay takes over and
## brings the ship in. Mission keeps the time, this knows the way, and ui/docking_view.gd
## shows it to the crew.

## What a bay is made of. The model of every dock has one of each.
const PARTS: Array[String] = ["Hangar", "Barrier", "Buoys", "DoorPort0", "DoorPort1", "DoorPort2", "DoorStarboard0", "DoorStarboard1", "DoorStarboard2"]
## Half the width and height of the opening, less the space that a ship needs.
const OPENING := Vector2(46.0, 26.0)
## The nose of the ship touches the barrier when its middle is this far in front of it.
const NOSE := 15.0
## Numbers are not exact. What was right in front of the barrier may be behind it by less than this when one
## looks back at it, and that should not go unnoticed.
const HAIR := 0.05
## Where the ship comes to rest, and where it is let go again.
const BERTH := Vector3(0, -9, -100)
const EXIT := Vector3(0, 0, 200)
const EXIT_SPEED := Config.UNDOCK_SPEED
## Seconds that it takes the ship to get from the barrier to its berth, and for the
## whole way in, until the crew may leave again.
const GLIDE_IN := maxf(Config.DOCK_GLIDE_IN, 0.01)
const DOCK_TIME := Config.DOCK_TIME
## When the doors start to close behind the ship, and how long they take to slide shut. After a short
## pause they push forward, until all leaves lie side by side against the barrier: first the two in
## the middle, and then the others.
const DOORS_CLOSE := 3.5
const DOORS_TIME := 1.7
const DOORS_PAUSE := 0.1
const PUSH_TIME := 1.0
const NEXT_PUSH := 0.25
const ALL_PUSHED := PUSH_TIME + 2.0 * NEXT_PUSH
## On the way out all of that happens the other way round, and they are pulled back faster than they were
## pushed. The ship starts to move when the doors are almost open.
const PULL_SPEED := 1.4
const DOORS_OPEN := ALL_PUSHED / PULL_SPEED + DOORS_PAUSE
const GLIDE_OUT_FROM := DOORS_OPEN + minf(1.1, Config.UNDOCK_TIME * 0.5)
const LEAVE_TIME := DOORS_OPEN + maxf(Config.UNDOCK_TIME, 0.01)
## How wide a leaf of the door is. While they slide, the first one is this far behind the barrier, and
## every other one is farther behind it. In the end nothing fits between them and the barrier.
const LEAF := 19.0
const SLIDES_AT := 6.0
const NEXT_SLIDES := 3.5
const FLAT_AT := 1.35
## For so many seconds one can see rings on the barrier.
const RIPPLES := 12.0
## What can be heard of them: when, which sound, how loud, and its pitch.
const DOOR_SOUNDS := {
	Mission.Phase.DOCKING: [
		[DOORS_CLOSE, "doors", -4.0, 1.0],
		[DOORS_CLOSE + DOORS_TIME + DOORS_PAUSE, "doors", -13.0, 1.5],
		[DOORS_CLOSE + DOORS_TIME + DOORS_PAUSE + PUSH_TIME * 0.93, "lock", -4.0, 1.0],
		[DOORS_CLOSE + DOORS_TIME + DOORS_PAUSE + PUSH_TIME * 0.93 + NEXT_PUSH, "lock", -6.0, 0.92],
		[DOORS_CLOSE + DOORS_TIME + DOORS_PAUSE + PUSH_TIME * 0.93 + 2.0 * NEXT_PUSH, "lock", -7.0, 0.85],
	],
	Mission.Phase.LEAVING: [[0.05, "lock", -8.0, 1.25], [DOORS_OPEN, "doors", -4.0, 1.0]],
}
## From farther away than this, in meters, the fog hides a bay, and nobody can make out doors that are open or
## see what its lamps shine on.
const SEEN_WITHIN := Universe.SIGHT + 50.0
const OPEN_DOORS_SEEN_WITHIN := 500.0
const LAMPS_WITHIN := 500.0

## The station or titan that it belongs to, and which of its bays this is, from 0.
var dock: Dock
var number := 0

## How far the leaves have slid shut, from 0 to 1, and for how many seconds they have been pushing forward.
var _doors := Vector2.ZERO
var _ripple := 100.0
var _ship_was := INF
## How many of DOOR_SOUNDS have been heard in this phase.
var _heard := 0
var _phase := Mission.Phase.FLY
var _barrier: ShaderMaterial


## Puts it together from the parts in the model of its dock.
func build(model: Node3D) -> void:
	for part in PARTS:
		var piece := MeshInstance3D.new()
		piece.name = part
		piece.mesh = (model.get_node(part) as MeshInstance3D).mesh
		piece.layers = Paint.LAMPS_LAYER
		piece.visibility_range_end = SEEN_WITHIN
		add_child(piece)
	# The barrier and the lights that lead to it are not solid, and the Gunner does not see them.
	for part: MeshInstance3D in [$Barrier, $Buoys]:
		part.layers = OutlineView.HIDDEN_LAYER
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_move_doors(Vector2.ZERO)


## `paints` has a material for the name of each part, and one without a name for all others.
func paint(paints: Dictionary) -> void:
	for part in PARTS:
		(get_node(part) as MeshInstance3D).material_override = paints.get(part, paints[""])
	_barrier = $Barrier.material_override.duplicate()  # every bay has rings of its own on it
	$Barrier.material_override = _barrier


func lamps() -> Array[OmniLight3D]:
	return [$FrontLight, $BackLight]


func _process(delta: float) -> void:
	var ship := to_local(Game.current.ship.shown().origin)
	var away := ship.length()
	for lamp in lamps():
		lamp.visible = away < LAMPS_WITHIN
	if away > SEEN_WITHIN:
		_ship_was = INF
		return
	var mission := Game.current.mission
	var time := mission.shown_clock
	var phase := mission.phase if mission.docking_bay() == self else Mission.Phase.FLY
	var doors := doors_at(phase, time)
	if doors != _doors:
		if _doors.y < PUSH_TIME and doors.y >= PUSH_TIME and phase == Mission.Phase.DOCKING:
			_touch_barrier(Vector2.ZERO, 0.4)  # the two in the middle have reached it
		_move_doors(doors)
	if phase != _phase:
		_phase = phase
		_heard = 0
	var sounds: Array = DOOR_SOUNDS.get(phase, [])
	while _heard < sounds.size() and time >= sounds[_heard][0]:
		if time < sounds[_heard][0] + 0.5:  # not if somebody has just arrived
			Sfx.play(sounds[_heard][1], sounds[_heard][2], sounds[_heard][3])
		_heard += 1

	# Rings spread from wherever the ship goes through the barrier.
	if _ripple < RIPPLES:
		_ripple += delta
		_barrier.set_shader_parameter(&"ripple_age", _ripple)
	var side := ship.z + (-NOSE if ship.z < _ship_was else NOSE)  # its nose, going either way
	var was := _ship_was + (-NOSE if ship.z < _ship_was else NOSE)
	if side * was <= 0.0 and side != was and absf(ship.x) < 54.0 and absf(ship.y) < 30.0 and absf(ship.z - _ship_was) < 100.0:
		_touch_barrier(Vector2(ship.x, ship.y))
		Sfx.play_at("barrier", Game.current.ship.global_position.distance_to(to_global(Vector3(ship.x, ship.y, 0))), -3.0)
	_ship_was = ship.z


# --------------------------------------------------------- the way in and out

## Whether the ship has just touched the barrier, coming from outside.
func is_entered_by(ship: PlayerShip, delta: float) -> bool:
	var now := to_local(ship.global_position)
	var before := to_local(ship.global_position - (ship.velocity - dock.contact.velocity()) * delta)
	if now.z > NOSE or before.z <= NOSE - HAIR or before.z <= now.z:
		return false
	var at := before.lerp(now, clampf(inverse_lerp(before.z, now.z, NOSE), 0.0, 1.0))
	return absf(at.x) < OPENING.x and absf(at.y) < OPENING.y


## Where the ship is this long after it touched the barrier. `from` and `velocity` are
## how it came in, as seen from the bay.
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


# ----------------------------------------------------------------------- the doors

## Where the doors are at some time in a phase: how far they have slid shut, from 0 to 1, and for how
## many seconds they have been pushing forward.
static func doors_at(phase: Mission.Phase, time: float) -> Vector2:
	match phase:
		Mission.Phase.DOCKING:
			var closing := time - DOORS_CLOSE
			return Vector2(smoothstep(0.0, DOORS_TIME, closing), clampf(closing - DOORS_TIME - DOORS_PAUSE, 0.0, ALL_PUSHED))
		Mission.Phase.DOCKED:
			return Vector2(1.0, ALL_PUSHED)
		Mission.Phase.LEAVING:
			return Vector2(1.0 - smoothstep(0.0, DOORS_TIME, time - DOORS_OPEN), clampf(ALL_PUSHED - time * PULL_SPEED, 0.0, ALL_PUSHED))
	return Vector2.ZERO


## Three leaves on each side slide out from behind the wall, one behind the other. Then they push forward
## to where they are side by side.
func _move_doors(doors: Vector2) -> void:
	_doors = doors
	# As long as they are behind the wall, they are not in the way of any light, and hardly anybody sees them.
	var is_open := doors.x <= 0.0
	for k in 3:
		for leaf: MeshInstance3D in [get_node("DoorPort%d" % k), get_node("DoorStarboard%d" % k)]:
			leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if is_open else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			leaf.visibility_range_end = OPEN_DOORS_SEEN_WITHIN if is_open else SEEN_WITHIN
		place_leaves(get_node("DoorPort%d" % k), get_node("DoorStarboard%d" % k), k, doors)


## The same for one of them on each side, counted from the middle. The space bar uses this as well.
static func place_leaves(port: Node3D, starboard: Node3D, k: int, doors: Vector2) -> void:
	var x := lerpf(63.5, LEAF * (k + 0.5), doors.x)
	# It starts slowly and stops when it hits the frame.
	var push := pow(clampf((doors.y - NEXT_PUSH * k) / PUSH_TIME, 0.0, 1.0), 1.8)
	var z := -lerpf(SLIDES_AT + NEXT_SLIDES * k, FLAT_AT, push)
	port.position = Vector3(-x, 0.0, z)
	starboard.position = Vector3(x, 0.0, z)


## Rings spread over the barrier from there.
func _touch_barrier(at: Vector2, strength := 1.0) -> void:
	_ripple = 0.0
	_barrier.set_shader_parameter(&"ripple_age", 0.0)
	_barrier.set_shader_parameter(&"ripple_middle", at)
	_barrier.set_shader_parameter(&"ripple_strength", strength)
