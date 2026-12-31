class_name Bartender
extends Node3D
## The robot behind the counter. It rides on a rail around the tower of bottles, to whoever has ordered
## something, mixes that and puts it on the counter. Otherwise it polishes glasses.

## A drink is ready for somebody. SpaceBar puts it where it belongs.
signal served(id: int, drink: int, place: Vector3)

const COLORS: Array[String] = ["b8b0a0", "8a8578", "e8e2d2", "c0282c", "8affd8"]
## How far from the middle it rides, and where it puts the glasses.
const RAIL := 1.70
const PUTS_AT := 2.82
## Meters per second, and how close to somebody is close enough, in radians.
const SPEED := 2.6
const CLOSE := 0.05
## Seconds that it takes to mix something, and to put it down.
const MIXING := 2.6
const SERVING := 0.8
const LINES: Array[String] = [
	"Welcome! Everything on the shelf is legal in at least one system.",
	"I have four hands and no patience for bad music. Lucky for them, they are good.",
	"The mustache is standard equipment. The charm costs extra.",
	"No tabs. The last one that I kept was older than the language that it was written in.",
	"Your captain can look for work over there, on the board. I only pour.",
	"The last crew that sat here left without paying. I still have their pilot's hat.",
	"I was a mining robot once. Same work, really. People come with a hole, and I fill it.",
	"Please do not feed the mushroom. It is not a decoration.",
]

## Orders that it has not taken care of yet: [who, which drink, at which angle].
var orders: Array[Array] = []
## Where somebody is standing whom it can look at, or nowhere.
var visitor := Vector3.INF

var _angle := PI / 2.0
var _speed := 0.0
var _busy := 0.0
var _order: Array = []
var _look := Vector2.ZERO
var _blink := 2.0
var _paint: ShaderMaterial
var _skeleton: Skeleton3D
var _shaker: MeshInstance3D
var _bones := {}


func _ready() -> void:
	var model := Folk.model_of("BartenderBones").duplicate()
	add_child(model)
	_skeleton = model if model is Skeleton3D else model.find_children("*", "Skeleton3D", true, false)[0]
	_paint = Folk.painted(COLORS)
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		part.material_override = _paint
		part.custom_aabb = AABB(Vector3(-0.9, -0.1, -0.9), Vector3(1.8, 2.3, 1.8))
	for i in _skeleton.get_bone_count():
		_bones[_skeleton.get_bone_name(i)] = i
	_shaker = Folk.make_thing("Mug", ["b8b0a0", "8a8578", "e8e2d2", "c0282c", "ffd27a"])
	_hold(_shaker, "GripA", Vector3(0, -0.17, 0))
	var glass := Folk.make_thing("Glass", ["c0d0e0", "a0b0c0", "ff4070", "ffe060", "b8e8ff"])
	_hold(glass, "GripB", Vector3(0, -0.17, 0))


func _hold(thing: Node3D, bone: String, at: Vector3) -> void:
	var hand := BoneAttachment3D.new()
	_skeleton.add_child(hand)
	hand.bone_idx = _bones[bone]
	hand.add_child(thing)
	thing.position = at


## Somebody at this place in the room wants something.
func take_order(id: int, drink: int, place: Vector3) -> void:
	orders.append([id, drink, _angle_to(place)])


func _angle_to(place: Vector3) -> float:
	var way := place - BarPlan.spot(BarPlan.PLAN.data.counter)
	return atan2(way.z, way.x)


func is_busy() -> bool:
	return not _order.is_empty()


func update(delta: float, time: float) -> void:
	if _order.is_empty() and not orders.is_empty():
		_order = orders.pop_front()
		_busy = 0.0
	# To the customer, or slowly back and forth when there is none.
	var goal: float = _order[2] if _order else PI / 2.0 + 0.9 * sin(time * 0.11) + 0.5 * sin(time * 0.23)
	var off := wrapf(goal - _angle, -PI, PI)
	var top := (SPEED if _order else 0.45) / RAIL
	_speed = move_toward(_speed, clampf(off * 3.5, -top, top), delta * 6.0)
	_angle = wrapf(_angle + _speed * delta, -PI, PI)
	var out := Vector3(cos(_angle), 0.0, sin(_angle))
	position = BarPlan.spot(BarPlan.PLAN.data.counter) + out * RAIL
	basis = Basis.looking_at(out)
	var is_there := absf(off) < CLOSE
	if _order and is_there:
		var before := _busy
		_busy += delta
		if before < 0.05 and _busy >= 0.05:
			Sfx.play("beep", -9.0)
		if before < 0.5 and _busy >= 0.5:
			Sfx.play("pour", -9.0)
		if before < MIXING and _busy >= MIXING:
			served.emit(_order[0], _order[1], position + out * (PUTS_AT - RAIL) + Vector3.UP * 1.085)
			Sfx.play("glass", -8.0)
		if _busy > MIXING + SERVING:
			_order = []
	_move_arms(time, delta)
	_show_face(time, delta)


func _bend(bone: String, x: float, y := 0.0, z := 0.0) -> void:
	_skeleton.set_bone_pose_rotation(_bones[bone], Quaternion.from_euler(Vector3(x, y, z)))


func _move_arms(time: float, _delta: float) -> void:
	var lean := clampf(_speed * 0.10, -0.2, 0.2)
	_bend("Body", 0.03 * sin(time * 1.3), 0.0, lean)
	var mix := smoothstep(0.15, 0.5, _busy) * (1.0 - smoothstep(MIXING - 0.4, MIXING, _busy)) if _order else 0.0
	var give := smoothstep(MIXING - 0.4, MIXING - 0.1, _busy) * (1.0 - smoothstep(MIXING + 0.1, MIXING + SERVING, _busy)) if _order else 0.0
	var polish := 1.0 - maxf(mix, give)
	var shake := sin(time * 26.0) * mix
	# One hand turns the cloth in the glass that the other one holds.
	_bend("ArmA", 0.72 * polish + (1.35 + 0.16 * shake) * mix + 0.75 * give, 0.0, -0.10 + 0.30 * polish)
	_bend("ForeA", (1.25 + 0.10 * sin(time * 5.0)) * polish + (1.15 + 0.30 * shake) * mix + 0.35 * give, 0.55 * polish)
	_bend("ArmB", 0.72 * polish + 0.70 * mix + 0.95 * give, 0.0, 0.10 - 0.30 * polish)
	_bend("ForeB", (1.25 + 0.10 * cos(time * 5.0)) * polish + 1.10 * mix + 0.45 * give, -0.55 * polish)
	# The other two never stop: they reach for bottles, or rest at its sides.
	_bend("ArmC", -0.35 + 0.25 * sin(time * 0.8) + 0.9 * mix, 0.0, -0.45 - 0.9 * mix * maxf(0.0, sin(time * 3.0)))
	_bend("ForeC", 0.55 + 0.35 * sin(time * 1.1) + 0.6 * mix)
	_bend("ArmD", -0.30 + 0.25 * sin(time * 0.7 + 2.0) + 0.9 * mix, 0.0, 0.45 + 0.9 * mix * maxf(0.0, sin(time * 3.0 + 1.5)))
	_bend("ForeD", 0.60 + 0.35 * cos(time * 0.9) + 0.6 * mix)


func _show_face(time: float, delta: float) -> void:
	var wish := Vector2(0.7 * sin(time * 0.41), 0.15 * sin(time * 0.6))
	if visitor != Vector3.INF:
		var way := global_basis.inverse() * (visitor - global_position - Vector3.UP * 1.6)
		wish = Vector2(atan2(-way.x, -way.z), atan2(way.y, Vector2(way.x, way.z).length()))
	wish = wish.clamp(Vector2(-1.5, -0.4), Vector2(1.5, 0.5))
	_look = _look.lerp(wish, 1.0 - exp(-6.0 * delta))
	_bend("Head", _look.y * 0.8, _look.x * 0.85, 0.05 * sin(time * 0.9))
	_blink -= delta
	if _blink < -0.16:
		_blink = randf_range(1.5, 5.0)
	var lids := 1.0 if _blink > 0.0 else 0.06
	_paint.set_shader_parameter(&"face", Vector4(clampf(-(wish.x - _look.x) * 2.0, -1.0, 1.0), clampf(_look.y, -0.5, 0.5), lids, 0.9 if visitor != Vector3.INF else 0.45))
