class_name SensorScope
extends SpaceMap
## The ball in the middle of the Comms panel: everything in sensor range, as it is around the ship.
## Our own ship is in the middle and does not turn. At first one looks at it from behind and
## above, so ahead is away from the player. The numbers on the ring around the ship are the same
## bearings that the Gunner's window shows, and the arc over it shows how far up or down something is.
## Stalks lead from every contact to the plane that the ship lies in.
##
## Drag the ball to turn it. Click a contact to select it, or point out any place to the Pilot with the
## right mouse button, whether there is anything or not. See PingAim.

signal contact_clicked(id: int)
signal pinged(place: Place)
signal ping_cleared(number: int)

## How a contact is drawn: a dot until it has been scanned.
enum { UNKNOWN, HOSTILE, GATE, SUPPLY, STATION, TITAN, CREATURE, NEUTRAL, NEST }

const GRID := Color(0.45, 0.89, 0.62)
const SWEEP_TIME := 4.0

var selected := 0

var _spots := {}  # contact id -> where it was drawn
var _ping_spots := {}  # the same for the number of a ping
var _aim := PingAim.new()
## Where labels have been written this time, so that they do not overlap.
var _taken: Array[Rect2] = []
var _static := 0.0
var _reach := 0.0
## What is on the map: [contact, where it is, whether it is really farther away].
var _seen: Array[Array] = []

var _giants: MapGiants
var _sweep: Node3D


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


## A hit on the ship puts static on the display for a moment.
func disturb(strength: float) -> void:
	_static = minf(1.0, _static + strength)


# ------------------------------------------------------------------ the stage

func set_up() -> void:
	_add_ball(new_lines(), GRID)
	stage.add_child(new_ball(GRID))
	_sweep = _make_sweep()
	stage.add_child(_sweep)
	_giants = MapGiants.new()
	stage.add_child(_giants)
	stage.add_child(new_ship(0.17))


## The rings around the ship with a line for every bearing, and an arc from below the ship over its
## nose to above it.
static func _add_ball(lines: MapLines, tint: Color) -> void:
	lines.compass(tint)
	for i in range(1, 4):
		lines.arc(Vector3.ZERO, Vector3.RIGHT * i / 4.0, Vector3.BACK * i / 4.0, Color(tint, 0.26), 1.0, 0.0, TAU, 72)
	for i in 8:
		var out := Vector3.FORWARD.rotated(Vector3.UP, i * PI / 4.0)
		lines.line(out * 0.12, out, Color(tint, 0.34 if i == 0 else 0.18), 1.0)
	lines.arc(Vector3.ZERO, Vector3.FORWARD, Vector3.UP, Color(tint, 0.34), 1.0, -PI / 2.0, PI / 2.0, 48)
	lines.arc(Vector3.ZERO, Vector3.FORWARD, Vector3.UP, Color(tint, 0.13), 1.0, PI / 2.0, PI * 1.5, 48)
	lines.arc(Vector3.ZERO, Vector3.RIGHT, Vector3.UP, Color(tint, 0.15), 1.0, 0.0, TAU, 72)
	for i in range(-5, 6):
		var out := Vector3.FORWARD.rotated(Vector3.RIGHT, i * PI / 12.0)
		lines.line(out, out * (1.035 if i % 2 == 0 else 1.015), Color(tint, 0.5), 1.0)
	lines.line(Vector3(0, -1, 0), Vector3(0, 1, 0), Color(tint, 0.14), 1.0)
	lines.finish()


## A beam that goes round, with a trail on the plane of the ship and an edge that reaches up and down.
func _make_sweep() -> Node3D:
	var sweep := Node3D.new()
	var trail := MeshInstance3D.new()
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	for i in 16:
		var near := Color(GRID, 0.26 * (1.0 - i / 16.0))
		var far := Color(GRID, 0.26 * (1.0 - (i + 1) / 16.0))
		points.append_array([Vector3.ZERO, Vector3.FORWARD.rotated(Vector3.UP, i * 0.045), Vector3.FORWARD.rotated(Vector3.UP, (i + 1) * 0.045)])
		colors.append_array([Color(GRID, 0.0), near, far])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	trail.mesh = mesh
	trail.material_override = paint
	sweep.add_child(trail)
	var edge := MapLines.new()
	edge.line(Vector3.ZERO, Vector3.FORWARD, Color(GRID, 0.6), 1.5)
	edge.arc(Vector3.ZERO, Vector3.FORWARD, Vector3.UP, Color(GRID, 0.42), 1.5, -PI / 2.0, PI / 2.0, 40)
	edge.finish()
	sweep.add_child(edge)
	return sweep


func update(delta: float) -> void:
	var game := Game.current
	var sensors := game.ship.sensors
	_static = maxf(0.0, _static - delta * 1.8)
	_reach = sensors.detection_range()
	_sweep.rotation.y = -fmod(Time.get_ticks_msec() / 1000.0, SWEEP_TIME) / SWEEP_TIME * TAU
	_seen.clear()
	var huge: Array[Contact] = []
	if _reach <= 0.0:
		_giants.show_all(huge, Transform3D.IDENTITY)
		return
	var into_map := _into_map()
	for contact in game.contacts():
		if contact.kind == Contact.Kind.FRIENDLY or not sensors.can_detect(contact):
			continue
		if contact.is_beacon() and not sensors.is_identified(contact):
			continue  # its position is what the scan is for
		if contact.is_huge():
			huge.append(contact)
		var place := into_map * sensors.whereabouts(contact)
		var is_outside := place.length() > 1.0
		if is_outside:
			place = place.normalized()
		_seen.append([contact, place, is_outside])
	# The ones at the far side first, so that those in front are on top of them.
	_seen.sort_custom(func(a: Array, b: Array) -> bool: return closeness(a[1]) < closeness(b[1]))
	_giants.show_all(huge, into_map)


## Turns a place in the scene into one on the map.
func _into_map() -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3.ONE / _reach), Vector3.ZERO) * Game.current.ship.global_transform.affine_inverse()


# ------------------------------------------------------------------ the mouse

func _clicked(at: Vector2, _twice: bool) -> void:
	var best := _nearest(_spots, at, 26.0)
	if best:
		contact_clicked.emit(best)


func _gui_input(event: InputEvent) -> void:
	super(event)
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		var number := _nearest(_ping_spots, event.position, 13.0)
		if number:
			ping_cleared.emit(number)
			return
	if _aim.handle(event, self) and _reach > 0.0:
		var game := Game.current
		var id := _nearest(_spots, _aim.pressed_at, 13.0) if _aim.height == 0.0 else 0
		var at := game.ship.sensors.whereabouts(game.contact(id)) if game.contact(id) else game.ship.global_transform * (_aim.point() * _reach)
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


# ------------------------------------------------------------------- letters

func _draw_marks(on: Layer) -> void:
	var game := Game.current
	var font := get_theme_default_font()
	on.position.x = randf_range(-9.0, 9.0) * _static
	draw_bearings(on, GRID)
	for i in range(1, 5):
		var at := Vector3.FORWARD.rotated(Vector3.UP, -0.30) * i / 4.0
		on.draw_string(font, spot_of(at) + Vector2(3, -2), Console.meters(_reach * i / 4.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(GRID, (0.45 + 0.25 * closeness(at)) * tilt()))

	Console.dot(on, spot_of(Vector3.ZERO), 1.8, Color.WHITE)  # in case that a titan hides our ship
	_spots.clear()
	_taken.clear()
	for item in _seen:
		if is_instance_valid(item[0]):
			draw_stalk(on, item[1], 0.0, color_of(item[0]))
	for item in _seen:
		if is_instance_valid(item[0]):
			var contact: Contact = item[0]
			var spot := spot_of(item[1])
			_spots[contact.id] = spot
			var near := closeness(item[1])
			on.draw_set_transform(spot, 0.0, Vector2.ONE * lerpf(0.78, 1.18, near))
			draw_symbol(on, symbol_of(contact), Vector2.ZERO, Color(color_of(contact), lerpf(0.62, 1.0, near)))
	on.draw_set_transform(Vector2.ZERO)
	for item in _seen:
		if is_instance_valid(item[0]):
			_draw_notes(on, item[0], _spots[item[0].id], item[2])

	_ping_spots.clear()
	if _reach > 0.0:
		var into_map := _into_map()
		for number: int in game.ship.sensors.pings:
			var at := (into_map * game.universe.to_scene(game.ship.sensors.ping_place(number))).limit_length(1.0)
			var spot := spot_of(at)
			_ping_spots[number] = spot
			draw_stalk(on, at, 0.0, TargetMarkers.PING)
			PingAim.draw_mark(on, spot, number)
	if _aim.is_active:
		var local := _aim.point() * _reach
		on.draw_dashed_line(spot_of(Vector3.ZERO), spot_of(_aim.foot), Color(TargetMarkers.PING, 0.4), 1.0, 5.0)
		_aim.draw_on(on, self, 0.0, "%d m%s" % [roundi(local.length()), ", %+d m" % roundi(local.y) if _aim.height else ""])
	for i in int(60.0 * _static):
		var from := Vector2(randf() * size.x, randf() * size.y)
		on.draw_line(from, from + Vector2(randf_range(6.0, 70.0), 0), Color(GRID.lightened(0.5), randf_range(0.1, 0.5) * _static), 1.5)


## Who has been told about a contact, and a frame around the one that is selected.
func _draw_notes(on: Layer, contact: Contact, spot: Vector2, is_outside: bool) -> void:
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
		on.draw_arc(spot, 11.0, 0.0, TAU, 28, tint, 1.0, true)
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
		on.draw_string_outline(font, box.position + Vector2(0, 11), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 5, Color(0.0, 0.02, 0.015, 0.85))
		on.draw_string(font, box.position + Vector2(0, 11), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, tint)
	if contact.id == selected:
		var half := 14.0 + sin(Time.get_ticks_msec() * 0.006) * 1.5
		on.draw_rect(Rect2(spot - Vector2(half, half), Vector2(half, half) * 2.0), Color.WHITE, false, 1.5)
