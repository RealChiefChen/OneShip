class_name TargetMarkers
extends Control
## Draws markers over things in the 3D view.
##
## The Pilot sees a course marker for everything Comms has sent, thin corners around every hostile in sensor
## range, and names once Comms has scanned them. The Gunner's window only marks
## what has been scanned: a name above it, corners (or a blue diamond if a torpedo
## would chase it), a lead marker that shows where to shoot, and an arrow at the
## edge if it is out of view. Whatever is behind our own ship gets no lead marker,
## because this turret cannot hit it.

@export var for_gunner := false
## Set this when the view underneath is a window with a camera of its own.
## Otherwise the screen's camera is used.
@export var camera: Camera3D
## How far from the edge arrows stay, for things that are out of view.
@export var edge := 74.0

const HOSTILE := Color(1.0, 0.42, 0.34)
const UNKNOWN := Color(0.76, 0.82, 0.88)
const NAV := Color(0.40, 0.95, 0.95)
const SUPPLY := Color(1.0, 0.83, 0.40)
const LEAD := Color(1.0, 0.92, 0.70)
const LOCK := Color(0.45, 0.85, 1.0)
const SHADOW := Color(0.0, 0.02, 0.03, 0.75)
## The fog has swallowed everything beyond this. See fog.gdshaderinc.
const SIGHT := 1900.0

var _view: Camera3D
## Where names have been written this time, so that they do not overlap.
var _taken: Array[Rect2] = []
## What to write once all the lines are drawn: [text, where, color, font size].
var _names: Array[Array] = []


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var game := Game.current
	_view = camera if camera else get_viewport().get_camera_3d()
	if game == null or _view == null or game.ship.destroyed:
		return
	_taken.clear()
	_names.clear()
	if for_gunner:
		_draw_for_gunner(game)
	else:
		_draw_for_pilot(game)
	# Letters come last, which is a lot less work for the graphics card than going back and
	# forth between lines and letters.
	var font := get_theme_default_font()
	for written in _names:
		if written[3] == 13:
			draw_string_outline(font, written[1], written[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, SHADOW)
	for written in _names:
		draw_string(font, written[1], written[0], HORIZONTAL_ALIGNMENT_LEFT, -1, written[3], written[2])


# ------------------------------------------------------------- the Gunner

func _draw_for_gunner(game: Game) -> void:
	var sensors := game.ship.sensors
	var lock := game.ship.weapons.torpedo_target() if game.ship.weapons.can_launch() else null
	var scanned := game.contacts().filter(func(c: Contact) -> bool: return sensors.is_identified(c) and c.distance_to_ship() < SIGHT)
	# The one closest to the middle comes first, so that its name is where it belongs.
	var middle := _view.global_position - _view.global_basis.z
	scanned.sort_custom(func(a: Contact, b: Contact) -> bool:
		return _off_center(a, middle) < _off_center(b, middle))
	for contact: Contact in scanned:
		var at := contact.screen_position()
		var tracked := sensors.on_tracker(contact)
		var marked := sensors.fire_targets.has(contact.id)
		if not _in_view(at):
			if tracked:
				_draw_edge_arrow(at, OutlineView.color_of(contact), 10.0 if marked else 6.0)
			continue
		var half := _half_size(contact)
		if tracked:
			_draw_hostile(contact, marked, half, contact == lock)
			if not game.ship.weapons.is_behind_ship(at):
				_draw_lead(contact, Weapons.BOLT_SPEED, _view.global_position)
		_draw_name(contact, half, OutlineView.color_of(contact))


func _off_center(contact: Contact, middle: Vector3) -> float:
	return (middle - _view.global_position).angle_to(contact.screen_position() - _view.global_position)


# -------------------------------------------------------------- the Pilot

func _draw_for_pilot(game: Game) -> void:
	var sensors := game.ship.sensors
	for contact in game.contacts():
		if contact.kind == Contact.Kind.HOSTILE and sensors.can_detect(contact):
			var marked := sensors.fire_targets.has(contact.id)
			if _in_view(contact.screen_position()):
				var half := _half_size(contact)
				_draw_hostile(contact, marked, half)
				if sensors.is_identified(contact):
					_draw_name(contact, half, HOSTILE)
					if contact.distance_to_ship() < Minigun.RANGE:
						_draw_lead(contact, Minigun.BOLT_SPEED, game.ship.to_global(Minigun.MUZZLE))
			elif marked:
				_draw_edge_arrow(contact.screen_position(), HOSTILE, 10.0)
		if sensors.nav_targets.has(contact.id):
			_draw_course(contact)


# ------------------------------------------------------------------ parts

## About half as wide as the contact looks on the screen, plus a little.
func _half_size(contact: Contact) -> float:
	return clampf(7.0 / maxf(contact.distance_to_ship(), 1.0) / tan(deg_to_rad(_view.fov) / 2.0) * size.y / 2.0 + 4.0, 9.0, size.y * 0.16)


func _draw_hostile(contact: Contact, marked: bool, half: float, locked := false) -> void:
	var spot := _spot_of(contact.screen_position())
	var tint := HOSTILE if Game.current.ship.sensors.is_identified(contact) else UNKNOWN
	if locked:
		_draw_diamond(spot, half * 1.35, LOCK)
	else:
		_draw_corners(spot, half, tint, 2.0 if marked else 1.2)
	if marked:
		draw_arc(spot, half * 1.55, 0.0, TAU, 40, Color(tint, 0.8), 1.5, true)


## Writes what it is and how far away above a scanned contact.
func _draw_name(contact: Contact, half: float, tint: Color) -> void:
	var font := get_theme_default_font()
	var spot := _spot_of(contact.screen_position())
	var text := "%s  %d m" % [contact.display_name, roundi(contact.distance_to_ship())]
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var box := Rect2(clampf(spot.x - wide / 2.0, 4.0, maxf(4.0, size.x - wide - 4.0)), maxf(3.0, spot.y - half - 19.0), wide, 14.0)
	for i in 4:
		for other in _taken:
			if other.intersects(box):
				box.position.y = other.position.y - box.size.y - 1.0
	if box.position.y < 0.0:
		return  # too crowded up there
	_taken.append(box)
	_names.append([text, box.position + Vector2(0, 12), tint.lightened(0.15), 13])


## Shows where to shoot: the same sum the guns do, plus a little extra for
## network delay.
func _draw_lead(contact: Contact, speed: float, from: Vector3) -> void:
	if contact.distance_to_ship() > 900.0:
		return
	var delay := Net.ping() + (0.0 if multiplayer.is_server() else Game.RENDER_DELAY)
	var at := contact.screen_position()
	var lead := Weapons.lead_point(from, at, contact.velocity() - Game.current.ship.velocity, speed, delay)
	if _in_view(lead):
		var spot := _spot_of(lead)
		draw_line(_spot_of(at), spot, Color(LEAD, 0.4), 1.0, true)
		Console.ring(self, spot, 6.0, LEAD)


func _draw_course(contact: Contact) -> void:
	var at := contact.screen_position()
	var tint := SUPPLY if contact.kind == Contact.Kind.SUPPLY else NAV
	if not _in_view(at):
		_draw_edge_arrow(at, tint, 13.0)
		return
	var spot := _spot_of(at)
	_draw_diamond(spot, 15.0, tint)
	Console.dot(self, spot, 2.0, tint)
	# The head-up display already says this, so keep the gun sight clear.
	var from_middle := (spot - size / 2.0).abs() * 720.0 / size.y
	if contact == Game.current.ship.sensors.course() and from_middle.x < 150.0 and from_middle.y < 130.0:
		return
	var distance := contact.distance_to_ship()
	var text := "%.1f km" % (distance / 1000.0) if distance >= 1000.0 else "%d m" % roundi(distance)
	_names.append([Game.current.ship.sensors.label_of(contact), spot + Vector2(23, -3), tint, 14])
	_names.append([text, spot + Vector2(23, 14), Color.WHITE, 16])


func _draw_diamond(spot: Vector2, reach: float, tint: Color) -> void:
	var points := PackedVector2Array([spot + Vector2(0, -reach), spot + Vector2(reach, 0), spot + Vector2(0, reach), spot + Vector2(-reach, 0), spot + Vector2(0, -reach)])
	if for_gunner:
		draw_polyline(points, SHADOW, 4.5, true)  # for against the white ship
	draw_polyline(points, tint, 2.0, true)


func _draw_corners(spot: Vector2, half: float, tint: Color, width: float) -> void:
	if for_gunner and tint != SHADOW:
		_draw_corners(spot, half, SHADOW, width + 2.5)
	var arm := half * 0.45
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var tip := spot + corner * half
		draw_line(tip, tip - Vector2(corner.x * arm, 0), tint, width, true)
		draw_line(tip, tip - Vector2(0, corner.y * arm), tint, width, true)


## An arrow at the edge for something that is out of view.
func _draw_edge_arrow(at: Vector3, tint: Color, arrow_size: float) -> void:
	var local := _view.global_transform.affine_inverse() * at
	var direction := Vector2(local.x, -local.y)
	direction = direction.normalized() if direction.length_squared() > 0.0001 else Vector2.DOWN
	var middle := size / 2.0
	var limit := middle - Vector2(edge, edge * 1.3)
	var reach := minf(limit.x / maxf(absf(direction.x), 0.001), limit.y / maxf(absf(direction.y), 0.001))
	var spot := middle + direction * reach
	var side := direction.orthogonal()
	Console.triangle(self, spot + direction * arrow_size, spot + (side * 0.75 - direction * 0.6) * arrow_size,
		spot - (side * 0.75 + direction * 0.6) * arrow_size, tint)


## Where a point in space appears on this control.
func _spot_of(at: Vector3) -> Vector2:
	return _view.unproject_position(at) * size / _view.get_viewport().get_visible_rect().size


func _in_view(at: Vector3) -> bool:
	return not _view.is_position_behind(at) and Rect2(Vector2.ZERO, size).grow(-edge / 4.0).has_point(_spot_of(at))
