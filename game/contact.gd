class_name Contact
extends Node
## Add this to a scene to make it a shared object: the host creates and removes
## it for everyone, its movement is sent over the network, and it shows up on
## the Comms sensors. The game refers to it by `id`.

enum Kind {
	HOSTILE,
	GATE,
	SUPPLY,
	FRIENDLY,  ## Our own torpedoes. Shared, but not shown on sensors.
}

@export var kind := Kind.HOSTILE
@export var display_name := "Contact"
## One line shown to Comms after a successful scan.
@export var description := ""
## Skips scanning: the sensors know what it is straight away.
@export var auto_identify := false
## Turn off for things that never move, to save bandwidth.
@export var moves := true
## Size of the explosion when it is destroyed. Zero for none.
@export var blast := 0.0

var id := 0
## Which scene this came from. See Game.ENTITY_SCENES.
var scene_key := ""
## Extra values the host passed when creating it.
var setup := {}
## Where on the dial Comms has to tune to scan it, 0 to 1.
var frequency := 0.5

var _motion := MotionBuffer.new()

## The object this belongs to.
var body: Node3D:
	get:
		return get_parent() as Node3D

var position: Vector3:
	get:
		return body.global_position


## The position to draw markers at, matching what is on screen this frame.
func screen_position() -> Vector3:
	return body.get_global_transform_interpolated().origin


func velocity() -> Vector3:
	if multiplayer.is_server():
		return body.get(&"velocity") if body is CharacterBody3D else Vector3.ZERO
	return _motion.velocity()


func distance_to_ship() -> float:
	return position.distance_to(Game.current.ship.global_position)


## Everyone except the host: a new position arrived.
func receive_motion(time: float, new_position: Vector3, rotation: Quaternion) -> void:
	_motion.push(time, new_position, rotation)


## Everyone except the host: moves the object to where it was at `time`.
func follow(time: float) -> void:
	if not _motion.is_empty():
		body.global_transform = _motion.sample(time)
