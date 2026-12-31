class_name BarPlan
extends RefCounted
## Where everything is in the space bar. tools/build_bar.py makes the model and this plan at the same
## time, so change it there.

const PLAN: JSON = preload("res://assets/models/space_bar.json")
## As many as bar_light.gdshaderinc has room for.
const MOST_LAMPS := 32
const MOST_RINGS := 8


## Tells a material where the lamps are.
static func light(paint: ShaderMaterial) -> void:
	var from := PackedVector4Array()
	var to := PackedVector4Array()
	var light_ := PackedVector3Array()
	var rings := PackedVector4Array()
	var ring_light := PackedVector4Array()
	for lamp: Array in PLAN.data.lamps:
		from.append(Vector4(lamp[0][0], lamp[0][1], lamp[0][2], lamp[3]))
		to.append(Vector4(lamp[1][0], lamp[1][1], lamp[1][2], lamp[4]))
		light_.append(spot(lamp[2]))
	for ring: Array in PLAN.data.rings:
		rings.append(Vector4(ring[0][0], ring[0][1], ring[0][2], ring[1]))
		ring_light.append(Vector4(ring[2][0], ring[2][1], ring[2][2], ring[3]))
	assert(from.size() <= MOST_LAMPS and rings.size() <= MOST_RINGS)
	paint.set_shader_parameter(&"lamp_count", from.size())
	paint.set_shader_parameter(&"ring_count", rings.size())
	from.resize(MOST_LAMPS)
	to.resize(MOST_LAMPS)
	light_.resize(MOST_LAMPS)
	rings.resize(MOST_RINGS)
	ring_light.resize(MOST_RINGS)
	paint.set_shader_parameter(&"lamp_from", from)
	paint.set_shader_parameter(&"lamp_to", to)
	paint.set_shader_parameter(&"lamp_light", light_)
	paint.set_shader_parameter(&"ring_at", rings)
	paint.set_shader_parameter(&"ring_light", ring_light)


## A place on the plan, like PLAN.data.door.
static func spot(numbers: Array) -> Vector3:
	return Vector3(numbers[0], numbers[1], numbers[2])


## What one bumps into, as shapes for a body: [shape, where it is].
static func solids() -> Array[Array]:
	var found: Array[Array] = []
	for solid: Array in PLAN.data.solids:
		if solid[0] == "box":
			var box := BoxShape3D.new()
			box.size = spot(solid[2])
			found.append([box, Transform3D(Basis(Vector3.UP, solid[3]), spot(solid[1]))])
		else:
			var can := CylinderShape3D.new()
			can.radius = solid[2]
			can.height = solid[3]
			found.append([can, Transform3D(Basis.IDENTITY, spot(solid[1]) + Vector3.UP * float(solid[3]) / 2.0)])
	return found
