class_name Effects
extends Node3D
## Explosions and sparks. Purely for show: every player makes their own.

const EXPLOSION := preload("res://effects/explosion.tscn")
const SPARK := preload("res://effects/spark.tscn")
## The most sparks at a time: for no effects, which is not a choice, then low, medium and high.
const MAX_SPARKS: Array[int] = [0, 8, 20, 40]
## The most explosions at a time, and how many there can be for another asteroid to show one. The Compatibility
## renderer has no room for more, see "What keeps it from flickering" in the README.
const MOST_EXPLOSIONS := 14
const MOST_FOR_ROCKS := 9
## The most asteroids whose pieces fly around, for the same choices as MAX_SPARKS. Nobody can see those of an asteroid
## that was farther away than so many times its own radius.
const MAX_RUBBLE: Array[int] = [0, 4, 8, 14]
const RUBBLE_WITHIN := 55.0
## Seconds from the sound of one breaking asteroid to the next. Something huge can break a lot of them at once.
const ROCK_PAUSE := 0.07
## The color of the dust.
const ROCK := Color(0.74, 0.62, 0.51, 0.42)

var _sparks := 0
var _explosions := 0
var _rubble := 0
var _last_rock := 0.0


## The middle of the scene has moved. See Universe.
func shift(by: Vector3) -> void:
	for effect: Node3D in get_children():
		effect.position -= by


func show_explosion(at: Vector3, size: float, tint := Color(1.0, 0.62, 0.28)) -> void:
	if Settings.is_headless():
		return
	_add_explosion(at, size, tint)
	Sfx.play_at("explosion", at.distance_to(Game.current.ship.global_position), 1.0, clampf(1.5 - size * 0.03, 0.65, 1.4))


## The same for an asteroid. If there is a lot going on already, it has to do without.
func show_breaking(at: Vector3, size: float) -> void:
	if Settings.is_headless():
		return
	if _explosions < MOST_FOR_ROCKS:
		_add_explosion(at, size, ROCK)
	var now := Time.get_ticks_msec() * 0.001
	if now - _last_rock > ROCK_PAUSE:
		_last_rock = now
		Sfx.play_at("explosion", at.distance_to(Game.current.ship.global_position), 1.0, clampf(1.5 - size * 0.03, 0.65, 1.4))


func _add_explosion(at: Vector3, size: float, tint: Color) -> void:
	if _explosions >= MOST_EXPLOSIONS:
		return
	_explosions += 1
	var explosion: Explosion = EXPLOSION.instantiate()
	explosion.size = size
	explosion.tint = tint
	explosion.position = at
	explosion.tree_exited.connect(func() -> void: _explosions -= 1)
	add_child(explosion)


## Pieces of an asteroid of this size fly apart.
func show_rubble(at: Vector3, radius: float) -> void:
	if Settings.is_headless() or _rubble >= MAX_RUBBLE[Settings.effects] or at.distance_to(Game.current.ship.global_position) > radius * RUBBLE_WITHIN:
		return
	_rubble += 1
	var rubble := Rubble.new()
	rubble.radius = radius
	rubble.position = at
	rubble.tree_exited.connect(func() -> void: _rubble -= 1)
	add_child(rubble)


func show_spark(at: Vector3, tint: Color) -> void:
	if Settings.is_headless() or _sparks >= MAX_SPARKS[Settings.effects]:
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
