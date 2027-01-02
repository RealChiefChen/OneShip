class_name RadarMap
extends SpaceMap
## The ball on the Pilot's radar: everything the sensors pick up in its range, as it is around
## the ship. The ship is in the middle and does not turn, and one looks at it from behind and above.
## Stalks show how far above or below the disc around the ship something is.
##
## The mouse steers the ship, so nobody can turn this one. RadarPage says when to draw it.

const REACH := maxf(Config.RADAR_RANGE, 1.0)
const INK := Color(0.36, 0.95, 0.55)
const HOSTILE := Color(1.0, 0.36, 0.26)
const UNKNOWN := Color(0.92, 0.95, 0.88)
const COURSE := Color(0.40, 0.95, 0.95)
## How far to each side the windshield shows what is ahead, in degrees.
const WINDSHIELD := 52.0

var hostiles := 0

## What is on it: [where, color, whether it is hostile, whether it is farther away than it seems].
var _seen: Array[Array] = []
var _giants: MapGiants


func _init() -> void:
	from_above = 0.60
	can_turn = false
	on_demand = true


func set_up() -> void:
	var lines := new_lines()
	for i in range(1, 3):
		lines.arc(Vector3.ZERO, Vector3.RIGHT * i / 2.0, Vector3.BACK * i / 2.0, Color(INK, 0.80 if i == 2 else 0.45), 2.4, 0.0, TAU, 60)
	for i in 12:
		var out := Vector3.FORWARD.rotated(Vector3.UP, i * PI / 6.0)
		lines.line(out * (0.93 if i % 3 else 0.86), out, Color(INK, 0.8), 2.4)
	for side: float in [-1.0, 1.0]:
		lines.line(Vector3.ZERO, Vector3.FORWARD.rotated(Vector3.UP, side * deg_to_rad(WINDSHIELD)), Color(INK, 0.32), 2.0)
	# How high up and how far down it goes.
	lines.arc(Vector3.ZERO, Vector3.FORWARD, Vector3.UP, Color(INK, 0.40), 2.0, -PI / 2.0, PI / 2.0, 40)
	lines.arc(Vector3.ZERO, Vector3.RIGHT, Vector3.UP, Color(INK, 0.24), 2.0, 0.0, TAU, 60)
	lines.finish()
	stage.add_child(new_ball(INK, Vector2(0.26, 0.015)))
	_giants = MapGiants.new()
	stage.add_child(_giants)
	stage.add_child(new_ship(0.24))


func update(_delta: float) -> void:
	var game := Game.current
	var sensors := game.ship.sensors
	var into_map := Transform3D(Basis.from_scale(Vector3.ONE / REACH), Vector3.ZERO) * game.ship.global_transform.affine_inverse()
	var huge: Array[Contact] = []
	_seen.clear()
	hostiles = 0
	if sensors.has_power():
		for contact in game.contacts():
			var on_course := sensors.nav_targets.has(contact.id)
			if contact.kind == Contact.Kind.FRIENDLY or not (on_course or sensors.can_detect(contact)):
				continue
			var known := sensors.is_identified(contact)
			if contact.is_beacon() and not known:
				continue  # only a signal so far
			if contact.is_huge():
				huge.append(contact)
			var at := into_map * sensors.whereabouts(contact)
			if at.length() > 1.0 and not on_course:
				continue
			var is_hostile := known and contact.kind == Contact.Kind.HOSTILE
			hostiles += int(is_hostile)
			var tint := UNKNOWN
			if known:
				tint = HOSTILE if is_hostile else COURSE if contact.is_beacon() else SensorScope.color_of(contact)
			_seen.append([at.limit_length(1.0), tint, is_hostile, on_course, at.length() > 1.0])
		for number: int in sensors.pings:
			var at := into_map * game.universe.to_scene(sensors.ping_place(number))
			_seen.append([at.limit_length(1.0), TargetMarkers.PING, false, true, at.length() > 1.0])
	_giants.show_all(huge, into_map)
	_seen.sort_custom(func(a: Array, b: Array) -> bool: return closeness(a[0]) < closeness(b[0]))


func glow() -> Color:
	return INK


func _draw_marks(on: Layer) -> void:
	Console.dot(on, spot_of(Vector3.ZERO), 2.5, Color.WHITE)  # in case that a titan hides our ship
	for item in _seen:
		var at: Vector3 = item[0]
		var tint: Color = item[1]
		var foot := spot_of(Vector3(at.x, 0, at.z))
		var spot := spot_of(at)
		if item[3]:  # the way to where the ship is going
			on.draw_dashed_line(spot_of(Vector3.ZERO), spot, Color(tint, 0.8), 2.0, 8.0)
		draw_stalk(on, at, 0.0, tint, 0.045)
		on.draw_line(foot, spot, Color(tint, 0.75), 2.2, true)
	for item in _seen:
		var spot := spot_of(item[0])
		var tint: Color = item[1]
		on.draw_set_transform(spot, 0.0, Vector2.ONE * lerpf(0.75, 1.3, closeness(item[0])))
		if tint == TargetMarkers.PING:
			on.draw_arc(Vector2.ZERO, 8.0, 0.0, TAU, 24, tint, 2.5, true)
			Console.dot(on, Vector2.ZERO, 2.5, tint)
		elif item[2]:
			Console.triangle(on, Vector2(0, -9), Vector2(8, 6), Vector2(-8, 6), tint)
		elif item[4]:  # it is out there somewhere
			on.draw_arc(Vector2.ZERO, 7.0, 0.0, TAU, 24, tint, 2.5, true)
		else:
			on.draw_rect(Rect2(-5, -5, 10, 10), tint, false, 2.5)
	on.draw_set_transform(Vector2.ZERO)
