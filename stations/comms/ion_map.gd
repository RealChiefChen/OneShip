class_name IonMap
extends SpaceMap
## A heat map of how much space is ionized around the ship. It is a ball that reaches equally far in all
## directions, with the ship in the middle and its nose away from the player.
##
## An ion storm is a cloud full of bumps and waves, and all of space around it glows. That glow doubles with
## every few kilometers towards the storm, and so does the number for the place where the ship is. The disc is a cut
## through all of that and shows it exactly. At first it lies at the height of the ship. The wheel or the keys
## move it up and down.
##
## Drag the map to turn it. Move the mouse over the disc to read any other place. The dashed line ahead of the
## ship is the way that the hyperdrive would take it, far beyond the edge of the map.

signal pinged(place: Place)
signal ping_cleared(number: int)

const DISC := preload("res://assets/shaders/map_ions.gdshader")
const HAZE := preload("res://assets/shaders/map_haze.gdshader")
## How far the map reaches, in kilometers, see config.gd. The rings are this far apart.
const REACH := Config.ION_MAP_REACH
const RINGS := REACH / 3.0
const INK := Color(0.80, 0.84, 0.94)
const JUMP := Color(0.62, 0.72, 1.0)
## What the scale next to the map says.
const TICKS: Array[float] = [0.01, 0.1, 0.25, 0.5, 1.0]
const SCALE_WIDTH := 46.0
## How far one step of the wheel moves the disc, in kilometers, and how far it goes.
const STEP := REACH / 12.0
const HIGHEST := REACH * 11.0 / 12.0
## How much of a storm there is to see, from outside and while the ship is in it. See MapStorm.
const SOLID := Vector2(0.92, 0.45)

## How high the disc is above the ship, in kilometers.
var height := 0.0

var _shown_height := 0.0
var _drawn_height := INF
var _aim := PingAim.new()
var _mouse := Vector2.INF
var _ping_spots := {}
## What the ship has gone through in the last few seconds, to tell where it is heading.
var _before := 0.0
var _trend := 0.0

## All that has to know where the storms are.
var _paints: Array[ShaderMaterial] = []
var _disc: MeshInstance3D
var _rings: MapLines
var _bodies: Array[MapStorm] = []
var _arrows: Array[Node3D] = []


func set_up() -> void:
	mouse_exited.connect(func() -> void: _mouse = Vector2.INF)
	for shader: Shader in [HAZE, DISC]:
		var paint := ShaderMaterial.new()
		paint.shader = shader
		paint.set_shader_parameter(&"storm_radius", IonStorms.RADIUS / REACH)
		paint.set_shader_parameter(&"doubles_every", IonStorms.DOUBLES_EVERY / REACH)
		paint.set_shader_parameter(&"calms_every", IonStorms.CALMS_EVERY / REACH)
		_paints.append(paint)
	_paints[0].render_priority = -1  # behind everything else
	var haze := new_ball(INK)
	haze.material_override = _paints[0]
	stage.add_child(haze)
	var plane := PlaneMesh.new()
	plane.size = Vector2(2, 2)
	_disc = new_shape(plane, _paints[1])
	stage.add_child(_disc)
	for i in IonStorms.MOST:
		var body := MapStorm.new()
		stage.add_child(body)
		_bodies.append(body)
		var arrow := new_arrow(new_hologram(Color.WHITE), 0.10)
		stage.add_child(arrow)
		_arrows.append(arrow)
	stage.add_child(new_ball(INK, Vector2(0.20, 0.0)))
	stage.add_child(new_ship(0.15))
	_rings = new_lines()


## Moves the disc up or down by so many steps.
func lift(steps: float) -> void:
	height = clampf(height + steps * STEP, -HIGHEST, HIGHEST)


func reset_view() -> void:
	super()
	height = 0.0


func update(delta: float) -> void:
	var storms := Game.current.storms
	_shown_height = lerpf(_shown_height, height, 1.0 - exp(-14.0 * delta))
	var ways := storms.ways()
	var seen := PackedVector3Array()
	var looks := storms.looks.duplicate()
	var time := Game.current.now()
	var into_ship := Game.current.ship.global_basis.inverse()
	for i in _bodies.size():
		_bodies[i].visible = i < ways.size()
		_arrows[i].visible = i < ways.size() and not storms.drift(i).is_zero_approx()
		if i < ways.size():
			var at := into_ship * ways[i] / REACH
			seen.append(at)
			_bodies[i].show_storm(i, at, IonStorms.RADIUS / REACH, into_ship, lerpf(SOLID.x, SOLID.y, storms.thickness), _shown_height / REACH)
		if _arrows[i].visible:
			# In front of it, this shows which way it drifts. It stays on the map even if the storm is not on it.
			var course := storms.drift(i).normalized()
			var way := into_ship * course
			var up := Vector3.UP if absf(way.y) < 0.95 else Vector3.RIGHT
			var front := into_ship * ways[i] / REACH + way * (IonStorms.RADIUS * IonStorms.bumps(course, looks[i]) / REACH + 0.11)
			_arrows[i].transform = Transform3D(Basis.looking_at(way, up).scaled(Vector3.ONE * 0.20), front.limit_length(0.90))
	for paint in _paints:
		paint.set_shader_parameter(&"storm_count", seen.size())
	seen.resize(IonStorms.MOST)
	looks.resize(IonStorms.MOST)
	for paint in _paints:
		paint.set_shader_parameter(&"storms", seen)
		paint.set_shader_parameter(&"looks", looks)
		paint.set_shader_parameter(&"clock", time)
		paint.set_shader_parameter(&"into_world", Game.current.ship.global_basis.orthonormalized())
	_disc.position.y = _shown_height / REACH
	if absf(_shown_height - _drawn_height) > 0.02:
		_drawn_height = _shown_height
		_draw_rings()

	var now := storms.ionization()
	_trend = lerpf(_trend, (now - _before) / maxf(delta, 0.001), 1.0 - exp(-2.0 * delta))
	_before = now


## The rings are where the disc is. The way that the hyperdrive goes always starts at the ship.
func _draw_rings() -> void:
	var up := Vector3.UP * _shown_height / REACH
	_rings.clear()
	for i in range(1, 4):
		var radius := sqrt(maxf(0.0, pow(RINGS * i / REACH, 2.0) - up.y * up.y))
		if radius > 0.0:
			_rings.arc(up * 1.002, Vector3.RIGHT * radius, Vector3.BACK * radius, Color(INK, 0.42 if i == 3 else 0.20), 1.4 if i == 3 else 1.0, 0.0, TAU, 60)
	_rings.line(Vector3.FORWARD * 0.10, Vector3.FORWARD, Color(JUMP, 0.55), 1.2, true)
	for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT]:
		_rings.line(Vector3.FORWARD, Vector3.FORWARD * 0.95 + side * 0.03, JUMP, 1.8)
	_rings.finish()


# ------------------------------------------------------------------- the mouse

func _gui_input(event: InputEvent) -> void:
	super(event)
	if event is InputEventMouse:
		_mouse = event.position
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				lift(1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			for number: int in _ping_spots:
				if event.position.distance_to(_ping_spots[number]) < 13.0:
					ping_cleared.emit(number)
					return
	if _aim.handle(event, self, height / REACH):
		pinged.emit(_place_at(_aim.point()))


## The place in the world that is at a point of the map.
func _place_at(point: Vector3) -> Place:
	var game := Game.current
	var here := game.universe.place_of(game.ship.global_position)
	return here.moved(game.ship.global_basis * point * REACH * Place.KILOMETER)


## The edge of the closest storm from a point of the map, in kilometers.
func _edge_at(point: Vector3) -> float:
	return Game.current.storms.edge_from(Game.current.ship.global_basis * point * REACH)


# --------------------------------------------------------------------- drawing

func glow() -> Color:
	return IonStorms.TINT


func room() -> Vector2:
	return Vector2(size.x - 2.0 * SCALE_WIDTH, size.y)


func _draw_marks(on: Layer) -> void:
	var game := Game.current
	var font := get_theme_default_font()
	var up := _shown_height / REACH
	draw_bearings(on, INK)
	for i in range(1, 4):
		var radius := sqrt(maxf(0.0, pow(RINGS * i / REACH, 2.0) - up * up))
		if radius > 0.05:
			var at := Vector3(-sin(0.42) * radius, up, -cos(0.42) * radius)
			_write(on, font, spot_of(at) + Vector2(4, -3), "%d km" % roundi(RINGS * i), Color(INK, (0.55 + 0.35 * closeness(at)) * tilt()))
	_write(on, font, spot_of(Vector3.FORWARD) + Vector2(10, 4), "Hyperjump, %s km" % thousands(Hyperdrive.RANGE), Color(0.76, 0.83, 1.0))
	if absf(_shown_height) > 0.25:
		# How far it is from the ship to the disc.
		on.draw_dashed_line(spot_of(Vector3.ZERO), spot_of(Vector3.UP * up), Color(INK, 0.7), 1.2, 4.0)
		_write(on, font, spot_of(Vector3.UP * up) + Vector2(7, 4), "%s%s km" % ["+" if up > 0.0 else "-", thousands(absf(_shown_height))], Color.WHITE)

	if game.storms.thickness > 0.0:
		# In the light of the storm, nobody would find the ship.
		on.draw_arc(spot_of(Vector3.ZERO), 13.0, 0.0, TAU, 32, Color(0.02, 0.015, 0.05, 0.8 * game.storms.thickness), 4.0, true)
		on.draw_arc(spot_of(Vector3.ZERO), 13.0, 0.0, TAU, 32, Color(1, 1, 1, 0.95 * game.storms.thickness), 1.6, true)

	_ping_spots.clear()
	for number: int in game.ship.sensors.pings:
		var way := game.universe.place_of(game.ship.global_position).to(game.ship.sensors.ping_place(number)) / Place.KILOMETER / REACH
		var at := way * game.ship.global_basis
		if at.length() < 1.0 and at.length() > 0.04:  # most of them are right here
			_ping_spots[number] = spot_of(at)
			draw_stalk(on, at, up, TargetMarkers.PING)
			PingAim.draw_mark(on, _ping_spots[number], number)
	_draw_reading(on, font)
	_draw_scale(on, font)
	if _aim.is_active:
		var away := _aim.point() * REACH
		_aim.draw_on(on, self, height / REACH, "%s km%s" % [thousands(away.length()), ", %s%s km" % ["+" if away.y > 0.0 else "-", thousands(absf(away.y))] if absf(away.y) >= 1.0 else ""])
	elif _mouse != Vector2.INF and _drag == Vector2.INF:
		_draw_cursor(on, font)


## Small text that can be read on dark and on light colors.
func _write(on: Layer, font: Font, at: Vector2, text: String, tint: Color) -> void:
	on.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 5, Color(0.02, 0.015, 0.05, 0.75 * tint.a))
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


## What it is like at the point of the disc that is under the mouse.
func _draw_cursor(on: Layer, font: Font) -> void:
	var point := plane_point(_mouse, _shown_height / REACH)
	if point.length() > 1.0 or _mouse.x > size.x - SCALE_WIDTH or absf(point.y - _shown_height / REACH) > 0.001:
		return
	# The cross lies on the disc.
	for way: Vector3 in [Vector3.RIGHT * 0.05, Vector3.BACK * 0.05]:
		on.draw_line(spot_of(point - way), spot_of(point + way), Color(1, 1, 1, 0.8), 1.2, true)
	var at := Vector2(_mouse.x + 10.0 if _mouse.x < size.x - SCALE_WIDTH - 90.0 else _mouse.x - 84.0, clampf(_mouse.y - 38.0, 4.0, size.y - 36.0))
	on.draw_rect(Rect2(at, Vector2(74, 32)), Color(0.008, 0.012, 0.020, 0.82))
	on.draw_string(font, at + Vector2(6, 14), percent(IonStorms.ionization_at(_edge_at(point))), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
	on.draw_string(font, at + Vector2(6, 27), "%s km" % thousands(point.length() * REACH), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(INK, 0.85))


## Small amounts need more digits, because they double all the time.
static func percent(amount: float) -> String:
	if amount < 0.0005:
		return "0%"
	return "%.1f%%" % (amount * 100.0) if amount < 0.0995 else "%d%%" % roundi(amount * 100.0)


static func _minutes(seconds: float) -> String:
	return "%d:%02d" % [floori(seconds / 60.0), int(seconds) % 60]


## With a comma after every three digits.
static func thousands(number: float) -> String:
	var digits := str(roundi(number))
	for at in range(digits.length() - 3, 0, -3):
		digits = digits.insert(at, ",")
	return digits
