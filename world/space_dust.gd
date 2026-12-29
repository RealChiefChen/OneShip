class_name SpaceDust
extends MultiMeshInstance3D
## Specks that drift past the camera to give a feeling of speed. The shader does
## the work; this only scatters them and passes on how fast we are moving.

const COUNT := 420
const BOX := 170

var _streak := Vector3.INF
var _origin := Vector3.INF

@onready var _material: ShaderMaterial = material_override


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	multimesh.instance_count = COUNT
	for i in COUNT:
		var at := Vector3(rng.randf(), rng.randf(), rng.randf()) * BOX
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
	_material.set_shader_parameter(&"box_size", float(BOX))
	Settings.changed.connect(_follow_settings)
	_follow_settings()


func _follow_settings() -> void:
	multimesh.visible_instance_count = roundi(COUNT * Settings.dust)
	visible = Settings.dust > 0.0
	set_process(visible and not Settings.is_headless())


func _process(_delta: float) -> void:
	var game := Game.current
	if game == null:
		return
	var streak := game.ship.velocity * 0.045
	if game.mission.phase == Mission.Phase.JUMP:  # space rushes past
		streak -= game.ship.global_basis.z * 90.0 * pow(game.mission.shown_clock / Mission.JUMP_TIME, 3.0)
	if streak != _streak:
		_streak = streak
		_material.set_shader_parameter(&"streak", streak)
	# The specks stay where they are when the middle of the scene moves.
	var origin := game.universe.origin
	var shifted := Vector3(posmod(origin.cell.x * 1000, BOX), posmod(origin.cell.y * 1000, BOX), posmod(origin.cell.z * 1000, BOX)) + origin.inside
	if shifted != _origin:
		_origin = shifted
		_material.set_shader_parameter(&"origin", shifted.posmod(BOX))
