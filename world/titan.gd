class_name Titan
extends Dock
## A titan: a warship that is three kilometers long. It flies slowly through space, always
## straight on, and minds its own business. Only when it has been shot at, its guns shoot back at
## whoever did that. Ships can dock at its stern in the same way as at a space station, see Dock.
##
## The host decides when one turns up, see Encounters. From then on everybody can work out
## where it is from the clock of the mission, see Contact.drift_to(). It is so large that
## nobody ever sees all of it in the fog. The model comes from tools/build_titan.py.

## From the nozzles to the tip of the bow, in meters.
const LENGTH := 3000.0
const HULL_SHADER := preload("res://assets/shaders/titan_hull.gdshader")
const FLAME_SHADER := preload("res://assets/shaders/exhaust.gdshader")
const NAMES: Array[String] = [
	"Atlas", "Coeus", "Crius", "Cronus", "Hyperion", "Iapetus", "Mnemosyne", "Oceanus", "Phoebe", "Prometheus", "Rhea", "Tethys", "Theia", "Themis",
]
## Paint for each kind of titan, and the light of its hangar.
const LIVERIES: Array[Array] = [
	[Color(0.75, 0.16, 0.12), Color(0.25, 0.80, 1.00)],
	[Color(0.82, 0.55, 0.12), Color(0.35, 0.95, 0.75)],
	[Color(0.14, 0.42, 0.72), Color(0.55, 0.75, 1.00)],
	[Color(0.80, 0.82, 0.84), Color(0.40, 0.95, 0.95)],
]
## Parts of the model that a ship can run into.
const SOLID: Array[String] = ["Hull0", "Hull1", "Hull2", "Hull3", "Hull4", "Hull5", "Hull6", "Hull7", "Tower", "Engines", "Hangar"]
## Boxes around all of it, to find out quickly what is close: the hull from the stern to the
## bow, the bridge, and the hangar with the keel in front of it.
const BOXES: Array[AABB] = [
	AABB(Vector3(-238, 40, -2000), Vector3(476, 305, 2030)),
	AABB(Vector3(-216, 60, -2445), Vector3(432, 260, 445)),
	AABB(Vector3(-206, 62, -2890), Vector3(412, 252, 445)),
	AABB(Vector3(-106, 138, -2970), Vector3(212, 112, 80)),
	AABB(Vector3(-132, 340, -865), Vector3(264, 270, 535)),
	AABB(Vector3(-82, -54, -700), Vector3(164, 96, 712)),
]
## The hull from above, for the screens of the sensors. The other half is the same.
const HALF_OUTLINE: Array[Vector3] = [
	Vector3(205, 195, 30), Vector3(236, 195, -900), Vector3(216, 195, -1980), Vector3(204, 195, -2445), Vector3(184, 195, -2740), Vector3(46, 195, -2970),
]
## Flames, compared to the width of the nozzle that they come out of.
const FLAME_LENGTH := 5.0
## The camera flies around the whole ship while the crew is inside: where the middle of its way
## is, and how far it is to the sides, above and along the ship.
const MIDDLE := Vector3(0, 195, -1470)
const WAY_AROUND := Vector3(780, 150, 2050)
const START_ANGLE := 0.38
const CAMERA_SPEED := 0.04
## Seconds between two looks at what is in the way, and how many seconds ahead it looks.
const LOOK_EVERY := 0.5
const LOOK_AHEAD := 60.0
## It does not mind a stray shot. This is how much damage it takes before its guns wake up, and how
## many seconds after the last hit it has forgotten all about it.
const PATIENCE := 40.0
const FORGETS_AFTER := 40.0

static var _paints := {}
static var _flames := {}

var _look_timer := 0.0
## Host only, first for the crew of our ship and then for everybody else: how much damage they have
## done to it lately, and how many seconds ago that was.
var _hurt := PackedFloat32Array([0.0, 0.0])
var _since := PackedFloat32Array([0.0, 0.0])


func _ready() -> void:
	super()
	var look: int = contact.setup.get("look", 0)
	contact.display_name = "Titan %s" % NAMES[posmod(look, NAMES.size())]
	contact.description = "A warship. It never shoots first. Dock at its stern."
	_paint(LIVERIES[posmod(look / NAMES.size(), LIVERIES.size())])
	_light_engines()
	set_physics_process(multiplayer.is_server())
	if multiplayer.is_server():
		for part in SOLID:
			add_child(_solid(part))
	_show_temper(contact.setup.get("shoots_at_ship", false), contact.setup.get("shoots_at_others", false))


## Host only: works out what is solid about a titan before there is one, because that takes a
## moment. See Game._prepare().
static func make_shapes(scene: PackedScene) -> void:
	var sample: Titan = scene.instantiate()
	for part in SOLID:
		sample._solid(part).free()
	sample.free()


# ------------------------------------------------------------------ temper

## Whether its guns are after our ship.
func is_angry() -> bool:
	return contact.kind == Contact.Kind.HOSTILE


## Host only. Nothing can really hurt it, but it does not like to be shot at.
func take_damage(amount: float, by_crew := true) -> void:
	var who := 0 if by_crew else 1
	_hurt[who] += amount
	_since[who] = 0.0
	_think_again()


func _think_again() -> void:
	var at_ship := _hurt[0] >= PATIENCE
	var at_others := _hurt[1] >= PATIENCE
	if at_ship != contact.setup.get("shoots_at_ship", false) or at_others != contact.setup.get("shoots_at_others", false):
		Game.current.broadcast(self, &"_show_temper", [at_ship, at_others])


@rpc("authority", "reliable")
func _show_temper(at_ship: bool, at_others: bool) -> void:
	contact.setup.shoots_at_ship = at_ship  # for players who join later
	contact.setup.shoots_at_others = at_others
	if at_ship != is_angry():
		contact.kind = Contact.Kind.HOSTILE if at_ship else Contact.Kind.TITAN
		Game.current.update_lists()


## Host only: asteroids in its way do not stay there for long. For anything else it stops. That
## hardly ever happens, because Encounters looks for a way that is free for a long time.
func _physics_process(delta: float) -> void:
	for who in 2:
		if _hurt[who] > 0.0:
			_since[who] += delta
			if _since[who] > FORGETS_AFTER:
				_hurt[who] = 0.0
				_think_again()
	_look_timer -= delta
	if _look_timer > 0.0 or is_queued_for_deletion():
		return
	_look_timer = LOOK_EVERY
	if contact.is_in_sight():
		Game.current.universe.crush(touches)
	var course: Vector3 = contact.setup.course
	for other in Game.current.contacts():
		if (other.kind == Contact.Kind.GATE or other.kind == Contact.Kind.STATION) and course != Vector3.ZERO and touches(other.position - course * LOOK_AHEAD, 700.0):
			var time := Game.current.now()
			var place := contact.place_at(time)
			Game.current.broadcast(self, &"_set_course", [place.cell, place.inside, Vector3.ZERO, time])
			return


## Everyone: from now on it flies like this. See Contact.setup.
@rpc("authority", "reliable")
func _set_course(cell: Vector3i, inside: Vector3, course: Vector3, since: float) -> void:
	contact.setup.merge({"cell": cell, "inside": inside, "course": course, "since": since}, true)


## Whether something round touches the hull. Roughly, but never the other way around.
func touches(middle: Vector3, radius: float) -> bool:
	var at := to_local(middle)
	for box in BOXES:
		if box.grow(radius).has_point(at):
			return true
	return false


func is_clear_of(point: Vector3, room: float) -> bool:
	return not touches(point, room)


## The part of the hull that is on a round screen around the ship, seen from above. The screen
## has a radius of one and shows what is within `range_shown` meters. Empty if there is nothing.
func on_screen(into_ship: Transform3D, range_shown: float) -> PackedVector2Array:
	var corners := PackedVector2Array()
	for i in HALF_OUTLINE.size() * 2:
		var half := i < HALF_OUTLINE.size()
		var corner := HALF_OUTLINE[i if half else HALF_OUTLINE.size() * 2 - 1 - i] * (Vector3.ONE if half else Vector3(-1, 1, 1))
		var at := into_ship * to_global(corner) / range_shown
		corners.append(Vector2(at.x, at.z))
	var parts := Geometry2D.intersect_polygons(corners, SensorScope.round_screen())
	return parts[0] if not parts.is_empty() else PackedVector2Array()


# ------------------------------------------------------------------ the camera

## The camera flies along the starboard side to the bow, and back on the other side.
func camera_at(time: float) -> Vector3:
	var angle := START_ANGLE + time * CAMERA_SPEED
	return MIDDLE + Vector3(sin(angle) * WAY_AROUND.x, WAY_AROUND.y + 90.0 * sin(angle * 0.7), cos(angle) * WAY_AROUND.z)


## It looks at the part of the ship that it gets to next.
func camera_target(time: float) -> Vector3:
	return Vector3(0, MIDDLE.y, clampf(camera_at(time + 7.0).z, -2650.0, -330.0))


# ----------------------------------------------------------------------- looks

## Gives the titan its own colors. Titans with the same ones share the paint.
func _paint(livery: Array) -> void:
	var guns: TitanGuns = $Guns
	if not _paints.has(livery):
		var plain := Paint.tinted($Model/Hangar.mesh.surface_get_material(0), {"accent": livery[0], "glow": livery[1]})
		var names: Array = plain.get_meta(&"names")
		var hull: ShaderMaterial = plain.duplicate()
		hull.shader = HULL_SHADER
		hull.set_shader_parameter(&"plated", 1 << names.find("hull") | 1 << names.find("hull2"))
		hull.set_shader_parameter(&"blinking", 1 << names.find("beacon"))
		var machines: ShaderMaterial = hull.duplicate()
		machines.set_shader_parameter(&"with_windows", false)
		_paints[livery] = _light_paints(livery[1])
		_paints[livery].merge({"": hull, "Engines": machines, "Hangar": Paint.with_lamps(plain, [$FrontLight, $BackLight])})
		for k in 3:
			_paints[livery].merge({"DoorPort%d" % k: plain, "DoorStarboard%d" % k: plain})
	var paints: Dictionary = _paints[livery]
	guns.set_up($Model, paints.Engines)
	for part in $Model.get_children():
		if part is MeshInstance3D:
			part.material_override = paints.get(String(part.name), paints[""])
	$Model/Hangar.layers = Paint.LAMPS_LAYER
	_set_up_lights()


## A flame comes out of every nozzle.
func _light_engines() -> void:
	for nozzle: Node3D in $Model.find_children("Nozzle*", "Node3D"):
		var width := nozzle.scale.x
		if not _flames.has(width):
			var cone := CylinderMesh.new()
			cone.top_radius = width * 0.04
			cone.bottom_radius = width * 0.86
			cone.height = width * FLAME_LENGTH
			cone.radial_segments = 20
			cone.rings = 8
			cone.cap_top = false
			cone.cap_bottom = false
			var paint := ShaderMaterial.new()
			paint.shader = FLAME_SHADER
			paint.set_shader_parameter(&"power", 0.85)
			paint.set_shader_parameter(&"color", Color(0.30, 0.62, 1.0))
			paint.set_shader_parameter(&"height", cone.height)
			paint.set_shader_parameter(&"flicker", 0.012)
			cone.material = paint
			_flames[width] = cone
		var flame := MeshInstance3D.new()
		flame.mesh = _flames[width]
		flame.layers = OutlineView.HIDDEN_LAYER
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.position = nozzle.position + Vector3(0, 0, width * FLAME_LENGTH / 2.0)
		flame.rotation.x = PI / 2.0  # its tip points along +Z
		add_child(flame)
