class_name WorldMap
extends Control
## The map of the world: everywhere the ship has been, every space station, jump gate and supply pod
## that Comms has scanned, and the clusters of asteroids along the way. See Chart, which keeps it.
##
## Everything is seen from above. 000 is up, as on the Pilot's compass. The map follows the ship until
## it is dragged somewhere else. The wheel or the keys zoom, from a few kilometers to all that there is.
## Click a mark to read more about it.

signal pinged(place: Place)
signal ping_cleared(number: int)
signal mark_chosen(key: String)

const GRID := Color(0.45, 0.89, 0.62)
const TRACK := Color(0.62, 0.95, 0.76)
## The color of a jump, for each Chart.Way.
const JUMPS := {Chart.Way.GATE: Color(0.40, 0.95, 0.95), Chart.Way.HYPERDRIVE: Color(0.62, 0.72, 1.0)}
const ROCKS := Color(0.74, 0.66, 0.56)
## How many kilometers the map can be wide, and how many it is at first.
const CLOSEST := 4.0
const WIDEST := 120000.0
const AT_FIRST := 26.0
const ZOOM_STEP := 1.35
## The map writes names next to all marks as long as it is no wider than this, in kilometers. After
## that, only stations have one.
const NAMES_UP_TO := 70.0
## The same for supply pods and clusters themselves.
const SMALL_THINGS_UP_TO := 300.0

## The key of the mark that has been clicked, or nothing.
var selected := ""

var _across := AT_FIRST
var _shown_across := AT_FIRST
## What is in the middle, or null while the map follows the ship.
var _center: Place
var _aim := PingAim.new()
var _mouse := Vector2.INF
var _drag := Vector2.INF
var _has_dragged := false
## The track as lines, in kilometers from the first point of it, and the jumps as [from, to, way].
var _base: Place
var _flights: Array[PackedVector2Array] = []
var _jumps: Array[Array] = []
var _drawn_version := -1
## Where marks and pings were drawn, and where there is already some text.
var _mark_spots := {}
var _ping_spots := {}
var _taken: Array[Rect2] = []
## Where the card with details was drawn. Nothing else may be written there.
var _card := Rect2()


func _ready() -> void:
	mouse_exited.connect(func() -> void: _mouse = Vector2.INF)


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_shown_across = exp(lerpf(log(_shown_across), log(_across), 1.0 - exp(-12.0 * delta)))
		queue_redraw()


# ------------------------------------------------------------------ looking around

func _km_per_pixel() -> float:
	return _shown_across / maxf(size.x, 1.0)


func _ship_place() -> Place:
	return Game.current.universe.place_of(Game.current.ship.global_position)


func _middle() -> Place:
	return _center if _center else _ship_place()


## Where a place is on the map.
func _spot_of(place: Place) -> Vector2:
	var way := _middle().to(place) / Place.KILOMETER / _km_per_pixel()
	return size / 2.0 + Vector2(way.x, way.z)


## Which place is at a point of the map, so many pixels above the ship.
func _place_at(spot: Vector2, rise := 0.0) -> Place:
	var middle := _middle()
	var flat := (spot - size / 2.0) * _km_per_pixel() * Place.KILOMETER
	var up := middle.to(_ship_place()).y + rise * _km_per_pixel() * Place.KILOMETER
	return middle.moved(Vector3(flat.x, up, flat.y))


## Above zero, it gets closer.
func zoom(steps: float, around := Vector2.INF) -> void:
	var before := _place_at(around) if around != Vector2.INF and _center else null
	_across = clampf(_across * pow(ZOOM_STEP, -steps), CLOSEST, WIDEST)
	if before:  # what is under the mouse stays there
		_shown_across = _across
		_center = _center.moved(_place_at(around).to(before))


func follow_ship() -> void:
	_center = null
	_across = AT_FIRST


## Zooms out until everything is on the map that is known.
func show_all() -> void:
	var chart := Game.current.chart
	var here := _ship_place()
	var low := Vector3.ZERO
	var high := Vector3.ZERO
	var places: Array[Place] = []
	for i in chart.point_count():
		places.append(chart.point(i))
	for mark: Chart.Mark in chart.marks.values():
		places.append(mark.place)
	for place in places:
		var way := here.to(place)
		low = low.min(way)
		high = high.max(way)
	var wide := (high - low) / Place.KILOMETER
	_center = here.moved((low + high) / 2.0)
	_across = clampf(maxf(wide.x, wide.z * size.x / maxf(size.y, 1.0)) * 1.25, AT_FIRST, WIDEST)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_mouse = event.position
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				zoom(1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0, event.position)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			_drag = event.position if event.pressed else Vector2.INF
			if event.pressed:
				_has_dragged = false
			elif not _has_dragged:
				_choose(_nearest(_mark_spots, event.position))
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			var number: Variant = _nearest(_ping_spots, event.position)
			if number != null:
				ping_cleared.emit(number)
				return
	elif event is InputEventMouseMotion and _drag != Vector2.INF:
		if _has_dragged or event.position.distance_to(_drag) > 4.0:
			var by: Vector2 = (event.position - _drag) * _km_per_pixel() * Place.KILOMETER
			_center = _middle().moved(Vector3(-by.x, 0.0, -by.y))
			_drag = event.position
			_has_dragged = true
	if _aim.handle(event):
		var key: Variant = _nearest(_mark_spots, _aim.foot) if _aim.rise == 0.0 else null
		pinged.emit(Game.current.chart.marks[key].place if key != null and Game.current.chart.marks.has(key) else _place_at(_aim.foot, _aim.rise))


## The key of whatever is closest to a point, or null if there is nothing.
func _nearest(spots: Dictionary, at: Vector2) -> Variant:
	var best: Variant = null
	var best_distance := 13.0
	for key: Variant in spots:
		var distance := at.distance_to(spots[key])
		if distance < best_distance:
			best = key
			best_distance = distance
	return best


func _choose(key: Variant) -> void:
	selected = key if key != null else ""
	mark_chosen.emit(selected)


# --------------------------------------------------------------------- drawing

func _draw() -> void:
	var game := Game.current
	if game == null or game.chart.point_count() == 0:
		return
	_draw_grid()
	_draw_storms()
	if _drawn_version != game.chart.version:
		_drawn_version = game.chart.version
		_trace_track()
	_draw_track()
	_ping_spots.clear()
	for number: int in game.ship.sensors.pings:
		var spot := _spot_of(game.ship.sensors.ping_place(number))
		if Rect2(Vector2.ZERO, size).has_point(spot):
			_ping_spots[number] = spot
			_taken.append(Rect2(spot - Vector2(6, 11), Vector2(24, 22)))
	_taken.append(Rect2(_spot_of(_ship_place()) - Vector2(9, 9), Vector2(18, 18)))
	_draw_marks()
	for number: int in _ping_spots:
		PingAim.draw_mark(self, _ping_spots[number], number)
	_draw_ship()
	_draw_card()
	if _aim.is_active:
		var up := _aim.rise * _km_per_pixel()
		_aim.draw_on(self, "%+.1f km" % up if absf(up) >= 0.05 else "Ping")


## Lines with a round number of kilometers between them, and the same numbers that Comms reads as
## the ship's position.
func _draw_grid() -> void:
	var font := get_theme_default_font()
	var pixel := _km_per_pixel()
	var step := _round_up(pixel * 74.0)
	var middle := _middle()
	var from := Vector2(middle.cell.x, middle.cell.z) + Vector2(middle.inside.x, middle.inside.z) / Place.KILOMETER
	var ink := Ink.new()
	var words: Array[Array] = []
	for axis in 2:
		var length := size.x if axis == 0 else size.y
		var start := ceilf((float(from[axis]) - length / 2.0 * pixel) / step)
		for i in ceili(length * pixel / step) + 1:
			var number := (start + i) * step
			var at := (number - from[axis]) / pixel + length / 2.0
			if at > length:
				break
			var is_main := posmod(int(start + i), 5) == 0
			var tint := Color(GRID, 0.17 if is_main else 0.08)
			if axis == 0:
				ink.bar(Vector2(at, 0), Vector2(at, size.y), tint)
				words.append([Vector2(at + 3.0, size.y - 5.0), _number(number)])
			else:
				ink.bar(Vector2(0, at), Vector2(size.x, at), tint)
				words.append([Vector2(4.0, at - 3.0), _number(number)])
	ink.put_on(self)
	# The scale is at the lower right, and the middle of every side says which way that is. All
	# other text has to leave room for those.
	var wide := step / pixel
	_taken = [_card, Rect2(size - Vector2(wide + 14.0, 26.0), Vector2(wide + 14.0, 26.0))]
	var sides: Array[Rect2] = []
	for i in 4:
		sides.append(Rect2(size / 2.0 + Vector2.UP.rotated(i * PI / 2.0) * (size / 2.0 - Vector2(16, 9)) - Vector2(16, 9), Vector2(32, 18)))
	_taken.append_array(sides)
	var numbers := _taken.duplicate()
	for word in words:
		var box := Rect2(word[0] - Vector2(0, 9), font.get_string_size(word[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 10))
		if not numbers.any(func(other: Rect2) -> bool: return other.intersects(box)):
			draw_string(font, word[0], word[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(GRID, 0.50))
			numbers.append(box)
	var end := Vector2(size.x - 10.0, size.y - 9.0)
	draw_line(end - Vector2(wide, 0), end, Color(0.88, 0.96, 0.92), 2.0)
	for x: float in [0.0, wide]:
		draw_line(end - Vector2(x, 4), end - Vector2(x, -1), Color(0.88, 0.96, 0.92), 1.5)
	draw_string(font, end - Vector2(wide, 6), "%s km" % _number(step), HORIZONTAL_ALIGNMENT_CENTER, wide, 11, Color(0.88, 0.96, 0.92))
	for i in 4:
		draw_string(font, sides[i].position + Vector2(-4, 13), "%03d" % (i * 90), HORIZONTAL_ALIGNMENT_CENTER, 40, 11, Color(GRID, 0.85))


## Ion storms, where they cut through the height that the ship is at.
func _draw_storms() -> void:
	var pixel := _km_per_pixel()
	if pixel < 4.0:
		return  # the edge would only be a straight line
	var storms := Game.current.storms
	for way in storms.ways():
		var wide := sqrt(maxf(0.0, IonStorms.RADIUS * IonStorms.RADIUS - way.y * way.y)) / pixel
		var spot := _spot_of(_ship_place()) + Vector2(way.x, way.z) / pixel
		if wide > 0.0:
			draw_circle(spot, wide, Color(IonStorms.TINT, 0.10))
			draw_arc(spot, wide, 0.0, TAU, 128, Color(IonStorms.TINT, 0.6), 1.5, true)


## Turns the points of the chart into lines. That only has to happen when there is a new one.
func _trace_track() -> void:
	var chart := Game.current.chart
	_base = chart.point(0)
	_flights.clear()
	_jumps.clear()
	var last := Vector2.ZERO
	for i in chart.point_count():
		var way := _base.to(chart.point(i)) / Place.KILOMETER
		var at := Vector2(way.x, way.z)
		if chart.arrivals[i] != Chart.Way.FLIGHT:
			if i > 0:
				_jumps.append([last, at, chart.arrivals[i]])
			_flights.append(PackedVector2Array())
		_flights[-1].append(at)
		last = at


func _draw_track() -> void:
	var enlarged := 1.0 / _km_per_pixel()
	var onto := Transform2D(Vector2(enlarged, 0), Vector2(0, enlarged), _spot_of(_base))
	var ship := _spot_of(_ship_place())
	for jump in _jumps:
		_draw_far_line(onto * (jump[0] as Vector2), onto * (jump[1] as Vector2), Color(JUMPS[jump[2]], 0.55), 7.0)
	for i in _flights.size():
		var line := onto * _flights[i]
		if i == _flights.size() - 1:
			line.append(ship)
		if line.size() > 1 and line[0].distance_to(line[-1]) + line.size() > 2.0:
			draw_polyline(line, Color(TRACK, 0.80), 1.5, true)


## A dashed line. Most of it can be far outside of the map, so that is cut off first.
func _draw_far_line(from: Vector2, to: Vector2, tint: Color, dash: float) -> void:
	var enter := 0.0
	var leave := 1.0
	var way := to - from
	for axis in 2:
		if absf(way[axis]) < 0.0001:
			if from[axis] < 0.0 or from[axis] > size[axis]:
				return
			continue
		var one := -from[axis] / way[axis]
		var other := (size[axis] - from[axis]) / way[axis]
		enter = maxf(enter, minf(one, other))
		leave = minf(leave, maxf(one, other))
	if enter < leave:
		draw_dashed_line(from + way * enter, from + way * leave, tint, 1.5, dash, true, true)


func _draw_marks() -> void:
	_mark_spots.clear()
	var chart := Game.current.chart
	var pixel := _km_per_pixel()
	var view := Rect2(Vector2.ZERO, size).grow(12.0)
	var names: Array[Array] = []
	for key: String in chart.marks:
		var mark: Chart.Mark = chart.marks[key]
		var is_small := mark.kind == Chart.Kind.SUPPLY or mark.kind == Chart.Kind.ASTEROIDS
		if is_small and _shown_across > SMALL_THINGS_UP_TO and key != selected:
			continue
		var spot := _spot_of(mark.place)
		if mark.kind == Chart.Kind.ASTEROIDS:
			var wide := AsteroidCluster.RADIUS / Place.KILOMETER / pixel
			if view.grow(wide).has_point(spot):
				draw_arc(spot, maxf(wide, 3.0), 0.0, TAU, clampi(int(wide), 12, 64), Color(ROCKS, 0.75), 1.5, true)
				for i in 7:
					var out := Vector2.from_angle(i * 2.4) * maxf(wide, 3.0) * sqrt((i + 0.5) / 8.0)
					Console.dot(self, spot + out, 1.0 + 1.3 * float(i % 3), Color(ROCKS, 0.8))
		if not view.has_point(spot):
			continue
		_mark_spots[key] = spot
		if mark.kind != Chart.Kind.ASTEROIDS:
			var symbol := {Chart.Kind.STATION: SensorScope.STATION, Chart.Kind.GATE: SensorScope.GATE, Chart.Kind.SUPPLY: SensorScope.SUPPLY}[mark.kind] as int
			SensorScope.draw_symbol(self, symbol, spot, Color(_tint_of(mark), 1.0 if mark.visited or is_small else 0.62))
			if mark.visited:  # a line below says that the ship has been there
				draw_line(spot + Vector2(-6, 10), spot + Vector2(6, 10), _tint_of(mark), 1.5)
			_taken.append(Rect2(spot - Vector2(8, 8), Vector2(16, 16)))
		names.append([key, mark, spot])
	var hovered: Variant = _nearest(_mark_spots, _mouse)
	names.sort_custom(func(a: Array, b: Array) -> bool: return a[1].kind < b[1].kind)
	for item in names:
		var is_important: bool = item[0] == selected or item[0] == hovered
		if is_important or item[1].kind == Chart.Kind.STATION or (_shown_across <= NAMES_UP_TO and item[1].kind != Chart.Kind.ASTEROIDS):
			_write_name(item[1].name, item[2], _tint_of(item[1]), is_important)
	if _mark_spots.has(selected):
		var half := 13.0 + sin(Time.get_ticks_msec() * 0.006) * 1.5
		draw_rect(Rect2(_mark_spots[selected] - Vector2(half, half), Vector2(half, half) * 2.0), Color.WHITE, false, 1.5)


static func _tint_of(mark: Chart.Mark) -> Color:
	match mark.kind:
		Chart.Kind.SUPPLY:
			return TargetMarkers.SUPPLY
		Chart.Kind.ASTEROIDS:
			return ROCKS
	return TargetMarkers.NAV


## Writes a name where there is still room for it: to the right of the mark, to the left, below or
## above. If there is none it is left out, unless it is important.
func _write_name(text: String, spot: Vector2, tint: Color, is_important: bool) -> void:
	var font := get_theme_default_font()
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var box := Rect2(spot + Vector2(12, -7), Vector2(wide, 14))
	var is_free := false
	for corner: Vector2 in [Vector2(12, -7), Vector2(-12.0 - wide, -7), Vector2(-wide / 2.0, 12), Vector2(-wide / 2.0, -24)]:
		var here := Rect2(spot + corner, box.size)
		if here.position.x > 3.0 and here.end.x < size.x - 3.0 and not _taken.any(func(other: Rect2) -> bool: return other.intersects(here)):
			box = here
			is_free = true
			break
	if not is_free:
		if not is_important:
			return
		if box.end.x > size.x - 4.0:
			box.position.x = spot.x - 12.0 - wide
	_taken.append(box)
	draw_string_outline(font, box.position + Vector2(0, 11), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color(0.0, 0.02, 0.015, 0.85))
	draw_string(font, box.position + Vector2(0, 11), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, tint.lightened(0.25))


func _draw_ship() -> void:
	var ship := Game.current.ship
	var spot := _spot_of(_ship_place())
	var nose := -ship.global_basis.z
	var way := Vector2(nose.x, nose.z)
	if way.length() > 0.15:
		way = way.normalized()
		var side := way.orthogonal()
		draw_line(spot + way * 14.0, spot + way * 30.0, Color(1, 1, 1, 0.35), 1.0, true)
		Console.triangle(self, spot + way * 11.0, spot - way * 7.0 + side * 7.0, spot - way * 7.0 - side * 7.0, Color.WHITE)
	else:  # it flies straight up or down
		Console.dot(self, spot, 5.0, Color.WHITE)


## What is known about the mark that has been clicked. Otherwise, where the ship is.
func _draw_card() -> void:
	var font := get_theme_default_font()
	var chart := Game.current.chart
	var here := _ship_place()
	var lines: Array[String] = []
	var title := "Position"
	var tint := Color.WHITE
	if chart.marks.has(selected):
		var mark: Chart.Mark = chart.marks[selected]
		var way := here.to(mark.place)
		title = mark.name
		tint = _tint_of(mark).lightened(0.3)
		lines.append("%s km, heading %03d" % [_number(way.length() / Place.KILOMETER), posmod(roundi(rad_to_deg(atan2(way.x, -way.z))), 360)])
		lines.append("%s km %s the ship" % [_number(absf(way.y) / Place.KILOMETER), "above" if way.y >= 0.0 else "below"])
		if mark.kind == Chart.Kind.GATE:
			var other := Game.current.universe.gate_beyond(mark.region)
			var away := _number(mark.place.to(other.place).length() / Place.KILOMETER)
			lines.append("Leads to gate %s, %s km away" % [other.extra.name, away] if chart.marks.has(other.key) else "The other end is %s km away" % away)
		elif mark.kind == Chart.Kind.STATION:
			lines.append("The ship has docked here" if mark.visited else "Not visited yet")
	else:
		lines.append("%s, %s, %s km" % [_number(here.cell.x), _number(here.cell.y), _number(here.cell.z)])
	var wide := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	for line in lines:
		wide = maxf(wide, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x)
	_card = Rect2(6, 6, wide + 16.0, 24.0 + 15.0 * lines.size())
	draw_rect(_card, Color(0.006, 0.018, 0.014, 0.80))
	draw_string(font, Vector2(14, 22), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, tint)
	for i in lines.size():
		draw_string(font, Vector2(14, 38 + 15 * i), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.80, 0.90, 0.85))


## The next number of the kind that people like: 1, 2 or 5, and any amount of zeros.
static func _round_up(number: float) -> float:
	var ten := pow(10.0, floorf(log(number) / log(10.0)))
	for nice: float in [1.0, 2.0, 5.0]:
		if ten * nice >= number:
			return ten * nice
	return ten * 10.0


static func _number(number: float) -> String:
	if absf(number) < 10.0 and absf(number - roundf(number)) > 0.04:
		return "%.1f" % number
	var text := str(absi(roundi(number)))
	for i in range(text.length() - 3, 0, -3):
		text = text.insert(i, ",")
	return "-" + text if number <= -0.5 else text
