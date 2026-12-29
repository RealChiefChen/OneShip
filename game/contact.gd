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
	STATION,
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
## Where it was one physics step ago. Only the host needs this.
var _before := Vector3.ZERO

## The object this belongs to.
var body: Node3D

var position: Vector3:
	get:
		return body.global_position


func _notification(what: int) -> void:
	if what == NOTIFICATION_PARENTED:
		body = get_parent() as Node3D


func _ready() -> void:
	_before = position


## The position to draw markers at, matching what is on screen this frame.
func screen_position() -> Vector3:
	if moves and multiplayer.is_server():
		return _before.lerp(position, Engine.get_physics_interpolation_fraction())
	return position


## Gates and stations send out a beacon that can be heard from far away. It does not
## tell what they are or where they are, that takes a scan.
func is_beacon() -> bool:
	return kind == Kind.GATE or kind == Kind.STATION


func velocity() -> Vector3:
	if multiplayer.is_server():
		return body.get(&"velocity") if body is CharacterBody3D else Vector3.ZERO
	return _motion.velocity()


func distance_to_ship() -> float:
	return position.distance_to(Game.current.ship.global_position)


## The host, at the start of every physics step, for everything that moves.
func remember() -> void:
	_before = position


## The middle of the scene has moved. See Universe.
func shift(by: Vector3) -> void:
	if setup.has("cell"):  # it has a fixed place in the world
		body.position = Game.current.universe.to_scene(Place.new(setup.cell, setup.inside))
	else:
		body.position -= by
	body.reset_physics_interpolation()
	Universe.update_physics(body)
	_motion.shift(by)
	_before = position


## Everyone except the host: a new position arrived.
func receive_motion(time: float, new_position: Vector3, rotation: Quaternion) -> void:
	_motion.push(time, new_position, rotation)


## Everyone except the host: moves the object to where it was at `time`.
func follow(time: float) -> void:
	if not _motion.is_empty():
		body.global_transform = _motion.sample(time)
