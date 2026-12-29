class_name WarmUp
extends Node3D
## Draws one of everything that only turns up later, while the screen is still covered.
## See Game._prepare().
##
## The graphics driver gets a shader ready when something is drawn with it for the first
## time, and the game has to wait for that. The first time it runs on a computer that
## takes a few seconds in all. Without this it would hang for a moment in the middle of a
## fight, when the first shield is hit or the first ship explodes.

## Shaders of things in space, for the two stations that can see them. If you make
## something new with a shader of its own, add that here.
const SHADERS := {
	Roles.PILOT: [
		preload("res://assets/shaders/asteroid.gdshader"),
		preload("res://assets/shaders/barrier.gdshader"),
		preload("res://assets/shaders/buoys.gdshader"),
		preload("res://assets/shaders/exhaust.gdshader"),
		preload("res://assets/shaders/fireball.gdshader"),
		preload("res://assets/shaders/gate_vortex.gdshader"),
		preload("res://assets/shaders/hull_damage.gdshader"),
		preload("res://assets/shaders/paint.gdshader"),
		preload("res://assets/shaders/paint_with_lamps.gdshader"),
		preload("res://assets/shaders/shield_bubble.gdshader"),
	],
	Roles.GUNNER: [
		preload("res://assets/shaders/asteroid.gdshader"),
		preload("res://assets/shaders/drawn_explosion.gdshader"),
		preload("res://assets/shaders/paint.gdshader"),
		preload("res://assets/shaders/paint_with_lamps.gdshader"),
		preload("res://assets/shaders/scanned_fill.gdshader"),
	],
}
## Where the samples are, seen from the ship: in front of everybody who looks ahead.
const AHEAD := Vector3(0, 0, -60)


func _ready() -> void:
	position = AHEAD


## Draws the station that is open, with samples in front of it if it can see them.
func draw_for(role: int) -> void:
	for sample in get_children():
		sample.queue_free()
	if SHADERS.has(role):
		for shader: Shader in SHADERS[role]:
			var material := ShaderMaterial.new()
			material.shader = shader
			_add(QuadMesh.new(), material)
		_add(Game.current.ship.visuals.muzzle_flash.mesh)
		_add_many(Game.current.bolts.multimesh.mesh)
		var spark: CPUParticles3D = Effects.SPARK.instantiate()
		_add_many(spark.mesh)
		spark.free()
		# Every shader comes in two versions, with and without a lamp or an explosion nearby.
		var lamp := OmniLight3D.new()
		lamp.omni_range = AHEAD.length() * 2.0
		add_child(lamp)
		await get_tree().process_frame
		lamp.hide()
	await get_tree().process_frame


func _add(mesh: Mesh, material: Material = null) -> void:
	var sample := MeshInstance3D.new()
	sample.mesh = mesh
	sample.material_override = material
	add_child(sample)


## For things that are drawn many at a time, which takes another version of the shader.
func _add_many(mesh: Mesh) -> void:
	var sample := MultiMeshInstance3D.new()
	sample.multimesh = MultiMesh.new()
	sample.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	sample.multimesh.use_colors = true
	sample.multimesh.mesh = mesh
	sample.multimesh.instance_count = 1
	sample.multimesh.set_instance_transform(0, Transform3D.IDENTITY)
	add_child(sample)
