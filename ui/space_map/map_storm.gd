class_name MapStorm
extends MeshInstance3D
## An ion storm on one of the maps of Comms. It has the same bumps and waves as the real one, see IonStorms. How it looks
## is up to map_storm.gdshader.

const SHADER := preload("res://assets/shaders/map_storm.gdshader")

static var _ball: SphereMesh

var _paint := ShaderMaterial.new()


## Nothing of it can be seen farther away from the middle of the map than `ends_at`.
func _init(ends_at := 1.0) -> void:
	if _ball == null:
		_ball = SphereMesh.new()
		_ball.radius = 1.0
		_ball.height = 2.0
		_ball.radial_segments = 128
		_ball.rings = 64
	mesh = _ball
	_paint.shader = SHADER
	_paint.set_shader_parameter(&"ends_at", ends_at)
	material_override = _paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(-Vector3.ONE * IonStorms.HIGHEST, Vector3.ONE * IonStorms.HIGHEST * 2.0)


## Shows one of the storms. `at` is where its middle is on the map, and `into_map` turns directions in the world into
## those of the map. `radius` is how long IonStorms.RADIUS is there. The more `solid` it is, from 0 to 1, the less can
## be seen through it. If a disc goes through the map, it also has to know how high that is.
func show_storm(i: int, at: Vector3, radius: float, into_map := Basis.IDENTITY, solid := 1.0, disc := -100.0) -> void:
	transform = Transform3D(into_map.scaled(Vector3.ONE * radius), at)
	_paint.set_shader_parameter(&"look", Game.current.storms.looks[i])
	_paint.set_shader_parameter(&"clock", Game.current.now())
	_paint.set_shader_parameter(&"solid", solid)
	_paint.set_shader_parameter(&"disc", disc)
