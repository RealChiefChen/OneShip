extends CockpitPage
## The left-hand screen in the cockpit: everything the sensors pick up, seen from
## above with the ship in the middle and its nose up. Lines up or down from a
## contact show that it is above or below the ship.

const REACH := 1000.0
const INK := Color(0.36, 0.95, 0.55)
const HOSTILE := Color(1.0, 0.36, 0.26)
const UNKNOWN := Color(0.92, 0.95, 0.88)
const COURSE := Color(0.40, 0.95, 0.95)


func _ready() -> void:
	super()
	Layer.add_to(self, _draw_grid, true)


func _process(delta: float) -> void:
	if is_due(delta):
		queue_redraw()


func _middle() -> Vector2:
	return Vector2(size.x / 2.0, size.y * 0.54)


## Everything that stays where it is.
func _draw_grid(layer: Layer) -> void:
	var font := get_theme_default_font()
	var middle := _middle()
	var radius := size.y * 0.40
	var ink := Ink.new()
	ink.rect(Rect2(Vector2.ZERO, size), Color(0.004, 0.014, 0.012))
	for i in range(1, 3):
		ink.arc(middle, radius * i / 2.0, 0.0, TAU, 72, Color(INK, 0.55 if i == 2 else 0.32), 2.0)
	for i in 12:
		var out := Vector2.from_angle(i * PI / 6.0 - PI / 2.0)
		ink.line(middle + out * radius * (0.92 if i % 3 else 0.86), middle + out * radius, Color(INK, 0.6), 2.0)
	# What the windshield shows.
	var half := deg_to_rad(52.0)
	for side: float in [-1.0, 1.0]:
		ink.line(middle, middle + Vector2.from_angle(-PI / 2.0 + side * half) * radius, Color(INK, 0.22), 2.0)
	ink.path(PackedVector2Array([middle + Vector2(0, -15), middle + Vector2(10, 11), middle + Vector2(0, 5), middle + Vector2(-10, 11), middle + Vector2(0, -15)]), INK, 2.5)
	ink.put_on(layer)
	layer.draw_string(font, Vector2(12, 30), "RADAR", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, INK)
	layer.draw_string(font, Vector2(0, 30), "1 KM", HORIZONTAL_ALIGNMENT_RIGHT, size.x - 12, 24, INK)


func _draw() -> void:
	var game := Game.current
	if game == null:
		return
	var ship := game.ship
	var font := get_theme_default_font()
	var middle := _middle()
	var radius := size.y * 0.40
	if not ship.sensors.has_power():
		draw_string(font, Vector2(0, middle.y + 60), "NO SENSORS", HORIZONTAL_ALIGNMENT_CENTER, size.x, 28, HOSTILE)
		return

	var into_ship := ship.global_transform.affine_inverse()
	var hostiles := 0
	for contact in game.contacts():
		var on_course := ship.sensors.nav_targets.has(contact.id)
		if contact.kind == Contact.Kind.FRIENDLY or not (on_course or ship.sensors.can_detect(contact)):
			continue
		var known := ship.sensors.is_identified(contact)
		if contact.is_beacon() and not known:
			continue  # only a signal so far
		if contact.is_huge():
			SensorScope.draw_shape(self, contact, into_ship, REACH, Transform2D(Vector2(radius, 0), Vector2(0, radius), middle), COURSE if contact.kind == Contact.Kind.TITAN and known else SensorScope.color_of(contact))
		var local := into_ship * ship.sensors.whereabouts(contact) / REACH
		var flat := Vector2(local.x, local.z)
		if on_course:
			draw_dashed_line(middle, middle + flat.limit_length(1.0) * radius, Color(COURSE, 0.8), 2.0, 8.0)
		elif flat.length() > 1.0:
			continue
		var spot := middle + flat.limit_length(1.0) * radius
		var tint := UNKNOWN
		if known:
			tint = HOSTILE if contact.kind == Contact.Kind.HOSTILE else COURSE if contact.is_beacon() else SensorScope.color_of(contact)
		draw_line(spot, spot - Vector2(0, clampf(local.y, -0.3, 0.3) * radius), Color(tint, 0.7), 2.0, true)
		if known and contact.kind == Contact.Kind.HOSTILE:
			hostiles += 1
			Console.triangle(self, spot + Vector2(0, -9), spot + Vector2(8, 6), spot + Vector2(-8, 6), tint)
		else:
			draw_rect(Rect2(spot - Vector2(5, 5), Vector2(10, 10)), tint, false, 2.5)
	for number: int in ship.sensors.pings:
		var local := into_ship * game.universe.to_scene(ship.sensors.ping_place(number)) / REACH
		var flat := Vector2(local.x, local.z)
		var spot := middle + flat.limit_length(1.0) * radius
		draw_dashed_line(middle, spot, Color(TargetMarkers.PING, 0.6), 2.0, 8.0)
		if flat.length() <= 1.0:
			draw_line(spot, spot - Vector2(0, clampf(local.y, -0.3, 0.3) * radius), Color(TargetMarkers.PING, 0.7), 2.0, true)
		draw_arc(spot, 8.0, 0.0, TAU, 24, TargetMarkers.PING, 2.5, true)
		Console.dot(self, spot, 2.5, TargetMarkers.PING)
	if hostiles > 0:
		draw_string(font, Vector2(12, size.y - 12), "%d HOSTILE" % hostiles, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, HOSTILE)
	draw_string(font, Vector2(0, size.y - 12), "%03d°" % posmod(roundi(rad_to_deg(-ship.global_rotation.y)), 360), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 12, 24, INK)
