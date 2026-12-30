class_name Solid
extends RefCounted
## Collects solid shapes and makes a single mesh out of them, so that hundreds of parts of a
## control panel are drawn in one go. What Ink is for drawings, this is for things to touch.
##
## Places are given the way they are in the layout of the panel: x to the right and y down, in
## pixels. z is how far something sticks out towards the player. Every corner also remembers where
## it is in the layout, because that is where the shader finds the letters and lights on it.

## The size of one pixel in the 3D scene.
const UNIT := 0.01

## What something is made of: how metallic and how rough it is.
const PAINT := Vector2(0.30, 0.58)
const METAL := Vector2(0.85, 0.34)
const PLASTIC := Vector2(0.0, 0.46)
const GLOSS := Vector2(0.0, 0.16)
const RUBBER := Vector2(0.0, 0.88)

## Whether the shapes from here on show what is drawn on them: 1 if so, and 0 if not.
var drawn := 1.0

## The size of the whole layout, and the point that ends up in the middle of the mesh.
var _layout: Vector2
var _pivot: Vector3
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _spots := PackedVector2Array()
var _finishes := PackedVector2Array()

## Shapes that there are many of, like screws and small lights, are only worked out once. After
## that they are copied: what makes them the way they are -> a Solid with only that.
static var _stamps := {}


func _init(layout: Vector2, pivot := Vector3.INF) -> void:
	_layout = layout
	_pivot = pivot if pivot != Vector3.INF else Vector3(layout.x / 2.0, layout.y / 2.0, 0.0)


func is_empty() -> bool:
	return _points.is_empty()


func to_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if not is_empty():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _points
		arrays[Mesh.ARRAY_NORMAL] = _normals
		arrays[Mesh.ARRAY_COLOR] = _colors
		arrays[Mesh.ARRAY_TEX_UV] = _spots
		arrays[Mesh.ARRAY_TEX_UV2] = _finishes
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Adds a copy of a shape at a place. `make` gets a Solid to put the shape in, around the point at
## (0, 0), but only if there is none yet for the same `key`.
func stamp(at: Vector2, key: Array, make: Callable) -> void:
	key.append(drawn)
	if not _stamps.has(key):
		var sample := Solid.new(Vector2.ONE, Vector3.ZERO)
		sample.drawn = drawn
		make.call(sample)
		_stamps[key] = sample
	var shape: Solid = _stamps[key]
	_points.append_array(Transform3D(Basis.IDENTITY, Vector3(at.x - _pivot.x, _pivot.y - at.y, -_pivot.z) * UNIT) * shape._points)
	_normals.append_array(shape._normals)
	_colors.append_array(shape._colors)
	_spots.append_array(Transform2D(Vector2(1.0 / _layout.x, 0), Vector2(0, 1.0 / _layout.y), at / _layout) * shape._spots)
	_finishes.append_array(shape._finishes)


func corner_count() -> int:
	return _points.size()


# ------------------------------------------------------------------------ faces

## A flat shape without dents that faces `out`, with one color or one for each of its corners.
func face(corners: PackedVector3Array, out: Vector3, color: Variant, finish := PAINT) -> void:
	var colors: PackedColorArray
	if color is Color:
		colors.resize(corners.size())
		colors.fill(color)
	else:
		colors = color
	# Seen from outside, the corners of a triangle have to go around clockwise.
	var turned_over := (corners[1] - corners[0]).cross(corners[2] - corners[0]).dot(out) < 0.0
	var normal := Vector3(out.x, -out.y, out.z)
	for i in range(1, corners.size() - 1):
		for k: int in [0, i + 1, i] if turned_over else [0, i, i + 1]:
			var at := corners[k]
			_points.append(Vector3(at.x - _pivot.x, _pivot.y - at.y, at.z - _pivot.z) * UNIT)
			_normals.append(normal)
			_colors.append(Color(colors[k], colors[k].a * drawn))
			_spots.append(Vector2(at.x, at.y) / _layout)
			_finishes.append(finish)


## The same for the sides of something: a strip between two outlines that have as many corners.
## It faces away from the middle, or towards it.
func strip(low: PackedVector2Array, low_z: float, high: PackedVector2Array, high_z: float, color: Variant, finish := PAINT, inwards := false) -> void:
	var low_color: Color = color[0] if color is Array else color
	var high_color: Color = color[1] if color is Array else color
	for i in low.size():
		var j := (i + 1) % low.size()
		var a := Vector3(low[i].x, low[i].y, low_z)
		var b := Vector3(low[j].x, low[j].y, low_z)
		var c := Vector3(high[j].x, high[j].y, high_z)
		var d := Vector3(high[i].x, high[i].y, high_z)
		var along := b - a if b.distance_squared_to(a) > 0.0001 else c - d
		if along.length_squared() < 0.0001:
			continue
		var out := along.cross(d - a).normalized()
		# Outlines go around clockwise in the layout, so this is how a side faces outwards.
		if out.dot(Vector3(along.y, -along.x, 0.0)) < 0.0:
			out = -out
		face([a, b, c, d], -out if inwards else out, PackedColorArray([low_color, low_color, high_color, high_color]), finish)


# ----------------------------------------------------------------------- shapes

## The corners of a rectangle, clockwise from the top left. They can be cut off. See Console.outline().
static func outline(area: Rect2, cut := 0.0) -> PackedVector2Array:
	if cut > 0.05:
		return Console.outline(area, cut)
	return PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)])


## A block from one height to another. With a bevel, its upper edges are sloped, and they
## catch the light.
func block(area: Rect2, low: float, high: float, color: Color, finish := PAINT, bevel := 0.0, cut := 0.0) -> void:
	var rim := outline(area, cut)
	var top := rim
	if bevel > 0.0:
		top = outline(area.grow(-bevel), maxf(cut - bevel * 0.586, 0.0) if cut > 0.0 else 0.0)
		if top.size() != rim.size():
			top = Console.outline(area.grow(-bevel), 0.06)
		strip(rim, high - bevel * 0.8, top, high, color.lightened(0.10), finish)
	strip(rim, low, rim, high - bevel * 0.8, [color.darkened(0.45), color.darkened(0.12)], finish)
	var corners := PackedVector3Array()
	for corner in top:
		corners.append(Vector3(corner.x, corner.y, high))
	face(corners, Vector3.BACK, color, finish)


## A plate with a sloped edge and rectangular holes in it. The ones with cut corners look like
## they are, too.
func plate(area: Rect2, low: float, high: float, color: Color, bevel: float, cut: float, holes: Array[Rect2], finish := PAINT) -> void:
	var rim := outline(area, cut)
	var inside := area.grow(-bevel)
	var inside_cut := maxf(cut - bevel * 0.586, 0.06)
	strip(rim, low, rim, high - bevel * 0.8, color.darkened(0.35), finish)
	strip(rim, high - bevel * 0.8, outline(inside, inside_cut), high, color.lightened(0.14), finish)
	# Cut the face into a grid along the edges of all holes, and leave out what is inside of one.
	var across := _cuts(inside.position.x, inside.end.x, inside_cut, holes, 0)
	var down := _cuts(inside.position.y, inside.end.y, inside_cut, holes, 1)
	for row in down.size() - 1:
		for column in across.size() - 1:
			var cell := Rect2(across[column], down[row], across[column + 1] - across[column], down[row + 1] - down[row])
			var middle := cell.get_center()
			if holes.any(func(hole: Rect2) -> bool: return hole.has_point(middle)):
				continue
			var corners: Array[Vector2] = [cell.position, Vector2(cell.end.x, cell.position.y), cell.end, Vector2(cell.position.x, cell.end.y)]
			# In the corners of the plate, only half of the cell is there.
			var is_left := column == 0
			var is_right := column == across.size() - 2
			if row == 0 and is_left:
				corners.remove_at(0)
			elif row == 0 and is_right:
				corners.remove_at(1)
			elif row == down.size() - 2 and is_right:
				corners.remove_at(2)
			elif row == down.size() - 2 and is_left:
				corners.remove_at(3)
			var points := PackedVector3Array()
			for corner in corners:
				points.append(Vector3(corner.x, corner.y, high))
			face(points, Vector3.BACK, color, finish)


static func _cuts(from: float, to: float, corner: float, holes: Array[Rect2], axis: int) -> PackedFloat32Array:
	var cuts := PackedFloat32Array([from, from + corner, to - corner, to])
	for hole in holes:
		for edge: float in [hole.position[axis], hole.end[axis]]:
			if edge > from + corner and edge < to - corner:
				cuts.append(edge)
	cuts.sort()
	var clean := PackedFloat32Array()
	for value in cuts:
		if clean.is_empty() or value - clean[-1] > 0.01:
			clean.append(value)
	return clean


## The walls and the floor of a hole. It gets darker towards the bottom.
func well(area: Rect2, top: float, floor_z: float, wall: Color, ground: Color, finish := GLOSS) -> void:
	var edge := outline(area)
	drawn = 0.0
	strip(edge, floor_z, edge, top, [wall.darkened(0.75), wall], PAINT, true)
	drawn = 1.0
	face([Vector3(area.position.x, area.position.y, floor_z), Vector3(area.end.x, area.position.y, floor_z), Vector3(area.end.x, area.end.y, floor_z), Vector3(area.position.x, area.end.y, floor_z)], Vector3.BACK, ground, finish)


## A raised frame around something, sloped on the outside.
func frame(area: Rect2, wide: float, low: float, high: float, color: Color, finish := PAINT, cut := 0.0) -> void:
	var outside := area.grow(wide)
	var ridge := area.grow(wide * 0.45)
	var outer := outline(outside, cut)
	var middle := outline(ridge, maxf(cut - wide * 0.55 * 0.586, 0.06) if cut > 0.0 else 0.0)
	var inner := outline(area, 0.06 if cut > 0.0 else 0.0)
	strip(outer, low, middle, high, color.lightened(0.06), finish)
	for i in middle.size():
		var j := (i + 1) % middle.size()
		face([Vector3(middle[i].x, middle[i].y, high), Vector3(middle[j].x, middle[j].y, high), Vector3(inner[j].x, inner[j].y, high), Vector3(inner[i].x, inner[i].y, high)], Vector3.BACK, color.lightened(0.12), finish)
	strip(inner, low - 1.0, inner, high, [color.darkened(0.7), color.darkened(0.25)], finish, true)


## Spins a line of points (radius, height) into a round shape. There can be a color for each
## of the bands between them.
func turned(at: Vector2, line: PackedVector2Array, steps: int, color: Variant, finish := METAL) -> void:
	stamp(at, [&"turned", line, steps, color, finish], func(shape: Solid) -> void: shape._turn(line, steps, color, finish))


func _turn(line: PackedVector2Array, steps: int, color: Variant, finish: Vector2) -> void:
	for k in line.size() - 1:
		var from := line[k]
		var to := line[k + 1]
		var tint: Color = color[k] if color is Array else color
		var slope := (to - from).normalized()
		for i in steps:
			var a := Vector2.from_angle(TAU * i / steps)
			var b := Vector2.from_angle(TAU * (i + 1) / steps)
			var normals: Array[Vector3] = []
			var corners := PackedVector3Array()
			for corner: Array in [[a, from], [b, from], [b, to], [a, to]]:
				corners.append(Vector3(corner[0].x * corner[1].x, corner[0].y * corner[1].x, corner[1].y))
				normals.append(Vector3(corner[0].x * slope.y, corner[0].y * slope.y, -slope.x))
			_round_face(corners, normals, tint, finish)


## Like face(), but every corner has a normal of its own, so that the edges do not show.
func _round_face(corners: PackedVector3Array, normals: Array[Vector3], color: Color, finish: Vector2) -> void:
	for triangle: Array in [[0, 1, 2], [0, 2, 3]]:
		var across := (corners[triangle[1]] - corners[triangle[0]]).cross(corners[triangle[2]] - corners[triangle[0]])
		if across.length_squared() < 0.0000001:
			continue
		var out: Vector3 = normals[triangle[0]] + normals[triangle[1]] + normals[triangle[2]]
		for k: int in [triangle[0], triangle[2], triangle[1]] if across.dot(out) < 0.0 else triangle:
			var at := corners[k]
			_points.append(Vector3(at.x - _pivot.x, _pivot.y - at.y, at.z - _pivot.z) * UNIT)
			_normals.append(Vector3(normals[k].x, -normals[k].y, normals[k].z).normalized())
			_colors.append(Color(color, color.a * drawn))
			_spots.append(Vector2(at.x, at.y) / _layout)
			_finishes.append(finish)


## A flat disc.
func disc(at: Vector2, radius: float, z: float, steps: int, color: Color, finish := GLOSS) -> void:
	var corners := PackedVector3Array()
	for i in steps:
		var out := Vector2.from_angle(TAU * i / steps) * radius
		corners.append(Vector3(at.x + out.x, at.y + out.y, z))
	face(corners, Vector3.BACK, color, finish)


func screw(at: Vector2, z: float, radius: float, angle: float) -> void:
	drawn = 0.0
	turned(at, [Vector2(radius * 1.25, z), Vector2(radius, z + radius * 0.35), Vector2(radius * 0.72, z + radius * 0.55), Vector2(0, z + radius * 0.6)], 12, Color(0.50, 0.55, 0.62))
	var slot := Vector2.from_angle(angle)
	var side := slot.orthogonal() * radius * 0.13
	var height := z + radius * 0.66
	var corners := PackedVector3Array()
	for corner: Vector2 in [slot * radius * 0.7 + side, slot * radius * 0.7 - side, -slot * radius * 0.7 - side, -slot * radius * 0.7 + side]:
		corners.append(Vector3(at.x + corner.x, at.y + corner.y, height))
	face(corners, Vector3.BACK, Color(0.05, 0.06, 0.08), RUBBER)
	drawn = 1.0


## A soft shadow around something that stands on a surface: black where it touches it, and
## nothing any more `reach` pixels away. This belongs in a Solid of its own, see PanelModule.
func shadow(area: Rect2, reach: float, z: float, strength: float, cut := 0.0) -> void:
	var dark := Color(0, 0, 0, strength)
	var clear := Color(0, 0, 0, 0)
	var inner := outline(area, maxf(cut, 0.06))
	var outer := outline(area.grow(reach), maxf(cut, 0.06) + reach * 0.586)
	for i in inner.size():
		var j := (i + 1) % inner.size()
		face([Vector3(inner[i].x, inner[i].y, z), Vector3(inner[j].x, inner[j].y, z), Vector3(outer[j].x, outer[j].y, z), Vector3(outer[i].x, outer[i].y, z)], Vector3.BACK, PackedColorArray([dark, dark, clear, clear]))


func round_shadow(at: Vector2, radius: float, reach: float, z: float, strength: float) -> void:
	stamp(at, [&"round_shadow", radius, reach, z, strength], func(shape: Solid) -> void:
		for i in 24:
			var a := Vector2.from_angle(TAU * i / 24.0)
			var b := Vector2.from_angle(TAU * (i + 1) / 24.0)
			var corners := PackedVector3Array()
			for corner: Vector2 in [a * radius, b * radius, b * (radius + reach), a * (radius + reach)]:
				corners.append(Vector3(corner.x, corner.y, z))
			shape.face(corners, Vector3.BACK, PackedColorArray([Color(0, 0, 0, strength), Color(0, 0, 0, strength), Color(0, 0, 0, 0), Color(0, 0, 0, 0)])))


## A row of equal blocks, for the small lights of a gauge.
func cells(places: Array[Rect2], low: float, high: float, color: Color, finish: Vector2, bevel: float) -> void:
	for place in places:
		var room := place.size.snapped(Vector2(0.01, 0.01))
		stamp(place.position, [&"cell", room, low, high, color, finish, bevel], func(shape: Solid) -> void:
			shape.block(Rect2(Vector2.ZERO, room), low, high, color, finish, bevel))


## A round bar between two points in the same plane, for hinges.
func rod(from: Vector2, to: Vector2, z: float, radius: float, color: Color, finish := METAL) -> void:
	var side := (to - from).orthogonal().normalized()
	for i in 8:
		var corners := PackedVector3Array()
		var normals: Array[Vector3] = []
		for corner: Array in [[from, i], [to, i], [to, i + 1], [from, i + 1]]:
			var out := Vector2.from_angle(PI * corner[1] / 8.0)  # only the half that can be seen
			corners.append(Vector3(corner[0].x + side.x * out.x * radius, corner[0].y + side.y * out.x * radius, z + out.y * radius))
			normals.append(Vector3(side.x * out.x, side.y * out.x, out.y))
		_round_face(corners, normals, color, finish)
