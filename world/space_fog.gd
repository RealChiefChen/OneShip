class_name SpaceFog
extends MeshInstance3D
## The fog around the ship, drawn over the finished 3D picture of a camera. What it looks
## like is up to space_fog.gdshader.
##
## Distant things are blurry in it. To find out what is there, the graphics card has to
## look at many points around each pixel, and that used to take longer than anything else
## in the picture. But most of the time there is hardly anything in the fog. This tells
## the shader where there is something, so that it can leave out all the rest.
##
## Asteroids and everything with a Contact are found by themselves. If you put something
## else into space that is solid and can be far away, add it in _find_things(). Otherwise
## the fog hides it. The kraken has a shape that only its shader knows, so it tells itself
## where it is.

## The most things at a time. Has to be the same number as in space_fog.gdshaderinc.
const MOST := 256
## Seconds until the next look around, and how far something can fly until then, in meters.
const PAUSE := 0.1
const FLIGHT := 25.0

var _pause := 0.0
## What was there the last time, and where the middle of the scene was.
var _contacts: Array[Contact] = []
var _origin: Place


func _process(delta: float) -> void:
	var contacts := Game.current.contacts()
	var origin := Game.current.universe.origin
	_pause -= delta
	if _pause > 0.0 and origin == _origin and is_same(contacts, _contacts):
		return
	_pause = PAUSE
	_contacts = contacts
	_origin = origin
	var things := _find_things()
	var fog: ShaderMaterial = material_override
	# With too many of them it looks everywhere.
	fog.set_shader_parameter(&"thing_count", things.size() if things.size() <= MOST else -1)
	things.resize(MOST)
	fog.set_shader_parameter(&"things", things)


## A ball around every solid thing that is close enough: its middle and its radius.
func _find_things() -> PackedVector4Array:
	var things := Game.current.universe.rock_balls()
	for item in _contacts:
		if item.position.distance_to(global_position) > Universe.SIGHT + item.reach:
			continue
		if item.body is Kraken:
			things.append_array((item.body as Kraken).balls())
			continue
		for part: MeshInstance3D in item.body.find_children("*", "MeshInstance3D", true, false):
			if part.visible:
				var box := part.get_aabb()
				var middle := part.global_transform * box.get_center()
				var radius := (box.size * part.global_basis.get_scale()).length() * 0.5
				things.append(Vector4(middle.x, middle.y, middle.z, radius + (FLIGHT if item.moves else 0.0)))
	return things
