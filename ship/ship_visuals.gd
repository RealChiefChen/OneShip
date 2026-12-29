class_name ShipVisuals
extends Node3D
## Everything about the ship that is only for show: engine glow, turrets, damage
## and the shield bubble. It reads the ship's systems and never changes them.

const DAMAGE_SHADER := preload("res://assets/shaders/hull_damage.gdshader")
## Model part for each entry in DamageControl.TARGETS.
const PARTS: Array[String] = ["HullFore", "HullAft", "HullPort", "HullStarboard", "EnginePort", "EngineStarboard"]
const FACING_DIRECTIONS: Array[Vector3] = [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]

var _overlays: Array[ShaderMaterial] = []
var _flash := 0.0
var _muzzle_flash := 0.0
var _barrel_spin := 0.0

@onready var ship: PlayerShip = get_parent()
@onready var _exhausts: Array[MeshInstance3D] = [$ExhaustPort, $ExhaustStarboard]
@onready var _turrets: Array[Node3D] = [$TurretDorsal, $TurretVentral]
@onready var _bubble: MeshInstance3D = $ShieldBubble
@onready var _barrels: Node3D = $Minigun.find_child("Barrels")


func _ready() -> void:
	for part in PARTS:
		var overlay := ShaderMaterial.new()
		overlay.shader = DAMAGE_SHADER
		var mesh: MeshInstance3D = $Model.find_child(part)
		mesh.material_overlay = overlay
		_overlays.append(overlay)
	for exhaust in _exhausts:
		exhaust.material_override = exhaust.material_override.duplicate()
	for part: VisualInstance3D in find_children("*", "VisualInstance3D", true, false):
		part.layers = OutlineView.HIDDEN_LAYER


## The guns move with the ship, so they have to be updated at the same moment it
## is: in the physics step on the host, every frame for everyone else.
func _physics_process(delta: float) -> void:
	if multiplayer.is_server():
		_move_guns(delta)


func _process(delta: float) -> void:
	if not multiplayer.is_server():
		_move_guns(delta)

	for i in 2:
		var power := 0.0
		if ship.engines.online[i]:
			power = 0.12 + 0.6 * absf(ship.helm.push()) + (0.5 if ship.helm.boosting else 0.0)
		var material: ShaderMaterial = _exhausts[i].material_override
		var shown: float = material.get_shader_parameter(&"power")
		material.set_shader_parameter(&"power", move_toward(shown, power, delta * 2.0))

	for i in _overlays.size():
		_overlays[i].set_shader_parameter(&"damage", 1.0 - ship.damage_control.health_of(i) / 100.0)
		_overlays[i].set_shader_parameter(&"heat", ship.engines.heat[i - 4] / 100.0 if i >= 4 else 0.0)

	_flash = maxf(0.0, _flash - delta * 2.2)
	_bubble.visible = _flash > 0.0
	_bubble.set_instance_shader_parameter(&"flash", _flash)


## The mini gun has fired a shot.
func flash_minigun() -> void:
	_muzzle_flash = 1.0


## Lights up one side of the shield, or a dull red glow if the hit got through.
func flash_shield(facing: int, shielded: bool) -> void:
	_flash = 1.0
	_bubble.set_instance_shader_parameter(&"hit_side", FACING_DIRECTIONS[facing])
	_bubble.set_instance_shader_parameter(&"tint", Color(0.35, 0.75, 1.0) if shielded else Color(1.0, 0.35, 0.15))


func _move_guns(delta: float) -> void:
	_point_turrets()
	_barrel_spin = move_toward(_barrel_spin, 20.0 if ship.minigun.firing else 0.0, delta * 30.0)
	_barrels.rotate_z(_barrel_spin * delta)
	_muzzle_flash = maxf(0.0, _muzzle_flash - delta * 11.0)
	$MuzzleFlash.visible = _muzzle_flash > 0.0
	$MuzzleFlash.scale = Vector3.ONE * (0.5 + 0.7 * _muzzle_flash)


func _point_turrets() -> void:
	for i in 2:
		var turret := _turrets[i]
		var local := ship.global_basis.inverse() * ship.weapons.aim
		if i != ship.weapons.turret:
			local = Vector3.FORWARD  # the turret that is not in use rests
		if i == 1:
			local = Vector3(-local.x, -local.y, local.z)  # mounted upside down
		var gun: Node3D = turret.get_node("Model/TurretModel/Gun")
		var yaw := atan2(-local.x, -local.z)
		var pitch := asin(clampf(local.normalized().y, -1.0, 1.0))
		gun.basis = Basis.from_euler(Vector3(pitch, yaw, 0.0))
