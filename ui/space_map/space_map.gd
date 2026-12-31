class_name SpaceMap
extends Control
## A picture of space with all of its three dimensions: the base of the maps of Comms and of the
## Pilot's radar.
##
## What is out there is a small 3D scene. The player can turn it with the mouse, so that everybody can
## see what is above, what is below, and how far apart things are. Everything in it is
## measured in the units of the map: a ball with a radius of one just fits into the picture. Letters
## and symbols are drawn on top of that, so that they are always sharp. spot_of() says where.
##
## To make a map, extend this, put things into `stage`, and draw the rest in _draw_marks().

## How large the ball is as seen from the camera, in degrees.
const FOV := 30.0
## How far the map turns for every pixel that the mouse moves, in radians, and how steeply one can look
## at it from above or below.
const TURN_SPEED := 0.0085
const STEEPEST := 1.53
## How far the mouse may move until that is no click any more, in pixels.
const SLACK := 4.0
## Behind everything there is.
const DARK := Color(0.004, 0.012, 0.013)
const OWN_SHIP := Color(0.80, 0.95, 1.0)
## How long our own ship really is, in meters. On a map it is a lot longer than it should be.
const SHIP_LENGTH := 28.0

## How far one looks down on the map at first, in radians.
@export var from_above := 0.62
## Whether the player can turn it.
@export var can_turn := true
## The Pilot's screens are only drawn again now and then. See draw_once().
@export var on_demand := false

var view: SubViewport
var camera: Camera3D
## Everything that is on the map.
var stage: Node3D

## How the map is turned: around its axis and up or down. It follows what the player wants a little
## later, which looks smooth.
var _turned := Vector2.ZERO
var _wanted := Vector2.ZERO
var _drag := Vector2.INF
var _has_dragged := false
var _is_moving := false
var _into_camera := Transform3D.IDENTITY
var _focal := 1.0
var _distance := 4.0
var _shine := Ink.new()
var _marks: Layer

static var _circle := _new_circle()


func _ready() -> void:
	view = SubViewport.new()
	view.own_world_3d = true
	view.handle_input_locally = false
	view.gui_disable_input = true
	view.positional_shadow_atlas_size = 0
	view.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(view, false, Node.INTERNAL_MODE_FRONT)
	var around := Environment.new()
	around.background_mode = Environment.BG_COLOR
	around.background_color = DARK
	around.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	var world := WorldEnvironment.new()
	world.environment = around
	view.add_child(world)
	camera = Camera3D.new()
	camera.fov = FOV
	camera.near = 0.05
	camera.far = 400.0
	view.add_child(camera)
	stage = Node3D.new()
	view.add_child(stage)
	_distance = 1.07 / sin(deg_to_rad(FOV) / 2.0)
	_marks = Layer.add_to(self, _draw_all_marks)
	_wanted = Vector2(0.0, from_above)
	_turned = _wanted
	resized.connect(_fit)
	Settings.changed.connect(_follow_settings)
	_follow_settings()
	_fit()
	set_up()
	aim()


## It moves to another viewport when the panel around it becomes solid.
func _enter_tree() -> void:
	get_viewport().size_changed.connect(_fit)


func _exit_tree() -> void:
	get_viewport().size_changed.disconnect(_fit)


func _follow_settings() -> void:
	Settings.set_up(view)


## The view is as sharp as the screen, however large the window is.
func _fit() -> void:
	if view == null or size.x < 1.0 or size.y < 1.0:
		return
	var home := get_viewport()
	var fine := 1.0
	if home.has_meta(&"panel"):
		fine = float((home as SubViewport).size.x) / home.get_visible_rect().size.x / Panel3D.OVERSAMPLE
	elif not home is SubViewport:
		fine = home.get_screen_transform().get_scale().x
	view.size = Vector2i((size * fine).round()).max(Vector2i.ONE * 16)
	# The ball fits into the picture no matter if that is wide or high.
	var space := room()
	_focal = maxf(minf(space.x, space.y), 16.0) / 2.0 / tan(deg_to_rad(FOV) / 2.0)
	camera.fov = rad_to_deg(2.0 * atan(size.y / 2.0 / _focal))
	queue_redraw()


## How much room there is for the ball in the middle of this control.
func room() -> Vector2:
	return size


func _process(delta: float) -> void:
	if on_demand:
		return
	var is_seen := is_visible_in_tree()
	var mode := SubViewport.UPDATE_ALWAYS if is_seen else SubViewport.UPDATE_DISABLED
	if view.render_target_update_mode != mode:
		view.render_target_update_mode = mode
	if not is_seen:
		return
	_turned = _turned.lerp(_wanted, 1.0 - exp(-16.0 * delta))
	aim()
	update(delta)
	_marks.queue_redraw()


## Draws all of it once more, for maps that do not do that all the time.
func draw_once() -> void:
	aim()
	update(0.0)
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	_marks.queue_redraw()


# ------------------------------------------------------- for each map to fill in

## Called once, when there is a stage.
func set_up() -> void:
	pass


## Called in every frame in which the map can be seen: moves everything to where it belongs.
func update(_delta: float) -> void:
	pass


## Letters and symbols on top of the picture.
func _draw_marks(_on: Layer) -> void:
	pass


## The player has clicked without turning the map.
func _clicked(_at: Vector2, _twice: bool) -> void:
	pass


## The player wants to move the map instead of turning it: with Shift, or with the middle mouse button.
func _moved(_from: Vector2, _to: Vector2) -> void:
	pass


# --------------------------------------------------------------- the camera

## Puts the map back the way it was at first.
func reset_view() -> void:
	_wanted = Vector2(roundf(_turned.x / TAU) * TAU, from_above)


## Turns it by hand, in radians.
func turn(by: Vector2) -> void:
	_wanted += by
	_wanted.y = clampf(_wanted.y, -STEEPEST, STEEPEST)


## Moves the camera to where it has to be. Everything that is asked below depends on that.
func aim() -> void:
	var facing := Basis(Vector3.UP, _turned.x) * Basis(Vector3.RIGHT, -_turned.y)
	camera.transform = Transform3D(facing, facing.z * _distance)
	_into_camera = camera.transform.affine_inverse()


## Which way is right, up and towards the player, as seen from the map.
func facing() -> Basis:
	return camera.basis


## Where a point of the map is on this control. See also is_ahead().
func spot_of(point: Vector3) -> Vector2:
	var seen := _into_camera * point
	return size / 2.0 + Vector2(seen.x, -seen.y) * _focal / maxf(-seen.z, 0.01)


## False for what is behind the camera. That can only happen on maps that go on outside of the ball.
func is_ahead(point: Vector3) -> bool:
	return (_into_camera * point).z < -0.1


## How close something in the ball is to the player, from 0 at the far side to 1 at the near one.
func closeness(point: Vector3) -> float:
	return clampf((_distance + 1.0 + (_into_camera * point).z) / 2.0, 0.0, 1.0)


## How many pixels something is wide that is one unit wide and at this point.
func pixels_at(point: Vector3) -> float:
	return _focal / maxf(-(_into_camera * point).z, 0.01)


## What is under a point of this control: where the camera is, and which way that leads.
func ray_at(at: Vector2) -> Array[Vector3]:
	var way := Vector3(at.x - size.x / 2.0, size.y / 2.0 - at.y, -_focal).normalized()
	return [camera.position, camera.basis * way]


## The point under the mouse on the plane that is this high above the middle. When one looks at that
## plane from the side, it is the closest point to the middle instead.
func plane_point(at: Vector2, height := 0.0) -> Vector3:
	var ray := ray_at(at)
	if absf(ray[1].y) > 0.10:
		var along := (height - ray[0].y) / ray[1].y
		if along > 0.0 and along < _distance * 4.0:
			return ray[0] + ray[1] * along
	var upright := Vector3(camera.basis.z.x, 0.0, camera.basis.z.z).normalized()
	return ray[0] - ray[1] * (ray[0].dot(upright) / ray[1].dot(upright))


## How high above a point of the map the mouse is, if it moves straight up or down from there.
func height_above(foot: Vector3, at: Vector2) -> float:
	# Where the line through the mouse comes closest to the one that goes straight up.
	var ray := ray_at(at)
	var off := foot - ray[0]
	var slope := ray[1].y
	return (slope * off.dot(ray[1]) - off.y) / maxf(1.0 - slope * slope, 0.02)


# ---------------------------------------------------------------- the mouse

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE]:
		if event.pressed:
			_drag = event.position
			_has_dragged = event.button_index == MOUSE_BUTTON_MIDDLE  # so that is never a click
			_is_moving = _has_dragged or event.shift_pressed
			if event.double_click and not _has_dragged:
				_clicked(event.position, true)
		else:
			if not _has_dragged and _drag != Vector2.INF:
				_clicked(event.position, false)
			_drag = Vector2.INF
	elif event is InputEventMouseMotion and _drag != Vector2.INF:
		if _has_dragged or event.position.distance_to(_drag) > SLACK:
			if _is_moving:
				_moved(_drag, event.position)
			elif can_turn:
				var by: Vector2 = event.position - _drag
				turn(Vector2(-by.x, by.y) * TURN_SPEED)
			_drag = event.position
			_has_dragged = true


# ------------------------------------------------------------------- drawing

static func _new_circle() -> PackedVector2Array:
	var circle := PackedVector2Array()
	for i in 15:
		circle.append(Vector2.from_angle(i * TAU / 14.0))
	return circle


func _draw() -> void:
	var area := Rect2(Vector2.ZERO, size)
	if view:
		draw_texture_rect(view.get_texture(), area, false)
	if glow().a > 0.0:
		if _shine.is_outdated([size, glow()]):
			Console.shimmer(_shine, area, glow())
		_shine.put_on(self)


## The faint light of the display. A map without one of its own has none.
func glow() -> Color:
	return Color(0.45, 0.89, 0.62)


func _draw_all_marks(on: Layer) -> void:
	if Game.current:
		_draw_marks(on)


## Something is above or below a plane: a line down to it, and a small ring where that ends.
func draw_stalk(on: CanvasItem, tip: Vector3, height: float, tint: Color, ring := 0.024) -> void:
	var foot := Vector3(tip.x, height, tip.z)
	if not is_ahead(tip) or not is_ahead(foot):
		return
	var at := spot_of(foot)
	var onto := Transform2D(spot_of(foot + Vector3.RIGHT * ring) - at, spot_of(foot + Vector3.BACK * ring) - at, at)
	on.draw_polyline(onto * _circle, Color(tint, tint.a * 0.75), 1.2, true)
	if absf(tip.y - height) > 0.004:
		on.draw_line(at, spot_of(tip), Color(tint, tint.a * 0.6), 1.2, true)


## Writes the bearings around the disc, and with `heights` also how far up or down it is along an arc
## over the front of it.
func draw_bearings(on: CanvasItem, tint: Color, heights := true) -> void:
	for i in 8:
		var out := Vector3.FORWARD.rotated(Vector3.UP, -i * PI / 4.0) * 1.11
		_write_at(on, out, "%03d" % (i * 45), 11, Color(tint, 0.42 + 0.45 * closeness(out)))
	for degrees: int in [-60, -30, 30, 60] if heights else []:
		var out := Vector3.FORWARD.rotated(Vector3.RIGHT, deg_to_rad(degrees)) * 1.10
		_write_at(on, out, "%+d°" % degrees, 10, Color(tint, 0.30 + 0.35 * closeness(out)))


func _write_at(on: CanvasItem, point: Vector3, text: String, letters: int, tint: Color) -> void:
	var at := spot_of(point) + Vector2(-20, letters * 0.36)
	on.draw_string_outline(get_theme_default_font(), at, text, HORIZONTAL_ALIGNMENT_CENTER, 40, letters, 4, Color(DARK, tint.a * 0.8))
	on.draw_string(get_theme_default_font(), at, text, HORIZONTAL_ALIGNMENT_CENTER, 40, letters, tint)


## How well one can see the disc: 1 from above or below, and 0 when it is only a line.
func tilt() -> float:
	return smoothstep(0.08, 0.30, absf(facing().z.y))


# ------------------------------------------------------- things to put on a map

## Makes a sheet for lines in space, see MapLines.
func new_lines() -> MapLines:
	var lines := MapLines.new()
	stage.add_child(lines)
	return lines


## A ball with a radius of one that can only be seen at its rim.
static func new_ball(tint: Color, strength := Vector2(0.30, 0.02)) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 64
	mesh.rings = 32
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://assets/shaders/map_ball.gdshader")
	paint.set_shader_parameter(&"tint", tint)
	paint.set_shader_parameter(&"strength", strength)
	return new_shape(mesh, paint)


## Our own ship as a hologram, with its nose towards -Z.
static func new_ship(length: float) -> Node3D:
	var ship := Node3D.new()
	var model := Node3D.new()
	var paint := new_hologram(OWN_SHIP)
	var visuals := Game.current.ship.visuals
	for part: MeshInstance3D in visuals.get_node("Model").find_children("*", "MeshInstance3D", true, false):
		var copy := new_shape(part.mesh, paint)
		copy.transform = visuals.global_transform.affine_inverse() * part.global_transform
		model.add_child(copy)
	model.scale = Vector3.ONE * length / SHIP_LENGTH
	ship.add_child(model)
	return ship


## An arrow that is one unit long and points to -Z, with its middle in the middle.
static func new_arrow(paint: ShaderMaterial, thickness := 0.16) -> Node3D:
	var arrow := Node3D.new()
	for part: Array in [[0.0, thickness * 1.9, 0.52, -0.24], [thickness * 0.8, thickness * 0.8, 0.5, 0.25]]:
		var mesh := CylinderMesh.new()
		mesh.top_radius = part[0]
		mesh.bottom_radius = part[1]
		mesh.height = part[2]
		mesh.radial_segments = 20
		mesh.rings = 1
		var shape := new_shape(mesh, paint)
		shape.transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0, 0, part[3]))
		arrow.add_child(shape)
	return arrow


## What solid things on a map are made of.
static func new_hologram(tint: Color, reach := 1000.0) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = MapGiants.MODEL
	paint.set_shader_parameter(&"tint", tint)
	paint.set_shader_parameter(&"reach", reach)
	return paint


static func new_shape(mesh: Mesh, paint: Material) -> MeshInstance3D:
	var shape := MeshInstance3D.new()
	shape.mesh = mesh
	shape.material_override = paint
	shape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return shape
