class_name Message
extends StreamPeerBuffer
## Packs what has to be sent many times a second into as few bytes as possible.
##
## Godot can send any value by itself, but then it adds what kind of value it is, and more
## digits than anybody could ever see. That is fine for things that only happen now and
## then. Everything else is written into one of these and read again in the same order.

## The longest offset, in meters. Whatever moves is gone when it is farther away than that, see
## Encounters. It is sent in steps of 16 mm, or a bit more if something in config.gd reaches even farther.
const REACH := maxf(16384.0, Encounters.SLEEPS_BEYOND)
## The largest number that fits into 20 bits, and the bits of a number with its sign.
const MOST := 0xFFFFF
const BITS := 0x1FFFFF


static func from(data: PackedByteArray) -> Message:
	var message := Message.new()
	message.data_array = data
	return message


# -------------------------------------------------------------- places and ways

## A place in the world. Only the last digits of its cubic kilometer are sent. That is
## enough, because the other side knows roughly where it must be.
func put_place(place: Place) -> void:
	_put_cell(place.cell)
	put_vector(place.inside)


## `near` is any place that is less than 30,000 km away.
func get_place(near: Place) -> Place:
	var cell := _get_cell(near.cell)
	return Place.new(cell, get_vector())


## The same, but only good to 2 cm. For shots and sparks.
func put_rough_place(place: Place) -> void:
	_put_cell(place.cell)
	for axis in 3:
		put_u16(mini(roundi(place.inside[axis] / Place.KILOMETER * 0xFFFF), 0xFFFF))


func get_rough_place(near: Place) -> Place:
	var cell := _get_cell(near.cell)
	return Place.new(cell, Vector3(get_u16(), get_u16(), get_u16()) / 0xFFFF * Place.KILOMETER)


## The way from the ship to something around it.
func put_offset(offset: Vector3) -> void:
	var steps := (offset / REACH).limit_length(1.0) * MOST
	put_64((roundi(steps.x) & BITS) | (roundi(steps.y) & BITS) << 21 | (roundi(steps.z) & BITS) << 42)


func get_offset() -> Vector3:
	var packed := get_64()
	return Vector3(_signed(packed), _signed(packed >> 21), _signed(packed >> 42)) / MOST * REACH


func put_vector(vector: Vector3) -> void:
	put_float(vector.x)
	put_float(vector.y)
	put_float(vector.z)


func get_vector() -> Vector3:
	return Vector3(get_float(), get_float(), get_float())


# ------------------------------------------------------------------- rotations

## Which way our own ship is facing. The whole view turns with it, so this is very exact.
func put_rotation(rotation: Quaternion) -> void:
	put_64(_pack_rotation(rotation, 20))


func get_rotation() -> Quaternion:
	return _unpack_rotation(get_64(), 20)


## Good to a tenth of a degree. For everything else.
func put_rough_rotation(rotation: Quaternion) -> void:
	put_u32(_pack_rotation(rotation, 10))


func get_rough_rotation() -> Quaternion:
	return _unpack_rotation(get_u32(), 10)


## The largest of the four numbers is left out, because the other three tell what it is.
func _pack_rotation(rotation: Quaternion, bits: int) -> int:
	var parts := Vector4(rotation.x, rotation.y, rotation.z, rotation.w)
	var largest := parts.abs().max_axis_index()
	if parts[largest] < 0.0:
		parts = -parts  # which is the same rotation
	var packed := largest
	for i in 4:
		if i != largest:
			packed = packed << bits | clampi(roundi((parts[i] / sqrt(2.0) + 0.5) * ((1 << bits) - 1)), 0, (1 << bits) - 1)
	return packed


func _unpack_rotation(packed: int, bits: int) -> Quaternion:
	var parts := Vector4.ZERO
	var largest := packed >> bits * 3
	for i in [3, 2, 1, 0]:
		if i != largest:
			parts[i] = (float(packed & ((1 << bits) - 1)) / ((1 << bits) - 1) - 0.5) * sqrt(2.0)
			packed >>= bits
	parts[largest] = sqrt(maxf(0.0, 1.0 - parts.length_squared()))
	return Quaternion(parts.x, parts.y, parts.z, parts.w).normalized()


# ---------------------------------------------------------------- other values

## Any value. Whoever reads it has to know its type.
func put_value(value: Variant) -> void:
	match typeof(value):
		TYPE_BOOL:
			put_u8(int(value))
		TYPE_INT:
			put_32(value)
		TYPE_FLOAT:
			put_float(value)
		TYPE_VECTOR3:
			put_vector(value)
		TYPE_PACKED_BYTE_ARRAY:
			put_u8(value.size())
			put_data(value)
		TYPE_PACKED_INT32_ARRAY:
			put_u8(value.size())
			for number: int in value:
				put_32(number)
		TYPE_PACKED_FLOAT32_ARRAY:
			put_u8(value.size())
			for number: float in value:
				put_float(number)
		_:
			put_var(value)


func get_value(type: int) -> Variant:
	match type:
		TYPE_BOOL:
			return get_u8() != 0
		TYPE_INT:
			return get_32()
		TYPE_FLOAT:
			return get_float()
		TYPE_VECTOR3:
			return get_vector()
		TYPE_PACKED_BYTE_ARRAY:
			return PackedByteArray(get_data(get_u8())[1])
		TYPE_PACKED_INT32_ARRAY:
			var whole := PackedInt32Array()
			for i in get_u8():
				whole.append(get_32())
			return whole
		TYPE_PACKED_FLOAT32_ARRAY:
			var broken := PackedFloat32Array()
			for i in get_u8():
				broken.append(get_float())
			return broken
		_:
			return get_var()


func _put_cell(cell: Vector3i) -> void:
	put_u16(cell.x & 0xFFFF)
	put_u16(cell.y & 0xFFFF)
	put_u16(cell.z & 0xFFFF)


func _get_cell(near: Vector3i) -> Vector3i:
	var way := Vector3i.ZERO
	for axis in 3:
		way[axis] = (get_u16() - near[axis] + 0x8000 & 0xFFFF) - 0x8000
	return near + way


## A number of 21 bits with its sign.
static func _signed(packed: int) -> int:
	return ((packed & BITS) ^ 0x100000) - 0x100000
