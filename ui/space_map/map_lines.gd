class_name MapLines
extends MeshInstance3D
## Collects lines in space for a SpaceMap and draws all of them at once. A line is as wide on the
## screen as it is meant to be, no matter how far away it is, but it gets fainter with the distance.
##
##     lines.clear()
##     lines.line(Vector3.ZERO, Vector3.UP, Color.GREEN)
##     lines.finish()

const SHADER := preload("res://assets/shaders/map_line.gdshader")

var paint := ShaderMaterial.new()

var _points := PackedVector3Array()
## For each corner, the other end of its line.
var _others := PackedFloat32Array()
## Which side of the line it is on, and how wide that is in pixels.
var _sides := PackedVector2Array()
## Which end of the line it is at, and whether that is dashed.
var _ends := PackedVector2Array()
var _colors := PackedColorArray()
var _corners := PackedInt32Array()


func _init() -> void:
	mesh = ArrayMesh.new()
	paint.shader = SHADER
	material_override = paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(-Vector3.ONE * 1e6, Vector3.ONE * 2e6)


## The lines fade out between these two distances from the middle of the map.
func fade_out(from: float, to: float) -> void:
	paint.set_shader_parameter(&"fade", Vector2(from, to))


func clear() -> void:
	_points.clear()
	_others.clear()
	_sides.clear()
	_ends.clear()
	_colors.clear()
	_corners.clear()


func line(from: Vector3, to: Vector3, color: Color, width := 1.0, dashed := false, end_color := Color(0, 0, 0, -1)) -> void:
	var first := _points.size()
	var last := end_color if end_color.a >= 0.0 else color
	var dash := 1.0 if dashed else 0.0
	_points.append_array([from, from, to, to])
	_others.append_array([to.x, to.y, to.z, to.x, to.y, to.z, from.x, from.y, from.z, from.x, from.y, from.z])
	_sides.append_array([Vector2(1, width), Vector2(-1, width), Vector2(-1, width), Vector2(1, width)])
	_ends.append_array([Vector2(0, dash), Vector2(0, dash), Vector2(1, dash), Vector2(1, dash)])
	_colors.append_array([color, color, last, last])
	_corners.append_array([first, first + 1, first + 2, first + 2, first + 1, first + 3])


func path(points: PackedVector3Array, color: Color, width := 1.0) -> void:
	for i in points.size() - 1:
		line(points[i], points[i + 1], color, width)


## A circle, or a part of it: from the direction `one` towards `other`, both as long as it is wide.
func arc(middle: Vector3, one: Vector3, other: Vector3, color: Color, width := 1.0, from := 0.0, to := TAU, steps := 64) -> void:
	var last := middle + one * cos(from) + other * sin(from)
	for i in steps:
		var angle := lerpf(from, to, (i + 1.0) / steps)
		var next := middle + one * cos(angle) + other * sin(angle)
		line(last, next, color, width)
		last = next


## A disc around the middle with a mark for every five degrees, like a compass that lies on a table.
func compass(color: Color) -> void:
	arc(Vector3.ZERO, Vector3.RIGHT, Vector3.BACK, Color(color, 0.62), 1.5, 0.0, TAU, 72)
	for i in 72:
		var out := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 72.0)
		line(out, out * (1.035 if i % 9 == 0 else 1.015), Color(color, 0.6), 1.0)


func finish() -> void:
	var sheet := mesh as ArrayMesh
	sheet.clear_surfaces()
	if _points.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_CUSTOM0] = _others
	arrays[Mesh.ARRAY_TEX_UV] = _sides
	arrays[Mesh.ARRAY_TEX_UV2] = _ends
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _corners
	sheet.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)


## Lines are measured in the pixels of the layout, and the view can have more or less of them.
func _process(_delta: float) -> void:
	var map := get_viewport().get_parent() as SpaceMap
	if map and is_visible_in_tree():
		paint.set_shader_parameter(&"pixel", map.view.size.y / maxf(map.size.y, 1.0))
