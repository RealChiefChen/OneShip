class_name ShipDiagram
extends Control
## The ship seen from above, with the four shields drawn as arcs around it. It does
## not show how healthy the ship is, because only the Engineer may know that.

## Writes the numbers next to each side. For the larger version on the Gunner's screen.
@export var show_numbers := false

const GOOD := Color(0.42, 0.86, 0.60)
const FAIR := Color(1.00, 0.76, 0.30)
const POOR := Color(1.00, 0.34, 0.26)
const PLAIN := Color(0.50, 0.58, 0.66)
const SHIELD := Color(0.42, 0.80, 1.00)
## Direction of each side on screen, in the order of PlayerShip's facings.
const SIDES: Array[Vector2] = [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]

## Outlines of the sections for a ship one unit long, nose at the top.
const FORE: Array[Vector2] = [Vector2(-0.05, -0.50), Vector2(0.05, -0.50), Vector2(0.15, -0.22), Vector2(-0.15, -0.22)]
const AFT: Array[Vector2] = [Vector2(-0.16, 0.20), Vector2(0.16, 0.20), Vector2(0.11, 0.46), Vector2(-0.11, 0.46)]
const PORT: Array[Vector2] = [Vector2(-0.155, -0.20), Vector2(-0.01, -0.20), Vector2(-0.01, 0.18), Vector2(-0.17, 0.18)]
const STARBOARD: Array[Vector2] = [Vector2(0.01, -0.20), Vector2(0.155, -0.20), Vector2(0.17, 0.18), Vector2(0.01, 0.18)]
const PORT_ENGINE: Array[Vector2] = [Vector2(-0.33, 0.06), Vector2(-0.23, 0.06), Vector2(-0.21, 0.46), Vector2(-0.35, 0.46)]
const STARBOARD_ENGINE: Array[Vector2] = [Vector2(0.23, 0.06), Vector2(0.33, 0.06), Vector2(0.35, 0.46), Vector2(0.21, 0.46)]

var _shown: Array = []
var _ink := Ink.new()


static func health_color(health: float) -> Color:
	if health > 60.0:
		return FAIR.lerp(GOOD, (health - 60.0) / 40.0)
	return POOR.lerp(FAIR, clampf((health - 20.0) / 40.0, 0.0, 1.0))


func _process(_delta: float) -> void:
	var ship := Game.current.ship
	var state: Array = [ship.shields.raised, ship.engines.online[0], ship.engines.online[1]]
	for side in 4:
		state.append(roundi(ship.shields.charge[side]))
		state.append(ship.shields.limit(side))
	if state != _shown:
		_shown = state
		queue_redraw()


func _draw() -> void:
	var center := size / 2.0
	var reach := minf(size.x, size.y)
	var radius := reach * (0.33 if show_numbers else 0.46)
	var game := Game.current
	if game == null:
		return
	var ship := game.ship
	if _ink.is_outdated([size, _shown]):
		_draw_ship(ship, center, reach * (0.50 if show_numbers else 0.66))
		for side in 4:
			_draw_shield(ship.shields, side, center, radius)
	_ink.put_on(self)
	if show_numbers:
		for side in 4:
			var at := center + SIDES[side] * (radius + (15.0 if side < 2 else 26.0))
			var charge := ship.shields.charge[side]
			draw_string(get_theme_default_font(), at + Vector2(-30, 6), "%d" % roundi(charge), HORIZONTAL_ALIGNMENT_CENTER, 60, 16, Color(0.93, 0.97, 1.0) if charge > Shields.CAPACITY * 0.05 else POOR)


func _draw_ship(ship: PlayerShip, center: Vector2, length: float) -> void:
	var shapes: Array = [FORE, AFT, PORT, STARBOARD, PORT_ENGINE, STARBOARD_ENGINE]
	for i in shapes.size():
		var tint := PLAIN
		if i >= 4 and not ship.engines.online[i - 4]:
			tint = Color(0.40, 0.44, 0.50)
		var points := PackedVector2Array()
		for point: Vector2 in shapes[i]:
			points.append(center + point * length)
		_ink.shape(points, Color(tint, 0.80))
		points.append(points[0])
		_ink.path(points, Color(tint, 0.80))


func _draw_shield(shields: Shields, side: int, center: Vector2, radius: float) -> void:
	var strength := shields.charge[side] / (Shields.CAPACITY * 0.25)
	var room := shields.limit(side) / (Shields.CAPACITY * 0.25)
	var middle := SIDES[side].angle()
	var half := deg_to_rad(39.0)
	var tint := SHIELD if shields.raised else Color(0.50, 0.56, 0.64)
	_ink.arc(center, radius, middle - half, middle + half, 19, Color(tint, 0.18), 1.5 + 3.0 * room)
	if strength > 0.01:
		_ink.arc(center, radius, middle - half, middle + half, 19, Color(tint, 0.45 + 0.55 * minf(strength, 1.0)), 1.0 + 3.5 * strength)
