class_name TargetMarkers
extends Control
## Draws markers over things in the 3D view.
##
## The Pilot sees a course marker for everything Comms has sent, a mark for every place that
## Comms has pinged, thin corners around every ship in sensor range, and names once Comms
## has scanned them. Hostile ones are red then. The Gunner's window only marks
## what has been scanned: a name above it, corners (or a blue diamond if a torpedo
## would chase it), a lead marker that shows where to shoot, and an arrow at the
## edge if it is out of view. Whatever is behind our own ship gets no lead marker,
## because this turret cannot hit it.

## What marks.gdshader can draw.
enum Mark { CORNERS, BOLD_CORNERS, DIAMOND, COURSE, RING, FALLING_LINE, RISING_LINE, ARROW, PING }

@export var for_gunner := false
## Set this when the view underneath is a window with a camera of its own.
## Otherwise the screen's camera is used.
@export var camera: Camera3D
## How far from the edge arrows stay, for things that are out of view.
@export var edge := 74.0

const HOSTILE := Color(1.0, 0.42, 0.34)
const NEUTRAL := Color(0.45, 0.95, 0.62)
const UNKNOWN := Color(0.76, 0.82, 0.88)
const NAV := Color(0.40, 0.95, 0.95)
const SUPPLY := Color(1.0, 0.83, 0.40)
const PING := Color(1.0, 0.56, 0.92)
const LEAD := Color(1.0, 0.92, 0.70)
const LOCK := Color(0.45, 0.85, 1.0)
const SHADOW := Color(0.0, 0.02, 0.03, 0.75)
## The fog has swallowed nearly everything beyond this share of how far one can see.
const SIGHT := 0.95
## Milliseconds between two readings of a distance. Nobody can read more than that, and new
## text takes a lot longer to draw than text that is still the same.
const READING_TIME := 100
## Readings are kept by the id of a contact, which is below 65536. Those of pings are down here.
const PING_READING := -1000000

const SHADER := preload("res://assets/shaders/marks.gdshader")
## The same as in the shader: how far apart the numbers are that tell it what to draw, and
## the room around a mark for its soft edges.
const STEP := 4096.0
const MARGIN := Vector2(6, 6)

var _view: Camera3D
## The part of this control that counts as in view.
var _visible_area := Rect2()
## How many of our pixels there are for each of the camera's.
var _enlarged := Vector2.ONE
## How big something looks at a distance of one meter, in pixels per meter.
var _zoom := 1.0
## Where names have been written this time, so that they do not overlap.
var _taken: Array[Rect2] = []
## What to write once all the marks are drawn: [text, where, color, font size].
var _names: Array[Array] = []
## The names and distances that are shown: contact id -> [when it was read, text, ...].
var _readings := {}
var _letters: Layer


func _ready() -> void:
	var paint := ShaderMaterial.new()
	paint.shader = SHADER
	paint.set_shader_parameter(&"with_shadows", for_gunner)
	material = paint
	_letters = Layer.add_to(self, _write_names)


func _process(_delta: float) -> void:
	queue_redraw()
	_letters.queue_redraw()  # after the marks, because those come up with the names


func _draw() -> void:
	_taken.clear()
	_names.clear()
	var game := Game.current
	_view = camera if camera else get_viewport().get_camera_3d()
	if game == null or _view == null or game.ship.destroyed:
		return
	_visible_area = Rect2(Vector2.ZERO, size).grow(-edge / 4.0)
	_enlarged = size / _view.get_viewport().get_visible_rect().size
	_zoom = size.y / 2.0 / tan(deg_to_rad(_view.fov) / 2.0)
	if for_gunner:
		_draw_for_gunner(game)
	else:
		_draw_for_pilot(game)


## Letters come last, which is a lot less work for the graphics card than going back and
## forth between marks and letters.
func _write_names(on: Layer) -> void:
	var font := get_theme_default_font()
	for written in _names:
		if written[3] == 13:
			on.draw_string_outline(font, written[1], written[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, SHADOW)
	for written in _names:
		on.draw_string(font, written[1], written[0], HORIZONTAL_ALIGNMENT_LEFT, -1, written[3], written[2])


# ------------------------------------------------------------- the Gunner

func _draw_for_gunner(game: Game) -> void:
	var sensors := game.ship.sensors
	var lock := game.ship.weapons.torpedo_target() if game.ship.weapons.can_launch() else null
	# The one closest to the middle comes first, so that its name is where it belongs.
	var eyes := _view.global_position
	var forward := -_view.global_basis.z
	var scanned: Array[Array] = []  # [how far off the middle, contact, where it is]
	for contact in game.contacts():
		if sensors.is_identified(contact) and contact.distance_to_ship() < SIGHT * game.universe.sight():
			var at := contact.screen_position()
			scanned.append([forward.angle_to(at - eyes), contact, at])
	scanned.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for item in scanned:
		var contact: Contact = item[1]
		var at: Vector3 = item[2]
		var spot := _spot_of(at)
		var tracked := sensors.on_tracker(contact)
		var marked := sensors.fire_targets.has(contact.id)
		if not _visible_area.has_point(spot):
			if tracked:
				_draw_edge_arrow(at, OutlineView.color_of(contact), 10.0 if marked else 6.0)
			continue
		var half := _half_size(contact)
		if tracked:
			_draw_ship(spot, marked, half, _tint_of(contact), contact == lock)
			if not game.ship.weapons.is_behind_ship(at):
				_draw_lead(contact, at, spot, Weapons.BOLT_SPEED, eyes)
		_draw_name(contact, spot, half, OutlineView.color_of(contact))


# -------------------------------------------------------------- the Pilot

func _draw_for_pilot(game: Game) -> void:
	var sensors := game.ship.sensors
	for contact in game.contacts():
		# The kraken does not get any corners before it is angry.
		# And a beacon is somewhere, but only a scan shows where.
		var is_ship := contact.is_target() and contact.kind != Contact.Kind.CREATURE and sensors.can_detect(contact) and (sensors.is_identified(contact) or not contact.is_beacon())
		var on_course := sensors.nav_targets.has(contact.id)
		if not is_ship and not on_course:
			continue
		var at := contact.screen_position()
		var spot := _spot_of(at)
		if is_ship:
			var marked := sensors.fire_targets.has(contact.id)
			var tint := _tint_of(contact) if sensors.is_identified(contact) else UNKNOWN
			if _visible_area.has_point(spot):
				var half := _half_size(contact)
				_draw_ship(spot, marked, half, tint)
				if tint != UNKNOWN:
					_draw_name(contact, spot, half, tint)
					if contact.distance_to_ship() < Minigun.RANGE:
						_draw_lead(contact, at, spot, Minigun.BOLT_SPEED, game.ship.to_global(Minigun.MUZZLE))
			elif marked:
				_draw_edge_arrow(at, tint, 10.0)
		if on_course:
			_draw_course(contact, at, spot)
	for number: int in sensors.pings:
		_draw_ping(game, number)


## A place that Comms has pointed out. Rings spread from it, quickly at first and then only now and
## then, so that nobody misses a new one.
func _draw_ping(game: Game, number: int) -> void:
	var at := game.universe.to_scene(game.ship.sensors.ping_place(number))
	var spot := _spot_of(at)
	var age := game.ship.sensors.ping_age(number)
	if not _visible_area.has_point(spot):
		_draw_edge_arrow(at, PING, 13.0)
		return
	_draw_mark(Mark.PING, spot, 17.0, PING)
	var beat := fmod(age, 1.0) if age < 5.0 else minf(fmod(age, 4.0), 1.0)
	_draw_mark(Mark.RING, spot, 17.0 + (70.0 if age < 5.0 else 26.0) * beat, Color(PING, 0.9 * (1.0 - beat)))
	var reading: Array = _readings.get(PING_READING - number, [])
	if _is_old(reading):
		reading = _remember(PING_READING - number, ["Ping %d" % number, _distance_text(at.distance_to(game.ship.global_position))])
	_names.append([reading[1], spot + Vector2(24, -3), PING, 14])
	_names.append([reading[2], spot + Vector2(24, 14), Color.WHITE, 16])


# ------------------------------------------------------------------ parts

## About half as wide as the contact looks on the screen, plus a little.
func _half_size(contact: Contact) -> float:
	return clampf(contact.marker_size / maxf(contact.distance_to_ship(), 1.0) * _zoom + 4.0, 9.0, size.y * 0.16)


static func _tint_of(contact: Contact) -> Color:
	return HOSTILE if contact.kind == Contact.Kind.HOSTILE else NEUTRAL


func _draw_ship(spot: Vector2, marked: bool, half: float, tint: Color, locked := false) -> void:
	if locked:
		_draw_mark(Mark.DIAMOND, spot, half * 1.35, LOCK)
	else:
		_draw_mark(Mark.BOLD_CORNERS if marked else Mark.CORNERS, spot, half, tint)
	if marked:
		_draw_mark(Mark.RING, spot, half * 1.55, Color(tint, 0.8))


## Writes what it is and how far away above a scanned contact.
func _draw_name(contact: Contact, spot: Vector2, half: float, tint: Color) -> void:
	var reading: Array = _readings.get(contact.id, [])
	if _is_old(reading):
		var said := "%s  %d m" % [contact.display_name, roundi(contact.distance_to_ship())]
		reading = _remember(contact.id, [said, get_theme_default_font().get_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x])
	var wide: float = reading[2]
	var box := Rect2(clampf(spot.x - wide / 2.0, 4.0, maxf(4.0, size.x - wide - 4.0)), maxf(3.0, spot.y - half - 19.0), wide, 14.0)
	for i in 4:
		for other in _taken:
			if other.intersects(box):
				box.position.y = other.position.y - box.size.y - 1.0
	if box.position.y < 0.0:
		return  # too crowded up there
	_taken.append(box)
	_names.append([reading[1], box.position + Vector2(0, 12), tint.lightened(0.15), 13])


func _is_old(reading: Array) -> bool:
	return reading.is_empty() or Time.get_ticks_msec() - reading[0] >= READING_TIME


func _remember(key: int, reading: Array) -> Array:
	if _readings.size() > 200:
		_readings.clear()  # most of them are long gone
	_readings[key] = [Time.get_ticks_msec()] + reading
	return _readings[key]


## Shows where to shoot: the same sum the guns do, plus a little extra for
## network delay.
func _draw_lead(contact: Contact, at: Vector3, spot: Vector2, speed: float, from: Vector3) -> void:
	if contact.distance_to_ship() > 900.0:
		return
	var delay := Net.ping() + (0.0 if multiplayer.is_server() else Game.RENDER_DELAY)
	var lead := _spot_of(Weapons.lead_point(from, at, contact.velocity() - Game.current.ship.velocity, speed, delay))
	if _visible_area.has_point(lead):
		_draw_line(spot, lead, Color(LEAD, 0.4))
		_draw_mark(Mark.RING, lead, 6.0, LEAD)


func _draw_course(contact: Contact, at: Vector3, spot: Vector2) -> void:
	var tint := SUPPLY if contact.kind == Contact.Kind.SUPPLY else NAV
	if not _visible_area.has_point(spot):
		_draw_edge_arrow(at, tint, 13.0)
		return
	_draw_mark(Mark.COURSE, spot, 15.0, tint)
	# The head-up display already says this, so keep the gun sight clear.
	var from_middle := (spot - size / 2.0).abs() * 720.0 / size.y
	if contact == Game.current.ship.sensors.course() and from_middle.x < 150.0 and from_middle.y < 130.0:
		return
	var reading: Array = _readings.get(-contact.id, [])  # a hostile can have both kinds
	if _is_old(reading):
		reading = _remember(-contact.id, [Game.current.ship.sensors.label_of(contact), _distance_text(contact.distance_to_ship())])
	_names.append([reading[1], spot + Vector2(23, -3), tint, 14])
	_names.append([reading[2], spot + Vector2(23, 14), Color.WHITE, 16])


static func _distance_text(distance: float) -> String:
	if distance < 1000.0:
		return "%d m" % roundi(distance)
	return "%.1f km" % (distance / 1000.0) if distance < 100000.0 else "%d km" % roundi(distance / 1000.0)


func _draw_mark(mark: Mark, spot: Vector2, reach: float, tint: Color) -> void:
	_draw_marked_area(mark, spot, Vector2(reach, reach), tint)


func _draw_line(from: Vector2, to: Vector2, tint: Color) -> void:
	var way := (to - from) / 2.0
	_draw_marked_area(Mark.FALLING_LINE if way.x * way.y >= 0.0 else Mark.RISING_LINE, from + way, way.abs(), tint)


## Draws a rectangle that the shader puts a mark in. It takes everything it has to know from
## the part of the texture that the rectangle seems to show.
func _draw_marked_area(mark: Mark, middle: Vector2, reach: Vector2, tint: Color) -> void:
	reach += MARGIN
	draw_texture_rect_region(Console.DOT, Rect2(middle - reach, reach * 2.0), Rect2(Vector2(0, mark * STEP) - reach, reach * 2.0), tint, false, false)


## An arrow at the edge for something that is out of view.
func _draw_edge_arrow(at: Vector3, tint: Color, arrow_size: float) -> void:
	var local := at * _view.global_transform
	var direction := Vector2(local.x, -local.y)
	direction = direction.normalized() if direction.length_squared() > 0.0001 else Vector2.DOWN
	var middle := size / 2.0
	var limit := middle - Vector2(edge, edge * 1.3)
	var reach := minf(limit.x / maxf(absf(direction.x), 0.001), limit.y / maxf(absf(direction.y), 0.001))
	draw_set_transform_matrix(Transform2D(direction, direction.orthogonal(), middle + direction * reach))
	_draw_mark(Mark.ARROW, Vector2.ZERO, arrow_size, tint)
	draw_set_transform_matrix(Transform2D.IDENTITY)


## Where a point in space appears on this control, or nowhere if it is behind the camera.
func _spot_of(at: Vector3) -> Vector2:
	return Vector2.INF if _view.is_position_behind(at) else _view.unproject_position(at) * _enlarged
