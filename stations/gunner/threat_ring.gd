class_name ThreatRing
extends Control
## The tracker: which way the scanned ships are, as far as the edge of the fog. Red ones are
## hostile. Our ship is in the middle with its nose up. The wedge shows what the turret
## window can see, so swing it onto a dot to find that ship. A line up or down
## from a dot shows that it is above or below us.

const REACH := maxf(Config.TRACKER_RANGE, 1.0)
const GRID := Color(1.0, 0.55, 0.47)

## The window's field of view in degrees. Set by the station.
@export var camera: Camera3D


func _ready() -> void:
	Layer.add_to(self, _draw_grid, true)


func _process(_delta: float) -> void:
	queue_redraw()


## Everything that stays where it is.
func _draw_grid(layer: Layer) -> void:
	var middle := size / 2.0
	var radius := minf(size.x, size.y) / 2.0 - 13.0
	var font := get_theme_default_font()
	var ink := Ink.new()
	for i in range(1, 5):
		ink.arc(middle, radius * i / 4.0, 0.0, TAU, 64, Color(GRID, 0.45 if i == 4 else 0.16))
	for i in 12:
		var out := Vector2.from_angle(i * PI / 6.0)
		ink.line(middle + out * radius * (0.94 if i % 3 else 0.12), middle + out * radius, Color(GRID, 0.30 if i % 3 else 0.16))
	ink.shape(PackedVector2Array([middle + Vector2(0, -9), middle + Vector2(6, 7), middle + Vector2(-6, 7)]), Color(0.92, 0.97, 1.0))
	ink.put_on(layer)
	layer.draw_string(font, middle + Vector2(5, 13 - radius), "Ahead", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(GRID, 0.8))
	layer.draw_string(font, Vector2(4, size.y - 5), "Edge: %s km" % String.num(REACH / 1000.0, 1).trim_suffix(".0"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Console.FAINT)
	layer.draw_string(font, Vector2(0, size.y - 5), "Scanned only", HORIZONTAL_ALIGNMENT_RIGHT, size.x - 4, 12, Console.FAINT)


func _draw() -> void:
	var game := Game.current
	if game == null or camera == null:
		return
	var ship := game.ship
	var middle := size / 2.0
	var radius := minf(size.x, size.y) / 2.0 - 13.0

	var into_ship := ship.global_transform.affine_inverse()
	var facing := atan2(ship.weapons.aim.z, ship.weapons.aim.x)
	var half := deg_to_rad(maxf(camera.fov, 10.0)) / 2.0
	var wedge := PackedVector2Array([middle])
	for i in 9:
		wedge.append(middle + Vector2.from_angle(facing - half + half * 2.0 * i / 8.0) * radius)
	draw_colored_polygon(wedge, Color(0.95, 0.98, 1.0, 0.13))
	draw_line(middle, middle + Vector2.from_angle(facing) * radius, Color(0.95, 0.98, 1.0, 0.65), 1.0, true)

	for contact in game.targets():
		if not ship.sensors.on_tracker(contact):
			continue
		var local := into_ship * contact.position / REACH
		var flat := Vector2(local.x, local.z)
		var tint := TargetMarkers.HOSTILE if contact.kind == Contact.Kind.HOSTILE else TargetMarkers.NEUTRAL
		var beyond := flat.length() > 1.0
		var foot := middle + flat.limit_length(1.0) * radius
		var tip := foot - Vector2(0, clampf(local.y, -0.35, 0.35) * radius)
		draw_line(foot, tip, Color(tint, 0.7), 1.0, true)
		Console.dot(self, foot, 2.5 if beyond else 4.0, Color(tint, 0.5 if beyond else 1.0))
		if ship.sensors.fire_targets.has(contact.id):
			draw_arc(foot, 9.0, 0.0, TAU, 24, tint, 1.5, true)
