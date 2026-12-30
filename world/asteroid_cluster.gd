class_name AsteroidCluster
extends Node3D
## A swarm of asteroids, two kilometers wide, that circle around a giant in the middle. None of
## them ever gets farther away from there than one kilometer.
##
## They fly in shells, one inside the other, and each shell turns as a whole around an axis
## of its own. So the distance of an asteroid from the middle never changes, and none of them
## can run into another one. Where they are only depends on the world seed and the clock of
## the mission. That is why every player sees the same without anything being sent.
##
## There are more than a hundred of them, so they are not built all at once. See build().

## Nothing sticks out farther than this, not even the highest bump of an asteroid.
const RADIUS := 1000.0
## Every shell from the outside in: the fewest and the most asteroids in it, and the smallest
## and the largest radius that they can have. The last one is the giant.
const SHELLS: Array[Array] = [
	[64, 78, 8.0, 22.0],
	[44, 54, 9.0, 32.0],
	[28, 34, 12.0, 46.0],
	[14, 18, 20.0, 66.0],
	[5, 7, 38.0, 94.0],
	[1, 1, 120.0, 150.0],
]
## Most of them are small. The higher this is, the rarer are large ones.
const RARITY := 1.9
## How fast asteroids fly at most, in meters per second. Those above the poles of a shell are slower.
const SPEED := Vector2(5.0, 16.0)
## Shells closer to the middle than this turn no faster than one that is this wide, in meters.
const WIDE := 320.0
## The room that there is at least between any two of them.
const GAP := 4.0

## Where its middle is.
var middle: Place
## The asteroids that are left: number -> Asteroid.
var asteroids := {}

var _dice: RandomNumberGenerator
var _shells: Array[Shell] = []
## The number of the next asteroid, and how far out there is still room for the next shell.
var _number := 0
var _edge := RADIUS
## The ones that are planned but not built yet: [shell, rock].
var _planned: Array[Array] = []


## The asteroids that keep the same distance from the middle, more or less.
class Shell:
	extends Node3D
	## What it turns around, and by how many radians per second.
	var axis := Vector3.UP
	var speed := 0.0
	## What is in it, as [number, position, radius, look], when the mission begins.
	var rocks: Array[Array] = []
	## The middle of each of its asteroids that are there, and how far they reach.
	var spots := PackedVector3Array()
	var reaches := PackedFloat32Array()


## The first asteroid gets `number`. `dice` are the random numbers that belong to this cluster.
func _init(where: Place, dice: RandomNumberGenerator, number: int) -> void:
	middle = where
	_dice = dice
	_number = number


## Works out and builds what is still missing, until the clock shows this many microseconds.
## Returns whether it is complete. `broken` are the numbers of those that have been shot to pieces.
func build(until: int, broken: PackedInt32Array, solid: bool) -> bool:
	while Time.get_ticks_usec() < until:
		if not _planned.is_empty():
			var next: Array = _planned.pop_back()
			if not broken.has(next[1][0]):
				_add(next[0], next[1], solid)
		elif _shells.size() < SHELLS.size():
			_plan_shell()
		else:
			return true
	return _planned.is_empty() and _shells.size() == SHELLS.size()


func _plan_shell() -> void:
	var kind := SHELLS[_shells.size()]
	var thickest: float = kind[3] * Asteroid.BUMP
	var orbit := _edge - thickest
	var shell := Shell.new()
	shell.axis = _any_direction()
	shell.speed = _dice.randf_range(SPEED.x, SPEED.y) / maxf(orbit, WIDE)
	for i in _dice.randi_range(kind[0], kind[1]):
		var radius := lerpf(kind[2], kind[3], pow(_dice.randf(), RARITY))
		var reach := radius * Asteroid.BUMP
		var look := _dice.randi()
		for attempt in 8:
			var at := _any_direction() * (orbit + _dice.randf_range(-1.0, 1.0) * (thickest - reach))
			if _has_room(shell, at, reach):
				var rock := [_number, at, radius, look]
				shell.rocks.append(rock)
				_planned.append([shell, rock])
				break
		_number += 1
	_edge = orbit - thickest - GAP
	_shells.append(shell)
	add_child(shell)


func _has_room(shell: Shell, at: Vector3, reach: float) -> bool:
	for other in shell.rocks:
		if at.distance_to(other[1]) < reach + other[2] * Asteroid.BUMP + GAP:
			return false
	return true


func _any_direction() -> Vector3:
	return Vector3(_dice.randfn(), _dice.randfn(), _dice.randfn()).normalized()


func _add(shell: Shell, rock: Array, solid: bool) -> void:
	var asteroid: Asteroid = Universe.ASTEROID.instantiate()
	asteroid.setup(middle.cell, rock[0], rock[2], rock[3], solid)
	asteroid.position = rock[1]
	asteroids[rock[0]] = asteroid
	shell.spots.append(rock[1])
	shell.reaches.append(rock[2] * Asteroid.BUMP)
	shell.add_child(asteroid)


## Takes an asteroid out of the cluster, because it breaks. Returns null if it is not there.
func take_out(number: int) -> Asteroid:
	var asteroid: Asteroid = asteroids.get(number)
	if asteroid:
		asteroids.erase(number)
		var shell: Shell = asteroid.get_parent()
		var i := shell.spots.find(asteroid.position)
		if i >= 0:
			shell.spots.remove_at(i)
			shell.reaches.remove_at(i)
	return asteroid


## Moves everything to where it is at this time of the mission.
func turn_to(time: float) -> void:
	for shell in _shells:
		shell.basis = Basis(shell.axis, fposmod(shell.speed * time, TAU))


## Adds a ball around each asteroid, as its middle and its radius. See Universe.rock_balls().
func add_balls(balls: PackedVector4Array) -> void:
	for shell in _shells:
		var spots := shell.global_transform * shell.spots
		for i in spots.size():
			balls.append(Vector4(spots[i].x, spots[i].y, spots[i].z, shell.reaches[i]))
