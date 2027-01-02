class_name OutlineView
extends MeshInstance3D
## Turns the picture of the camera it is in into a drawing. Everything out there
## is only an outline until Comms has scanned it. Then it is filled in, with a
## color that shows whose side it is on. Names are drawn by TargetMarkers.
##
## The Gunner never sees as far as the Pilot. Every line and color in here fades sooner, by
## the same share in clear space and in an ion storm. Universe.show_visibility() takes care of that.
##
## Things on the 3D layer "Hidden from the turret window" are left out: our own
## ship, dust and flames. The camera's cull mask takes care of that. The ship is
## then added again as a plain white shape, see ship_shape.gd.

const FILL := "res://assets/shaders/scanned_fill.gdshader"
const HOSTILE := Color(1.0, 0.30, 0.22)
const HARMLESS := Color(0.30, 0.92, 0.55)
const HIDDEN_LAYER := 2
## How far the Gunner can see, as a share of how far the Pilot can. See config.gd.
const REACH := Config.GUNNER_SIGHT

## The camera whose picture is a drawing, while the local player is looking at one.
## Shots and explosions then look the part.
static var camera: Camera3D

var _materials := {}  # color -> ShaderMaterial
var _filled := {}     # contact id -> color


static func color_of(contact: Contact) -> Color:
	return HOSTILE if contact.kind == Contact.Kind.HOSTILE else HARMLESS


func _enter_tree() -> void:
	camera = get_parent()
	Game.current.universe.show_visibility()


func _ready() -> void:
	for tint: Color in [HOSTILE, HARMLESS]:
		var material := ShaderMaterial.new()
		material.shader = load(FILL)
		material.set_shader_parameter(&"tint", tint)
		_materials[tint] = material


func _process(_delta: float) -> void:
	var game := Game.current
	for contact in game.contacts():
		var tint := color_of(contact)
		if _filled.get(contact.id) != tint and game.ship.sensors.is_identified(contact):
			_filled[contact.id] = tint
			_fill(contact, _materials[tint])


## The drawing is only for the Gunner, so nothing is left behind.
func _exit_tree() -> void:
	camera = null
	if Game.current:
		Game.current.universe.show_visibility()
		for contact in Game.current.contacts():
			_fill(contact, null)
	_filled.clear()


func _fill(contact: Contact, material: ShaderMaterial) -> void:
	if contact.body is Kraken:  # only its own shader knows its shape
		(contact.body as Kraken).fill(material.get_shader_parameter(&"tint") if material else null)
		return
	for part: MeshInstance3D in contact.body.find_children("*", "MeshInstance3D", true, false):
		if part.layers & HIDDEN_LAYER == 0:
			part.material_overlay = material
