class_name Sector
extends Node3D
## Builds the space around the ship: asteroids, fog and sunlight.
##
## Everything comes from one random seed, so the host only has to send that
## number and every player builds exactly the same sector.

const ASTEROID := preload("res://world/asteroid.tscn")
const ROCKS: Array[Mesh] = [
	preload("res://assets/models/asteroid_1.obj"),
	preload("res://assets/models/asteroid_2.obj"),
	preload("res://assets/models/asteroid_3.obj"),
	preload("res://assets/models/asteroid_4.obj"),
	preload("res://assets/models/asteroid_5.obj"),
]

## The fog drawn over everything far away. See space_fog.gdshader.
const FOG: ShaderMaterial = preload("res://world/space_fog_material.tres")

## Fog and sunlight colors, one set per sector.
const PALETTES: Array[Dictionary] = [
	{"near": Color(0.27, 0.36, 0.60), "far": Color(0.16, 0.44, 0.50), "sun": Color(1.0, 0.95, 0.88)},
	{"near": Color(0.60, 0.29, 0.44), "far": Color(0.31, 0.27, 0.58), "sun": Color(1.0, 0.84, 0.70)},
	{"near": Color(0.22, 0.48, 0.43), "far": Color(0.44, 0.46, 0.26), "sun": Color(0.96, 1.0, 0.86)},
	{"near": Color(0.60, 0.41, 0.26), "far": Color(0.50, 0.25, 0.32), "sun": Color(1.0, 0.78, 0.58)},
]

var sector_seed := 0
var number := 1
var gate_position := Vector3.ZERO
## Asteroids that have been shot to pieces, for players who join late.
var broken := PackedInt32Array()

var _asteroids: Array[Asteroid] = []

@onready var _environment: WorldEnvironment = $WorldEnvironment
@onready var _sun: DirectionalLight3D = $Sun


func _ready() -> void:
	# Godot 4.4's Compatibility renderer cannot do glow and the fog's blur at once.
	var old := Engine.get_version_info().hex as int < 0x040500
	if old and RenderingServer.get_current_rendering_method() == "gl_compatibility":
		_environment.environment.glow_enabled = false


func build(new_number: int, new_seed: int) -> void:
	number = new_number
	sector_seed = new_seed
	broken.clear()
	for asteroid in _asteroids:
		if is_instance_valid(asteroid):
			asteroid.queue_free()
	_asteroids.clear()

	var rng := RandomNumberGenerator.new()
	rng.seed = new_seed
	var heading := Vector3.FORWARD.rotated(Vector3.UP, rng.randf_range(-0.9, 0.9)).rotated(Vector3.RIGHT, rng.randf_range(-0.3, 0.3))
	gate_position = heading * rng.randf_range(2000.0, 2500.0)
	_scatter_asteroids(rng)
	_paint_fog(rng)


@rpc("authority", "reliable")
func break_asteroid(index: int) -> void:
	broken.append(index)
	var asteroid := _asteroids[index]
	if is_instance_valid(asteroid):
		Game.current.effects.show_explosion(asteroid.global_position, asteroid.radius * 0.9, Color(0.8, 0.7, 0.6))
		asteroid.queue_free()


func _scatter_asteroids(rng: RandomNumberGenerator) -> void:
	# Clusters along the way to the gate, so there is something to fly around...
	var clusters := 7 + number
	for c in clusters:
		var along := (c + 1.0) / (clusters + 1.0)
		var center := gate_position * along + _random_offset(rng, 60.0, 260.0)
		for i in 8 + number:
			var radius := pow(rng.randf(), 2.2) * 34.0 + 5.0
			_add_asteroid(rng, center + _random_offset(rng, 0.0, 170.0), radius)
	# ...and loose rocks all around to give a sense of place.
	for i in 40:
		var radius := pow(rng.randf(), 1.6) * 60.0 + 8.0
		_add_asteroid(rng, gate_position * 0.5 + _random_offset(rng, 300.0, 1500.0), radius)


func _add_asteroid(rng: RandomNumberGenerator, at: Vector3, radius: float) -> void:
	var clear_of_start := at.length() > 130.0 + radius
	var clear_of_gate := at.distance_to(gate_position) > 140.0 + radius
	var mesh := ROCKS[rng.randi() % ROCKS.size()]
	var asteroid: Asteroid = ASTEROID.instantiate()
	asteroid.position = at
	asteroid.setup(_asteroids.size(), mesh, radius, rng)
	if clear_of_start and clear_of_gate:
		add_child(asteroid)
		_asteroids.append(asteroid)
	else:
		asteroid.free()


func _random_offset(rng: RandomNumberGenerator, nearest: float, farthest: float) -> Vector3:
	var direction := Vector3(rng.randfn(), rng.randfn() * 0.55, rng.randfn()).normalized()
	return direction * rng.randf_range(nearest, farthest)


func _paint_fog(rng: RandomNumberGenerator) -> void:
	var palette := PALETTES[(number - 1) % PALETTES.size()]
	var offset := Vector3(rng.randf(), rng.randf(), rng.randf()) * 20.0
	# Put the sun behind the crew's shoulder or off to one side, never dead ahead.
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var to_sun := gate_position.normalized().rotated(Vector3.UP, side * rng.randf_range(1.0, 1.7))
	to_sun.y = rng.randf_range(0.35, 0.65)
	to_sun = to_sun.normalized()
	_sun.basis = Basis.looking_at(-to_sun)
	_sun.light_color = palette.sun

	# The fog, and the background behind it, which only shows as reflections.
	for material: ShaderMaterial in [FOG, _environment.environment.sky.sky_material]:
		material.set_shader_parameter(&"near_color", palette.near)
		material.set_shader_parameter(&"far_color", palette.far)
		material.set_shader_parameter(&"sun_color", palette.sun)
		material.set_shader_parameter(&"sun_direction", to_sun)
	FOG.set_shader_parameter(&"offset", offset)
