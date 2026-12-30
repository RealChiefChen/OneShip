@tool
class_name Panel3D
extends Control
## Turns a flat layout of controls into a real control panel: plates that are bent towards the
## player, with buttons that go down, knobs that turn, needles, lamps and screens behind glass.
##
## In the editor, put a layout inside of this and arrange it like any other. In the game it
## moves into a picture that nobody sees by itself, which holds all the letters and lights. Then
## every ConsoleModule in it becomes a solid plate, see PanelModule, and the picture lies over
## all of them. The controls still do their work in the layout. When the mouse is over a plate, this
## finds out where that is in the layout and passes everything on that the mouse does.
##
## Everything here is measured in the pixels of the layout, and is only turned into the units of the
## 3D scene at the very end. See Solid.

## The space between two plates.
const GAP := 10.0
## How much of the panel the player sees at once, from top to bottom in degrees.
const FOV := 34.0
## Room that is left at the edges of the screen: at the sides, above, and below for the list of keys.
const MARGIN := Vector2(6.0, 4.0)
const KEYS_ROOM := 27.0
## How far that list stands out, so that no other plate is in front of it.
const KEYS_LIFT := 125.0
## The letters and lights are drawn this many times as large as they are shown, or they would not
## be sharp where the panel is bent.
const OVERSAMPLE := 1.6
## How far the player leans over with the mouse, and how far something sticks out where the mouse
## is assumed to touch it.
const LEAN := Vector2(115.0, 52.0)
const TOUCH := 4.0
## Below the layout there is room for plates that float in front of the panel: the list of keys and
## covers. See add_cover() and shift_of().
const COVER_ROOM := 230.0
## How many levels of containers there can be in a layout. See _settle().
const SETTLE_ROUNDS := 10

## The brightness of the lamp over the player's shoulder, and where it is.
const KEY_LIGHT := 1.25
const KEY_PLACE := Vector3(-5.0, 9.0, 8.5)

const THEME := preload("res://ui/theme.tres")
const SOLID_SHADER := preload("res://ui/console/panel_solid.gdshader")
## Does the same in a third of the time, for computers that need it.
const SIMPLE_SHADER := preload("res://ui/console/panel_simple.gdshader")

## The color of the light that shines on the panel from below.
@export var accent := Color(0.36, 0.78, 0.98)
## Leaves out everything behind the plates, for a panel that hangs in front of something else.
@export var see_through := false

var view: SubViewport
## What the plates are made of, the same for those that have a battery, so that their lights never
## go out, and for glass and soft shadows.
var paint: ShaderMaterial
var lasting_paint: ShaderMaterial
var glass_paint: ShaderMaterial
var shade_paint: ShaderMaterial
## How bright its letters and lights are. The station turns them off when it has no power.
var light := 1.0
## Where the player looks, -1 to 1, while the mouse belongs to something else.
var glance := Vector2.ZERO

## The picture with all letters and lights, and the layout in it.
var _drawing: SubViewport
var _sheet: Control
var _camera: Camera3D
var _key_light: DirectionalLight3D
var _modules: Array[PanelModule] = []
var _covers: Array[ConsoleModule] = []
var _keys: KeyPlate
var _wall: MeshInstance3D
var _distance := 1000.0
var _height := 0.0
var _lean := Vector2.ZERO
var _shake := 0.0
var _rounds := 0
var _is_empty := false
## The plate that the mouse went down on. Everything goes there until the button is let go.
var _held: PanelModule
var _last_spot := Vector2.ZERO
var _has_mouse := false

static var _grain: Texture2D


## The panel that a control is on, or null if it is in a flat layout.
static func of(control: CanvasItem) -> Panel3D:
	var home := control.get_viewport() if control.is_inside_tree() else null
	return home.get_meta(&"panel") if home and home.has_meta(&"panel") else null


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	mouse_filter = Control.MOUSE_FILTER_PASS
	_set_up_views()
	_set_up_scene()
	for child in get_children():
		if child is Control:
			child.reparent(_sheet, false)
	_keys = KeyPlate.new()
	_sheet.add_child(_keys)
	resized.connect(_fit)
	get_viewport().size_changed.connect(_fit)
	mouse_exited.connect(_let_go)
	Settings.changed.connect(_follow_settings)
	_follow_settings()
	_fit()


func _set_up_views() -> void:
	view = SubViewport.new()
	view.own_world_3d = true
	view.handle_input_locally = false
	view.transparent_bg = see_through
	# Everything on it moves in _process(), so there is nothing to smooth.
	view.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view, false, Node.INTERNAL_MODE_FRONT)
	_drawing = SubViewport.new()
	_drawing.disable_3d = true
	_drawing.transparent_bg = true
	_drawing.size_2d_override_stretch = true
	_drawing.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_drawing.set_meta(&"panel", self)
	view.add_child(_drawing)
	_sheet = Control.new()
	_sheet.theme = THEME
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drawing.add_child(_sheet)

	paint = ShaderMaterial.new()
	paint.shader = SOLID_SHADER
	paint.set_shader_parameter(&"drawing", _drawing.get_texture())
	paint.set_shader_parameter(&"grain", _brushed())
	paint.set_shader_parameter(&"accent", accent)
	paint.set_shader_parameter(&"key_way", KEY_PLACE.normalized())
	lasting_paint = paint.duplicate()
	shade_paint = ShaderMaterial.new()
	shade_paint.shader = preload("res://ui/console/panel_shade.gdshader")
	glass_paint = ShaderMaterial.new()
	glass_paint.shader = preload("res://ui/console/panel_glass.gdshader")
	glass_paint.render_priority = 1


## Long scratches in one direction. It is made once and then used for every panel.
static func _brushed() -> Texture2D:
	if _grain == null:
		var noise := FastNoiseLite.new()
		noise.frequency = 0.9
		noise.seed = 3
		var picture := Image.create(128, 256, false, Image.FORMAT_L8)
		for y in 256:
			for x in 128:
				var long := noise.get_noise_2d(x * 0.02, y) * 0.75 + noise.get_noise_2d(x * 0.12 + 60.0, y * 0.5) * 0.35
				picture.set_pixel(x, y, Color.from_hsv(0.0, 0.0, clampf(0.5 + long * 0.5, 0.0, 1.0)))
		picture.generate_mipmaps()
		_grain = ImageTexture.create_from_image(picture)
	return _grain


func _set_up_scene() -> void:
	var sky := Sky.new()
	sky.sky_material = ShaderMaterial.new()
	(sky.sky_material as ShaderMaterial).shader = preload("res://ui/console/panel_sky.gdshader")
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	var around := Environment.new()
	around.background_mode = Environment.BG_CLEAR_COLOR if see_through else Environment.BG_COLOR
	around.background_color = Color(0.010, 0.013, 0.018)
	around.sky = sky
	around.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	around.ambient_light_energy = 0.9
	around.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	around.glow_intensity = 0.32
	around.glow_strength = 0.85
	around.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	around.glow_hdr_threshold = 0.82
	var world := WorldEnvironment.new()
	world.environment = around
	view.add_child(world)

	_camera = Camera3D.new()
	_camera.fov = FOV
	_camera.near = 1.0
	_camera.far = 60.0
	view.add_child(_camera)
	_camera.make_current()

	# A lamp over the left shoulder. Its light comes in at a low angle, so that everything that
	# sticks out has a bright edge and a shadow.
	_key_light = DirectionalLight3D.new()
	_key_light.light_color = Color(0.94, 0.97, 1.0)
	_key_light.light_energy = KEY_LIGHT
	_key_light.light_angular_distance = 1.2
	_key_light.shadow_blur = 1.4
	# With less than this there are fine stripes on the left plate, where the light hardly gets.
	_key_light.shadow_bias = 0.05
	_key_light.shadow_normal_bias = 1.6
	_key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_key_light.directional_shadow_max_distance = 34.0
	view.add_child(_key_light)
	_key_light.look_at_from_position(KEY_PLACE, Vector3.ZERO)
	var below := OmniLight3D.new()
	below.light_color = accent
	below.light_energy = 1.1
	below.omni_range = 11.0
	below.position = Vector3(0.0, -5.2, 3.4)
	view.add_child(below)


func _follow_settings() -> void:
	Settings.set_up(view)
	_key_light.shadow_enabled = Settings.shadows > Settings.OFF
	for one: ShaderMaterial in [paint, lasting_paint]:
		one.shader = SIMPLE_SHADER if Settings.detail == Settings.LOW else SOLID_SHADER
	for child in view.get_children():
		if child is WorldEnvironment:
			child.environment.glow_enabled = Settings.glow and not see_through


## A plate that comes up in front of the panel while it is visible. In the layout it is below
## everything else.
func add_cover(cover: ConsoleModule) -> void:
	_covers.append(cover)
	_sheet.add_child(cover)
	_fit()


func is_cover(plate: ConsoleModule) -> bool:
	return plate in _covers


## Whether a plate is in front of the panel and not a part of it.
func is_floating(plate: ConsoleModule) -> bool:
	return plate == _keys or plate in _covers


## How far a plate is from where it is in the layout, in pixels: to the right, up and towards the
## player. The ones that are parts of the panel are right there.
func shift_of(plate: ConsoleModule, area: Rect2) -> Vector3:
	var up := area.get_center().y - size.y / 2.0  # from there to the middle of the panel
	if is_cover(plate):
		return Vector3(0.0, up + _height, plate.lift)
	if plate == _keys:
		# Just above the lower edge of the screen, from where the player looks.
		var focal := size.y / 2.0 / tan(deg_to_rad(FOV) / 2.0)
		var smaller := (_distance - KEYS_LIFT) / focal
		return Vector3(0.0, up + _height - (size.y / 2.0 - KEYS_ROOM / 2.0) * smaller, KEYS_LIFT)
	return Vector3(0.0, 0.0, plate.lift)


## Lists the keys of the station on a strip along the lower edge.
func show_keys(keys: Array, tint: Color) -> void:
	_keys.show_keys(keys, tint)


func set_keys_shown(on: bool) -> void:
	_keys.visible = on


# ------------------------------------------------------------- size and shape

## An empty sheet for solid shapes on this panel. See Solid.
func new_solid(pivot := Vector3.INF) -> Solid:
	return Solid.new(Vector2(_drawing.size_2d_override), pivot if pivot != Vector3.INF else Vector3(size.x / 2.0, size.y / 2.0, 0.0))


## Where a place in the layout is in the 3D scene, before any plate is bent.
func to_space(place: Vector3) -> Vector3:
	return Vector3(place.x - size.x / 2.0, size.y / 2.0 - place.y, place.z) * Solid.UNIT


func _fit() -> void:
	var pixels := size * get_viewport().get_screen_transform().get_scale()
	view.size = Vector2i(pixels.round()).max(Vector2i.ONE * 16)
	var canvas := size + Vector2(0, COVER_ROOM)
	_drawing.size_2d_override = Vector2i(canvas.ceil())
	_drawing.size = Vector2i((Vector2(_drawing.size_2d_override) * pixels.x / maxf(size.x, 1.0) * OVERSAMPLE).round()).max(Vector2i.ONE * 16)
	_sheet.size = size
	_keys.size = Vector2((size.x - 2.0 * MARGIN.x) * 0.9, KeyPlate.HEIGHT)
	_keys.position = Vector2((size.x - _keys.size.x) / 2.0, size.y + COVER_ROOM - KeyPlate.HEIGHT - 6.0)
	for one: ShaderMaterial in [paint, lasting_paint]:
		one.set_shader_parameter(&"grain_scale", canvas / Vector2(900.0, 256.0))
	for cover in _covers:
		cover.position = Vector2((size.x - cover.size.x) / 2.0, size.y + 12.0)
	var is_waiting := _rounds > 0
	_rounds = SETTLE_ROUNDS
	if not is_waiting:
		_settle.call_deferred()


## Containers arrange what is in them a moment later, one level after the other. This waits for
## that, but all of it still happens before anything is drawn.
func _settle() -> void:
	_rounds -= 1
	if _rounds > 0:
		_settle.call_deferred()
	elif is_inside_tree():
		_build()


func _build() -> void:
	for module in _modules:
		module.free()
	_modules.clear()
	_held = null
	_find_modules(_sheet)
	_frame_view()
	for module in _modules:
		module.place()
	if not see_through:
		_build_wall()


## The wall that the panel is mounted on. There is not much to see of it between the plates.
func _build_wall() -> void:
	var shape := new_solid()
	shape.drawn = 0.0
	var dark := Color(0.034, 0.040, 0.050)
	shape.block(Rect2(-size.x * 0.3, -size.y * 0.3, size.x * 1.6, size.y * 1.6), -150.0, -120.0, dark)
	for i in range(-2, 13):
		shape.block(Rect2(size.x * i / 10.0 - 16.0, -size.y * 0.3, 32.0, size.y * 1.6), -120.0, -92.0, dark.lightened(0.05), Solid.PAINT, 7.0)
	for y: float in [-10.0, 90.0, size.y - 60.0]:
		shape.rod(Vector2(-size.x * 0.3, y), Vector2(size.x * 1.3, y), -84.0, 7.0, Color(0.16, 0.18, 0.21))
		shape.rod(Vector2(-size.x * 0.3, y + 18.0), Vector2(size.x * 1.3, y + 18.0), -86.0, 4.0, Color(0.30, 0.17, 0.09), Solid.RUBBER)
	if _wall == null:
		_wall = MeshInstance3D.new()
		_wall.material_override = paint
		view.add_child(_wall)
	_wall.mesh = shape.to_mesh()


func _find_modules(parent: Node) -> void:
	for child in parent.get_children():
		if child is ConsoleModule:
			var module := PanelModule.new()
			module.panel = self
			module.plate = child
			view.add_child(module)
			module.build()
			_modules.append(module)
		elif child is Control:
			_find_modules(child)


## Moves the camera back until all plates are in the picture, and up or down until there is as much
## room above as below.
func _frame_view() -> void:
	var corners := PackedVector3Array()
	for module in _modules:
		if is_floating(module.plate):
			continue
		var place := module.area
		for corner: Vector2 in [place.position, Vector2(place.end.x, place.position.y), place.end, Vector2(place.position.x, place.end.y)]:
			corners.append(module.transform * to_space(Vector3(corner.x, corner.y, 0.0)) / Solid.UNIT)
	var focal := size.y / 2.0 / tan(deg_to_rad(FOV) / 2.0)
	_distance = focal
	_height = 0.0
	if corners.is_empty():
		return
	for attempt in 24:
		var widest := 0.0
		var top := -INF
		var bottom := INF
		for corner in corners:
			var enlarged := focal / (_distance - corner.z)
			widest = maxf(widest, absf(corner.x) * enlarged)
			top = maxf(top, (corner.y - _height) * enlarged)
			bottom = minf(bottom, (corner.y - _height) * enlarged)
		var too_wide := widest / (size.x / 2.0 - MARGIN.x)
		var too_tall := (top - bottom) / (size.y - MARGIN.y - KEYS_ROOM)
		if see_through:  # the plates stay at the edges of the screen where they are in the layout
			too_tall = 0.0
		else:
			_height += (top + bottom - KEYS_ROOM + MARGIN.y) / 2.0
		_distance *= lerpf(1.0, maxf(too_wide, too_tall), 0.8)
	# The shadow map only has to reach around the panel, which makes it a lot finer.
	_camera.near = maxf(1.0, (_distance - 330.0) * Solid.UNIT)
	_key_light.directional_shadow_max_distance = (_distance + 160.0) * Solid.UNIT


## Where the player looks from. Call this when the camera has to be in place at once.
func _place_camera() -> void:
	var eye := Vector3(_lean.x * LEAN.x, _height - _lean.y * LEAN.y, _distance)
	var there := Vector3(_lean.x * LEAN.x * 0.25, _height - _lean.y * LEAN.y * 0.25, 0.0)
	_camera.look_at_from_position(eye * Solid.UNIT, there * Solid.UNIT)
	if _shake > 0.0:
		_camera.rotate_object_local(Vector3.FORWARD, randf_range(-1.0, 1.0) * _shake * 0.012)
		_camera.position += Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * _shake * 0.10


## From where the player looks at something on the panel: how far that is to the right and how
## far up, for every pixel that they are away from it. See ViewWindow.look_through().
func eye_from(control: Control) -> Vector2:
	for module in _modules:
		if module.plate.is_ancestor_of(control):
			var middle := control.get_global_rect().get_center()
			var eye := module.global_transform.affine_inverse() * _camera.position - to_space(Vector3(middle.x, middle.y, 0.0))
			return Vector2(eye.x, eye.y) / maxf(eye.z, 0.01)
	return Vector2.ZERO


## Shakes the panel, for when the ship is hit.
func shake(strength: float) -> void:
	_shake = maxf(_shake, strength)


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var wanted := glance
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and get_window().has_focus():
		wanted = (get_local_mouse_position() / size * 2.0 - Vector2.ONE).clampf(-1.0, 1.0)
	_lean = _lean.lerp(wanted, 1.0 - exp(-4.0 * delta))
	_shake = move_toward(_shake, 0.0, delta * maxf(_shake, 0.3) * 3.5)
	_place_camera()
	paint.set_shader_parameter(&"light", light)
	_key_light.light_energy = lerpf(0.3, KEY_LIGHT, light)
	for one: ShaderMaterial in [paint, lasting_paint]:
		one.set_shader_parameter(&"key_light", _key_light.light_energy)
	_is_empty = true
	for module in _modules:
		module.visible = module.plate.is_visible_in_tree()
		module.dim(light)
		if module.visible:
			_is_empty = false
			if module.is_outdated():
				module.build()
	# With nothing to see on it, there is nothing to do for the graphics card.
	var mode := SubViewport.UPDATE_DISABLED if _is_empty and see_through else SubViewport.UPDATE_ALWAYS
	if view.render_target_update_mode != mode:
		view.render_target_update_mode = mode
		_drawing.render_target_update_mode = mode
	queue_redraw()


func _draw() -> void:
	if view and not (_is_empty and see_through):
		draw_texture_rect(view.get_texture(), Rect2(Vector2.ZERO, size), false)


# ------------------------------------------------------------------ the mouse

## Which plate is at a place on the screen, and where in the layout that is.
func _find_spot(at: Vector2, only: PanelModule = null) -> Array:
	var pixel := at * Vector2(view.size) / size
	var from := _camera.project_ray_origin(pixel)
	var way := _camera.project_ray_normal(pixel)
	var best: PanelModule = null
	var best_spot := Vector2.ZERO
	var best_distance := INF
	for module in _modules:
		if (only and module != only) or not module.visible:
			continue
		var into := module.global_transform.affine_inverse()
		var start := into * from
		var line := into.basis * way
		if absf(line.z) < 0.0001:
			continue
		var distance := (TOUCH * Solid.UNIT - start.z) / line.z
		var hit := (start + line * distance) / Solid.UNIT
		var spot := Vector2(hit.x + size.x / 2.0, size.y / 2.0 - hit.y)
		if distance > 0.0 and distance < best_distance and (only or module.area.has_point(spot)):
			best = module
			best_spot = spot
			best_distance = distance
	return [best, best_spot]


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse or _camera == null:
		return
	_place_camera()
	var found := _find_spot(event.position, _held)
	var module: PanelModule = found[0]
	var spot: Vector2 = found[1] if module else Vector2(-1000, -1000)
	var copy: InputEventMouse = event.duplicate()
	copy.position = spot
	copy.global_position = spot
	if copy is InputEventMouseMotion:
		copy.relative = spot - _last_spot if module else Vector2.ZERO
	_last_spot = spot
	if not _has_mouse:
		_has_mouse = true
		_drawing.notify_mouse_entered()
	_drawing.push_input(copy, true)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_held = module if event.pressed else null
	if _drawing.is_input_handled():
		accept_event()
	var hovered := _drawing.gui_get_hovered_control()
	mouse_default_cursor_shape = hovered.get_cursor_shape() if hovered else CURSOR_ARROW
	tooltip_text = hovered.get_meta(&"hint", "") if hovered else ""


## The mouse is somewhere else now, for example on a menu.
func _let_go() -> void:
	if _has_mouse and _drawing.is_inside_tree():
		_has_mouse = false
		var away := InputEventMouseMotion.new()
		away.position = Vector2(-1000, -1000)
		away.global_position = away.position
		_drawing.push_input(away, true)
		_drawing.notify_mouse_exited()
