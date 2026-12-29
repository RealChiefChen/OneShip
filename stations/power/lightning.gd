class_name Lightning
extends MeshInstance3D
## Lightning around the reactor's orb.
##
## `intensity` decides how much there is. Near zero a small arc crawls over the
## orb now and then. As it rises there are more of them, then bolts that jump to
## the rings and the electrodes, and near the top they strike the chamber walls.

const ORB := 1.36
const MAX_BOLTS := 26
const STEPS := 13
## How often each bolt changes shape, in seconds.
const FLICKER := 0.045

enum Kind { CRAWL, RING, ELECTRODE, WALL }

class Bolt:
	var kind: Kind
	var from: Vector3
	var to: Vector3
	var bulge: float
	var width: float
	var life: float
	var age := 0.0
	var next_shape := 0.0
	var jitter := PackedVector3Array()

## 0 to 1. Set by reactor_view.gd from the power being made.
var intensity := 0.5

var _bolts: Array[Bolt] = []
var _wait := 0.0
var _mesh := ArrayMesh.new()


func _ready() -> void:
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## How much light the bolts are giving off right now.
func glow() -> float:
	var total := 0.0
	for bolt in _bolts:
		total += _brightness(bolt) * bolt.width * 8.0
	return total


func _process(delta: float) -> void:
	for i in range(_bolts.size() - 1, -1, -1):
		_bolts[i].age += delta
		if _bolts[i].age >= _bolts[i].life:
			_bolts.remove_at(i)

	# New bolts arrive at random: about one a second at the bottom of the range,
	# more than ninety a second at the top.
	_wait -= delta
	while _wait <= 0.0 and intensity > 0.0:
		_wait += -log(maxf(randf(), 0.001)) / lerpf(1.2, 95.0, pow(intensity, 1.7))
		if _bolts.size() < MAX_BOLTS:
			_bolts.append(_new_bolt())
	_rebuild(delta)


func _new_bolt() -> Bolt:
	var bolt := Bolt.new()
	var start := _random_direction()
	bolt.from = start * ORB
	var roll := randf()
	if roll < (intensity - 0.75) * 0.9:
		bolt.kind = Kind.WALL
		bolt.to = (start + _random_direction() * 0.5).normalized() * randf_range(4.5, 7.0)
		bolt.width = randf_range(0.16, 0.26)
	elif roll < (intensity - 0.45) * 1.1:
		bolt.kind = Kind.ELECTRODE
		var up := 1.0 if start.y > 0.0 else -1.0
		bolt.from = Vector3(start.x * 0.6, up, start.z * 0.6).normalized() * ORB
		bolt.to = Vector3(randf_range(-0.6, 0.6), up * 3.15, randf_range(-0.6, 0.6))
		bolt.width = randf_range(0.14, 0.24)
	elif roll < (intensity - 0.18) * 1.2:
		bolt.kind = Kind.RING
		bolt.to = (start + _random_direction() * 0.7).normalized() * randf_range(1.95, 2.9)
		bolt.width = randf_range(0.09, 0.17)
	else:
		bolt.kind = Kind.CRAWL
		bolt.to = (start + _random_direction() * randf_range(0.5, 1.4)).normalized() * ORB
		bolt.width = randf_range(0.06, 0.12)
	bolt.bulge = randf_range(0.06, 0.45)
	bolt.life = randf_range(0.10, 0.32)
	return bolt


static func _random_direction() -> Vector3:
	return Vector3(randfn(0.0, 1.0), randfn(0.0, 1.0), randfn(0.0, 1.0)).normalized()


func _brightness(bolt: Bolt) -> float:
	var progress := bolt.age / bolt.life
	return (1.0 - progress * progress) * (0.65 + 0.35 * sin(bolt.age * 160.0))


## Builds every bolt as a ribbon that faces the camera.
func _rebuild(delta: float) -> void:
	_mesh.clear_surfaces()
	var camera := get_viewport().get_camera_3d()
	if _bolts.is_empty() or camera == null:
		return
	var eye := to_local(camera.global_position)
	var points := PackedVector3Array()
	var across := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for bolt in _bolts:
		bolt.next_shape -= delta
		if bolt.next_shape <= 0.0:
			bolt.next_shape = FLICKER
			_reshape(bolt)
		var light := _brightness(bolt)
		var first := points.size()
		var previous := bolt.from
		for i in STEPS + 1:
			var at := _point_on(bolt, i)
			var along := _point_on(bolt, i + 1) - at if i < STEPS else at - previous
			var side := along.cross(eye - at).normalized() * bolt.width * (1.0 - 0.45 * i / STEPS)
			points.append_array([at - side, at + side])
			across.append_array([Vector2(0, 0), Vector2(1, 0)])
			var fade := light * (1.0 if i < STEPS else 0.35)
			colors.append_array([Color(fade, fade, fade), Color(fade, fade, fade)])
			if i < STEPS:
				var n := first + i * 2
				indices.append_array([n, n + 1, n + 2, n + 1, n + 3, n + 2])
			previous = at
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = across
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


func _reshape(bolt: Bolt) -> void:
	bolt.jitter.resize(STEPS + 1)
	var reach := bolt.from.distance_to(bolt.to)
	var drift := Vector3.ZERO
	for i in STEPS + 1:
		# Loose in the middle, pinned at both ends.
		var hold := sin(PI * i / STEPS)
		drift = drift * 0.55 + _random_direction() * reach * 0.075
		bolt.jitter[i] = drift * hold


func _point_on(bolt: Bolt, i: int) -> Vector3:
	var along := float(i) / STEPS
	if bolt.kind == Kind.CRAWL:
		# Follow the curve of the orb, arching a little above it.
		var direction := bolt.from.normalized().slerp(bolt.to.normalized(), along)
		return direction * (ORB + bolt.bulge * sin(PI * along)) + bolt.jitter[i] * 0.8
	return bolt.from.lerp(bolt.to, along) + bolt.jitter[i]
