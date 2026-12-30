extends Control
## The crosshair in the Gunner's window, with scales along two edges that move
## with the turret: bearing at the top, elevation on the left. Everything has a
## dark edge, so that it also shows up against the white shape of our own ship.

const SCALE_TINT := Color(0.55, 0.78, 0.90)
const SHADOW := Color(0.01, 0.02, 0.03, 0.85)

@export var camera: Camera3D


var _tint := Color.WHITE
var _locked := false

@onready var _crosshair := Layer.add_to(self, _draw_crosshair)


func _process(_delta: float) -> void:
	var weapons := Game.current.ship.weapons
	var locked := weapons.can_launch() and weapons.torpedo_target() != null
	var tint := Console.DANGER if weapons.overheated else Color(0.45, 0.85, 1.0) if locked else Color(0.95, 0.98, 1.0)
	if tint != _tint or locked != _locked:
		_tint = tint
		_locked = locked
		_crosshair.queue_redraw()
	visible = not Game.current.ship.destroyed
	queue_redraw()


func _draw_crosshair(layer: Layer) -> void:
	var middle := size / 2.0
	var ink := Ink.new()
	for color: Color in [SHADOW, _tint]:
		var extra := 2.5 if color == SHADOW else 0.0
		ink.circle(middle, 1.6 + extra / 2.0, color)
		for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			ink.line(middle + direction * (8.0 - extra / 2.0), middle + direction * (18.0 + extra / 2.0), color, 1.5 + extra)
		if _locked:
			ink.arc(middle, 25.0, 0.0, TAU, 40, Color(color, 0.7), 1.0 + extra)
	for across: bool in [true, false]:
		var length := size.x if across else size.y
		var center := Vector2(length / 2.0, 0) if across else Vector2(0, length / 2.0)
		var inward := Vector2(0, 1) if across else Vector2(1, 0)
		var side := Vector2(1, 0) if across else Vector2(0, 1)
		ink.shape(PackedVector2Array([center + inward * 6.0, center + side * 4.0, center - side * 4.0]), Color(1.0, 0.55, 0.47))
	ink.put_on(layer)


func _draw() -> void:
	if Game.current == null:
		return
	var ship := Game.current.ship
	var weapons := ship.weapons
	var local := ship.global_basis.inverse() * weapons.aim
	var bearing := rad_to_deg(atan2(local.x, -local.z))
	var elevation := rad_to_deg(asin(clampf(local.y, -1.0, 1.0)))
	# First all lines and then all numbers, which is less work for the graphics card.
	for pass_number in 3:
		_draw_scale(bearing, true, pass_number)
		_draw_scale(elevation, false, pass_number)
	if weapons.is_held_back():
		var other := "bottom" if weapons.turret == Weapons.TOP else "top"
		draw_rect(Rect2(0, size.y - 24, size.x, 24), SHADOW)
		draw_string(get_theme_default_font(), Vector2(0, size.y - 8), "Ship in the way. Q: %s turret" % other, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, Console.WARNING)


## A scale in degrees with the turret's own direction in the middle: its lines, the dark
## edges of its numbers, or the numbers.
func _draw_scale(value: float, across: bool, pass_number: int) -> void:
	var font := get_theme_default_font()
	var length := size.x if across else size.y
	var spacing := length / camera.fov  # pixels for each degree
	var reach := camera.fov / 2.0
	for step in range(ceili((value - reach) / 5.0), floori((value + reach) / 5.0) + 1):
		var degrees := step * 5
		var labeled := degrees % 15 == 0
		if pass_number > 0 and not labeled:
			continue
		var along := length / 2.0 + (degrees - value) * spacing * (1.0 if across else -1.0)
		# Fades out towards the corners.
		var strength := clampf(minf(along, length - along) / 30.0, 0.0, 1.0)
		var ink := Color(SCALE_TINT, 0.9 * strength)
		var edge := Color(SHADOW, SHADOW.a * strength)
		if pass_number == 0:
			var from := Vector2(along, 0) if across else Vector2(0, along)
			var tip := from + (Vector2(0, 1) if across else Vector2(1, 0)) * (7.0 if labeled else 4.0)
			draw_line(from, tip, edge, 3.0)
			draw_line(from, tip, ink, 1.0)
			continue
		var text := str(posmod(degrees, 360) if across else degrees)
		var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		var at := Vector2(along - wide / 2.0, 18) if across else Vector2(10, along + 3.5)
		if pass_number == 1:
			draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 4, edge)
		else:
			draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, ink)
