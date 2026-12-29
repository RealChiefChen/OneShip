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
	if _is_smooth and not Engine.is_editor_hint():
		Settings.changed.connect(_follow_settings)
		_follow_settings()
	resized.connect(_fit)
	get_viewport().size_changed.connect(_fit)
	_fit()


## The part you can see through.
func pane() -> Rect2:
	return Rect2(Vector2.ZERO, size).grow(-frame)


## Where something in the 3D view appears on this control.
func spot_of(point: Vector3) -> Vector2:
	var camera := view.get_camera_3d()
	return pane().position + camera.unproject_position(point) * pane().size / Vector2(view.size)


func _follow_settings() -> void:
	Settings.set_up(view)


func _fit() -> void:
	if view and not Engine.is_editor_hint():
		var pixels := pane().size * get_viewport().get_screen_transform().get_scale() * oversample
		view.size = Vector2i(maxi(16, roundi(pixels.x)), maxi(16, roundi(pixels.y)))


func _draw() -> void:
	var glass := pane()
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
