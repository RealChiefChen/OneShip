extends Control
## The Pilot's head-up display, drawn in one color like a fighter jet's.
##
##   top       compass, with a mark for the course
##   left      speed, right throttle
##   middle    where the mini gun points, a ladder that shows which way is up,
##             the stick, and a small winged circle where the ship is really going
##   bottom    how hard the turn is, the boost, and the distance to go
##
## Sizes are for a screen 720 pixels high; everything is scaled from the middle,
## so that it stays inside the pane of glass in the cockpit.

const INK := Color(0.45, 1.0, 0.58)
const WARNING := Color(1.0, 0.42, 0.28)
const STICK_RADIUS := 46.0
const LEFT := -134.0
const RIGHT := 134.0
const TOP := -118.0

## How hard the turn presses the pilot into the seat, in g.
var _load := 0.0
var _last_nose := Vector3.FORWARD
## Pixels from the middle for something 45 degrees off.
var _focal := 495.0

@onready var _station: Control = owner


func _process(delta: float) -> void:
	var nose := -Game.current.ship.global_basis.z
	if delta > 0.0:
		var pull := Game.current.ship.velocity.length() * nose.angle_to(_last_nose) / delta / 9.81
		_load = lerpf(_load, minf(pull, 12.0), 1.0 - exp(-4.0 * delta))
	_last_nose = nose
	queue_redraw()


func _draw() -> void:
	if Game.current == null or Game.current.ship.destroyed or not _station.has_power():
		return
	var ship := Game.current.ship
	draw_set_transform(size / 2.0, 0.0, Vector2.ONE * size.y / 720.0)
	_focal = 360.0 / tan(deg_to_rad(_station.camera.fov) / 2.0)
	var view: Basis = _station.camera.global_basis.orthonormalized()

	_draw_ladder(view)
	_draw_compass(ship, view)
	_draw_tape(LEFT, ship.velocity.length(), 1.1, 10, "M/S", 0.0, 1000.0, ship.helm.top_speed())
	_draw_tape(RIGHT, _station.throttle * 100.0, 0.75, 20, "THR %", -100.0, 100.0, NAN)
	_draw_stick()
	_draw_path(ship, view)
	_draw_gun(ship)
	_draw_notes(ship)
	_draw_charge()


# ------------------------------------------------------------------- parts

## Lines every ten degrees above and below the level of the compass.
func _draw_ladder(view: Basis) -> void:
	var up := view.inverse() * Vector3.UP
	if Vector2(up.x, up.y).length() < 0.05:
		return  # looking straight up or down
	var rise := Vector2(up.x, -up.y).normalized()
	var along := rise.orthogonal()
	var pitch := rad_to_deg(asin(clampf(-view.z.y, -1.0, 1.0)))
	for step in range(ceili((pitch - 14.0) / 10.0), floori((pitch + 14.0) / 10.0) + 1):
		var degrees := step * 10
		var offset := tan(deg_to_rad(degrees - pitch)) * _focal
		var ink := 0.62 * clampf((86.0 - absf(offset)) / 20.0, 0.0, 1.0)
		if absi(degrees) > 80 or ink <= 0.0:
			continue
		var middle := rise * offset
		var length := 40.0 if degrees == 0 else 20.0
		for side: float in [-1.0, 1.0]:
			var near := middle + along * side * 50.0
			var far := near + along * side * length
			if degrees < 0:
				draw_dashed_line(near, far, Color(INK, ink), 1.5, 6.0)
			else:
				draw_line(near, far, Color(INK, ink), 1.5, true)
			if degrees != 0:
				draw_line(far, far - rise * signf(degrees) * 6.0, Color(INK, ink), 1.5, true)
				_write(str(absi(degrees)), far + along * side * 12.0 + Vector2(0, 4), 11, HORIZONTAL_ALIGNMENT_CENTER, ink)


func _draw_compass(ship: PlayerShip, view: Basis) -> void:
	var heading := rad_to_deg(atan2(-view.z.x, view.z.z))
	var spacing := 3.6
	for step in range(ceili((heading - 27.0) / 5.0), floori((heading + 27.0) / 5.0) + 1):
		var x := (step * 5 - heading) * spacing
		var ink := 0.9 * clampf((100.0 - absf(x)) / 22.0, 0.0, 1.0)
		var tall := step % 2 == 0
		draw_line(Vector2(x, TOP + 20), Vector2(x, TOP + (12 if tall else 16)), Color(INK, ink), 1.5)
		if tall:
			_write("%02d" % roundi(posmod(step * 5, 360) / 10.0), Vector2(x, TOP + 9), 12, HORIZONTAL_ALIGNMENT_CENTER, ink)
	draw_polyline(PackedVector2Array([Vector2(-5, TOP + 29), Vector2(0, TOP + 22), Vector2(5, TOP + 29)]), INK, 1.5, true)
	var target := Game.current.contact(ship.sensors.nav_target)
	if target:
		var way := ship.global_position.direction_to(target.screen_position())
		var aside := wrapf(rad_to_deg(atan2(way.x, -way.z)) - heading, -180.0, 180.0)
		var x := clampf(aside * spacing, -98.0, 98.0)
		draw_colored_polygon(PackedVector2Array([Vector2(x, TOP + 21), Vector2(x + 5, TOP + 14), Vector2(x, TOP + 7), Vector2(x - 5, TOP + 14)]), TargetMarkers.NAV)


## A scale that slides past a box with the exact number in it. `mark` puts an
## arrow next to a value on the scale.
func _draw_tape(x: float, value: float, spacing: float, every: int, unit: String, lowest: float, highest: float, mark: float) -> void:
	var side := signf(x)
	var reach := 56.0 / spacing
	for step in range(ceili((value - reach) / every), floori((value + reach) / every) + 1):
		var y := (value - step * every) * spacing
		var ink := 0.8 * clampf((60.0 - absf(y)) / 16.0, 0.0, 1.0)
		if absf(y) < 13.0 or step * every < lowest or step * every > highest:
			continue
		draw_line(Vector2(x - side * 30.0, y), Vector2(x - side * 23.0, y), Color(INK, ink), 1.5)
		_write(str(step * every), Vector2(x - side * 20.0, y + 4), 11, HORIZONTAL_ALIGNMENT_LEFT if side > 0 else HORIZONTAL_ALIGNMENT_RIGHT, ink)
	if not is_nan(mark) and absf(value - mark) < reach:  # the most it can do right now
		var y := (value - mark) * spacing
		draw_polyline(PackedVector2Array([Vector2(x - side * 38, y - 5), Vector2(x - side * 32, y), Vector2(x - side * 38, y + 5)]), INK, 1.5, true)
	var from := x if side < 0 else x - 38.0
	draw_rect(Rect2(from, -11, 38, 22), Color(0.0, 0.05, 0.03, 0.45))
	draw_rect(Rect2(from, -11, 38, 22), INK, false, 1.5)
	_write(str(roundi(value)), Vector2(from + 19.0, 6), 17, HORIZONTAL_ALIGNMENT_CENTER)
	_write(unit, Vector2(from + 19.0, TOP + 52), 11, HORIZONTAL_ALIGNMENT_CENTER, 0.75)


func _draw_stick() -> void:
	draw_arc(Vector2.ZERO, STICK_RADIUS, 0.0, TAU, 64, Color(INK, 0.24), 1.0, true)
	var hand: Vector2 = _station.hand * STICK_RADIUS
	if hand.length() > STICK_RADIUS * 0.03:
		var out := hand.normalized()
		if hand.length() > 14.0:
			draw_line(out * 12.0, hand - out * 4.0, Color(INK, 0.55), 1.5, true)
		draw_circle(hand, 4.0, INK, false, 2.0, true)


## A small circle with wings where the ship is heading, which is a little behind
## the nose in a hard turn.
func _draw_path(ship: PlayerShip, view: Basis) -> void:
	if ship.velocity.length() < 4.0:
		return
	var way := view.inverse() * ship.velocity.normalized()
	if way.z > -0.2:
		return
	var spot := (Vector2(way.x, -way.y) / -way.z * _focal).limit_length(112.0)
	draw_circle(spot, 5.0, Color(INK, 0.9), false, 1.5, true)
	draw_line(spot + Vector2(-13, 0), spot + Vector2(-5, 0), Color(INK, 0.9), 1.5)
	draw_line(spot + Vector2(5, 0), spot + Vector2(13, 0), Color(INK, 0.9), 1.5)
	draw_line(spot + Vector2(0, -10), spot + Vector2(0, -5), Color(INK, 0.9), 1.5)


func _draw_gun(ship: PlayerShip) -> void:
	var ink := 1.0 if not ship.minigun.firing or fmod(Time.get_ticks_msec() / 1000.0, 0.16) < 0.08 else 0.45
	draw_circle(Vector2.ZERO, 1.4, Color(INK, ink))
	for way: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(way * 5.0, way * 11.0, Color(INK, ink), 1.5)
	if ship.minigun.on_target():
		draw_arc(Vector2.ZERO, 16.0, 0.0, TAU, 32, INK, 1.5, true)
		_write("SHOOT", Vector2(0, 34), 13, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_notes(ship: PlayerShip) -> void:
	_write("G %.1f" % _load, Vector2(LEFT, 78), 13, HORIZONTAL_ALIGNMENT_LEFT)
	var boost := "BOOST" if ship.helm.boosting else "BST RDY" if ship.engines.can_boost() else "NO BST"
	_write(boost, Vector2(LEFT, 94), 13, HORIZONTAL_ALIGNMENT_LEFT, 1.0 if ship.helm.boosting else 0.75)

	var target := Game.current.contact(ship.sensors.nav_target)
	if target:
		var distance := target.distance_to_ship()
		var closing := ship.velocity.dot(ship.global_position.direction_to(target.position))
		_write(target.display_name.to_upper(), Vector2(RIGHT, 78), 13, HORIZONTAL_ALIGNMENT_RIGHT)
		_write("%.1f KM  %s" % [distance / 1000.0, "%d S" % roundi(distance / closing) if closing > 3.0 else "--"], Vector2(RIGHT, 94), 13, HORIZONTAL_ALIGNMENT_RIGHT)

	var trouble := ""
	if Game.current.hostiles().any(func(c: Contact) -> bool: return c.scene_key == "hostile_torpedo" and c.distance_to_ship() < 700.0):
		trouble = "TORPEDO"
	elif ship.engines.online.has(0):
		trouble = "ENGINE OUT"
	elif ship.power.level(Roles.PILOT) < 0.35:
		trouble = "LOW POWER"
	if not trouble.is_empty() and fmod(Time.get_ticks_msec() / 1000.0, 0.5) < 0.32:
		_write(trouble, Vector2(0, 80), 17, HORIZONTAL_ALIGNMENT_CENTER, 1.0, WARNING)


## Progress while the jump drive charges, and the jump itself.
func _draw_charge() -> void:
	var mission := Game.current.mission
	if mission.phase == Mission.Phase.CHARGE or mission.phase == Mission.Phase.JUMP:
		var cyan := TargetMarkers.NAV
		draw_arc(Vector2.ZERO, STICK_RADIUS + 12.0, -PI / 2.0, -PI / 2.0 + TAU, 64, Color(cyan, 0.2), 5.0, true)
		draw_arc(Vector2.ZERO, STICK_RADIUS + 12.0, -PI / 2.0, -PI / 2.0 + TAU * mission.charge, 64, cyan, 5.0, true)
		var text := "JUMPING" if mission.phase == Mission.Phase.JUMP else "JUMP DRIVE %d%%" % floori(mission.charge * 100.0)
		_write(text, Vector2(0, -STICK_RADIUS - 24.0), 15, HORIZONTAL_ALIGNMENT_CENTER, 1.0, cyan)


func _write(text: String, at: Vector2, font_size: int, side: HorizontalAlignment, ink := 1.0, tint := INK) -> void:
	var from := at
	if side == HORIZONTAL_ALIGNMENT_CENTER:
		from.x -= 80.0
	elif side == HORIZONTAL_ALIGNMENT_RIGHT:
		from.x -= 160.0
	draw_string(get_theme_default_font(), from, text, side, 160.0, font_size, Color(tint, ink))
