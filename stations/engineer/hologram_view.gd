class_name HologramView
extends Node3D
## The hologram on the Engineer's panel. It is made from the real ship model, so
## if you replace the model the hologram follows.
##
## Each part that can be repaired is colored by its health, like everywhere
## else: green, then amber, then red. The rest of the ship is blue.

const SHADER := "res://assets/shaders/hologram.gdshader"
const NEUTRAL := Color(0.30, 0.72, 1.0)
const DISTANCE := 45.0
## The view must be this many times wider than high to fit the ship. In a
## narrower window the camera takes in more height as well.
const WIDTH_NEEDED := 1.25
## Edges sharper than this get a bright line, in degrees.
const CREASE := 24.0
## Which way to look from for each entry in DamageControl.TARGETS: turn, height.
const VIEWS: Array[Vector2] = [Vector2(28, 24), Vector2(152, 28), Vector2(68, 20), Vector2(-68, 20), Vector2(126, 26), Vector2(-126, 26)]
## A point on each of them, for labels to point at.
const ANCHORS: Array[Vector3] = [Vector3(0, 1.4, -11), Vector3(0, 2.0, 9.5), Vector3(-4.2, 0.6, 0), Vector3(4.2, 0.6, 0), Vector3(-6.4, 1.6, 7.5), Vector3(6.4, 1.6, 7.5)]

## Built once and kept, because finding the edges takes a moment.
static var _line_meshes := {}

## What is being worked on, as an index into DamageControl.TARGETS.
var selected := 0

var _fov := 34.0
var _yaw := deg_to_rad(28.0)
var _pitch := deg_to_rad(24.0)
var _nudge := Vector2.ZERO
var _shown_selected := -1
var _disturbance := 0.0
var _surfaces: Array[ShaderMaterial] = []
var _lines: Array[ShaderMaterial] = []
## What each part shows at the moment.
var _shown: Array[Array] = []

@onready var _model: Node3D = $Ship
@onready var _camera: Camera3D = $Camera


func _ready() -> void:
	_fov = _camera.fov
	for i in ShipVisuals.PARTS.size():
		_surfaces.append(_new_material(0.0))
		_lines.append(_new_material(1.0))
		_shown.append([])
	for part: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		var index := ShipVisuals.PARTS.find(part.name)
		part.material_override = _surfaces[index] if index >= 0 else _new_material(0.0)
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var edges := MeshInstance3D.new()
		edges.mesh = _edges_of(part.mesh)
		edges.material_override = _lines[index] if index >= 0 else _new_material(1.0)
		edges.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.add_child(edges)


func _new_material(is_line: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load(SHADER)
	material.set_shader_parameter(&"tint", NEUTRAL)
	material.set_shader_parameter(&"is_line", is_line)
	return material


## Turns the hologram by hand. It swings back when something else is chosen.
func turn(by: Vector2) -> void:
	_nudge += by
	_nudge.y = clampf(_nudge.y, -1.0, 0.9)


## Shakes the picture, for when the ship is hit.
func disturb(amount: float) -> void:
	_disturbance = minf(1.0, _disturbance + amount)


func _process(delta: float) -> void:
	var ship := Game.current.ship
	if selected != _shown_selected:
		_shown_selected = selected
		_nudge = Vector2.ZERO
	_disturbance = move_toward(_disturbance, 0.0, delta * 1.4)

	for i in _surfaces.size():
		var health := ship.damage_control.health_of(i)
		var runs := i < 4 or ship.engines.online[i - 4] == 1
		var heat := smoothstep(0.70, 1.0, ship.engines.heat[i - 4] / 100.0) if i >= 4 else 0.0
		var state := [health, runs, heat, i == selected, _disturbance]
		if state != _shown[i]:
			_shown[i] = state
			_show_part(i, health, runs, heat)

	var blend := 1.0 - exp(-4.0 * delta)
	_yaw = lerp_angle(_yaw, deg_to_rad(VIEWS[selected].x) + _nudge.x, blend)
	_pitch = lerpf(_pitch, deg_to_rad(VIEWS[selected].y) + _nudge.y, blend)
	var out := Vector3(-sin(_yaw) * cos(_pitch), sin(_pitch), -cos(_yaw) * cos(_pitch))
	var center := Vector3(0, -1.4, 0)
	_camera.look_at_from_position(center + out * DISTANCE, center)
	var window := get_viewport().get_visible_rect().size
	var narrow := maxf(1.0, WIDTH_NEEDED * window.y / window.x)
	_camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(_fov) / 2.0) * narrow))
	(get_viewport().get_parent() as ViewWindow).look_through(_camera, DISTANCE)
	$Projector.rotate_y(delta * 0.35)


func _show_part(part: int, health: float, runs: bool, heat: float) -> void:
	var tint := ShipDiagram.health_color(health) if runs else Color(0.45, 0.50, 0.58)
	for material: ShaderMaterial in [_surfaces[part], _lines[part]]:
		material.set_shader_parameter(&"tint", tint.lerp(Color(1.0, 0.36, 0.10), heat))
		material.set_shader_parameter(&"damage", 1.0 - health / 100.0)
		material.set_shader_parameter(&"selected", 1.0 if part == selected else 0.0)
		material.set_shader_parameter(&"disturbance", _disturbance)


# ----------------------------------------------------------- finding edges

## Lines along every sharp edge of a mesh.
static func _edges_of(mesh: Mesh) -> ArrayMesh:
	if _line_meshes.has(mesh):
		return _line_meshes[mesh]
	var sides := {}  # each edge -> [from, to, normals of the faces it belongs to]
	var faces := mesh.get_faces()
	for i in range(0, faces.size(), 3):
		var normal := (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).normalized()
		for corner in 3:
			var from := faces[i + corner]
			var to := faces[i + (corner + 1) % 3]
			var a := Vector3i((from * 200.0).round())
			var b := Vector3i((to * 200.0).round())
			var key := [a, b] if a < b else [b, a]
			if sides.has(key):
				sides[key][2].append(normal)
			else:
				sides[key] = [from, to, [normal]]

	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var limit := cos(deg_to_rad(CREASE))
	for side: Array in sides.values():
		var around: Array = side[2]
		var outward := Vector3.ZERO
		var sharp := around.size() == 1
		for normal: Vector3 in around:
			outward += normal
			sharp = sharp or normal.dot(around[0]) < limit
		if sharp:
			points.append_array([side[0], side[1]])
			normals.append_array([outward.normalized(), outward.normalized()])

	var lines := ArrayMesh.new()
	if not points.is_empty():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		lines.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	_line_meshes[mesh] = lines
	return lines
