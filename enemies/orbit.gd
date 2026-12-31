class_name Orbit
extends RefCounted
## How to fly in a circle around something, or to get to that circle first. The kraken does that around
## its home, and drones around their nest.


## Which way to go from a point. `ring` is the axis of the circle, and as long as the circle is wide.
static func way(middle: Vector3, ring: Vector3, from: Vector3) -> Vector3:
	var radius := ring.length()
	var axis := ring / radius
	var away := from - middle
	var high := away.dot(axis)
	var wide := (away - axis * high).length()
	var out := outwards(away, axis)
	# How far it is from the circle, compared to how large that is.
	var off := clampf((wide - radius) / radius * 1.6, -1.0, 1.0)
	var above := clampf(high / radius * 1.6, -1.0, 1.0)
	return (axis.cross(out) * (1.0 - maxf(absf(off), absf(above))) - out * off - axis * above).normalized()


## Straight away from the axis, or any way like that for a point that is right on it.
static func outwards(away: Vector3, axis: Vector3) -> Vector3:
	var out := away - axis * away.dot(axis)
	return out.normalized() if out.length() > 1.0 else axis.cross(Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.BACK).normalized()
