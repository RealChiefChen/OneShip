class_name StormParticles
extends Node3D
## What flies around the ship while it is in an ion storm: a blizzard of charged particles that
## glow, and lightning that jumps through it. The fog and the light in the clouds are up to
## Universe.
##
## The shader moves the particles. This only tells it how the wind blows, which is the way the storm
## drifts. Lightning also lights up whatever is close to it.

const MOTES_SHADER := preload("res://assets/shaders/storm_motes.gdshader")
const ARCS_SHADER := preload("res://assets/shaders/storm_arcs.gdshader")
## How many particles there are: for no effects, which is not a choice, then low, medium and high.
const MOTES: Array[int] = [0, 700, 1500, 2600]
## They fill a box around the camera that is this wide, in meters, and fly this fast.
const BOX := 180
const WIND := 85.0
## The most bolts at a time, for the same choices, and seconds from one to the next.
const ARCS: Array[int] = [0, 5, 9, 14]
const PAUSE := Vector2(0.05, 0.6)
## How far away from the ship they are, and how long, in meters.
const DISTANCE := Vector2(35.0, 170.0)
const LENGTH := Vector2(25.0, 95.0)
const LIFE := Vector2(0.12, 0.38)
## How often a bolt changes its shape, in seconds.
const FLICKER := 0.05


class Arc:
	var number := 0.0
	var width := 0.0
	var age := 0.0
	var life := 0.0
	var next_shape := 0.0
	var is_branch := false


var _motes := MultiMeshInstance3D.new()
var _bolts := MultiMeshInstance3D.new()
var _light := OmniLight3D.new()
var _arcs: Array[Arc] = []
var _wait := 0.0
## How far the wind has carried the particles, less whole boxes.
var _drift := Vector3.ZERO
var _wind := Vector3.RIGHT * WIND


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visible = false
	set_process(not Settings.is_headless())
	var dice := RandomNumberGenerator.new()
	dice.seed = 2
	_motes.multimesh = _many(QuadMesh.new(), MOTES[Settings.HIGH], MOTES_SHADER)
	for i in MOTES[Settings.HIGH]:
		_motes.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(dice.randf(), dice.randf(), dice.randf()) * BOX))
	_motes.material_override.set_shader_parameter(&"box_size", float(BOX))
	# There is no room for thousands of moving specks in the Gunner's drawing. Lightning is fine.
	_motes.layers = OutlineView.HIDDEN_LAYER
	var ribbon := QuadMesh.new()
	ribbon.subdivide_depth = 23
	_bolts.multimesh = _many(ribbon, ARCS[Settings.HIGH], ARCS_SHADER)
	for part: MultiMeshInstance3D in [_motes, _bolts]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.custom_aabb = AABB(Vector3.ONE * -20000.0, Vector3.ONE * 40000.0)
		add_child(part)
	_light.light_color = Color(0.66, 0.72, 1.0)
	_light.omni_range = 260.0
	_light.visible = false
	add_child(_light)
	Settings.changed.connect(_follow_settings)
	_follow_settings()


func _many(mesh: Mesh, count: int, shader: Shader) -> MultiMesh:
	var paint := ShaderMaterial.new()
	paint.shader = shader
	(_motes if shader == MOTES_SHADER else _bolts).material_override = paint
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = shader == ARCS_SHADER
	many.mesh = mesh
	many.instance_count = count
	many.visible_instance_count = 0
	return many


func _follow_settings() -> void:
	_motes.multimesh.visible_instance_count = MOTES[Settings.effects]


## The middle of the scene has moved. See Universe.
func shift(by: Vector3) -> void:
	_bolts.position -= by
	_light.position -= by


func _process(delta: float) -> void:
	var game := Game.current
	var strength := game.storms.thickness
	visible = strength > 0.0
	if not visible:
		_arcs.clear()
		return
	_blow(game, delta, strength)
	_flash(game, delta, strength)


func _blow(game: Game, delta: float, strength: float) -> void:
	if game.storms.count() > 0:
		_wind = _wind.slerp(game.storms.closest_drift().normalized() * WIND, minf(1.0, delta))
	_drift = (_drift + _wind * delta).posmod(BOX)
	var origin := game.universe.origin
	var middle := Vector3(posmod(origin.cell.x * 1000, BOX), posmod(origin.cell.y * 1000, BOX), posmod(origin.cell.z * 1000, BOX)) + origin.inside
	var paint: ShaderMaterial = _motes.material_override
	paint.set_shader_parameter(&"origin", (middle - _drift).posmod(BOX))
	paint.set_shader_parameter(&"streak", (game.ship.velocity - _wind) * 0.035)
	paint.set_shader_parameter(&"strength", strength)


# ------------------------------------------------------------------ lightning

func _flash(game: Game, delta: float, strength: float) -> void:
	for i in range(_arcs.size() - 1, -1, -1):
		_arcs[i].age += delta
		if _arcs[i].age >= _arcs[i].life:
			# The last one takes its place.
			var last := _arcs.size() - 1
			_bolts.multimesh.set_instance_transform(i, _bolts.multimesh.get_instance_transform(last))
			_arcs[i] = _arcs[last]
			_arcs.pop_back()
	if _arcs.is_empty():
		_bolts.position = Vector3.ZERO
	_wait -= delta * strength
	if _wait <= 0.0:
		_wait = randf_range(PAUSE.x, PAUSE.y)
		_strike(game)

	var brightest := 0.0
	for i in _arcs.size():
		var arc := _arcs[i]
		arc.next_shape -= delta
		if arc.next_shape <= 0.0:
			arc.next_shape = FLICKER
			arc.number = randf() * 1000.0
		var left := 1.0 - arc.age / arc.life
		var light := sqrt(left) * randf_range(0.65, 1.0) * (0.55 if arc.is_branch else 1.0)
		brightest = maxf(brightest, light)
		_bolts.multimesh.set_instance_custom_data(i, Color(arc.number, light, arc.width, 0.0))
	_bolts.multimesh.visible_instance_count = _arcs.size()
	_light.visible = brightest > 0.0 and Settings.effects == Settings.HIGH
	_light.light_energy = brightest * 5.0


## A bolt somewhere around the ship, and one or two smaller ones that branch off from it.
func _strike(game: Game) -> void:
	var from := _any_direction() * randf_range(DISTANCE.x, DISTANCE.y)
	var way := _any_direction() * randf_range(LENGTH.x, LENGTH.y)
	# None of them goes right through the ship.
	if Geometry3D.get_closest_point_to_segment(Vector3.ZERO, from, from + way).length() < DISTANCE.x * 0.8:
		way = -way
	from += game.ship.shown().origin
	var life := randf_range(LIFE.x, LIFE.y)
	_add_arc(from, way, randf_range(2.4, 4.5), life, false)
	_light.position = from + way * 0.5
	for i in randi_range(0, 2):
		_add_arc(from + way * randf_range(0.2, 0.7), (way.normalized() + _any_direction() * 0.9) * way.length() * randf_range(0.25, 0.45), 1.8, life * 0.8, true)


func _add_arc(from: Vector3, way: Vector3, width: float, life: float, is_branch: bool) -> void:
	if _arcs.size() >= ARCS[Settings.effects]:
		return
	var arc := Arc.new()
	arc.width = width
	arc.life = life
	arc.is_branch = is_branch
	var side := way.cross(Vector3.UP if absf(way.normalized().y) < 0.9 else Vector3.RIGHT).normalized()
	_bolts.multimesh.set_instance_transform(_arcs.size(), Transform3D(Basis(side, way, side.cross(way).normalized()), from - _bolts.position))
	_arcs.append(arc)


static func _any_direction() -> Vector3:
	return Vector3(randfn(0.0, 1.0), randfn(0.0, 1.0), randfn(0.0, 1.0)).normalized()
