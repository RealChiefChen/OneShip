class_name KrakenArms
extends MeshInstance3D
## The arms of the kraken. In every frame this works out where the joints of all ten are, and
## the shader bends the skin around them, see kraken.gdshaderinc.
##
## Everybody does that alone. The arms look the same for everyone, give or take a few meters,
## because they only depend on the time and on where the ship is.
##
## When it holds the ship, two arms wind around it, one around each end. The two long ones reach
## around all of that and curl up behind it. Every one of them has space of its own, because an arm
## that is stuck in another one looks as if it had been cut in half.
##
## Everything here is seen from the kraken: its mouth is at the origin and opens towards -Z.

const ARMS := 10
## Points along each arm. The shader has the same number.
const JOINTS := 16
## These two are longer than the others and end in a club.
const LONG: Array[int] = [0, 5]
const LENGTH := 620.0
const LONG_LENGTH := 930.0
## The arms grow out of a ring around the mouth: how wide it is, and how deep in the head.
const ROOTS := 74.0
const ROOT_DEPTH := 14.0

## The ones that wind around the ship: the end of it that is closer to the mouth, or the other one.
const COILS := {2: -1.0, 7: 1.0}
## A coil begins at this joint. It is so many turns long, keeps that far from the middle of the ship and
## moves on by so many meters with every turn. Both of them wind away from the mouth, or an arm would
## have to go through its own coil. The skin keeps a distance from the middle that the ship fits into,
## no matter which way it is turned.
const COIL_FROM := 6
const TURNS := 1.4
const COIL_AT := 16.0
const PITCH := 21.0
const CLEARANCE := 20.0
## The long ones curl up behind the ship from this joint on: how far behind the middle of the ship
## and how far to the side the bend is, how wide it is, and how far it goes in radians.
const CURL_FROM := 11
const CURL_AT := Vector2(54.0, 38.0)
const CURL_RADIUS := 46.0
const CURL := 2.0
## An arm that has farther to go than it is long gets longer, and one that does not have to go far
## gets shorter. This is how much longer than the direct way it still is then.
const SLACK := 1.25
const MORE_SLACK := 70.0
## They hold on to the ship until it is this close to the mouth, and have let go of it at the other
## distance. From then on, all of them close around the beak.
const LETS_GO := Vector2(120.0, 75.0)
## The back of an arm turns by this much at most from one joint to the next, in radians. With a lot
## more than that, the skin would be wrung like a towel.
const MOST_TWIST := 0.7

## 0 while the arms trail behind, 1 when they are spread wide around the mouth.
var spread := 0.0
## How firmly they hold on to `prey`, 0 to 1.
var grip := 0.0
var prey := Vector3(0, 0, -300)
## How much they wave, and how fast.
var waving := 1.0
var pace := 0.7

## Where the joints are, one arm after the other, and which way the back of the arm is there.
var joints := PackedVector4Array()
var backs := PackedVector4Array()

var _outwards := PackedVector3Array()
var _phase := 0.0


func _init() -> void:
	joints.resize(ARMS * JOINTS)
	backs.resize(ARMS * JOINTS)
	for arm in ARMS:
		var angle := TAU * arm / ARMS  # the large eyes are in between
		_outwards.append(Vector3(cos(angle), sin(angle), 0.0))


func joint(arm: int, number: int) -> Vector3:
	var at := joints[arm * JOINTS + number]
	return Vector3(at.x, at.y, at.z)


## How thick an arm is, from 0 at its root to 1 at its tip, as a radius in meters. The same as in
## tools/build_kraken.py.
static func thickness(arm: int, along: float) -> float:
	if not arm in LONG:
		return 22.0 * pow(1.0 - along, 0.8) + 1.2
	if along < 0.76:
		return 14.0 * pow(1.0 - along, 0.55) + 1.2
	return 1.2 + 17.0 * pow(sin(PI * clampf((along - 0.70) / 0.30, 0.0, 1.0)), 0.8)


## Moves the arms on.
func pose(delta: float) -> void:
	_phase = fposmod(_phase + delta * pace, TAU * 100.0)
	var away := prey.distance_to(Kraken.MOUTH)
	var hold := grip * smoothstep(LETS_GO.y, LETS_GO.x, away)
	var cage := grip - hold
	var free := PackedVector3Array()
	var held := PackedVector3Array()
	var facing := PackedVector3Array()
	free.resize(JOINTS)
	held.resize(JOINTS)
	facing.resize(JOINTS)
	for arm in ARMS:
		_reach_out(arm, cage, free)
		var share := hold
		if share > 0.0:
			if COILS.has(arm):
				_wind_around(arm, held, facing)
			elif arm in LONG:
				_curl_behind(arm, held, facing)
			else:
				share = 0.0
		if share > 0.0:
			for k in range(1, JOINTS):
				free[k] = free[k].lerp(held[k], share * smoothstep(0.0, 0.2, float(k) / (JOINTS - 1)))
		_turn_skin(arm, free, facing, share)


## An arm that has nothing to hold on to: it trails behind or is spread wide, and waves.
func _reach_out(arm: int, cage: float, into: PackedVector3Array) -> void:
	var out := _outwards[arm]
	var side := Vector3(-out.y, out.x, 0.0)
	var length := LONG_LENGTH if arm in LONG else LENGTH
	var wide := lerpf(spread, 0.45, cage)
	# Neighbors wave almost together, so that they do not get in each other's way.
	var own := arm * TAU / ARMS + 0.12 * sin(arm * 2.3)
	var at := Vector3(out.x * ROOTS, out.y * ROOTS * 0.9, ROOT_DEPTH)
	into[0] = at
	for k in range(1, JOINTS):
		var share := (k - 0.5) / (JOINTS - 1)
		var wave := _phase - share * 5.4 + own
		var swing := (0.14 + 0.46 * share) * waving * (1.0 - 0.6 * cage)
		var outwards := lerpf(0.34 - 0.24 * share, 1.30 - 1.45 * share, wide) - cage * 0.62 * smoothstep(0.15, 0.6, share)
		var way := (out * (outwards + cos(wave * 0.8 + 1.0) * swing * 0.8)
			+ side * sin(wave) * swing
			+ Vector3(0, 0, -lerpf(1.0, 0.30 + 0.80 * share, wide))).normalized()
		# The joints are closer together towards the tip, where the arm bends the most.
		at += way * length * lerpf(1.6, 0.4, (k - 1.0) / (JOINTS - 2.0)) / (JOINTS - 1)
		into[k] = at


## The way from the mouth to the ship, and which way that arm is from it.
func _frame(arm: int) -> Array[Vector3]:
	var axis := (prey - Kraken.MOUTH).normalized()
	if axis.z > -0.2:  # it is about to turn around, so its arms do not go through its own head
		axis = Vector3(axis.x, axis.y, -0.2).normalized()
	var out := (_outwards[arm] - axis * _outwards[arm].dot(axis)).normalized()
	return [axis, out]


## Around one end of the ship, closer to it with every turn.
func _wind_around(arm: int, into: PackedVector3Array, facing: PackedVector3Array) -> void:
	var frame := _frame(arm)
	var axis := frame[0]
	var out := frame[1]
	var around := axis.cross(out)
	var begins: float = COIL_AT if COILS[arm] > 0.0 else -COIL_AT - PITCH * TURNS
	# It gets a little tighter and looser all the time.
	var squeeze := 1.0 + 0.05 * sin(_phase * 0.9 + arm)
	for k in range(COIL_FROM, JOINTS):
		var share := float(k - COIL_FROM) / (JOINTS - 1 - COIL_FROM)
		var angle := share * TURNS * TAU
		facing[k] = out * cos(angle) + around * sin(angle)
		var radius := (CLEARANCE + thickness(arm, float(k) / (JOINTS - 1))) * squeeze
		into[k] = prey + axis * (begins + PITCH * TURNS * share) + facing[k] * radius
	_bridge(arm, COIL_FROM, into[COIL_FROM + 1] - into[COIL_FROM], into, facing)


## Past the ship and all that is wound around it, and then around the corner.
func _curl_behind(arm: int, into: PackedVector3Array, facing: PackedVector3Array) -> void:
	var frame := _frame(arm)
	var axis := frame[0]
	var out := frame[1]
	var curl := CURL * (1.0 + 0.06 * sin(_phase * 0.7 + arm))
	for k in range(CURL_FROM, JOINTS):
		var angle := curl * (k - CURL_FROM) / (JOINTS - 1 - CURL_FROM)
		facing[k] = axis * sin(angle) + out * cos(angle)
		into[k] = prey + axis * CURL_AT.x + out * CURL_AT.y + facing[k] * CURL_RADIUS
	_bridge(arm, CURL_FROM, axis, into, facing)


## The part of an arm between its root and the joint where it has got hold of something. It is an arch
## that begins outwards, ends in a given direction and has about the right length.
func _bridge(arm: int, last: int, end: Vector3, into: PackedVector3Array, facing: PackedVector3Array) -> void:
	var out := _outwards[arm]
	var from := Vector3(out.x * ROOTS, out.y * ROOTS * 0.9, ROOT_DEPTH)
	var to := into[last]
	var direct := from.distance_to(to)
	var length := minf((LONG_LENGTH if arm in LONG else LENGTH) * 0.62, direct * SLACK + MORE_SLACK)
	var bulge := 0.55 * sqrt(maxf(length * length - direct * direct, 0.0)) + 0.18 * direct
	var one := from + (out + Vector3(0, 0, -0.55)).normalized() * bulge
	var other := to - end.normalized() * minf(bulge, direct * 0.45)
	for k in last:
		var t := float(k) / last
		var rest := 1.0 - t
		into[k] = from * rest * rest * rest + one * 3.0 * rest * rest * t + other * 3.0 * rest * t * t + to * t * t * t
		facing[k] = out.lerp(facing[last], t)


## Works out which way the back of an arm is at every joint. It follows the bends of the arm, and
## turns towards `facing` as far as it is allowed to, so that the suckers are on the side of the ship.
func _turn_skin(arm: int, line: PackedVector3Array, facing: PackedVector3Array, share: float) -> void:
	var first := arm * JOINTS
	var way := (line[1] - line[0]).normalized()
	var out := _outwards[arm]
	var back := (out - way * out.dot(way)).normalized()
	joints[first] = Vector4(line[0].x, line[0].y, line[0].z, 0.0)
	backs[first] = Vector4(back.x, back.y, back.z, 0.0)
	for k in range(1, JOINTS):
		var next := (line[mini(k + 1, JOINTS - 1)] - line[k - 1]).normalized()
		# Mirrored twice, which carries it around the bend without turning it.
		var step := line[k] - line[k - 1]
		var size := maxf(step.length_squared(), 0.0001)
		var mirrored := back - step * (2.0 * step.dot(back) / size)
		var off := next - (way - step * (2.0 * step.dot(way) / size))
		if off.length_squared() > 0.0001:
			mirrored -= off * (2.0 * off.dot(mirrored) / off.length_squared())
		back = (mirrored - next * mirrored.dot(next)).normalized()
		if share > 0.0:
			var wanted := facing[k] - next * facing[k].dot(next)
			if wanted.length_squared() > 0.01:
				var turn := clampf(back.signed_angle_to(wanted, next), -MOST_TWIST, MOST_TWIST) * share
				back = back.rotated(next, turn)
		way = next
		joints[first + k] = Vector4(line[k].x, line[k].y, line[k].z, 0.0)
		backs[first + k] = Vector4(back.x, back.y, back.z, 0.0)


## Hands the joints to a material that has the shape of the arms.
func show_on(paint: ShaderMaterial) -> void:
	paint.set_shader_parameter(&"joints", joints)
	paint.set_shader_parameter(&"backs", backs)
