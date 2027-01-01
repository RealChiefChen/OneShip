class_name Contact
extends Node
## Add this to a scene to make it a shared object: the host creates and removes
## it for everyone, its movement is sent over the network, and it shows up on
## the Comms sensors. The game refers to it by `id`.

enum Kind {
	HOSTILE,   ## Attacks the ship. Nobody does that unless the crew has shot at them first.
	GATE,
	SUPPLY,
	FRIENDLY,  ## Our own torpedoes. Shared, but not shown on sensors.
	STATION,
	TITAN,
	CREATURE,  ## The kraken, as long as nobody shoots at it. After that it is hostile.
	NEUTRAL,   ## A ship that minds its own business. The same goes for that.
	NEST,      ## A drone nest. And for that.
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
## How far it reaches from its middle, in meters, for things that are huge. They can be seen
## while their middle is still far away.
@export var reach := 0.0
## About half as wide as the markers around it should be, in meters.
@export var marker_size := 7.0
@export_group("Huge things")
## For titans and the kraken: a line through the middle of them, as seen from themselves, and
## how many meters they reach from it to all sides. The sensors go by this and not by a single
## point, because that can be kilometers away while the rest is right next to the ship.
@export var spine_from := Vector3.ZERO
@export var spine_to := Vector3.ZERO
@export var girth := 0.0

var id := 0
## Which scene this came from. See Game.ENTITY_SCENES.
var scene_key := ""
## Extra values the host passed when creating it. Something that stays where it is in the world
## has its place in here, as `cell` and `inside`. If it flies straight on forever, there is also
## its `course` in meters per second, and `since` when it does that.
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
	return goal()


## Where the ship has to go to get there. For a titan, that is the closest one of its docking bays.
func goal() -> Vector3:
	return (body as Dock).closest_bay().global_position if body is Dock else position


## Gates and stations send out a beacon that can be heard from far away, and so do drone nests, for
## their drones. It does not tell what they are or where they are, that takes a scan.
func is_beacon() -> bool:
	return kind == Kind.GATE or kind == Kind.STATION or body is DroneNest


## Whether it makes sense to aim at it: at ships and their torpedoes, at drone nests, and at the
## kraken. They do not have to be hostile. A titan does not even notice.
func is_target() -> bool:
	return kind in [Kind.HOSTILE, Kind.NEUTRAL, Kind.CREATURE, Kind.NEST] and not body is Titan


## Titans and the kraken. The echo of something that large comes back from far away. It shows
## where it is and how large, but what it is takes a scan as well.
func is_huge() -> bool:
	return girth > 0.0


## Whether it flies straight on. Then everybody can work out where it is, so that is not sent.
func is_drifting() -> bool:
	return setup.has("course")


## Where something is at this time of the mission, if it has a place of its own in the world.
func place_at(time: float) -> Place:
	var place := Place.new(setup.cell, setup.inside)
	return place.after(setup.course, time - setup.since) if is_drifting() else place


func velocity() -> Vector3:
	if is_drifting():
		return setup.course
	if multiplayer.is_server():
		return body.get(&"velocity") if body is CharacterBody3D else Vector3.ZERO
	return _motion.velocity()


func distance_to_ship() -> float:
	return goal().distance_to(Game.current.ship.global_position)


## How far away the closest part of it is. That only makes a difference for huge things.
func gap_to_ship() -> float:
	if not is_huge():
		return distance_to_ship()
	var ship := Game.current.ship.global_position
	var there := body.global_transform
	return maxf(0.0, Geometry3D.get_closest_point_to_segment(ship, there * spine_from, there * spine_to).distance_to(ship) - girth)


## The middle of something huge, and how long all of it is.
func middle() -> Vector3:
	return body.global_transform * ((spine_from + spine_to) / 2.0)


func length() -> float:
	return spine_from.distance_to(spine_to) + 2.0 * girth


## Whether any of it may be close enough to be seen through the fog.
func is_in_sight() -> bool:
	return position.distance_to(Game.current.ship.global_position) < Universe.SIGHT + reach


## The host, at the start of every physics step, for everything that moves.
func remember() -> void:
	_before = position


## The middle of the scene has moved. See Universe.
func shift(by: Vector3) -> void:
	if setup.has("cell"):  # it has a place of its own in the world
		body.position = Game.current.universe.to_scene(place_at(Game.current.now()))
	else:
		body.position -= by
	body.reset_physics_interpolation()
	Universe.update_physics(body)
	_motion.shift(by)
	_before = position


## Everyone: moves something that flies straight on to where it is at this time.
func drift_to(time: float) -> void:
	body.position = Game.current.universe.to_scene(place_at(time))
	body.force_update_transform()


## Everyone except the host: a new position arrived.
func receive_motion(time: float, new_position: Vector3, rotation: Quaternion) -> void:
	_motion.push(time, new_position, rotation)


## Everyone except the host: moves the object to where it was at `time`.
func follow(time: float) -> void:
	if not _motion.is_empty():
		body.global_transform = _motion.sample(time)
