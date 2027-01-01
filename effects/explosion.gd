class_name Explosion
extends Node3D
## A flash, a fireball and some debris. Removes itself when it is over.

const DURATION := 1.1
## Replaces the fireball in the Gunner's window, where everything is a drawing.
const DRAWN := "res://assets/shaders/drawn_explosion.gdshader"

var size := 6.0
## The less opaque it is, the less fire there is in it. See fireball.gdshader.
var tint := Color(1.0, 0.62, 0.28)

var _age := 0.0

@onready var _fireball: MeshInstance3D = $Fireball
@onready var _light: OmniLight3D = $Light
@onready var _debris: CPUParticles3D = $Debris


func _ready() -> void:
	if OutlineView.camera:
		var drawing := ShaderMaterial.new()
		drawing.shader = load(DRAWN)
		_fireball.material_override = drawing
	_light.visible = Settings.effects == Settings.HIGH
	_light.light_color = Color(tint, 1.0)
	_light.omni_range = size * 9.0
	_debris.amount = [1, 8, 16, 26][Settings.effects]
	_debris.color = Color(tint, 1.0)
	_debris.initial_velocity_min = size * 0.9
	_debris.initial_velocity_max = size * 3.2
	_debris.scale_amount_min = size * 0.03
	_debris.scale_amount_max = size * 0.10
	_debris.emitting = true
	_fireball.set_instance_shader_parameter(&"tint", tint)
	_update()


func _process(delta: float) -> void:
	_age += delta
	if _age > _debris.lifetime + 0.2:
		queue_free()
	else:
		_update()


func _update() -> void:
	var progress := minf(_age / DURATION, 1.0)
	_fireball.visible = progress < 1.0
	_fireball.scale = Vector3.ONE * size * (0.3 + 1.7 * pow(progress, 0.4))
	_fireball.set_instance_shader_parameter(&"progress", progress)
	_light.light_energy = 7.0 * tint.a * pow(1.0 - progress, 2.0)
