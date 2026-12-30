extends CockpitPage
## The right-hand screen in the cockpit: every place that Comms has sent or pinged, how far away
## it is and how long it takes to get there. An arrow shows which way to turn the nose, and it
## becomes a dot when the place is straight ahead.

const INK := Color(0.36, 0.95, 0.55)
const FAINT := Color(0.24, 0.52, 0.38)
const MOST_ROWS := 5
const ROW := 54.0
## Closer to the middle than this, in degrees, counts as straight ahead.
const AHEAD := 4.0

var _shown: Array = []


## Draws the page again, but only when something on it has changed.
func _process(delta: float) -> void:
	if not is_due(delta):
		return
	var rows := _rows()
	if rows != _shown:
		_shown = rows
		queue_redraw()


## What the page says, the closest place first: [name, color, distance, time, direction, degrees].
func _rows() -> Array:
	var game := Game.current
	var ship := game.ship
	var found := []
	for id in ship.sensors.nav_targets:
		var contact := game.contact(id)
		if contact:
			var tint := TargetMarkers.SUPPLY if contact.kind == Contact.Kind.SUPPLY else TargetMarkers.NAV
			found.append([contact.distance_to_ship(), ship.sensors.label_of(contact), tint, contact.position, contact.velocity()])
	for number: int in ship.sensors.pings:
		var at := game.universe.to_scene(ship.sensors.ping_place(number))
		found.append([at.distance_to(ship.global_position), "Ping %d" % number, TargetMarkers.PING, at, Vector3.ZERO])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var rows := []
	for item: Array in found.slice(0, MOST_ROWS):
		var way: Vector3 = ship.global_position.direction_to(item[3])
		var local := way * ship.global_basis
		var closing: float = (ship.velocity - item[4]).dot(way)
		var seconds: float = item[0] / closing if closing > 3.0 else INF
		var time := "--" if seconds > 5999.0 else "%d:%02d" % [int(seconds / 60.0), int(seconds) % 60]
		rows.append([item[1].to_upper(), item[2], _distance(item[0]), time, snappedf(Vector2(local.x, -local.y).angle(), 0.06), roundi(rad_to_deg(Vector3.FORWARD.angle_to(local)))])
	return rows


static func _distance(meters: float) -> String:
	if meters < 1000.0:
		return "%d M" % (roundi(meters / 5.0) * 5)
	return "%.1f KM" % (meters / 1000.0) if meters < 100000.0 else "%d KM" % roundi(meters / 1000.0)


func _draw() -> void:
	var font := get_theme_default_font()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.004, 0.014, 0.012))
	draw_string(font, Vector2(12, 30), "NAV", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, INK)
	draw_string(font, Vector2(0, 30), "FROM COMMS", HORIZONTAL_ALIGNMENT_RIGHT, size.x - 12, 24, FAINT)
	draw_line(Vector2(12, 42), Vector2(size.x - 12, 42), Color(INK, 0.4), 2.0)
	if _shown.is_empty():
		draw_string(font, Vector2(0, size.y / 2.0 + 14.0), "NOTHING SENT", HORIZONTAL_ALIGNMENT_CENTER, size.x, 26, FAINT)
		return
	for i in _shown.size():
		var row: Array = _shown[i]
		var tint: Color = row[1]
		var top := 48.0 + i * ROW
		var middle := Vector2(34, top + ROW / 2.0)
		draw_arc(middle, 19.0, 0.0, TAU, 32, Color(tint, 0.35), 2.0, true)
		if row[5] <= AHEAD:
			draw_circle(middle, 6.0, tint, true, -1.0, true)
		else:
			# The arrow points where the nose has to go. It is hollow while the place is behind.
			var way := Vector2.from_angle(row[4])
			var side := way.orthogonal() * 8.0
			var arrow := PackedVector2Array([middle + way * 16.0, middle - way * 5.0 + side, middle - way * 5.0 - side])
			if row[5] <= 90:
				draw_colored_polygon(arrow, tint)
			else:
				draw_polyline(arrow + PackedVector2Array([arrow[0]]), tint, 2.5, true)
		draw_string(font, Vector2(64, top + 23), row[0], HORIZONTAL_ALIGNMENT_LEFT, 236, 23, tint)
		draw_string(font, Vector2(64, top + 47), row[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, INK)
		draw_string(font, Vector2(0, top + 23), "%d°" % row[5], HORIZONTAL_ALIGNMENT_RIGHT, size.x - 14.0, 22, FAINT.lightened(0.25))
		draw_string(font, Vector2(0, top + 47), row[3], HORIZONTAL_ALIGNMENT_RIGHT, size.x - 14.0, 22, INK)
