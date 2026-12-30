class_name KrakenArms
extends MeshInstance3D
## The arms of the kraken. In every frame this works out where the joints of all ten are, and
## the shader bends the skin around them, see kraken.gdshaderinc.
##
## Everybody does that alone. The arms look the same for everyone, give or take a few meters,
## because they only depend on the time and on where the ship is.
##
## Everything here is seen from the kraken: its mouth is at the origin and opens towards -Z.

const ARMS := 10
## Points along each arm. The shader has the same number.
const JOINTS := 12
## These two are longer than the others and end in a club.
const LONG: Array[int] = [0, 5]
## The ones that hold the ship, and how wide they coil around it, in meters. The others stay
## spread. The coils go around the line from the mouth to the ship, so that the crew can see
## what is waiting for them at the other end.
const HOLDING := {0: 29.0, 2: 37.0, 5: 33.0, 7: 41.0}
const LENGTH := 620.0
const LONG_LENGTH := 930.0
## The arms grow out of a ring around the mouth: how wide it is, and how deep in the head.
const ROOTS := 74.0
const ROOT_DEPTH := 14.0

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


## Moves the arms on.
func pose(delta: float) -> void:
	_phase = fposmod(_phase + delta * pace, TAU * 100.0)
	var axis := (prey + Vector3(0, 0, -25.0)).normalized()  # out of the mouth and to the ship
	for arm in ARMS:
		var out := _outwards[arm]
		var side := Vector3(-out.y, out.x, 0.0)
		var at := Vector3(out.x * ROOTS, out.y * ROOTS * 0.9, ROOT_DEPTH)
		var back := out
		var is_long := arm in LONG
		var length := LONG_LENGTH if is_long else LENGTH
		var ring: float = HOLDING.get(arm, 0.0)
		var hold := grip if ring > 0.0 else 0.0
		var turn := 1.0 if arm % 2 == 0 else -1.0
		var i := arm * JOINTS
		joints[i] = Vector4(at.x, at.y, at.z, 0.0)
		backs[i] = Vector4(back.x, back.y, back.z, 0.0)
		for k in range(1, JOINTS):
			var share := (k - 0.5) / (JOINTS - 1)
			var wave := _phase - share * 5.4 + arm * 2.13
			var swing := (0.14 + 0.46 * share) * waving
			var way := (out * (lerpf(0.34 - 0.24 * share, 1.30 - 1.45 * share, spread) + cos(wave * 0.8 + arm) * swing * 0.8)
				+ side * sin(wave) * swing
				+ Vector3(0, 0, -lerpf(1.0, 0.30 + 0.80 * share, spread))).normalized()
			if hold > 0.0:
				# First past the mouth to the ship, and around it from there on.
				var from_prey := at - prey
				var beyond := from_prey.dot(axis)
				var aside := from_prey - axis * beyond
				var away := maxf(aside.length(), 1.0)
				aside /= away
				var outwards := clampf((ring - away) / ring, -1.0, 1.0)
				var goal := axis + aside * outwards * 0.8
				if beyond > -35.0:
					goal = axis.cross(aside) * turn + aside * outwards * 1.4 + axis * clampf((ring - 32.0 - beyond) / 40.0, -0.45, 0.45)
				way = way.lerp(goal.normalized(), hold * smoothstep(0.0, 0.22, share)).normalized()
			# The joints are closer together towards the tip, where the arm bends the most.
			at += way * length * (1.6 - 0.12 * (k - 1)) / (JOINTS - 1)
			back = (back - way * back.dot(way)).normalized()
			joints[i + k] = Vector4(at.x, at.y, at.z, 0.0)
			backs[i + k] = Vector4(back.x, back.y, back.z, 0.0)


## Hands the joints to a material that has the shape of the arms.
func show_on(paint: ShaderMaterial) -> void:
	paint.set_shader_parameter(&"joints", joints)
	paint.set_shader_parameter(&"backs", backs)
