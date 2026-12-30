@tool
class_name ConsoleButton
extends BaseButton
## A push button on a control panel. It shows the key that does the same thing,
## and can carry a row of lights to double as a gauge. On a solid panel its cap goes down when
## it is pressed, with the mouse or with that key.

@export var caption := "":
	set(new_caption):
		if new_caption != caption:
			caption = new_caption
			queue_redraw()
## The keyboard key or mouse button with the same effect.
@export var key := "":
	set(new_key):
		if new_key != key:
			key = new_key
			queue_redraw()
## The input action that belongs to that key.
@export var action := &""
@export var tint := Color(0.36, 0.78, 0.98):
	set(new_tint):
		if new_tint != tint:
			tint = new_tint
			queue_redraw()
@export var centered := false

## How far the cap sticks out, and how far it goes down, in pixels.
const HEIGHT := 9.0
const TRAVEL := 5.0

## Lights the button up, to show that what it does is switched on.
var lit := false:
	set(new_lit):
		if new_lit != lit:
			lit = new_lit
			queue_redraw()
## Text at the right-hand side, such as a percentage.
var reading := "":
	set(new_reading):
		if new_reading != reading:
			reading = new_reading
			queue_redraw()
## Share of the lights that are on, 0 to 1. Below zero there are none.
var level := -1.0:
	set(new_level):
		new_level = snappedf(new_level, 0.0025)
		if new_level != level:
			level = new_level
			queue_redraw()
var level_color := Console.GOOD:
	set(new_color):
		if new_color != level_color:
			level_color = new_color
			queue_redraw()

var _ink := Ink.new()
## The cap on a solid panel, and how far it is down, 0 to 1.
var _cap: Node3D
var _pushed := 0.0


func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	button_down.connect(queue_redraw)
	button_up.connect(queue_redraw)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)


func _get_minimum_size() -> Vector2:
	return Vector2(40, 25)


## Whether it is held down with the mouse, or with its key.
func _is_down() -> bool:
	return not disabled and (is_pressed() or (action != &"" and InputMap.has_action(action) and Input.is_action_pressed(action)))


func build(module: PanelModule) -> void:
	var area := module.area_of(self)
	module.solid.drawn = 0.0
	module.solid.block(area.grow(-0.5), 0.0, 0.5, Color(0.012, 0.014, 0.018), Solid.RUBBER)
	module.solid.drawn = 1.0
	module.shade.shadow(area.grow(-0.5), 5.0, 0.3, 0.5)
	var shape := module.new_part()
	shape.block(area.grow(-2.0), 0.6, HEIGHT, Console.CAP, Solid.PLASTIC, 2.4, 4.0)
	# The light on its left side is a rod of glass in the cap.
	shape.block(Rect2(area.position + Vector2(6.5, 7), Vector2(3.5, size.y - 14)), HEIGHT - 1.0, HEIGHT + 0.9, Console.GLASS, Solid.GLOSS, 0.7)
	_cap = module.add_part(shape)
	_move_cap()


func _move_cap() -> void:
	_cap.position.z = -_pushed * TRAVEL * Solid.UNIT


func _process(delta: float) -> void:
	if not is_instance_valid(_cap):
		return
	var goal := float(_is_down())
	if _pushed != goal:
		_pushed = move_toward(_pushed, goal, delta * (24.0 if goal > 0.5 else 11.0))
		_move_cap()


func _draw() -> void:
	var font := get_theme_default_font()
	var solid := Console.is_solid(self)
	var down := is_pressed() and not disabled
	var cap := Rect2(2, 1.0 if not down or solid else 2.5, size.x - 4, size.y - 4)
	var color := Console.CAP if not disabled else Console.PLATE
	if lit:
		color = color.lerp(tint, 0.34)
	if is_hovered() and not disabled:
		color = color.lightened(0.07)
	if down:
		color = color.darkened(0.12)

	var strip := Rect2(cap.position + Vector2(5, 6), Vector2(3, cap.size.y - 12))
	var has_level := level >= 0.0
	var middle := cap.position.y + (cap.size.y - (12.0 if has_level else 0.0)) / 2.0 + 5.0
	var ink := Color(Console.ENGRAVED, 0.42) if disabled else Color.WHITE if lit else Console.ENGRAVED
	var left := strip.end.x + 7.0
	var caption_width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var key_width := font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 9.0 if not key.is_empty() else 0.0
	if centered:
		var gap := 7.0 if key_width > 0.0 and caption_width > 0.0 else 0.0
		left = maxf(left, cap.position.x + (cap.size.x - key_width - gap - caption_width) / 2.0)

	if _ink.is_outdated([size, down, color, tint, lit, disabled, is_hovered(), level, level_color, left, key_width, solid]):
		if solid:
			_draw_light_in_cap()
		else:
			_ink.rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55))
			Console.plate(_ink, cap, 4.0, color, 0.0 if down else 1.5)
		# A light down the left side, brighter while the button is on.
		if lit:
			_ink.rect(strip.grow(2.0), Color(tint, 0.28))
		_ink.rect(strip.grow(0.5) if solid else strip, tint.lightened(0.2) if lit else Color(tint, 0.16 if disabled else 0.40))
		if key_width > 0.0:
			var box := Rect2(left, middle - 14.0, key_width, 18)
			_ink.rect(box, Color(0, 0, 0, 0.42))
			_ink.frame(box, Color(tint, 0.18 if disabled else 0.65))
		if has_level:
			Console.leds(_ink, Rect2(strip.end.x + 7.0, cap.end.y - 12.0, cap.end.x - strip.end.x - 16.0, 6), level, level_color)
	_ink.put_on(self)

	if key_width > 0.0:
		draw_string(font, Vector2(left, middle - 0.5), key, HORIZONTAL_ALIGNMENT_CENTER, key_width, 12, Color(tint.lightened(0.35), 0.4 if disabled else 1.0))
		left += key_width + 7.0
	draw_string(font, Vector2(left, middle), caption, HORIZONTAL_ALIGNMENT_LEFT, cap.end.x - left - 6.0, 14, ink)
	if not reading.is_empty():
		draw_string(font, Vector2(left, middle), reading, HORIZONTAL_ALIGNMENT_RIGHT, cap.end.x - left - 9.0, 15, level_color.lightened(0.25) if has_level else ink)


## The cap of a solid button is see-through, with a lamp inside. This is what shines through it.
func _draw_light_in_cap() -> void:
	var all := Rect2(Vector2.ZERO, size)
	if lit:
		_ink.rect(all, Color(tint, 0.24))
		_ink.fade(Rect2(Vector2(0, size.y * 0.3), Vector2(size.x, size.y * 0.7)), Color(tint, 0.0), Color(tint, 0.16))
	if disabled:
		_ink.rect(all, Color(0, 0, 0, 0.35))
	elif is_hovered():
		_ink.rect(all, Color(0.75, 0.85, 1.0, 0.07))
