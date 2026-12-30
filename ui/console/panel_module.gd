class_name PanelModule
extends Node3D
## The solid counterpart of a ConsoleModule. Every control on it that has a function build() adds
## its own shapes here:
##
##     func build(module: PanelModule) -> void:
##         module.solid.block(module.area_of(self), 0.0, 8.0, Console.CAP)
##
## All of that becomes a single mesh. What moves by itself is a part of its own, see add_part().
## Letters and lights do not have to be built. They are drawn in _draw() as always, and end up on
## whatever is solid in that place.

## How thick a plate is, and how wide the slope around its edge, in pixels.
const THICKNESS := 26.0
const BEVEL := 3.5
const CUT := 9.0

var panel: Panel3D
var plate: ConsoleModule
## Where the plate is in the layout.
var area := Rect2()
var solid: Solid
## Soft shadows on the plate, and glass over its screens.
var shade: Solid
var glass: Solid

var _holes: Array[Rect2] = []
## Paints of parts that glow by themselves, and how brightly they do.
var _glowing := {}
var _shown_light := 1.0
## Everything that was built, and where it was at that time.
var _controls: Array[Control] = []
var _places: Array[Rect2] = []


## Where a control is in the layout.
func area_of(control: Control) -> Rect2:
	return control.get_global_rect()


## Whether something has moved, come or gone since the last time.
func is_outdated() -> bool:
	if plate.get_global_rect() != area:
		return true
	for i in _controls.size():
		if not is_instance_valid(_controls[i]) or _place_of(_controls[i]) != _places[i]:
			return true
	return false


func _place_of(control: Control) -> Rect2:
	return control.get_global_rect() if control.is_visible_in_tree() else Rect2()


func build() -> void:
	for part in get_children():
		part.free()
	area = plate.get_global_rect()
	solid = panel.new_solid()
	shade = panel.new_solid()
	glass = panel.new_solid()
	_holes.clear()
	_controls.clear()
	_places.clear()
	_glowing.clear()
	_shown_light = 1.0
	_build_all(plate)
	plate.build(self)
	_add_mesh(solid, _paint(), true)
	_add_mesh(shade, panel.shade_paint, false)
	_add_mesh(glass, panel.glass_paint, false)
	place()


func _paint() -> ShaderMaterial:
	return panel.lasting_paint if plate.has_battery else panel.paint


## Turns down whatever glows by itself, together with the lights of the panel.
func dim(light: float) -> void:
	if light == _shown_light or plate.has_battery:
		return
	_shown_light = light
	for glow: StandardMaterial3D in _glowing:
		glow.emission_energy_multiplier = _glowing[glow] * light


func _build_all(parent: Node) -> void:
	for child in parent.get_children():
		if child is Control:
			if child.has_method(&"build"):
				_controls.append(child)
				_places.append(_place_of(child))
				if child.is_visible_in_tree():
					child.call(&"build", self)
			_build_all(child)


func _add_mesh(shape: Solid, paint: Material, casts_shadow: bool) -> MeshInstance3D:
	if shape.is_empty():
		return null
	var part := MeshInstance3D.new()
	part.mesh = shape.to_mesh()
	part.material_override = paint
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part


## Bends the plate around the edges next to its neighbors, with the hinge in the middle of the gap, and
## puts it where it belongs.
func place() -> void:
	var half := Panel3D.GAP / 2.0
	var across := panel.to_space(Vector3(area.end.x + half if plate.bend.x > 0.0 else area.position.x - half, 0, 0))
	var down := panel.to_space(Vector3(0, area.position.y - half if plate.bend.y > 0.0 else area.end.y + half, 0))
	var turn := Transform3D(Basis(Vector3.UP, deg_to_rad(plate.bend.x)), Vector3.ZERO)
	var tip := Transform3D(Basis(Vector3.RIGHT, -deg_to_rad(plate.bend.y)), Vector3.ZERO)
	var to_side := Transform3D(Basis.IDENTITY, Vector3(across.x, 0, 0))
	var to_edge := Transform3D(Basis.IDENTITY, Vector3(0, down.y, 0))
	var shift := Transform3D(Basis.IDENTITY, panel.shift_of(plate, area) * Solid.UNIT)
	transform = shift * to_side * turn * to_side.affine_inverse() * to_edge * tip * to_edge.affine_inverse()


## A bent plate hangs on its neighbor. The middle of the hinge is what it turns around.
func _add_hinges() -> void:
	const STEEL := Color(0.30, 0.34, 0.40)
	var half := Panel3D.GAP / 2.0
	if panel.is_floating(plate) or panel.see_through:
		return  # there is nothing that it could hang on
	solid.drawn = 0.0
	if plate.bend.x != 0.0:
		var x := area.end.x + half if plate.bend.x > 0.0 else area.position.x - half
		_add_hinge(Vector2(x, area.position.y + 14.0), Vector2(x, area.end.y - 14.0), STEEL)
	if plate.bend.y != 0.0:
		var y := area.position.y - half if plate.bend.y > 0.0 else area.end.y + half
		_add_hinge(Vector2(area.position.x + 14.0, y), Vector2(area.end.x - 14.0, y), STEEL)
	solid.drawn = 1.0


func _add_hinge(from: Vector2, to: Vector2, color: Color) -> void:
	solid.rod(from, to, -5.0, 2.6, color.darkened(0.3))
	var count := maxi(2, roundi(from.distance_to(to) / 34.0))
	for i in count:
		solid.rod(from.lerp(to, (i + 0.12) / count), from.lerp(to, (i + 0.88) / count), -5.0, 4.4, color)


# ---------------------------------------------------------- for the controls on it

## Leaves out this part of the plate. What is behind it is up to whoever calls this.
func hole(opening: Rect2) -> void:
	_holes.append(opening)


## Adds something that moves by itself. `shape` comes from new_part(), and `pivot` is the same.
func add_part(shape: Solid, pivot := Vector3.INF, paint: Material = null) -> MeshInstance3D:
	var part := _add_mesh(shape, paint if paint else _paint(), true)
	if paint is StandardMaterial3D and paint.emission_enabled:
		_glowing[paint] = paint.emission_energy_multiplier
	if pivot != Vector3.INF:
		part.position = panel.to_space(pivot)
	return part


## An empty sheet for a part that turns around a point.
func new_part(pivot := Vector3.INF) -> Solid:
	return panel.new_solid(pivot)


## A dark display behind glass, sunk into the plate, with a metal frame around it.
func add_screen(opening: Rect2, depth: float, rim := 3.0, height := 2.5) -> void:
	hole(opening)
	solid.well(opening, 0.0, -depth, Color(0.10, 0.115, 0.14), Console.GLASS)
	if rim > 0.0:
		solid.drawn = 0.0
		solid.frame(opening, rim, -0.5, height, Color(0.20, 0.23, 0.27), Solid.METAL)
		solid.drawn = 1.0
		shade.shadow(opening.grow(rim), 5.0, 0.25, 0.45)
	var z := minf(height * 0.4, 1.0)
	glass.face([Vector3(opening.position.x, opening.position.y, z), Vector3(opening.end.x, opening.position.y, z), Vector3(opening.end.x, opening.end.y, z), Vector3(opening.position.x, opening.end.y, z)], Vector3.BACK, Color.WHITE)


## A round light under a small dome. Its color comes from the drawing.
func add_lamp(at: Vector2, radius: float) -> void:
	solid.drawn = 0.0
	solid.turned(at, [Vector2(radius * 1.55, 0.0), Vector2(radius * 1.42, 2.0), Vector2(radius * 1.08, 2.4), Vector2(radius, 0.6)], 18, Color(0.34, 0.38, 0.44))
	solid.drawn = 1.0
	solid.turned(at, [Vector2(radius, 0.8), Vector2(radius * 0.92, radius * 0.42), Vector2(radius * 0.68, radius * 0.72), Vector2(radius * 0.36, radius * 0.90), Vector2(0.0, radius * 0.96)], 18, Color(0.06, 0.07, 0.08), Solid.GLOSS)
	shade.round_shadow(at, radius * 1.5, 3.5, 0.25, 0.4)


## A row of small lights as separate blocks of glass, for whatever has been drawn on them.
func add_cells(places: Array[Rect2], low: float, high: float) -> void:
	solid.cells(places, low, high, Color(0.03, 0.035, 0.045), Solid.GLOSS, 0.7)


## The plate itself, with a screw in each corner. Call this last, when all holes are known.
func add_plate(color: Color, screws := true, cut := CUT) -> void:
	solid.plate(area, -THICKNESS, 0.0, color, BEVEL, cut, _holes)
	_add_hinges()
	if screws:
		for i in 4:
			var corner := Vector2(area.end.x - 10.0 if i % 2 else area.position.x + 10.0, area.end.y - 10.0 if i > 1 else area.position.y + 10.0)
			solid.screw(corner, 0.0, 3.4, 0.6 + i * 1.3 + area.position.x)
			shade.round_shadow(corner, 4.0, 2.5, 0.2, 0.4)
