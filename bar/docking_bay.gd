class_name DockingBay
extends Node3D
## What is behind the window of the space bar: the bay with our own ship in it.
##
## It is the same bay that the ship came in through. Its walls, its platform and its doors are copies of
## those of the station or titan, in the same colors, and the doors are shut. The crane, the bridge and
## everything else around the ship comes with the room, see bay() in tools/build_bar.py.

## The trolley of the crane goes back and forth this far to each side, in meters, and takes so many seconds.
const TROLLEY_WAY := 15.0
const TROLLEY_TIME := 46.0
## Lamps that only shine on the ship and on the doors: where they are as seen from the ship, their color,
## how bright they are and how far they reach.
const LAMPS: Array[Array] = [
	[Vector3(-13, 12, 19), Color(1.0, 0.94, 0.84), 9.0, 60.0],
	[Vector3(17, 8, 15), Color(0.80, 0.90, 1.0), 6.0, 55.0],
	[Vector3(-20, 14, -70), Color(1.0, 0.88, 0.72), 10.0, 95.0],
	[Vector3(26, 2, -72), Color(1.0, 0.88, 0.72), 8.0, 95.0],
]
## The platform glows a lot. From here, a part of that is enough.
const GLOW := 0.30
## Where the name of the place is on the beam of the crane, so that no post of the window is in front of it
## for whoever stands in the middle.
const SIGN_AT := Vector3(4.0, 0.1, 1.80)
## The small robots that weld fly for so many seconds to the next place, and then they work there.
const FLIES := 5.0
const WELDS := 6.5
## Where the flame of their torch is.
const TORCH := Vector3(0.0, -0.45, -1.45)
## The places on the hull, and which way a robot looks there. Everyone has PLACES_EACH of them.
const PLACES_EACH := 4
const PLACES: Array[Array] = [
	[Vector3(0.8, 1.44, -11.0), Vector3(0.62, -0.66, -0.42)],
	[Vector3(-4.04, 0.8, 0.5), Vector3(0.55, -0.75, 0.35)],
	[Vector3(-7.2, 0.4, 1.6), Vector3(0.35, -0.25, 0.9)],
	[Vector3(0.0, 3.1, -4.0), Vector3(-0.62, -0.66, 0.42)],

	[Vector3(-3.08, 0.4, -9.0), Vector3(0.8, -0.3, 0.5)],
	[Vector3(-7.0, 1.68, 5.5), Vector3(0.62, -0.66, -0.42)],
	[Vector3(-1.5, 2.2, 7.0), Vector3(-0.62, -0.66, 0.42)],
	[Vector3(-2.2, 1.28, -8.0), Vector3(0.5, -0.8, -0.3)],

	[Vector3(-7.5, 1.28, 8.6), Vector3(0.6, -0.55, -0.55)],
	[Vector3(2.4, 2.03, 1.0), Vector3(-0.62, -0.7, 0.3)],
	[Vector3(-6.4, 1.56, 11.0), Vector3(-0.62, -0.66, 0.42)],
	[Vector3(3.0, 0.4, -9.5), Vector3(-0.8, -0.35, 0.3)],
]

var _ship: Node3D
var _trolley: MeshInstance3D
var _welders: Array[MeshInstance3D] = []
var _flames: Array[MeshInstance3D] = []
var _sparks: Array[CPUParticles3D] = []


## Builds the bay of this dock. `room` is the model of the bar, and `paint` is what it is painted with.
func build(dock: Dock, room: Node3D, paint: ShaderMaterial) -> void:
	var plan: Dictionary = BarPlan.PLAN.data
	var hall := Node3D.new()
	hall.transform = Transform3D(Basis(Vector3.UP, PI), BarPlan.spot(plan.bay))
	add_child(hall)
	var model := dock.get_node("Model")
	var walls: MeshInstance3D = model.get_node("Hangar").duplicate()
	walls.material_override = _dimmed(walls.material_override)
	hall.add_child(walls)
	for k in 3:
		var port: Node3D = model.get_node("DoorPort%d" % k).duplicate()
		var starboard: Node3D = model.get_node("DoorStarboard%d" % k).duplicate()
		hall.add_child(port)
		hall.add_child(starboard)
		Dock.place_leaves(port, starboard, k, Dock.doors_at(Mission.Phase.DOCKED, 0.0))
		for leaf: MeshInstance3D in [port, starboard]:
			leaf.layers = 1  # in here the lamps shine on them
	for lamp: String in ["FrontLight", "BackLight"]:
		hall.add_child(dock.get_node(lamp).duplicate())

	_ship = Game.current.ship.visuals.copy()
	_ship.position = BarPlan.spot(plan.ship)
	_ship.rotation.y = plan.ship[3]
	add_child(_ship)
	for lamp in LAMPS:
		var light := OmniLight3D.new()
		light.position = _ship.position + (lamp[0] as Vector3)
		light.light_color = lamp[1]
		light.light_energy = lamp[2]
		light.omni_range = lamp[3]
		light.light_cull_mask = 0xFFFFF & ~Paint.LAMPS_LAYER
		add_child(light)

	# The air out there is clearer than in the bar.
	var clear: ShaderMaterial = paint.duplicate()
	clear.set_shader_parameter(&"smoke", Vector4(0.11, 0.13, 0.17, 0.0035))
	clear.set_shader_parameter(&"most_reflections", 0)
	(room.get_node("Bay") as MeshInstance3D).material_override = clear
	_trolley = room.get_node("Trolley")
	_trolley.material_override = clear
	var welder: MeshInstance3D = room.get_node("Welder")
	welder.material_override = clear
	for i in floori(float(PLACES.size()) / PLACES_EACH):
		var one: MeshInstance3D = welder if i == 0 else welder.duplicate()
		if i > 0:
			room.add_child(one)
		_welders.append(one)
	for one in _welders:
		_add_torch(one)
	_add_sign("%s   Bay 1" % dock.contact.display_name, BarPlan.spot(plan.beam) + SIGN_AT)


## Moves everything to where it is at that time.
func update(time: float) -> void:
	# The trolley rests for a moment at every end.
	var along := clampf(sin(time / TROLLEY_TIME * TAU) * 1.25, -1.0, 1.0)
	_trolley.position = BarPlan.spot(BarPlan.PLAN.data.beam) + Vector3.RIGHT * TROLLEY_WAY * along
	for i in _welders.size():
		var clock := time + i * 4.3
		var step := floori(clock / (FLIES + WELDS))
		var into := fmod(clock, FLIES + WELDS)
		var share := smoothstep(0.0, 1.0, into / FLIES)
		var from := _place(i, step)
		var to := _place(i, step + 1)
		var pose := from.interpolate_with(to, share)
		# It flies over the ship, and not through it.
		pose.origin.y += (2.5 + 0.25 * from.origin.distance_to(to.origin)) * sin(PI * share)
		_welders[i].transform = pose
		var is_on := into > FLIES + 0.3 and fmod(into * 1.7 + i, 1.9) < 1.35
		_flames[i].visible = is_on
		_flames[i].scale = Vector3.ONE * (0.7 + 0.6 * absf(sin(time * 41.0 + i) * sin(time * 27.0)))
		var flies_off := is_on and Settings.effects > Settings.LOW
		if _sparks[i].emitting != flies_off:
			_sparks[i].emitting = flies_off


## Where a robot is while it works for the step-th time: such that its torch touches the hull.
func _place(robot: int, step: int) -> Transform3D:
	var place := PLACES[robot * PLACES_EACH + posmod(step, PLACES_EACH)]
	var way := Basis.looking_at(place[1])
	return _ship.transform * Transform3D(way, place[0] - way * TORCH)


## The paint of the walls, with less of a glow.
static func _dimmed(material: ShaderMaterial) -> ShaderMaterial:
	var names: Array = material.get_meta(&"names")
	var lights: PackedColorArray = material.get_shader_parameter(&"lights")
	return Paint.tinted(material, {"glow": lights[names.find("glow")] * Color(GLOW, GLOW, GLOW)})


## The light of a torch, and what flies off.
func _add_torch(welder: MeshInstance3D) -> void:
	var ball := SphereMesh.new()
	ball.radius = 0.16
	ball.height = 0.32
	ball.radial_segments = 8
	ball.rings = 4
	var flame := MeshInstance3D.new()
	flame.mesh = ball
	flame.material_override = _glowing(Color(0.80, 0.93, 1.0))
	flame.position = TORCH
	welder.add_child(flame)
	_flames.append(flame)
	var sparks: CPUParticles3D = Effects.SPARK.instantiate()
	sparks.one_shot = false
	sparks.explosiveness = 0.0
	sparks.local_coords = false
	sparks.amount = 14
	sparks.lifetime = 0.7
	sparks.direction = Vector3(0, 0.3, 1)
	sparks.spread = 70.0
	sparks.gravity = Vector3(0, -7, 0)
	sparks.initial_velocity_min = 1.5
	sparks.initial_velocity_max = 4.0
	sparks.scale_amount_min = 0.25
	sparks.scale_amount_max = 0.45
	sparks.color = Color(1.0, 0.72, 0.35)
	sparks.position = TORCH
	welder.add_child(sparks)
	_sparks.append(sparks)


## Letters on a board.
func _add_sign(text: String, at: Vector3) -> void:
	var letters := TextMesh.new()
	letters.text = text
	letters.font = preload("res://assets/fonts/ChakraPetch-SemiBold.ttf")
	letters.font_size = 96
	letters.pixel_size = 0.018
	letters.depth = 0.10
	var words := MeshInstance3D.new()
	words.mesh = letters
	words.material_override = _glowing(Color(1.0, 0.90, 0.70))
	words.position.z = 0.15
	var plate := BoxMesh.new()
	plate.size = Vector3(letters.get_aabb().size.x + 1.8, 2.3, 0.16)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.06, 0.07, 0.10)
	dark.roughness = 0.6
	var board := MeshInstance3D.new()
	board.mesh = plate
	board.material_override = dark
	board.position = at
	board.add_child(words)
	add_child(board)


static func _glowing(color: Color) -> StandardMaterial3D:
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = color
	return glow
