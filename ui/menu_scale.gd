class_name MenuScale
extends Control
## Everything in here is as large as the player wants menus to be, see `menu_scale` in
## autoload/settings.gd.
##
## It is laid out as if the window was smaller or larger, and then drawn so that it fills the
## window again. So anchors and containers work as always. The control panels of the stations
## have nothing to do with this.

## Space around the menu, which does not grow along with it.
@export var margin := Vector2.ZERO
## The menu cannot be larger than this, or it would not fit into the smallest window: 1280 x 720
## pixels. Everything is stretched in larger ones, so there is always at least that much room.
@export var most := 1.4

var _is_sharp := false


func _ready() -> void:
	Settings.changed.connect(_fit)
	get_parent_control().resized.connect(_fit)
	visibility_changed.connect(_sharpen)
	_fit()


func _exit_tree() -> void:
	if _is_sharp:
		get_viewport().oversampling_override = 0.0


func _fit() -> void:
	var zoom := minf(Settings.menu_scale, most)
	scale = Vector2.ONE * zoom
	position = margin
	size = (get_parent_area_size() - margin * 2.0) / zoom
	_sharpen()


## Letters are drawn once and then used again and again. That has to happen at the size that they
## have on the screen in the end, or they are blurred.
func _sharpen() -> void:
	var view := get_viewport()
	if is_visible_in_tree() and not is_equal_approx(scale.x, 1.0):
		_is_sharp = true
		view.oversampling_override = view.get_final_transform().get_scale().x * scale.x
	elif _is_sharp:
		_is_sharp = false
		view.oversampling_override = 0.0


## Drop-downs are windows of their own. Godot makes them as large as the rest of the menu, but not
## as sharp. It decides about that whenever one opens, so this has to wait until it has.
static func sharpen_choices(button: OptionButton) -> void:
	var choices := button.get_popup()
	choices.about_to_popup.connect(func() -> void:
		await button.get_tree().process_frame
		if is_instance_valid(button) and button.is_inside_tree() and button.get_viewport().oversampling_override > 0.0:
			choices.oversampling_override = button.get_viewport().oversampling_override)
