class_name SpaceStation
extends Dock
## A space station. Where it stands, what it is called and what it looks like all come from
## the world seed. How the ship docks is in Dock, and the model comes from
## tools/build_station.py.

## Things that not every station has, and the chance that this one does.
const EXTRAS := {"Ring": 0.85, "Tower": 0.75, "Tanks": 0.6, "Solar": 0.7}
## Parts that a ship can run into, apart from those.
const ALWAYS_SOLID: Array[String] = ["Hangar", "Core"]
## Parts that do not move, so the light of the lamps in the hangar can be a part of their paint.
const UNDER_LAMPS: Array[String] = ["Hangar", "Core", "Tower", "Tanks", "Solar"]
## Paint and light for each kind of station.
const LIVERIES: Array[Array] = [
	[Color(0.94, 0.48, 0.14), Color(0.25, 0.80, 1.00)],
	[Color(0.90, 0.22, 0.20), Color(0.40, 0.95, 0.85)],
	[Color(0.22, 0.62, 0.90), Color(0.62, 0.70, 1.00)],
	[Color(0.95, 0.76, 0.20), Color(0.35, 0.95, 0.60)],
	[Color(0.60, 0.40, 0.90), Color(0.95, 0.60, 1.00)],
]
const NAMES: Array[String] = [
	"Kestrel", "Haven", "Meridian", "Lantern", "Osprey", "Harbor", "Solace", "Ironwood", "Tidewater", "Beacon Hill", "Halcyon",
	"Juniper", "Northlight", "Quarry", "Saltmarsh", "Verity", "Windmill", "Ember", "Farpoint", "Gossamer", "Larkspur", "Mirador",
	"Ironside", "Johnson", "Smith", "Brokenshire", "Brokenshower", "Green Egg", "Flathead", "Liberty", "Loss", "Heaven", "Deep Space 9",
]
## The middle of the station, and the circle around it that the camera follows.
const MIDDLE := Vector3(0, 12, -205)
const CIRCLE := 455.0
const HEIGHT := 125.0
const START_ANGLE := 0.72
const CAMERA_SPEED := 0.045

static var _paints := {}

var _turn_speed := 0.03

@onready var _ring: MeshInstance3D = $Model/Ring


func _ready() -> void:
	super()
	var dice := RandomNumberGenerator.new()
	dice.seed = contact.setup.get("look", 0)
	contact.display_name = "%s Station" % NAMES[dice.randi() % NAMES.size()]
	contact.description = "A place to dock and repair ships."
	_turn_speed = dice.randf_range(0.02, 0.05) * (1.0 if dice.randf() < 0.5 else -1.0)
	_paint(LIVERIES[dice.randi() % LIVERIES.size()])
	var solid := ALWAYS_SOLID.duplicate()
	for part: String in EXTRAS:
		var has_it: bool = dice.randf() < EXTRAS[part]
		$Model.get_node(part).visible = has_it
		if has_it:
			solid.append(part)
	if multiplayer.is_server():
		_make_solid(solid)
	for part: MeshInstance3D in $Model.get_children():
		part.visibility_range_end = 2600.0  # the fog hides it long before


func _process(delta: float) -> void:
	super(delta)
	if contact.is_in_sight():
		# Ships and shots can hit the ring, so it has to be in the same place for everyone.
		_ring.rotation.z = fposmod(_turn_speed * Game.current.shown_time(), TAU)


func is_clear_of(point: Vector3, room: float) -> bool:
	return point.distance_to(to_global(Vector3(0, 0, -200))) > 330.0 + room


func camera_at(time: float) -> Vector3:
	var angle := START_ANGLE + time * CAMERA_SPEED
	return MIDDLE + Vector3(sin(angle) * CIRCLE, HEIGHT, cos(angle) * CIRCLE)


func camera_target(_time: float) -> Vector3:
	return MIDDLE


## Gives the station its own colors. Stations with the same ones share the paint.
func _paint(livery: Array) -> void:
	if not _paints.has(livery):
		var plain := Paint.tinted($Model/Hangar.mesh.surface_get_material(0), {"accent": livery[0], "glow": livery[1]})
		_paints[livery] = _light_paints(livery[1])
		_paints[livery].merge({"": Paint.with_lamps(plain, [], WINDOWS), "lamps": Paint.with_lamps(plain, [$FrontLight, $BackLight], WINDOWS)})
	var paints: Dictionary = _paints[livery]
	for part: MeshInstance3D in $Model.get_children():
		part.material_override = paints.lamps if part.name in UNDER_LAMPS else paints.get(String(part.name), paints[""])
		part.layers = Paint.LAMPS_LAYER
	_set_up_lights()


## Host only: ships and shots cannot go through the walls.
func _make_solid(parts: Array) -> void:
	for part: String in parts:
		if part == "Ring":  # it turns, so it needs a body of its own
			var body := StaticBody3D.new()
			body.collision_layer = collision_layer
			body.collision_mask = 0
			body.add_child(_solid(part))
			_ring.add_child(body)
		else:
			add_child(_solid(part))
