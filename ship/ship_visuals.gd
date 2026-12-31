class_name ShipVisuals
extends Node3D
## Everything about the ship that is only for show: engine glow, turrets, damage
## and the shield bubble. It reads the ship's systems and never changes them.

const DAMAGE_SHADER := preload("res://assets/shaders/hull_damage.gdshader")
## Model part for each entry in DamageControl.TARGETS.
const PARTS: Array[String] = ["HullFore", "HullAft", "HullPort", "HullStarboard", "EnginePort", "EngineStarboard"]
const FACING_DIRECTIONS: Array[Vector3] = [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]

var _parts: Array[MeshInstance3D] = []
var _overlays: Array[ShaderMaterial] = []
## How much damage each part shows at the moment, from 0 to 1.
var _wear := PackedFloat32Array()
var _glow := PackedFloat32Array([0.0, 0.0])
var _flash := 0.0
var _muzzle_light := 0.0
var _barrel_spin := 0.0

@onready var ship: PlayerShip = get_parent()
@onready var muzzle_flash: MeshInstance3D = $MuzzleFlash
@onready var _exhausts: Array[MeshInstance3D] = [$ExhaustPort, $ExhaustStarboard]
@onready var _bubble: MeshInstance3D = $ShieldBubble
@onready var _barrels: Node3D = $Minigun.find_child("Barrels")
@onready var _guns: Array[Node3D] = [$TurretDorsal/Model/TurretModel/Gun, $TurretVentral/Model/TurretModel/Gun]


func _ready() -> void:
	for part in PARTS:
		var overlay := ShaderMaterial.new()
		overlay.shader = DAMAGE_SHADER
		_overlays.append(overlay)
		_parts.append($Model.find_child(part))
	_wear.resize(PARTS.size())
	for exhaust in _exhausts:
		exhaust.material_override = exhaust.material_override.duplicate()
	for part: VisualInstance3D in find_children("*", "VisualInstance3D", true, false):
		part.layers = OutlineView.HIDDEN_LAYER
	set_process(not Settings.is_headless())
	set_physics_process(multiplayer.is_server() and not Settings.is_headless())


## The guns move with the ship, so they have to be updated at the same moment it
## is: in the physics step on the host, every frame for everyone else.
func _physics_process(delta: float) -> void:
	_move_guns(delta)


func _process(delta: float) -> void:
	if not multiplayer.is_server():
		_move_guns(delta)

	for i in 2:
		var power := 0.0
		if ship.engines.online[i]:
			power = 0.12 + 0.6 * ship.helm.effort() + (0.5 if ship.helm.boosting else 0.0)
		if _glow[i] != power:
			_glow[i] = move_toward(_glow[i], power, delta * 2.0)
			_exhausts[i].material_override.set_shader_parameter(&"power", _glow[i])

	for i in PARTS.size():
		var wear := snappedf(1.0 - ship.damage_control.health_of(i) / 100.0, 0.001)
		if not is_equal_approx(wear, _wear[i]):
			_wear[i] = wear
			_show_wear(i)

	if _bubble.visible:
		_flash = maxf(0.0, _flash - delta * 2.2)
		_bubble.visible = _flash > 0.0
		_bubble.set_instance_shader_parameter(&"flash", _flash)


## The mini gun has fired a shot.
func flash_minigun() -> void:
	_muzzle_light = 1.0


## Lights up one side of the shield, or a dull red glow if the hit got through.
func flash_shield(facing: int, shielded: bool) -> void:
	_flash = 1.0
	_bubble.visible = true
	_bubble.set_instance_shader_parameter(&"hit_side", FACING_DIRECTIONS[facing])
	_bubble.set_instance_shader_parameter(&"tint", Color(0.35, 0.75, 1.0) if shielded else Color(1.0, 0.35, 0.15))


## The ship as it looks right now, for showing it somewhere else: with its guns, and with its engines off.
func copy() -> Node3D:
	var other := Node3D.new()
	for part: Node3D in [$Model, $TurretDorsal, $TurretVentral, $Minigun]:
		other.add_child(part.duplicate(0))
	for part: VisualInstance3D in other.find_children("*", "VisualInstance3D", true, false):
		part.layers = 1
	return other


## Burns show from 2% damage on. The parts of the ship without any are not covered with anything,
## which would mean drawing them twice.
func _show_wear(part: int) -> void:
	var overlay := _overlays[part] if _wear[part] >= 0.02 else null
	if _parts[part].material_overlay != overlay:
		_parts[part].material_overlay = overlay
	if overlay:
		overlay.set_shader_parameter(&"damage", _wear[part])


func _move_guns(delta: float) -> void:
	_point_turrets()
	_barrel_spin = move_toward(_barrel_spin, 20.0 if ship.minigun.firing else 0.0, delta * 30.0)
	_barrels.rotate_z(_barrel_spin * delta)
	if _muzzle_light > 0.0:
		_muzzle_light = maxf(0.0, _muzzle_light - delta * 11.0)
		muzzle_flash.visible = _muzzle_light > 0.0
		muzzle_flash.scale = Vector3.ONE * (0.5 + 0.7 * _muzzle_light)


func _point_turrets() -> void:
	for i in 2:
		var local := ship.weapons.aim
		if i != ship.weapons.turret:
			local = Vector3.FORWARD  # the turret that is not in use rests
		if i == 1:
			local = Vector3(-local.x, -local.y, local.z)  # mounted upside down
		var yaw := atan2(-local.x, -local.z)
		var pitch := asin(clampf(local.normalized().y, -1.0, 1.0))
		_guns[i].basis = Basis.from_euler(Vector3(pitch, yaw, 0.0))
