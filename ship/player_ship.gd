class_name PlayerShip
extends CharacterBody3D
## The crew's ship. Each of its systems is a child node with its own script in
## ship/systems, grouped by the station that runs it.

## Something hit us. Emitted for every player, so that screens can shake.
signal was_hit(facing: int, shielded: bool, amount: float)

## The four sides of the ship. Shields and hull sections are numbered the same way.
enum { FORE, AFT, PORT, STARBOARD }

const FACING_NAMES: Array[String] = ["Fore", "Aft", "Port", "Starboard"]

@onready var helm: Helm = $Helm
@onready var minigun: Minigun = $Minigun
@onready var weapons: Weapons = $Weapons
@onready var shields: Shields = $Shields
@onready var damage_control: DamageControl = $DamageControl
@onready var engines: Engines = $Engines
@onready var sensors: Sensors = $Sensors
@onready var hyperdrive: Hyperdrive = $Hyperdrive
@onready var power: PowerGrid = $PowerGrid
@onready var visuals: ShipVisuals = $Visuals

## All of the above, in tree order.
var systems: Array[ShipSystem] = []
var destroyed := false

var _motion := MotionBuffer.new()
## Where the ship was one physics step ago. Only the host needs this.
var _before := Transform3D.IDENTITY


func _ready() -> void:
	for child in get_children():
		if child is ShipSystem:
			systems.append(child)


## Host only, every physics tick. While a station has the ship, it does not fly by itself.
func simulate(delta: float) -> void:
	if not destroyed:
		for system in systems:
			if system != helm or not Game.current.mission.is_docked():
				system.simulate(delta)


## Host only: a space station repairs everything.
func service() -> void:
	for system in systems:
		system.on_docked()


# ------------------------------------------------------------------ damage

## Which side of the ship a point in space is on.
func facing_towards(point: Vector3) -> int:
	var local := to_local(point)
	if absf(local.z) >= absf(local.x):
		return FORE if local.z < 0.0 else AFT
	return STARBOARD if local.x > 0.0 else PORT


## Host only. Shields on that side soak up what they can; the rest hits the hull.
func take_damage(amount: float, from: Vector3) -> void:
	if destroyed or Game.current.mission.is_safe():
		return
	amount *= Game.current.mission.damage_scale()
	var facing := facing_towards(from)
	var leaked := shields.absorb(facing, amount)
	damage_control.damage(facing, leaked)
	power.surge(leaked)
	if facing == AFT:
		engines.shake_up(leaked)
	Game.current.broadcast(self, &"_on_hit", [facing, leaked < amount * 0.5, amount])
	if damage_control.is_ship_lost():
		Game.current.broadcast(self, &"_on_destroyed", [])
		Game.current.mission.ship_lost()


@rpc("authority", "reliable")
func _on_hit(facing: int, shielded: bool, amount: float) -> void:
	Sfx.play("shield_hit" if shielded else "hull_hit", -6.0 if shielded else 0.0)
	visuals.flash_shield(facing, shielded)
	was_hit.emit(facing, shielded, amount)


@rpc("authority", "reliable")
func _on_destroyed() -> void:
	destroyed = true
	visuals.hide()
	Game.current.effects.show_explosion(global_position, 26.0)
	Sfx.play("explosion", 4.0, 0.7)


# --------------------------------------------------------------- movement

## What to draw this frame: somewhere between the last two physics steps.
func shown() -> Transform3D:
	if multiplayer.is_server():
		return _before.interpolate_with(global_transform, Engine.get_physics_interpolation_fraction())
	return global_transform


## The host, at the start of every physics step.
func remember() -> void:
	_before = global_transform


## Everyone: the ship appears somewhere else.
func arrive(there: Transform3D) -> void:
	_motion.clear()
	global_transform = there
	reset_physics_interpolation()
	force_update_transform()
	_before = there
	if multiplayer.is_server():
		for system in systems:
			system.on_arrival()


## The middle of the scene has moved. See Universe.
func shift(by: Vector3) -> void:
	global_position -= by
	reset_physics_interpolation()
	force_update_transform()
	_motion.shift(by)
	_before = global_transform


## Everyone except the host.
func receive_motion(time: float, new_position: Vector3, rotation_now: Quaternion, new_velocity: Vector3) -> void:
	_motion.push(time, new_position, rotation_now)
	velocity = new_velocity


## Everyone except the host: moves the ship to where it was at `time`.
func follow(time: float) -> void:
	if not _motion.is_empty():
		global_transform = _motion.sample(time)
