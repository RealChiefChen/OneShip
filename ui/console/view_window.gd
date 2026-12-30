@tool
class_name ViewWindow
extends Control
## A window in the control panel that looks into a 3D view. Put a SubViewport
## inside it. The view is drawn at the screen's real resolution, so it stays
## sharp when the game window is large.

## Thickness of the metal around the glass.
@export var frame := 14.0:
	set(new_frame):
		frame = new_frame
		queue_redraw()
@export var bolts := 5
## Draws the view larger than it is shown, which makes fine lines smoother.
@export_range(1.0, 3.0) var oversample := 1.0

var view: SubViewport

## Drawings have hard edges, and only real pictures get smoothed by the settings.
var _is_smooth := false
var _metal := Ink.new()
var _shine := Ink.new()


func _ready() -> void:
	for child in get_children():
		if child is SubViewport:
			view = child
			view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			_is_smooth = view.msaa_3d != Viewport.MSAA_DISABLED
			# A view of space stays one, even when it moves into a panel with a world of its own.
			if not view.own_world_3d and not Engine.is_editor_hint():
				view.world_3d = get_viewport().find_world_3d()
	if _is_smooth and not Engine.is_editor_hint():
		Settings.changed.connect(_follow_settings)
		_follow_settings()
	resized.connect(_fit)
	_fit()


## It moves to another viewport when the panel around it becomes solid.
func _enter_tree() -> void:
	get_viewport().size_changed.connect(_fit)


func _exit_tree() -> void:
	get_viewport().size_changed.disconnect(_fit)


## A thick frame, bolted to the plate, with the glass deep inside of it.
func build(module: PanelModule) -> void:
	var area := module.area_of(self)
	var glass := area.grow(-frame)
	module.hole(glass)
	module.solid.well(glass, 0.0, -14.0, Color(0.14, 0.16, 0.19), Console.GLASS)
	module.solid.drawn = 0.0
	module.solid.frame(glass, frame - 1.0, 0.0, 8.0, Color(0.23, 0.26, 0.31), Solid.PAINT, 10.0)
	module.solid.drawn = 1.0
	module.shade.shadow(area.grow(-1.0), 8.0, 0.25, 0.55, 10.0)
	for i in bolts:
		var along := float(i) / maxi(bolts - 1, 1)
		for down: float in [frame * 0.42, size.y - frame * 0.42]:
			module.solid.screw(area.position + Vector2(lerpf(frame * 0.5, size.x - frame * 0.5, along), down), 7.6, 3.0, 0.4 + i * 1.7 + down)
		if i > 0 and i < bolts - 1:
			for across: float in [frame * 0.42, size.x - frame * 0.42]:
				module.solid.screw(area.position + Vector2(across, size.y * along), 7.6, 3.0, i * 0.9 + across)
	module.glass.face([Vector3(glass.position.x, glass.position.y, -4.0), Vector3(glass.end.x, glass.position.y, -4.0), Vector3(glass.end.x, glass.end.y, -4.0), Vector3(glass.position.x, glass.end.y, -4.0)], Vector3.BACK, Color.WHITE)


## The part you can see through.
func pane() -> Rect2:
	return Rect2(Vector2.ZERO, size).grow(-frame)


## Where something in the 3D view appears on this control.
func spot_of(point: Vector3) -> Vector2:
	var camera := view.get_camera_3d()
	return pane().position + camera.unproject_position(point) * pane().size / Vector2(view.size)


## Lets the player look around what is behind the glass by leaning over, as if it really was in
## there. `inside` is the camera of the view. It has to look at the middle of everything from this
## distance. What is that far away stays where it is in the window. Closer things stand out
## from it, and everything else is behind.
func look_through(inside: Camera3D, distance: float) -> void:
	var panel := Panel3D.of(self)
	if panel == null:
		return
	var aside := panel.eye_from(self) * distance
	inside.translate_object_local(Vector3(aside.x, aside.y, 0.0))
	inside.set_frustum(2.0 * inside.near * tan(deg_to_rad(inside.fov) / 2.0), -aside * inside.near / distance, inside.near, inside.far)


func _follow_settings() -> void:
	Settings.set_up(view)


func _fit() -> void:
	if view and not Engine.is_editor_hint():
		# How many real pixels there are for each of those that the layout is measured in.
		var home := get_viewport()
		var fine := (home as SubViewport).size.x / home.get_visible_rect().size.x / Panel3D.OVERSAMPLE if home is SubViewport else home.get_screen_transform().get_scale().x
		var pixels := pane().size * fine * oversample
		view.size = Vector2i(maxi(16, roundi(pixels.x)), maxi(16, roundi(pixels.y)))


func _draw() -> void:
	var glass := pane()
	if Console.is_solid(self):
		if view:
			draw_texture_rect(view.get_texture(), glass, false)
		return
	if _metal.is_outdated([size, frame, bolts]):
		Console.plate(_metal, Rect2(Vector2.ZERO, size), 10.0, Console.PLATE.lightened(0.06), 4.0)
		for i in bolts:
			var along := float(i) / maxi(bolts - 1, 1)
			for edge: Vector2 in [Vector2(lerpf(frame * 0.5, size.x - frame * 0.5, along), frame * 0.5), Vector2(lerpf(frame * 0.5, size.x - frame * 0.5, along), size.y - frame * 0.5)]:
				Console.screw(_metal, edge, 0.4 + i * 1.7)
			if i > 0 and i < bolts - 1:
				Console.screw(_metal, Vector2(frame * 0.5, size.y * along), i * 0.9)
				Console.screw(_metal, Vector2(size.x - frame * 0.5, size.y * along), i * 1.1 + 1.0)
		_metal.rect(glass.grow(3.0), Color(0, 0, 0, 0.8))
		_metal.bar(Vector2(glass.position.x - 3, glass.end.y + 3.5), glass.end + Vector2(3, 3.5), Console.EDGE_LIGHT)
		# A faint reflection, and a shadow where the frame overhangs the glass.
		var a := glass.position
		var b := glass.end
		var dark := Color(0, 0, 0, 0.4)
		_shine.clear()
		_shine.shape(PackedVector2Array([a, Vector2(a.x + glass.size.x * 0.34, a.y), Vector2(a.x, a.y + glass.size.y * 0.52)]), Color(0.8, 0.9, 1.0, 0.035))
		_shine.fade(Rect2(a, Vector2(glass.size.x, 12)), Color(0, 0, 0, 0.5), Color(0, 0, 0, 0))
		_shine.shade(PackedVector2Array([a, Vector2(a.x + 9, a.y), Vector2(a.x + 9, b.y), Vector2(a.x, b.y)]), PackedColorArray([dark, Color(dark, 0.0), Color(dark, 0.0), dark]))
	_metal.put_on(self)
	if view and not Engine.is_editor_hint():
		draw_texture_rect(view.get_texture(), glass, false)
	else:
		draw_rect(glass, Console.GLASS)
	_shine.put_on(self)
