class_name JumpGate
extends Node3D
## A shortcut through space. A ship that flies into the ring comes out of another
## gate far away, which leads back to this one. Mission takes care of that.

## How close to the middle of the ring counts as inside.
const RADIUS := 62.0

## Where a ship comes out, this far in front of the ring.
const EXIT := 160.0

## The same for every gate, so it is only made once.
static var _paint: ShaderMaterial

var _power := 0.25

@onready var contact: Contact = $Contact
@onready var _vortex: MeshInstance3D = $Vortex
@onready var _model: Node3D = $Model


func _ready() -> void:
	var universe := Game.current.universe
	var other := universe.gate_beyond(contact.setup.region)
	var kilometers := universe.place_of(global_position).to(other.place).length() / Place.KILOMETER
	contact.display_name = "Jumpgate %s" % contact.setup.name
	contact.description = "Legally distinct stargate. Fly through the ring to teleport %s, %d km away." % [other.extra.name, roundi(kilometers)]
	for part: MeshInstance3D in $Model.find_children("*", "MeshInstance3D"):
		if not _paint:
			_paint = Paint.with_lamps(part.mesh.surface_get_material(0), [$Light])
		part.material_override = _paint
		part.layers = Paint.LAMPS_LAYER
	_vortex.material_override = _vortex.get_active_material(0).duplicate()  # it can be brighter than others


func _process(delta: float) -> void:
	if not contact.is_in_sight():
		return
	_model.rotate_z(delta * 0.05)
	var mission := Game.current.mission
	var charge := mission.charge if mission.gate_id == contact.id else 0.0
	if _power != 0.25 + 0.75 * charge:
		_power = 0.25 + 0.75 * charge
		(_vortex.material_override as ShaderMaterial).set_shader_parameter(&"power", _power)


## Whether the ship has been inside the ring since the last physics step, however
## fast it is.
func is_entered_by(ship: PlayerShip, delta: float) -> bool:
	var before := ship.global_position - ship.velocity * delta
	return Geometry3D.get_closest_point_to_segment(global_position, before, ship.global_position).distance_to(global_position) < RADIUS
