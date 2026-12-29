class_name FiringArc
## Where a turret can aim without hitting our own ship.
##
## This is worked out from the ship's model: for every degree around the turret,
## how high the ship reaches when it is seen from the gun. So it also fits another
## model. The Gunner sees the same thing as a solid white shape, see ship_shape.gd.
##
## Directions are seen from the ship: -Z is ahead, +X is to starboard and +Y is up.

const STEPS := 360
## The gun stops this far away from the ship, in degrees.
const MARGIN := 1.2
## No turret aims further past level than this, in degrees.
const LOWEST := -60.0
## A gun that is pushed away by the ship turns aside by no more than this, in degrees.
const ASIDE := 6
const TOLERANCE := 0.002

## 1 for a turret on top of the ship, -1 for one underneath. Everything below is
## worked out for a turret on top; the other one is the same thing upside down.
var _side: float
## For every degree of bearing, the lowest height that is clear, in radians.
var _heights := PackedFloat32Array()
## The same as a ring of directions.
var _ring := PackedVector3Array()


## `gun` is the point that the turret's guns turn around.
func _init(ship: Node3D, model: Node3D, gun: Vector3, side: float) -> void:
	_side = side
	var slopes := PackedFloat32Array()
	slopes.resize(STEPS)
	slopes.fill(tan(deg_to_rad(LOWEST)))
	var seen_from_gun := Transform3D(Basis.from_scale(Vector3(1.0, side, 1.0)), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -gun) * ship.global_transform.affine_inverse()
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		_trace(seen_from_gun * part.global_transform * part.mesh.get_faces(), slopes)

	for step in STEPS:
		var slope := maxf(slopes[step], maxf(slopes[posmod(step - 1, STEPS)], slopes[posmod(step + 1, STEPS)]))
		var height := atan(slope) + deg_to_rad(MARGIN)
		_heights.append(height)
		_ring.append(Vector3.FORWARD.rotated(Vector3.RIGHT, height).rotated(Vector3.UP, -deg_to_rad(step)))


func is_blocked(direction: Vector3) -> bool:
	return asin(clampf(direction.y * _side, -1.0, 1.0)) < _lowest_at(_bearing_of(direction)) - TOLERANCE


## The direction closest to this one that is not blocked.
func nearest_clear(direction: Vector3) -> Vector3:
	return _closest_on_ring(direction) if is_blocked(direction) else direction


## The same bearing, but far enough from the ship to be clear.
func lifted_clear(direction: Vector3) -> Vector3:
	if not is_blocked(direction):
		return direction
	var bearing := _bearing_of(direction)
	return Vector3.FORWARD.rotated(Vector3.RIGHT, _lowest_at(bearing) * _side).rotated(Vector3.UP, -deg_to_rad(bearing))


## True if the ship is right next to where the gun points.
func is_at_ship(direction: Vector3) -> bool:
	return direction.angle_to(_closest_on_ring(direction)) < 0.006


## In degrees: 0 is ahead, 90 is to starboard.
static func _bearing_of(direction: Vector3) -> float:
	return rad_to_deg(atan2(direction.x, -direction.z))


func _lowest_at(bearing: float) -> float:
	var step := floori(bearing)
	return lerpf(_heights[posmod(step, STEPS)], _heights[posmod(step + 1, STEPS)], bearing - step)


func _closest_on_ring(direction: Vector3) -> Vector3:
	var from := Vector3(direction.x, direction.y * _side, direction.z)
	var ahead := roundi(_bearing_of(direction))
	var best := Vector3.FORWARD
	var best_distance := INF
	for step in range(ahead - ASIDE, ahead + ASIDE):
		var point := Geometry3D.get_closest_point_to_segment(from, _ring[posmod(step, STEPS)], _ring[posmod(step + 1, STEPS)])
		var distance := from.distance_squared_to(point)
		if distance < best_distance:
			best = point
			best_distance = distance
	return Vector3(best.x, best.y * _side, best.z).normalized()


## Raises `slopes` to the top of every triangle. `corners` holds three for each.
static func _trace(corners: PackedVector3Array, slopes: PackedFloat32Array) -> void:
	for i in range(0, corners.size(), 3):
		for corner in 3:
			var from := corners[i + corner]
			var to := corners[i + (corner + 1) % 3]
			var start := _bearing_of(from)
			var turn := wrapf(_bearing_of(to) - start, -180.0, 180.0)
			# The corner itself counts for the degrees on both sides of it.
			var slope := from.y / maxf(Vector2(from.x, from.z).length(), 0.001)
			for step: int in [floori(start), ceili(start)]:
				slopes[posmod(step, STEPS)] = maxf(slopes[posmod(step, STEPS)], slope)
			# Then every whole degree that the edge to the next corner passes.
			for step in range(ceili(minf(start, start + turn)), floori(maxf(start, start + turn)) + 1):
				var heading := Vector2.from_angle(deg_to_rad(step - 90.0))
				var here := Vector2(from.x, from.z).cross(heading)
				var there := Vector2(to.x, to.z).cross(heading)
				if absf(here - there) > 0.00001:
					var at := from.lerp(to, clampf(here / (here - there), 0.0, 1.0))
					slopes[posmod(step, STEPS)] = maxf(slopes[posmod(step, STEPS)], at.y / maxf(Vector2(at.x, at.z).length(), 0.001))
