class_name Dock
extends StaticBody3D
## Something that the ship can dock at: a space station or a titan. It has one or more docking bays, and
## everything about those is in Bay.

const BAY := preload("res://world/bay.tscn")
## How thick the thinnest rows of windows on a hangar and a station are, in meters.
const WINDOWS := 3.0
## Another bay has to be this much closer, in meters, before it is the closest one. Otherwise the mark of
## the Pilot could jump back and forth all the time.
const CLOSER := 60.0

## Collision shapes are the same for everything with the same model, so they are only made once.
static var _shapes := {}

var bays: Array[Bay] = []

var _closest: Bay

@onready var contact: Contact = $Contact


## The model has a node for each of the bays: Bay0, Bay1 and so on. If there is none, there is just one bay,
## right at the origin.
func _ready() -> void:
	var places: Array[Transform3D] = []
	for spot: Node3D in $Model.find_children("Bay*", "Node3D"):
		places.append(spot.transform)
	if places.is_empty():
		places.append(Transform3D.IDENTITY)
	for place in places:
		var bay: Bay = BAY.instantiate()
		bay.dock = self
		bay.number = bays.size()
		bay.transform = place
		bay.build($Model)
		add_child(bay)
		bays.append(bay)
	for part in Bay.PARTS:
		$Model.get_node(part).free()  # these were only samples
	_closest = bays[0]


## What tells it apart from all others. It is the same whenever the ship comes back.
func key() -> String:
	return contact.setup.get("site", "titan %d" % contact.setup.get("look", 0))


## The docking bay that our ship has just flown into, or null.
func bay_entered_by(ship: PlayerShip, delta: float) -> Bay:
	for bay in bays:
		if bay.is_entered_by(ship, delta):
			return bay
	return null


## The one that our ship does not have to fly as far to.
func closest_bay() -> Bay:
	var ship := Game.current.ship.global_position
	var least := _closest.global_position.distance_to(ship) - CLOSER
	for bay in bays:
		var away := bay.global_position.distance_to(ship)
		if away < least:
			least = away
			_closest = bay
	return _closest


# ----------------------------------------------- for each kind of dock to fill in

## Whether a point in space is at least this many meters away from it. Roughly.
func is_clear_of(_point: Vector3, _room: float) -> bool:
	return true


## Where the camera is while the ship is docked in this bay, so long after it has come to rest, and
## what it looks at. Both are measured from the dock.
func camera_at(_bay: Bay, _time: float) -> Vector3:
	return Vector3.ZERO


func camera_target(_bay: Bay, _time: float) -> Vector3:
	return Vector3.FORWARD


# ----------------------------------------------------------------------- looks

## Gives everything its color. `paints` has a material for the names of parts, and one without a name for
## all others.
func _dress(paints: Dictionary) -> void:
	for bay in bays:
		bay.paint(paints)
	for part in $Model.get_children():
		if part is MeshInstance3D:
			part.material_override = paints.get(String(part.name), paints[""])
			part.layers = Paint.LAMPS_LAYER


## The barrier and the lights that lead to it, all in one color.
static func _light_paints(color: Color) -> Dictionary:
	var barrier := ShaderMaterial.new()
	barrier.shader = preload("res://assets/shaders/barrier.gdshader")
	barrier.set_shader_parameter(&"color", color)
	var buoys := ShaderMaterial.new()
	buoys.shader = preload("res://assets/shaders/buoys.gdshader")
	buoys.set_shader_parameter(&"color", color)
	return {"Barrier": barrier, "Buoys": buoys}


# ----------------------------------------------------------------------- walls

## Host only: ships and shots cannot go through the walls of the hangars, or of these parts of the model.
func _make_solid(parts: Array) -> void:
	for bay in bays:
		var walls := _solid(bay.get_node("Hangar").mesh)
		walls.transform = bay.transform
		add_child(walls)
	for part: String in parts:
		add_child(_solid($Model.get_node(part).mesh))


static func _solid(mesh: Mesh) -> CollisionShape3D:
	if not _shapes.has(mesh):
		_shapes[mesh] = mesh.create_trimesh_shape()
	var shape := CollisionShape3D.new()
	shape.shape = _shapes[mesh]
	return shape
