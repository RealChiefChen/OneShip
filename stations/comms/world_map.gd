class_name WorldMap
extends SpaceMap
## The map of the world: everywhere the ship has been, every space station, jump gate, supply pod and
## drone nest that Comms has scanned, and the clusters of asteroids along the way. See Chart, which
## keeps it.
##
## It is as high and as deep as the world. The disc lies at the height of whatever is in the middle of
## it, and a stalk leads from every mark to that disc. So one can see how far above or below it is.
## 000 is the same direction as on the Pilot's compass, and away from the player at first.
##
## Drag the map to turn it. With Shift or the middle mouse button it moves instead, and a double click
## puts something in the middle. Until then, that is the ship. The wheel or the keys zoom, from a few
## kilometers to all that there is. Click a mark to read more about it.

signal pinged(place: Place)
signal ping_cleared(number: int)
signal mark_chosen(key: String)

const GRID := Color(0.45, 0.89, 0.62)
const TRACK := Color(0.62, 0.95, 0.76)
## The color of a jump, for each Chart.Way.
const JUMPS := {Chart.Way.GATE: Color(0.40, 0.95, 0.95), Chart.Way.HYPERDRIVE: Color(0.62, 0.72, 1.0)}
const ROCKS := Color(0.74, 0.66, 0.56)
const LETTERS := Color(0.88, 0.96, 0.92)
## How many kilometers it can be from the middle to the edge of the disc, and how many it is at first.
const CLOSEST := 2.0
const WIDEST := 60000.0
## How much of an ion storm there is to see, because other things may be in it, and how large it is at least, compared
## to the map. See MapStorm.
const STORM_SOLID := 0.5
const SMALLEST_STORM := 0.02
const AT_FIRST := 10.0
const ZOOM_STEP := 1.35
## The map writes names next to all marks as long as the disc reaches no farther than this, in
## kilometers. After that, only stations have one.
const NAMES_UP_TO := 28.0
## The same for supply pods and clusters themselves.
const SMALL_THINGS_UP_TO := 120.0
## The squares of the grid are at least this wide in pixels, and it has so many lines to each side.
const SQUARE := 42.0
const LINES := 13

## The key of the mark that has been clicked, or nothing.
var selected := ""

var _reach := AT_FIRST
var _shown_reach := AT_FIRST
## What is in the middle, or null while the map follows the ship.
var _center: Place
## How far the map still has to slide until that is in the middle.
var _slide := Vector3.ZERO
## Kilometers between two lines of the grid.
var _step := 1.0
var _aim := PingAim.new()
var _mouse := Vector2.INF
## The first point of the track. All others are drawn from there, in kilometers.
var _base: Place
## How many points have been turned into lines, and the last of them.
var _drawn_points := 0
var _drawn_to: Place
var _drawn_version := -1
## Where marks and pings were drawn, and where there is already some text.
var _mark_spots := {}
var _ping_spots := {}
var _taken: Array[Rect2] = []
## Where the card with details was drawn. Nothing else may be written there.
var _card := Rect2()

var _grid: MapLines
var _track: MapLines
var _ship: Node3D
var _storms: Array[MapStorm] = []


func set_up() -> void:
	mouse_exited.connect(func() -> void: _mouse = Vector2.INF)
	var disc := new_lines()
	disc.compass(GRID)
	disc.finish()
	# One square of it is one unit wide. It gets as large as it has to be later.
	_grid = new_lines()
	_grid.fade_out(0.85, 1.35)
	for i in range(-LINES, LINES + 1):
		var tint := Color(GRID, 0.50 if i % 5 == 0 else 0.26)
		_grid.line(Vector3(i, 0, -LINES), Vector3(i, 0, LINES), tint)
		_grid.line(Vector3(-LINES, 0, i), Vector3(LINES, 0, i), tint)
	_grid.finish()
	for i in IonStorms.MOST:
		var storm := MapStorm.new(1000.0)
		_storms.append(storm)
		stage.add_child(storm)
	_track = new_lines()
	_track.fade_out(1.8, 3.2)
	_ship = new_ship(0.17)
	stage.add_child(_ship)


# ------------------------------------------------------------------ looking around

func _ship_place() -> Place:
	return Game.current.universe.place_of(Game.current.ship.global_position)


func _middle() -> Place:
	return _center if _center else _ship_place()


## Where a place is on the map.
func _point_of(place: Place) -> Vector3:
	return _middle().to(place) / Place.KILOMETER / _shown_reach + _slide


## Which place is at a point of the map.
func _place_at(point: Vector3) -> Place:
	return _middle().moved((point - _slide) * _shown_reach * Place.KILOMETER)


## Puts something in the middle, or the ship for null, and slides there.
func look_at_place(place: Place) -> void:
	var before := _middle()
	_center = place
	_slide = (_slide + before.to(_middle()) / Place.KILOMETER / _shown_reach).limit_length(3.0)


## Above zero, it gets closer.
func zoom(steps: float, around := Vector2.INF) -> void:
	var before := _place_at(plane_point(around)) if around != Vector2.INF and _center else null
	_reach = clampf(_reach * pow(ZOOM_STEP, -steps), CLOSEST, WIDEST)
	if before:  # what is under the mouse stays there
		_shown_reach = _reach
		_center = _center.moved(_place_at(plane_point(around)).to(before))


func follow_ship() -> void:
	look_at_place(null)
	reset_view()
	_reach = AT_FIRST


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
	look_at_place(here.moved((low + high) / 2.0))
	_reach = clampf((high - low).length() / 2.0 / Place.KILOMETER * 1.05, AT_FIRST, WIDEST)


# ------------------------------------------------------------------- the stage

func update(delta: float) -> void:
	var game := Game.current
	var soon := 1.0 - exp(-12.0 * delta)
	_shown_reach = exp(lerpf(log(_shown_reach), log(_reach), soon))
	_slide = _slide.lerp(Vector3.ZERO, soon * 0.8) if _slide.length() > 0.0005 else Vector3.ZERO
	_step = _round_up(SQUARE / pixels_at(Vector3.ZERO) * _shown_reach)

	# The lines of the grid have round numbers, so it is a little off the middle. Every fifth line is brighter.
	var middle := _middle()
	var off := Vector3.ZERO
	for axis: int in [0, 2]:
		off[axis] = -fposmod(_kilometers(middle, axis), _step * 5.0) / _shown_reach + _slide[axis]
	_grid.transform = Transform3D(Basis.from_scale(Vector3.ONE * _step / _shown_reach), off)

	var here := _point_of(_ship_place())
	_ship.transform = Transform3D(game.ship.global_basis, here)
	_ship.visible = is_ahead(here)
	var ways := game.storms.ways()
	var size_of_storm := IonStorms.RADIUS / _shown_reach
	for i in _storms.size():
		# From close by, its edge would only be a wall.
		_storms[i].visible = i < ways.size() and size_of_storm < 2.4
		if _storms[i].visible:
			_storms[i].show_storm(i, here + ways[i] / _shown_reach, maxf(size_of_storm, SMALLEST_STORM), Basis.IDENTITY, STORM_SOLID)

	if game.chart.point_count() > 0:
		if _drawn_version != game.chart.version:
			_drawn_version = game.chart.version
			_trace_track()
		_track.transform = Transform3D(Basis.from_scale(Vector3.ONE / _shown_reach), _point_of(_base))


## A coordinate of a place, exactly.
static func _kilometers(place: Place, axis: int) -> float:
	return float(place.cell[axis]) + place.inside[axis] / Place.KILOMETER


## Turns the points of the chart into lines. That only has to happen when there is a new one, and
## then the others mostly are still the same.
func _trace_track() -> void:
	var chart := Game.current.chart
	var count := chart.point_count()
	if _drawn_points == 0 or count < _drawn_points or _drawn_to.to(chart.point(_drawn_points - 1)) != Vector3.ZERO:
		_track.clear()
		_drawn_points = 0
		_base = chart.point(0)
	var last := _base.to(chart.point(maxi(_drawn_points - 1, 0))) / Place.KILOMETER
	for i in range(maxi(_drawn_points, 1), count):
		var at := _base.to(chart.point(i)) / Place.KILOMETER
		var way := chart.arrivals[i]
		if way == Chart.Way.FLIGHT:
			_track.line(last, at, Color(TRACK, 0.85), 1.6)
		elif JUMPS.has(way):
			_track.line(last, at, Color(JUMPS[way], 0.70), 1.6, true)
		last = at
	_drawn_points = count
	_drawn_to = chart.point(count - 1)
	_track.finish()


# ------------------------------------------------------------------- the mouse

func _gui_input(event: InputEvent) -> void:
	super(event)
	if event is InputEventMouse:
		_mouse = event.position
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				zoom(1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0, event.position)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			var number: Variant = _nearest(_ping_spots, event.position)
			if number != null:
				ping_cleared.emit(number)
				return
	if _aim.handle(event, self):
		var key: Variant = _nearest(_mark_spots, _aim.pressed_at) if _aim.height == 0.0 else null
		pinged.emit(Game.current.chart.marks[key].place if key != null and Game.current.chart.marks.has(key) else _place_at(_aim.point()))


func _clicked(at: Vector2, twice: bool) -> void:
	var key: Variant = _nearest(_mark_spots, at)
	if not twice:
		selected = key if key != null else ""
		mark_chosen.emit(selected)
	elif key != null and Game.current.chart.marks.has(key):
		look_at_place(Game.current.chart.marks[key].place)
	else:
		look_at_place(_place_at(plane_point(at)))


## The map stays under the mouse while it is moved.
func _moved(from: Vector2, to: Vector2) -> void:
	_center = _place_at(plane_point(from) - plane_point(to) + _slide)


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


# --------------------------------------------------------------------- drawing

func _draw_marks(on: Layer) -> void:
	var game := Game.current
	if game.chart.point_count() == 0:
		return
	var here := _point_of(_ship_place())
	_draw_grid(on)
	var last := _point_of(game.chart.point(game.chart.point_count() - 1))
	if is_ahead(last) and is_ahead(here):
		on.draw_line(spot_of(last), spot_of(here), Color(TRACK, 0.85), 1.6, true)
	draw_stalk(on, here, _slide.y, Color.WHITE, 0.05)
	_ping_spots.clear()
	for number: int in game.ship.sensors.pings:
		var point := _point_of(game.ship.sensors.ping_place(number))
		if _is_in_view(point):
			_ping_spots[number] = spot_of(point)
			draw_stalk(on, point, _slide.y, TargetMarkers.PING)
			_taken.append(Rect2(_ping_spots[number] - Vector2(6, 11), Vector2(24, 22)))
	_taken.append(Rect2(spot_of(here) - Vector2(12, 9), Vector2(24, 18)))
	_draw_places(on)
	for number: int in _ping_spots:
		PingAim.draw_mark(on, _ping_spots[number], number)
	_draw_card(on)
	if _aim.is_active:
		var way := _ship_place().to(_place_at(_aim.point())) / Place.KILOMETER
		_aim.draw_on(on, self, 0.0, "%s km%s" % [_number(way.length()), ", %s%s km" % ["+" if way.y > 0.0 else "", _number(way.y)] if _aim.height else ""])


## Whether a point is on the picture and not much farther away than the edge of the disc.
func _is_in_view(point: Vector3) -> bool:
	return point.length_squared() < 9.0 and is_ahead(point) and Rect2(Vector2.ZERO, size).grow(12.0).has_point(spot_of(point))


## Numbers for the lines of the grid. They are the same that Comms reads as the ship's position.
func _draw_grid(on: Layer) -> void:
	var font := get_theme_default_font()
	draw_bearings(on, GRID, false)
	# How large a square is at the lower right. All other text has to leave room for that and the bearings.
	var wide := clampf(_step / _shown_reach * pixels_at(Vector3.ZERO), 20.0, 120.0)
	_taken = [_card, Rect2(size - Vector2(wide + 14.0, 26.0), Vector2(wide + 14.0, 26.0))]
	for i in 8:
		_taken.append(Rect2(spot_of(Vector3.FORWARD.rotated(Vector3.UP, -i * PI / 4.0) * 1.11) - Vector2(13, 7), Vector2(26, 14)))
	var end := Vector2(size.x - 10.0, size.y - 9.0)
	on.draw_line(end - Vector2(wide, 0), end, LETTERS, 2.0)
	for x: float in [0.0, wide]:
		on.draw_line(end - Vector2(x, 4), end - Vector2(x, -1), LETTERS, 1.5)
	on.draw_string(font, end - Vector2(wide + 20.0, 6), "%s km" % _number(_step), HORIZONTAL_ALIGNMENT_CENTER, wide + 40.0, 11, LETTERS)

	# Every line has its number where it leaves the disc, on the side of the player.
	var numbers := _taken.duplicate()
	var middle := _middle()
	var towards := camera.position
	for axis: int in [0, 2]:
		var from := _kilometers(middle, axis)
		var first := ceili((from - _shown_reach) / _step)
		for i in range(first, floori((from + _shown_reach) / _step) + 1):
			var at := (i * _step - from) / _shown_reach
			var side := sqrt(maxf(0.0, 1.0 - at * at)) * (1.0 if towards[2 - axis] >= -0.01 else -1.0)
			var point := (Vector3(at, 0, side) if axis == 0 else Vector3(side, 0, at)) * 1.05
			var text := _number(i * _step)
			var box := Rect2(spot_of(point) - Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x / 2.0, 5), Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x, 10))
			if not numbers.any(func(other: Rect2) -> bool: return other.intersects(box.grow(2.0))):
				numbers.append(box)
				on.draw_string(font, box.position + Vector2(0, 9), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(GRID, 0.30 + 0.35 * closeness(point)))

	# And how high up something is, on a line through the middle.
	var axis_ends := [spot_of(Vector3(0, -1, 0)), spot_of(Vector3(0, 1, 0))]
	if (axis_ends[0] as Vector2).distance_to(axis_ends[1]) > 60.0:
		on.draw_line(axis_ends[0], axis_ends[1], Color(GRID, 0.22), 1.0, true)
		for i in range(-floori(_shown_reach / _step), floori(_shown_reach / _step) + 1):
			if i != 0:
				var spot := spot_of(Vector3(0, i * _step / _shown_reach, 0))
				on.draw_line(spot - Vector2(3, 0), spot + Vector2(3, 0), Color(GRID, 0.5), 1.0)
				var text := "%s%s" % ["+" if i > 0 else "", _number(i * _step)]
				var box := Rect2(spot + Vector2(6, -5), Vector2(24, 10))
				if not numbers.any(func(other: Rect2) -> bool: return other.intersects(box)):
					numbers.append(box)
					on.draw_string(font, spot + Vector2(6, 3), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(GRID, 0.55))


## Everything that has been found, and what it is called.
func _draw_places(on: Layer) -> void:
	_mark_spots.clear()
	var chart := Game.current.chart
	var found: Array[Array] = []
	for key: String in chart.marks:
		var mark: Chart.Mark = chart.marks[key]
		var is_small := mark.kind == Chart.Kind.SUPPLY or mark.kind == Chart.Kind.ASTEROIDS
		if is_small and _shown_reach > SMALL_THINGS_UP_TO and key != selected:
			continue
		var point := _point_of(mark.place)
		if _is_in_view(point):
			found.append([key, mark, point, spot_of(point), closeness(point)])
	# Those in front are on top of the others.
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[4] < b[4])
	for item in found:
		var mark: Chart.Mark = item[1]
		var spot: Vector2 = item[3]
		var tint := _tint_of(mark)
		_mark_spots[item[0]] = spot
		draw_stalk(on, item[2], _slide.y, Color(tint, 0.35 + 0.5 * item[4]))
		if mark.kind == Chart.Kind.ASTEROIDS:
			_draw_cluster(on, mark.place, item[2], spot)
			continue
		var symbol := {Chart.Kind.STATION: SensorScope.STATION, Chart.Kind.GATE: SensorScope.GATE, Chart.Kind.SUPPLY: SensorScope.SUPPLY, Chart.Kind.NEST: SensorScope.NEST}[mark.kind] as int
		on.draw_set_transform(spot, 0.0, Vector2.ONE * lerpf(0.8, 1.15, item[4]))
		SensorScope.draw_symbol(on, symbol, Vector2.ZERO, Color(tint, (1.0 if mark.visited or mark.kind == Chart.Kind.SUPPLY else 0.75) * lerpf(0.65, 1.0, item[4])))
		if mark.visited:  # a line below says that the ship has been there
			on.draw_line(Vector2(-6, 10), Vector2(6, 10), tint, 1.5)
		on.draw_set_transform(Vector2.ZERO)
		_taken.append(Rect2(spot - Vector2(8, 8), Vector2(16, 16)))
	var hovered: Variant = _nearest(_mark_spots, _mouse)
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[1].kind < b[1].kind)
	for item in found:
		var is_important: bool = item[0] == selected or item[0] == hovered
		if is_important or item[1].kind == Chart.Kind.STATION or (_shown_reach <= NAMES_UP_TO and item[1].kind != Chart.Kind.ASTEROIDS):
			_write_name(on, item[1].name, item[3], _tint_of(item[1]), is_important)
	for ball in _storms:
		if ball.visible and _is_in_view(ball.position + Vector3.UP * ball.scale.y):
			_write_name(on, "Ion storm", spot_of(ball.position + Vector3.UP * ball.scale.y), IonStorms.TINT, false)
	if _mark_spots.has(selected):
		var half := 13.0 + sin(Time.get_ticks_msec() * 0.006) * 1.5
		on.draw_rect(Rect2(_mark_spots[selected] - Vector2(half, half), Vector2(half, half) * 2.0), Color.WHITE, false, 1.5)


## A cluster of asteroids is a ball with a lot of rocks in it. How large it is follows from the world seed.
func _draw_cluster(on: Layer, place: Place, point: Vector3, spot: Vector2) -> void:
	const DOTS := 46
	var plan := Game.current.universe.cluster_in(Universe._divide(place.cell, Universe.CLUSTER_FIELD))
	if plan == null:
		return
	var radius := maxf(plan.radius / Place.KILOMETER / _shown_reach, 0.02)
	var wide := radius * pixels_at(point)
	var near := lerpf(0.55, 1.0, closeness(point))
	on.draw_circle(spot, wide, Color(ROCKS, 0.07 * near))
	on.draw_arc(spot, wide, 0.0, TAU, clampi(int(wide), 12, 64), Color(ROCKS, 0.45 * near), 1.2, true)
	for i in DOTS if wide > 14.0 else 15:
		# Spread out evenly in all directions, and from the middle to the edge.
		var up := 1.0 - fposmod((i + 0.5) * 0.754878, 1.0) * 2.0
		var around := i * 2.399963
		var out := Vector3(cos(around) * sqrt(1.0 - up * up), up, sin(around) * sqrt(1.0 - up * up)) * radius * 0.94 * pow(fposmod((i + 0.5) * 0.569840, 1.0), 1.0 / 3.0)
		Console.dot(on, spot_of(point + out), (0.6 + 0.5 * float(i % 3) + 0.9 * float(i % 11 == 0)) * clampf(wide / 34.0, 0.5, 1.7), Color(ROCKS, near * lerpf(0.5, 1.0, closeness(point + out))))


static func _tint_of(mark: Chart.Mark) -> Color:
	match mark.kind:
		Chart.Kind.SUPPLY:
			return TargetMarkers.SUPPLY
		Chart.Kind.ASTEROIDS:
			return ROCKS
		Chart.Kind.NEST:
			return TargetMarkers.NEUTRAL
	return TargetMarkers.NAV


## Writes a name where there is still room for it: to the right of the mark, to the left, below or
## above. If there is none it is left out, unless it is important.
func _write_name(on: Layer, text: String, spot: Vector2, tint: Color, is_important: bool) -> void:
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
	on.draw_string_outline(font, box.position + Vector2(0, 11), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color(0.0, 0.02, 0.015, 0.85))
	on.draw_string(font, box.position + Vector2(0, 11), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, tint.lightened(0.25))


## What is known about the mark that has been clicked. Otherwise, where the ship is.
func _draw_card(on: Layer) -> void:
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
	on.draw_rect(_card, Color(0.006, 0.018, 0.014, 0.80))
	on.draw_string(font, Vector2(14, 22), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, tint)
	for i in lines.size():
		on.draw_string(font, Vector2(14, 38 + 15 * i), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.80, 0.90, 0.85))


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
