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
@onready var intercom: Intercom = $Intercom
@onready var power: PowerGrid = $PowerGrid
@onready var visuals: ShipVisuals = $Visuals

## All of the above, in tree order.
var systems: Array[ShipSystem] = []
var destroyed := false

var _motion := MotionBuffer.new()


func _ready() -> void:
	for child in get_children():
		if child is ShipSystem:
			systems.append(child)


## Host only, every physics tick.
func simulate(delta: float) -> void:
	if not destroyed:
		for system in systems:
			system.simulate(delta)


# ------------------------------------------------------------------ damage

## Which side of the ship a point in space is on.
func facing_towards(point: Vector3) -> int:
	var local := to_local(point)
	if absf(local.z) >= absf(local.x):
		return FORE if local.z < 0.0 else AFT
	return STARBOARD if local.x > 0.0 else PORT


## Host only. Shields on that side soak up what they can; the rest hits the hull.
func take_damage(amount: float, from: Vector3) -> void:
	if destroyed or Game.current.mission.phase == Mission.Phase.JUMP:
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

## Host only: puts the ship at the start of a new sector.
func arrive() -> void:
	global_transform = Transform3D.IDENTITY
	reset_physics_interpolation()
	for system in systems:
		system.on_new_sector()


## Everyone except the host.
func receive_motion(time: float, new_position: Vector3, rotation_now: Quaternion, new_velocity: Vector3) -> void:
	_motion.push(time, new_position, rotation_now)
	velocity = new_velocity


## Everyone except the host: moves the ship to where it was at `time`.
func follow(time: float) -> void:
	if not _motion.is_empty():
		global_transform = _motion.sample(time)


## Everyone except the host: forgets old positions, for example after a jump.
func clear_motion() -> void:
	_motion.clear()
