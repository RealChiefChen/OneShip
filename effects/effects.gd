class_name Effects
extends Node3D
## Explosions and sparks. Purely for show: every player makes their own.

const EXPLOSION := preload("res://effects/explosion.tscn")
const SPARK := preload("res://effects/spark.tscn")
const MAX_SPARKS := 40

var _sparks := 0


## The middle of the scene has moved. See Universe.
func shift(by: Vector3) -> void:
	for effect: Node3D in get_children():
		effect.position -= by


func show_explosion(at: Vector3, size: float, tint := Color(1.0, 0.62, 0.28)) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var explosion: Explosion = EXPLOSION.instantiate()
	explosion.size = size
	explosion.tint = tint
	explosion.position = at
	add_child(explosion)
	Sfx.play_at("explosion", at.distance_to(Game.current.ship.global_position), 1.0, clampf(1.5 - size * 0.03, 0.65, 1.4))


func show_spark(at: Vector3, tint: Color) -> void:
	if DisplayServer.get_name() == "headless" or _sparks >= MAX_SPARKS:
		return
	var spark: CPUParticles3D = SPARK.instantiate()
	spark.position = at
	spark.color = tint
	add_child(spark)
	spark.emitting = true
	_sparks += 1
	await spark.finished
	_sparks -= 1
	spark.queue_free()
