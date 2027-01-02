class_name MapGiants
extends Node3D
## Titans and krakens on a SpaceMap, as small models that lie there just like the real ones do. Until
## Comms has scanned one, it is only a blur, as long and as wide as its echo.

const MODEL := preload("res://assets/shaders/map_model.gdshader")
const ECHO := preload("res://assets/shaders/map_echo.gdshader")

## contact id -> what stands for it
var _shown := {}


class Giant:
	extends Node3D
	var is_known := false
	var paints: Array[ShaderMaterial] = []


## `into_map` turns a place in the scene into one on the map. Whatever is farther away from the middle
## of the map than `reach` is cut off.
func show_all(contacts: Array[Contact], into_map: Transform3D, reach := 1.0) -> void:
	var sensors := Game.current.ship.sensors
	var gone := _shown.duplicate()
	for contact in contacts:
		if not contact.is_huge():
			continue
		gone.erase(contact.id)
		var giant: Giant = _shown.get(contact.id)
		var known := sensors.is_identified(contact)
		if giant == null or giant.is_known != known:
			if giant:
				giant.queue_free()
			giant = _make_model(contact) if known else _make_echo(contact)
			giant.is_known = known
			_shown[contact.id] = giant
			add_child(giant)
		giant.transform = into_map * contact.body.global_transform
		var tint := SensorScope.color_of(contact)
		for paint in giant.paints:
			paint.set_shader_parameter(&"tint", tint)
			paint.set_shader_parameter(&"reach", reach)
		if known and contact.body is Kraken:
			(contact.body as Kraken).show_shape_on(giant.paints)
	for id: int in gone:
		_shown[id].queue_free()
		_shown.erase(id)


func _add(giant: Giant, mesh: Mesh, place: Transform3D, shader: Shader) -> ShaderMaterial:
	var part := MeshInstance3D.new()
	var paint := ShaderMaterial.new()
	paint.shader = shader
	part.mesh = mesh
	part.transform = place
	part.material_override = paint
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.custom_aabb = AABB(-Vector3.ONE * 5000.0, Vector3.ONE * 10000.0)  # the shader moves some of them
	giant.add_child(part)
	giant.paints.append(paint)
	return paint


func _make_model(contact: Contact) -> Giant:
	var giant := Giant.new()
	if contact.body is Kraken:
		var kraken := contact.body as Kraken
		# In the order of show_shape_on().
		for part: MeshInstance3D in [kraken.get_node("Model/Body"), kraken.arms, kraken.get_node("Model/Maw")]:
			_add(giant, part.mesh, part.transform, MODEL)
		giant.paints[0].set_shader_parameter(&"is_body", true)
		giant.paints[1].set_shader_parameter(&"is_arms", true)
		giant.paints[2].set_shader_parameter(&"is_maw", true)
	else:
		for part: String in Titan.SOLID:
			var piece: MeshInstance3D = contact.body.get_node("Model/" + part)
			_add(giant, piece.mesh, piece.transform, MODEL)
		for bay in (contact.body as Titan).bays:
			_add(giant, bay.get_node("Hangar").mesh, bay.transform, MODEL)
	return giant


func _make_echo(contact: Contact) -> Giant:
	var giant := Giant.new()
	var way := contact.spine_to - contact.spine_from
	for share: float in [1.0, 0.6]:
		var blur := CapsuleMesh.new()
		blur.radius = contact.girth * share
		blur.height = way.length() + 2.0 * blur.radius
		blur.radial_segments = 24
		blur.rings = 6
		var up := way.normalized()
		var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.UP).normalized()
		_add(giant, blur, Transform3D(Basis(side, up, side.cross(up)), (contact.spine_from + contact.spine_to) / 2.0), ECHO)
	return giant
