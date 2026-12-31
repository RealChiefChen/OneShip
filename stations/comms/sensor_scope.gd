class_name SensorScope
extends Control
## The round display in the middle of the Comms panel: everything in sensor range,
## seen from above and behind the ship. Ahead is up, and the numbers around the
## edge are the same bearings that the Gunner's window shows. Stalks show how far
## a contact is above or below us. Click a contact to select it, or point out any place to the
## Pilot with the right mouse button, whether there is anything or not. See PingAim.

signal contact_clicked(id: int)
signal pinged(place: Place)
signal ping_cleared(number: int)

## How a contact is drawn: a dot until it has been scanned.
enum { UNKNOWN, HOSTILE, GATE, SUPPLY, STATION, TITAN, CREATURE, NEUTRAL, NEST }

## Seen from straight above, TILT would be 1 and RISE 0.
const TILT := 0.76
const RISE := 0.65
const GRID := Color(0.45, 0.89, 0.62)
const SWEEP_TIME := 4.0

static var _circle := PackedVector2Array()

var selected := 0

var _spots := {}  # contact id -> where it was drawn
var _ping_spots := {}  # the same for the number of a ping
var _aim := PingAim.new()
## Where labels have been written this time, so that they do not overlap.
var _taken: Array[Rect2] = []
var _static := 0.0
var _reach := 0.0

@onready var _grid := Layer.add_to(self, _draw_grid, true)
## The beam that goes round. It is drawn once and then only turned.
@onready var _sweep := _add_sweep()
@onready var _scale := Layer.add_to(self, _draw_scale, true)


## How contacts are colored everywhere on the Comms panel.
static func color_of(contact: Contact) -> Color:
	match symbol_of(contact):
		HOSTILE:
			return Color(1.0, 0.42, 0.34)
		GATE, STATION, TITAN:
			return Color(0.40, 0.95, 0.95)
		SUPPLY:
			return Color(1.0, 0.83, 0.40)
		CREATURE:
			return Color(0.80, 0.62, 1.0)
		NEUTRAL, NEST:
			return Color(1.0, 0.42, 0.34) if contact.kind == Contact.Kind.HOSTILE else TargetMarkers.NEUTRAL
	return Color(0.80, 0.86, 0.92)


static func symbol_of(contact: Contact) -> int:
	if not Game.current.ship.sensors.is_identified(contact):
		return UNKNOWN
	if contact.body is DroneNest:
		return NEST
	match contact.kind:
		Contact.Kind.HOSTILE:
			return HOSTILE
		Contact.Kind.GATE:
			return GATE
		Contact.Kind.STATION:
			return STATION
		Contact.Kind.TITAN:
			return TITAN
		Contact.Kind.CREATURE:
			return CREATURE
		Contact.Kind.NEUTRAL:
			return NEUTRAL
	return SUPPLY


static func draw_symbol(canvas: CanvasItem, symbol: int, at: Vector2, tint: Color) -> void:
	match symbol:
		HOSTILE:
			Console.triangle(canvas, at + Vector2(0, 6), at + Vector2(6, -5), at + Vector2(-6, -5), tint)
		NEUTRAL:
			canvas.draw_polyline(PackedVector2Array([at + Vector2(0, 5), at + Vector2(5, -4), at + Vector2(-5, -4), at + Vector2(0, 5), at + Vector2(5, -4)]), tint, 2.0, true)
		GATE:
			canvas.draw_arc(at, 6.5, 0.0, TAU, 24, tint, 2.5, true)
		STATION:
			canvas.draw_rect(Rect2(at - Vector2(6, 5), Vector2(12, 10)), tint, false, 2.0)
			canvas.draw_rect(Rect2(at - Vector2(2, 2), Vector2(4, 4)), tint)
		TITAN:
			canvas.draw_polyline(PackedVector2Array([at + Vector2(-4, 8), at + Vector2(-4, -3), at + Vector2(0, -9), at + Vector2(4, -3), at + Vector2(4, 8), at + Vector2(-4, 8)]), tint, 2.0)
			canvas.draw_rect(Rect2(at - Vector2(1, 3), Vector2(2, 8)), tint)
		CREATURE:
			Console.dot(canvas, at - Vector2(0, 3), 4.0, tint)
			for i in 4:
				canvas.draw_line(at + Vector2(i * 2.0 - 3.0, -1), at + Vector2(i * 4.4 - 6.6, 8), tint, 1.5)
		SUPPLY:
			canvas.draw_rect(Rect2(at - Vector2(4.5, 4.5), Vector2(9, 9)), tint)
		NEST:
			Console.dot(canvas, at, 3.0, tint)
			for i in 3:
				canvas.draw_arc(at, 7.0, i * TAU / 3.0, i * TAU / 3.0 + 1.3, 8, tint, 2.0, true)
		_:
			Console.dot(canvas, at, 4.0, tint)


## The edge of a round screen with a radius of one.
static func round_screen() -> PackedVector2Array:
	if _circle.is_empty():
		for step in 48:
			_circle.append(Vector2.from_angle(TAU * step / 48.0))
	return _circle


## Draws something that is far too large for a symbol on a round screen that shows what is within
## `range_shown` meters. Until it has been scanned it is only a blur, as long and as wide as its
## echo. `onto_screen` puts a circle with a radius of one where the screen is.
static func draw_shape(canvas: CanvasItem, contact: Contact, into_ship: Transform3D, range_shown: float, onto_screen: Transform2D, tint: Color) -> void:
	if not Game.current.ship.sensors.is_identified(contact):
		var seen := into_ship * contact.body.global_transform
		var from := seen * contact.spine_from / range_shown
		var to := seen * contact.spine_to / range_shown
		var ink := Ink.new()
		for share: float in [1.0, 0.72, 0.44]:
			var points := PackedVector2Array()
			for step in 12:
				var out := Vector2.from_angle(TAU * step / 12.0) * contact.girth * share / range_shown
				points.append(Vector2(from.x, from.z) + out)
				points.append(Vector2(to.x, to.z) + out)
			for part in Geometry2D.intersect_polygons(Geometry2D.convex_hull(points), round_screen()):
				ink.shape(onto_screen * part, Color(tint, 0.16))
		ink.put_on(canvas)
	elif contact.body is Titan:
		var hull := (contact.body as Titan).on_screen(into_ship, range_shown)
		if hull.size() > 2:
			Console.area(canvas, onto_screen * hull, tint)
	elif contact.body is Kraken:
		var parts := (contact.body as Kraken).on_screen(into_ship, range_shown)
		if parts[0].size() > 2:
			Console.area(canvas, onto_screen * parts[0], tint)
		for arm in parts.slice(1):
			canvas.draw_polyline(onto_screen * arm, Color(tint, 0.6), 1.5, true)


## A hit on the ship puts static on the display for a moment.
func disturb(strength: float) -> void:
	_static = minf(1.0, _static + strength)


func _process(delta: float) -> void:
	_static = maxf(0.0, _static - delta * 1.8)
	var reach := Game.current.ship.sensors.detection_range()
	if reach != _reach:
		_reach = reach
		_scale.queue_redraw()
	var shaken := randf_range(-9.0, 9.0) * _static
	_grid.position.x = shaken
	_scale.position.x = shaken
	var angle := _sweep_angle()
	_sweep.transform = Transform2D(Vector2(cos(angle), sin(angle) * TILT) * _radius(), Vector2(-sin(angle), cos(angle) * TILT) * _radius(), size / 2.0 + Vector2(shaken, 0))
	queue_redraw()


func _radius() -> float:
	return minf(size.x / 2.0 - 28.0, (size.y / 2.0 - 22.0) / TILT)


func _sweep_angle() -> float:
	return fmod(Time.get_ticks_msec() / 1000.0, SWEEP_TIME) / SWEEP_TIME * TAU


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var best := _nearest(_spots, event.position, 26.0)
		if best:
			contact_clicked.emit(best)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		var number := _nearest(_ping_spots, event.position, 13.0)
		if number:
			ping_cleared.emit(number)
			return
	if _aim.handle(event) and _reach > 0.0:
		var game := Game.current
		var id := _nearest(_spots, _aim.foot, 13.0) if _aim.rise == 0.0 else 0
		var at := game.ship.sensors.whereabouts(game.contact(id)) if game.contact(id) else game.ship.global_transform * _local_at(_aim.foot, _aim.rise)
		pinged.emit(game.universe.place_of(at))


## The id of whatever was drawn closest to a point, or 0 if there is nothing.
func _nearest(spots: Dictionary, at: Vector2, within: float) -> int:
	var best := 0
	for id: int in spots:
		var distance := at.distance_to(spots[id])
		if distance < within:
			best = id
			within = distance
	return best


## The place at a point of the display, so many pixels above the plane of the ship. It is seen from
## the ship, in meters.
func _local_at(foot: Vector2, rise: float) -> Vector3:
	var flat := (foot - size / 2.0) / Vector2(1.0, TILT) / _radius()
	return Vector3(flat.x, rise / (_radius() * RISE), flat.y) * _reach


## The rings, the lines between them and the bearings around the edge.
func _draw_grid(layer: Layer) -> void:
	var middle := size / 2.0
	var radius := _radius()
	var ink := Ink.new()
	for i in range(1, 5):
		var points := PackedVector2Array()
		for step in 65:
			points.append(middle + Vector2.from_angle(TAU * step / 64.0) * Vector2(1.0, TILT) * radius * i / 4.0)
		ink.path(points, Color(GRID, 0.50 if i == 4 else 0.20))
	for i in 8:
		var out := Vector2.from_angle(i * PI / 4.0) * Vector2(1.0, TILT)
		ink.line(middle + out * radius * 0.08, middle + out * radius, Color(GRID, 0.14))
	ink.put_on(layer)
	for i in 8:
		var out := Vector2.from_angle((i - 2) * PI / 4.0) * Vector2(1.0, TILT)
		layer.draw_string(get_theme_default_font(), middle + out * (radius + 15.0) + Vector2(-20, 4), "%03d" % (i * 45), HORIZONTAL_ALIGNMENT_CENTER, 40, 11, Color(GRID, 0.75))


## How far away each ring is, and our own ship in the middle.
func _draw_scale(layer: Layer) -> void:
	var middle := size / 2.0
	Console.triangle(layer, middle + Vector2(0, -9), middle + Vector2(7, 6), middle + Vector2(-7, 6), Color(0.92, 0.98, 1.0))
	for i in range(1, 5):
		layer.draw_string(get_theme_default_font(), middle + Vector2(5, -_radius() * i / 4.0 * TILT + 13), "%d m" % roundi(_reach * i / 4.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(GRID, 0.65))


## A trail that fades out behind the beam, for a scope that is one unit wide.
func _add_sweep() -> Node2D:
	var sweep := Node2D.new()
	sweep.show_behind_parent = true
	sweep.draw.connect(func() -> void:
		var ink := Ink.new()
		for i in 16:
			var near := Color(GRID, 0.30 * (1.0 - i / 16.0))
			var far := Color(GRID, 0.30 * (1.0 - (i + 1) / 16.0))
			ink.shade(PackedVector2Array([Vector2.ZERO, Vector2.from_angle(-i * 0.045), Vector2.from_angle(-(i + 1) * 0.045)]), PackedColorArray([Color(GRID, 0.0), near, far]))
		ink.put_on(sweep))
	add_child(sweep, false, Node.INTERNAL_MODE_FRONT)
	return sweep


func _draw() -> void:
	var game := Game.current
	if game == null or _reach == 0.0:
		return  # not before the first _process()
	var sensors := game.ship.sensors
	var radius := _radius()
	var middle := size / 2.0 + Vector2(_grid.position.x, 0)
	draw_line(middle, middle + Vector2.from_angle(_sweep_angle()) * Vector2(1.0, TILT) * radius, Color(GRID, 0.55), 1.5, true)

	_spots.clear()
	_taken.clear()
	var into_ship := game.ship.global_transform.affine_inverse()
	var shown: Array[Contact] = []
	var feet := PackedVector2Array()
	var outside: Array[bool] = []
	for contact in game.contacts():
		if contact.kind == Contact.Kind.FRIENDLY or not sensors.can_detect(contact):
			continue
		if contact.is_beacon() and not sensors.is_identified(contact):
			continue  # its position is what the scan is for
		if contact.is_huge():
			draw_shape(self, contact, into_ship, _reach, Transform2D(Vector2(radius, 0), Vector2(0, radius * TILT), middle), color_of(contact))
		var local := into_ship * sensors.whereabouts(contact) / _reach
		var flat := Vector2(local.x, local.z)
		outside.append(flat.length() > 1.0)
		if outside[-1]:
			flat = flat.normalized()
			local.y = 0.0
		var foot := middle + flat * Vector2(1.0, TILT) * radius
		var spot := foot - Vector2(0, clampf(local.y, -0.6, 0.6) * radius * RISE)
		spot.y = clampf(spot.y, 14.0, size.y - 14.0)
		shown.append(contact)
		feet.append(foot)
		_spots[contact.id] = spot
	# All lines first, then all rings and so on. That way it is only a handful of orders
	# to the graphics card.
	for i in shown.size():
		draw_line(feet[i], _spots[shown[i].id], Color(color_of(shown[i]), 0.5), 1.0, true)
	for i in shown.size():
		Console.ring(self, feet[i], 4.0, Color(color_of(shown[i]), 0.5), TILT)
	for contact in shown:
		draw_symbol(self, symbol_of(contact), _spots[contact.id], color_of(contact))
	for i in shown.size():
		_draw_marks(shown[i], _spots[shown[i].id], outside[i])

	_draw_pings(into_ship, middle, radius)
	for i in int(60.0 * _static):
		var from := Vector2(randf() * size.x, randf() * size.y)
		draw_line(from, from + Vector2(randf_range(6.0, 70.0), 0), Color(GRID.lightened(0.5), randf_range(0.1, 0.5) * _static), 1.5)


## The places that the Pilot has been told about, and the one that is being pointed at.
func _draw_pings(into_ship: Transform3D, middle: Vector2, radius: float) -> void:
	var game := Game.current
	_ping_spots.clear()
	for number: int in game.ship.sensors.pings:
		var local := into_ship * game.universe.to_scene(game.ship.sensors.ping_place(number)) / _reach
		var flat := Vector2(local.x, local.z)
		if flat.length() > 1.0:
			flat = flat.normalized()
			local.y = 0.0
		var foot := middle + flat * Vector2(1.0, TILT) * radius
		var spot := foot - Vector2(0, clampf(local.y, -0.6, 0.6) * radius * RISE)
		_ping_spots[number] = spot
		draw_line(foot, spot, Color(TargetMarkers.PING, 0.5), 1.0, true)
		Console.ring(self, foot, 4.0, Color(TargetMarkers.PING, 0.5), TILT)
		PingAim.draw_mark(self, spot, number)
	if _aim.is_active:
		var local := _local_at(_aim.foot, _aim.rise)
		_aim.draw_on(self, "%d m%s" % [roundi(local.length()), ", %+d m" % roundi(local.y) if _aim.rise else ""])


## Who has been told about a contact, and a frame around the one that is selected.
func _draw_marks(contact: Contact, spot: Vector2, is_outside: bool) -> void:
	var sensors := Game.current.ship.sensors
	var font := get_theme_default_font()
	var tint := color_of(contact)
	var marks: PackedStringArray = []
	if is_outside:
		marks.append(Console.meters(contact.gap_to_ship()))
	var for_helm := sensors.nav_targets.has(contact.id)
	var for_gunner := sensors.fire_targets.has(contact.id)
	if for_helm:
		marks.append("Helm")
	if for_gunner:
		marks.append("Gunner")
	if for_helm or for_gunner:
		draw_arc(spot, 11.0, 0.0, TAU, 28, tint, 1.0, true)
	if not marks.is_empty():
		var text := ", ".join(marks)
		var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var box := Rect2(clampf(spot.x - wide / 2.0, 3.0, size.x - wide - 3.0), spot.y + 14.0, wide, 13.0)
		# Below the contact, one under the other. At the lower edge they go above it instead.
		var is_low := box.end.y > size.y - 3.0
		if is_low:
			box.position.y = spot.y - 30.0
		for i in _taken.size():
			for other in _taken:
				if other.intersects(box):
					box.position.y = other.position.y - 13.5 if is_low else other.end.y + 0.5
		_taken.append(box)
		draw_string_outline(font, box.position + Vector2(0, 11), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 5, Color(0.0, 0.02, 0.015, 0.85))
		draw_string(font, box.position + Vector2(0, 11), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, tint)
	if contact.id == selected:
		var half := 14.0 + sin(Time.get_ticks_msec() * 0.006) * 1.5
		draw_rect(Rect2(spot - Vector2(half, half), Vector2(half, half) * 2.0), Color.WHITE, false, 1.5)
