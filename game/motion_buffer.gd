class_name MotionBuffer
extends RefCounted
## Remembers the last few positions received for one object and blends between
## them, so that motion looks smooth even though updates arrive in steps.

const KEEP := 8
## How long to keep an object moving when updates stop arriving, in seconds.
const MAX_GUESS := 0.15

var _times: Array[float] = []
var _positions: Array[Vector3] = []
var _rotations: Array[Quaternion] = []


func clear() -> void:
	_times.clear()
	_positions.clear()
	_rotations.clear()


## The middle of the scene has moved. See Universe.
func shift(by: Vector3) -> void:
	for i in _positions.size():
		_positions[i] -= by


func is_empty() -> bool:
	return _times.is_empty()


func push(time: float, position: Vector3, rotation: Quaternion) -> void:
	if not _times.is_empty() and time <= _times[-1]:
		return
	_times.append(time)
	_positions.append(position)
	_rotations.append(rotation.normalized())
	if _times.size() > KEEP:
		_times.pop_front()
		_positions.pop_front()
		_rotations.pop_front()


## Where the object was at the given time.
func sample(time: float) -> Transform3D:
	var last := _times.size() - 1
	if last < 0:
		return Transform3D.IDENTITY
	if time <= _times[0] or last == 0:
		return Transform3D(Basis(_rotations[0]), _positions[0])
	if time >= _times[last]:
		var ahead := minf(time - _times[last], MAX_GUESS)
		return Transform3D(Basis(_rotations[last]), _positions[last] + velocity() * ahead)
	var i := last
	while _times[i - 1] > time:
		i -= 1
	var weight := (time - _times[i - 1]) / (_times[i] - _times[i - 1])
	return Transform3D(
		Basis(_rotations[i - 1].slerp(_rotations[i], weight)),
		_positions[i - 1].lerp(_positions[i], weight))


## Speed and direction, measured from the two most recent positions.
func velocity() -> Vector3:
	var last := _times.size() - 1
	if last < 1:
		return Vector3.ZERO
	return (_positions[last] - _positions[last - 1]) / (_times[last] - _times[last - 1])
