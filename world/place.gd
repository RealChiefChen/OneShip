class_name Place
extends RefCounted
## A point in the world.
##
## The world is far too big for ordinary coordinates, which get coarser the farther
## something is from the middle. So a place is written in two parts: the cubic
## kilometer it is in, counted in whole numbers that are always exact, and where it
## is inside that, in meters from 0 to 1000.

const KILOMETER := 1000.0

var cell := Vector3i.ZERO
var inside := Vector3.ZERO


## `new_inside` may be outside of the cell. It is then carried over to the right one.
func _init(new_cell := Vector3i.ZERO, new_inside := Vector3.ZERO) -> void:
	var over := (new_inside / KILOMETER).floor()
	cell = new_cell + Vector3i(over)
	inside = new_inside - over * KILOMETER


## The place this many meters away.
func moved(by: Vector3) -> Place:
	return Place.new(cell, inside + by)


## The place where something is that leaves from here and flies straight on. This is exact even
## after many hours.
func after(velocity: Vector3, seconds: float) -> Place:
	var place := Place.new(cell, inside)
	for axis in 3:
		var meters: float = inside[axis] + velocity[axis] * seconds
		var over := floori(meters / KILOMETER)
		place.cell[axis] += over
		place.inside[axis] = meters - over * KILOMETER
	return place


## The way from here to another place in meters. Exact if it is close, and good
## enough to point at it if it is not.
func to(other: Place) -> Vector3:
	return Vector3(other.cell - cell) * KILOMETER + (other.inside - inside)
