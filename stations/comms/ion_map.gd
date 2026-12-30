class_name IonMap
extends Control
## A heat map of how much space is ionized around the ship. It is thousands of kilometers wide, seen
## from above, with the ship in the middle and its nose up. An ion storm shows as a light disc
## with a glow around it. That glow doubles with every 1000 km towards the storm, and so does the
## number for the place where the ship is.
##
## Move the mouse over the map to read any other place. The cross ahead of the ship is where the
## hyperdrive would take it.

signal pinged(place: Place)
signal ping_cleared(number: int)

const SHADER := preload("res://assets/shaders/ion_map.gdshader")
## How far the map reaches ahead of the ship, in kilometers. The rings are this far apart.
const REACH := 12000.0
const RINGS := 4000.0
const INK := Color(0.80, 0.84, 0.94)
## What the scale next to the map says.
const TICKS: Array[float] = [0.01, 0.1, 0.25, 0.5, 1.0]
const SCALE_WIDTH := 46.0

var _paint := ShaderMaterial.new()
var _field := ColorRect.new()
var _marks: Layer
var _aim := PingAim.new()
var _mouse := Vector2.INF
var _ping_spots := {}
## What the ship has gone through in the last few seconds, to tell where it is heading.
var _before := 0.0
var _trend := 0.0


func _ready() -> void:
	_paint.shader = SHADER
	_paint.set_shader_parameter(&"storm_radius", IonStorms.RADIUS)
	_paint.set_shader_parameter(&"doubles_every", IonStorms.DOUBLES_EVERY)
	_field.material = _paint
	_field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_field, false, Node.INTERNAL_MODE_FRONT)
	_marks = Layer.add_to(self, _draw_marks)  # on top of the colors
	mouse_exited.connect(func() -> void: _mouse = Vector2.INF)


## The part of the display that is the map. The scale is to the right of it.
func _map() -> Rect2:
	return Rect2(0, 0, size.x - SCALE_WIDTH, size.y)


func _middle() -> Vector2:
	return Vector2(_map().size.x / 2.0, size.y * 0.56)


func _km_per_pixel() -> float:
	return REACH / (_middle().y - 12.0)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var game := Game.current
	_field.position = _map().position
	_field.size = _map().size
	var seen := PackedVector3Array()
	for way in game.storms.ways():
		seen.append(_as_seen(way))
	_paint.set_shader_parameter(&"storm_count", mini(seen.size(), 3))
	seen.resize(3)
	_paint.set_shader_parameter(&"storms", seen)
	_paint.set_shader_parameter(&"map_size", _map().size)
	_paint.set_shader_parameter(&"ship", _middle())
	_paint.set_shader_parameter(&"km_per_pixel", _km_per_pixel())
	var now := game.storms.ionization()
	_trend = lerpf(_trend, (now - _before) / maxf(delta, 0.001), 1.0 - exp(-2.0 * delta))
	_before = now
	_marks.queue_redraw()


## Turns a way in space into one on the map: to starboard, astern and up.
func _as_seen(way: Vector3) -> Vector3:
	var local := way * Game.current.ship.global_basis
	return Vector3(local.x, local.z, local.y)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_mouse = event.position if _map().has_point(event.position) else Vector2.INF
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		for number: int in _ping_spots:
			if event.position.distance_to(_ping_spots[number]) < 13.0:
				ping_cleared.emit(number)
				return
	if _aim.handle(event):
		pinged.emit(_place_at(_aim.foot, _aim.rise))


## The place in the world that is at a point of the map, so many pixels above it.
func _place_at(spot: Vector2, rise: float) -> Place:
	var game := Game.current
	var flat := (spot - _middle()) * _km_per_pixel()
	var way := game.ship.global_basis * Vector3(flat.x, rise * _km_per_pixel(), flat.y)
	var here := game.universe.place_of(game.ship.global_position)
	return Place.new(here.cell + Vector3i(way.round()), here.inside)


## The edge of the closest storm from a point of the map, in kilometers.
func _edge_at(spot: Vector2) -> float:
	var closest := INF
	var flat := (spot - _middle()) * _km_per_pixel()
	for way in Game.current.storms.ways():
		var storm := _as_seen(way)
		closest = minf(closest, Vector3(flat.x - storm.x, flat.y - storm.y, storm.z).length() - IonStorms.RADIUS)
	return closest


# --------------------------------------------------------------------- drawing

func _draw_marks(on: Layer) -> void:
	var game := Game.current
	var font := get_theme_default_font()
	var middle := _middle()
	var map := _map()
	var pixel := _km_per_pixel()
	var storms := game.storms
	# Rings around the ship, and where a jump of the hyperdrive ends.
	for i in range(1, 4):
		var radius := RINGS * i / pixel
		on.draw_arc(middle, radius, 0.0, TAU, 96, Color(INK, 0.16), 1.0, true)
		_write(on, font, middle + Vector2(5, -radius + 13), "%d,000 km" % roundi(RINGS * i / 1000.0), Color(INK, 0.72))
	var jump := middle - Vector2(0, Hyperdrive.RANGE / pixel)
	for way: Vector2 in [Vector2(5, 5), Vector2(5, -5)]:
		on.draw_line(jump - way, jump + way, Color(0.62, 0.72, 1.0), 1.5, true)
	_write(on, font, jump + Vector2(11, 4), "Hyperjump", Color(0.76, 0.83, 1.0))
	Console.triangle(on, middle + Vector2(0, -9), middle + Vector2(7, 6), middle + Vector2(-7, 6), Color.WHITE)

	# An arrow on every storm shows which way it drifts.
	for i in storms.count():
		var storm := _as_seen(storms.ways()[i])
		var drift := _as_seen(storms.drift(i))
		var at := middle + Vector2(storm.x, storm.y) / pixel
		var way := Vector2(drift.x, drift.y).normalized()
		at = at.clamp(map.position + Vector2(24, 60), map.end - Vector2(24, 24))
		on.draw_line(at - way * 13.0, at + way * 8.0, Color(0.05, 0.04, 0.10, 0.85), 5.0, true)
		on.draw_line(at - way * 12.0, at + way * 7.0, Color.WHITE, 2.0, true)
		Console.triangle(on, at + way * 14.0, at + way * 5.0 + way.orthogonal() * 5.0, at + way * 5.0 - way.orthogonal() * 5.0, Color.WHITE)

	_ping_spots.clear()
	for number: int in game.ship.sensors.pings:
		var flat := _as_seen(game.universe.place_of(game.ship.global_position).to(game.ship.sensors.ping_place(number)) / Place.KILOMETER)
		var spot := middle + Vector2(flat.x, flat.y) / pixel
		if map.has_point(spot) and spot.distance_to(middle) > 12.0:  # most of them are right here
			_ping_spots[number] = spot
			PingAim.draw_mark(on, spot, number)
	_draw_reading(on, font)
	_draw_scale(on, font)
	if _aim.is_active:
		_aim.draw_on(on, "%+d km" % roundi(_aim.rise * pixel) if _aim.rise else "Ping")
	elif _mouse != Vector2.INF:
		_draw_cursor(on, font)


## Small text that can be read on dark and on light colors.
func _write(on: Layer, font: Font, at: Vector2, text: String, tint: Color) -> void:
	on.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 5, Color(0.02, 0.015, 0.05, 0.75))
	on.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, tint)


## What it is like where the ship is, and what comes next.
func _draw_reading(on: Layer, font: Font) -> void:
	var storms := Game.current.storms
	var amount := storms.ionization()
	on.draw_rect(Rect2(6, 6, 176, 58), Color(0.008, 0.012, 0.020, 0.72))
	on.draw_string(font, Vector2(13, 22), "Ionization here", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(INK, 0.80))
	on.draw_string(font, Vector2(13, 44), percent(amount), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)
	if absf(_trend) > 0.0004:
		var up := -1.0 if _trend > 0.0 else 1.0
		Console.triangle(on, Vector2(166, 36 + up * 7), Vector2(172, 36 - up * 4), Vector2(160, 36 - up * 4), Console.WARNING if _trend > 0.0 else Console.GOOD)
	var seconds := storms.seconds_to_border()
	var news := "No storm in sight"
	if storms.is_inside():
		news = "Out of the storm in %s" % _minutes(seconds)
	elif seconds < INF:
		news = "The storm is here in %s" % _minutes(seconds)
	elif storms.count() > 0:
		news = "The storm passes by"
	on.draw_string(font, Vector2(13, 58), news, HORIZONTAL_ALIGNMENT_LEFT, 166, 11, Color(INK, 0.80))


## The scale of the map, light at the top. It has the same colors as in the shader.
func _draw_scale(on: Layer, font: Font) -> void:
	const RAMP: Array[Color] = [Color(0.012, 0.016, 0.026), Color(0.085, 0.060, 0.200), Color(0.265, 0.180, 0.560), Color(0.545, 0.430, 0.930), Color(0.880, 0.830, 1.000)]
	var bar := Rect2(size.x - SCALE_WIDTH + 6.0, 14.0, 9.0, size.y - 28.0)
	var ink := Ink.new()
	for i in 4:
		ink.fade(Rect2(bar.position.x, bar.end.y - bar.size.y * (i + 1) / 4.0, bar.size.x, bar.size.y / 4.0), RAMP[i + 1], RAMP[i])
	ink.frame(bar, Color(INK, 0.35))
	ink.put_on(on)
	for tick in TICKS:
		var y := bar.end.y - bar.size.y * sqrt(tick)
		on.draw_line(Vector2(bar.end.x, y), Vector2(bar.end.x + 3.0, y), Color(INK, 0.8), 1.0)
		on.draw_string(font, Vector2(bar.end.x + 5.0, y + 4.0), "%d%%" % roundi(tick * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(INK, 0.85))
	# Where the ship is on it.
	var here := bar.end.y - bar.size.y * sqrt(Game.current.storms.ionization())
	Console.triangle(on, Vector2(bar.position.x, here), Vector2(bar.position.x - 6.0, here - 4.5), Vector2(bar.position.x - 6.0, here + 4.5), Color.WHITE)


func _draw_cursor(on: Layer, font: Font) -> void:
	var text := percent(IonStorms.ionization_at(_edge_at(_mouse)))
	var away := "%s km" % _thousands((_mouse - _middle()).length() * _km_per_pixel())
	on.draw_line(_mouse - Vector2(7, 0), _mouse + Vector2(7, 0), Color(1, 1, 1, 0.7), 1.0)
	on.draw_line(_mouse - Vector2(0, 7), _mouse + Vector2(0, 7), Color(1, 1, 1, 0.7), 1.0)
	var at := Vector2(_mouse.x + 10.0 if _mouse.x < _map().size.x - 84.0 else _mouse.x - 84.0, clampf(_mouse.y - 34.0, 4.0, size.y - 36.0))
	on.draw_rect(Rect2(at, Vector2(74, 32)), Color(0.008, 0.012, 0.020, 0.82))
	on.draw_string(font, at + Vector2(6, 14), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
	on.draw_string(font, at + Vector2(6, 27), away, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(INK, 0.85))


## Small amounts need more digits, because they double all the time.
static func percent(amount: float) -> String:
	if amount < 0.0005:
		return "0%"
	return "%.1f%%" % (amount * 100.0) if amount < 0.0995 else "%d%%" % roundi(amount * 100.0)


static func _minutes(seconds: float) -> String:
	return "%d:%02d" % [floori(seconds / 60.0), int(seconds) % 60]


static func _thousands(number: float) -> String:
	var whole := roundi(number)
	return "%d,%03d" % [floori(whole / 1000.0), whole % 1000] if whole >= 1000 else str(whole)
