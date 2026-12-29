@tool
extends EditorScenePostImport
## Godot runs this whenever it imports one of the models in assets/models.
##
## The models have a separate surface for each of their colors, and every surface has to
## be drawn on its own, up to four times in each frame. This joins the surfaces of each
## part into one. The colors move to a table in the material, see
## assets/shaders/paint.gdshaderinc.
##
## To use it for a new model, pick this file under Import > Import Script > Path. All
## the materials have to be plain colors without pictures or transparency.

const SHADER := preload("res://assets/shaders/paint.gdshader")
## The size of the table. The shader has the same number.
const PAINTS := 8


func _post_import(scene: Node) -> Object:
	var names: Array[String] = []
	var colors := PackedColorArray()
	var lights := PackedColorArray()
	var material := ShaderMaterial.new()
	for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var whole := SurfaceTool.new()
		var outline := SurfaceTool.new()
		whole.begin(Mesh.PRIMITIVE_TRIANGLES)
		outline.begin(Mesh.PRIMITIVE_TRIANGLES)
		for surface in part.mesh.get_surface_count():
			var paint: BaseMaterial3D = part.mesh.surface_get_material(surface)
			var row := names.find(paint.resource_name)
			if row < 0:
				row = names.size()
				names.append(paint.resource_name)
				colors.append(Color(paint.albedo_color, paint.metallic))
				var light := paint.emission * paint.emission_energy_multiplier if paint.emission_enabled else Color.BLACK
				lights.append(Color(light, paint.roughness))
			var arrays := part.mesh.surface_get_arrays(surface)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			whole.set_color(Color8(row, 0, 0))
			for corner: int in arrays[Mesh.ARRAY_INDEX]:
				whole.set_normal(normals[corner])
				whole.add_vertex(points[corner])
				outline.add_vertex(points[corner])
		var mesh := _finish(whole)
		mesh.shadow_mesh = _finish(outline)  # shadows only need to know where the corners are
		mesh.surface_set_material(0, material)
		mesh.resource_name = part.mesh.resource_name
		part.mesh = mesh
	if names.size() > PAINTS:
		push_error("%s has more than %d colors." % [get_source_file(), PAINTS])
	material.shader = SHADER
	material.set_shader_parameter(&"colors", colors)
	material.set_shader_parameter(&"lights", lights)
	material.set_meta(&"names", names)
	return scene


## Shares corners that are the same and sorts them for the graphics card.
func _finish(tool: SurfaceTool) -> ArrayMesh:
	tool.index()
	tool.optimize_indices_for_cache()
	return tool.commit()
