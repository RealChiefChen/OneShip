class_name AsteroidCluster
extends Node3D
## A swarm of asteroids that circle around the same point. None of them ever gets farther
## away from it than a third of a kilometer.
##
## They fly in shells, one inside the other, and each shell turns as a whole around an axis
## of its own. So the distance of an asteroid from the middle never changes, and none of them
## can run into another one. Where they are only depends on the world seed and the clock of
## the mission. That is why every player sees the same without anything being sent.

## Nothing sticks out farther than this, not even the highest bump of an asteroid.
const RADIUS := 1000.0 / 3.0
## Every shell from the outside in: the fewest and the most asteroids in it, and the smallest
## and the largest radius that they can have. The last one is a pair.
const SHELLS: Array[Array] = [
	[7, 10, 5.0, 11.0],
	[6, 9, 6.0, 15.0],
	[5, 7, 9.0, 21.0],
	[3, 4, 14.0, 34.0],
	[2, 2, 14.0, 26.0],
]
## How fast asteroids fly at most, in meters per second. Those above the poles of a shell are slower.
const SPEED := Vector2(4.0, 13.0)
## Shells closer to the middle than this turn no faster than one that is this wide, in meters.
const WIDE := 90.0
## The room that there is at least between any two of them.
const GAP := 4.0

var _shells: Array[Shell] = []


## The asteroids that keep the same distance from the middle, more or less.
class Shell:
	extends Node3D
	## What it turns around, and by how many radians per second.
	var axis := Vector3.UP
	var speed := 0.0
	## What is in it, as [number, position, radius, look], when the mission begins.
	var rocks := []


## Works out what is in a cluster. The first asteroid gets `number`.
static func plan(dice: RandomNumberGenerator, number: int) -> Array[Shell]:
	var shells: Array[Shell] = []
	var edge := RADIUS
	for kind in SHELLS:
		var thickest: float = kind[3] * Asteroid.BUMP
		var orbit := edge - thickest
		var shell := Shell.new()
		shell.axis = _any_direction(dice)
		shell.speed = dice.randf_range(SPEED.x, SPEED.y) / maxf(orbit, WIDE)
		for i in dice.randi_range(kind[0], kind[1]):
			var radius := lerpf(kind[2], kind[3], pow(dice.randf(), 1.5))
			var reach := radius * Asteroid.BUMP
			var look := dice.randi()
			for attempt in 8:
				var at := _any_direction(dice) * (orbit + dice.randf_range(-1.0, 1.0) * (thickest - reach))
				if kind[1] == 2 and i == 1:
					at = -shell.rocks[0][1].normalized() * at.length()
				if shell.rocks.all(func(other: Array) -> bool: return at.distance_to(other[1]) > reach + other[2] * Asteroid.BUMP + GAP):
					shell.rocks.append([number, at, radius, look])
					break
			number += 1
		shells.append(shell)
		edge = orbit - thickest - GAP
	return shells


static func _any_direction(dice: RandomNumberGenerator) -> Vector3:
	return Vector3(dice.randfn(), dice.randfn(), dice.randfn()).normalized()


func _init(shells: Array[Shell]) -> void:
	_shells = shells
	for shell in shells:
		add_child(shell)


## Moves everything to where it is at this time of the mission.
func turn_to(time: float) -> void:
	for shell in _shells:
		shell.basis = Basis(shell.axis, fposmod(shell.speed * time, TAU))
