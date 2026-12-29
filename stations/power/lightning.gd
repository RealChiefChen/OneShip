class_name Lightning
extends MeshInstance3D
## Lightning around the reactor's orb.
##
## `intensity` decides how much there is. Near zero a small arc crawls over the
## orb now and then. As it rises there are more of them, then bolts that jump to
## the rings and the electrodes, and near the top they strike the chamber walls.
##
## This only decides where the bolts are. The shader gives them their shape.

const ORB := 1.36
## The same as in lightning.gdshader.
const MAX_BOLTS := 26
const STEPS := 13
## How often each bolt changes shape, in seconds.
const FLICKER := 0.045

class Bolt:
	## Its place in the lists for the shader.
	var slot: int
	var width: float
	var life: float
	var age := 0.0
	var next_shape := 0.0

## 0 to 1. Set by reactor_view.gd from the power being made.
var intensity := 0.5

var _bolts: Array[Bolt] = []
var _wait := 0.0
var _free_slots: Array[int] = []
## What the shader knows about each bolt. See lightning.gdshader.
var _starts := PackedVector4Array()
var _ends := PackedVector4Array()
var _shapes := PackedVector4Array()

@onready var _material: ShaderMaterial = material_override


func _ready() -> void:
	mesh = _make_ribbons()
	custom_aabb = AABB(Vector3.ONE * -8.0, Vector3.ONE * 16.0)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_starts.resize(MAX_BOLTS)
	_ends.resize(MAX_BOLTS)
	_shapes.resize(MAX_BOLTS)
	for i in MAX_BOLTS:
		_free_slots.append(i)


## How much light the bolts are giving off right now.
func glow() -> float:
	var total := 0.0
	for bolt in _bolts:
		total += _ends[bolt.slot].w * bolt.width * 8.0
	return total


func _process(delta: float) -> void:
	for i in range(_bolts.size() - 1, -1, -1):
		_bolts[i].age += delta
		if _bolts[i].age >= _bolts[i].life:
			_starts[_bolts[i].slot] = Vector4.ZERO
			_free_slots.append(_bolts[i].slot)
			_bolts.remove_at(i)

	# New bolts arrive at random: about one a second at the bottom of the range,
	# more than ninety a second at the top.
	_wait -= delta
	while _wait <= 0.0 and intensity > 0.0:
		_wait += -log(maxf(randf(), 0.001)) / lerpf(1.2, 95.0, pow(intensity, 1.7))
		if not _free_slots.is_empty():
			_add_bolt()

	for bolt in _bolts:
		bolt.next_shape -= delta
		if bolt.next_shape <= 0.0:
			bolt.next_shape = FLICKER
			_shapes[bolt.slot].z = randf() * 100.0
		var progress := bolt.age / bolt.life
		_ends[bolt.slot].w = (1.0 - progress * progress) * (0.65 + 0.35 * sin(bolt.age * 160.0))
	visible = not _bolts.is_empty()
	if visible:
		_material.set_shader_parameter(&"starts", _starts)
		_material.set_shader_parameter(&"ends", _ends)
		_material.set_shader_parameter(&"shapes", _shapes)


func _add_bolt() -> void:
	var bolt := Bolt.new()
	bolt.slot = _free_slots.pop_back()
	bolt.life = randf_range(0.10, 0.32)
	var crawls := false
	var start := _random_direction()
	var from := start * ORB
	var to := Vector3.ZERO
	var roll := randf()
	if roll < (intensity - 0.75) * 0.9:  # it strikes the wall
		to = (start + _random_direction() * 0.5).normalized() * randf_range(4.5, 7.0)
		bolt.width = randf_range(0.16, 0.26)
	elif roll < (intensity - 0.45) * 1.1:  # one of the electrodes
		var up := 1.0 if start.y > 0.0 else -1.0
		from = Vector3(start.x * 0.6, up, start.z * 0.6).normalized() * ORB
		to = Vector3(randf_range(-0.6, 0.6), up * 3.15, randf_range(-0.6, 0.6))
		bolt.width = randf_range(0.14, 0.24)
	elif roll < (intensity - 0.18) * 1.2:  # one of the rings
		to = (start + _random_direction() * 0.7).normalized() * randf_range(1.95, 2.9)
		bolt.width = randf_range(0.09, 0.17)
	else:
		crawls = true
		to = (start + _random_direction() * randf_range(0.5, 1.4)).normalized() * ORB
		bolt.width = randf_range(0.06, 0.12)
	_starts[bolt.slot] = Vector4(from.x, from.y, from.z, bolt.width)
	_ends[bolt.slot] = Vector4(to.x, to.y, to.z, 0.0)
	_shapes[bolt.slot] = Vector4(1.0 if crawls else 0.0, randf_range(0.06, 0.45), 0.0, 0.0)
	_bolts.append(bolt)


static func _random_direction() -> Vector3:
	return Vector3(randfn(0.0, 1.0), randfn(0.0, 1.0), randfn(0.0, 1.0)).normalized()


## One flat ribbon for each bolt. Instead of a position, a corner has the number of its
## bolt and how many steps along it is.
func _make_ribbons() -> ArrayMesh:
	var points := PackedVector3Array()
	var across := PackedVector2Array()
	var corners := PackedInt32Array()
	for bolt in MAX_BOLTS:
		for i in STEPS + 1:
			var n := points.size()
			for side in 2:
				points.append(Vector3(bolt, i, 0))
				across.append(Vector2(side, 0))
			if i < STEPS:
				corners.append_array([n, n + 1, n + 2, n + 1, n + 3, n + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = across
	arrays[Mesh.ARRAY_INDEX] = corners
	var ribbons := ArrayMesh.new()
	ribbons.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return ribbons
