class_name Folk
extends Node3D
## Somebody in the space bar: an alien, or a member of our own crew.
##
## All of them have the same bones, see tools/build_folk.py, so everybody can do everything: sit, drink,
## talk, dance, play an instrument or walk around. How they move follows from the time alone, so it is
## the same for every player who is looking.

enum Doing { STAND, STOOL, BOOTH, DANCE, DRUMS, KEYS, HORN, WALK }
enum { HIPS, SPINE, CHEST, NECK, HEAD, ARM_L, FORE_L, HAND_L, ARM_R, FORE_R, HAND_R, LEG_L, SHIN_L, FOOT_L, LEG_R, SHIN_R, FOOT_R, JAW, FEEL_L, FEEL_R }

const BONES: Array[StringName] = [
	&"Hips", &"Spine", &"Chest", &"Neck", &"Head", &"ArmL", &"ForeL", &"HandL", &"ArmR", &"ForeR", &"HandR",
	&"LegL", &"ShinL", &"FootL", &"LegR", &"ShinR", &"FootR", &"Jaw", &"FeelL", &"FeelR",
]
const MODELS := preload("res://assets/models/bar_folk.glb")
const SHADER := preload("res://assets/shaders/bar_folk.gdshader")
## Those who are not from Earth.
const ALIENS: Array[String] = ["Grey", "Brute", "Toad", "Mantis", "Mushroom", "Squid", "Furry", "Crystal", "Jelly"]

## The colors of every species, a few sets for each: skin, second skin, cloth, second cloth, eyes that glow.
const LOOKS := {
	"Grey": [["8fa3a0", "6f8f9a", "5b2f6b", "c08a3a", "9fe8ff"], ["b9a58f", "8f6f5a", "1f4a5a", "b04a2a", "ffd27a"], ["7f93b5", "4f6fa5", "7a2430", "c9a24a", "b0fff0"]],
	"Brute": [["7a5a48", "b59a7a", "3f5a3a", "3a3230", "ffb347"], ["5a6a78", "9aa5a8", "7a3a22", "2f2f38", "ff5a3a"], ["8a4a3a", "c9a080", "2f3f5f", "33302c", "ffe066"]],
	"Toad": [["5f8f3a", "d8c98a", "a8562a", "4a3a2a", "ffc12e"], ["3a8f83", "d9d2a5", "7a2f55", "3a2f2f", "ff8a3a"], ["a5762f", "e6d3a0", "2f5a7a", "3a2f2a", "9aff5a"]],
	"Mantis": [["5f9a3f", "c9d86a", "3a5a2a", "2f3a20", "ff4a6a"], ["8a5a2f", "e0b060", "5a3a20", "3a2a1a", "4affd0"], ["4a7a9a", "a5d5e0", "2f4a5a", "1f2f3a", "ffb84a"]],
	"Mushroom": [["b5382f", "e6d8b8", "2f6a5a", "3a2f2a", "fff0a8"], ["5a3f9a", "d8d0e0", "a86a2a", "2f2a3a", "8affea"], ["2f7a8a", "e0dcc5", "8a2f4a", "2a3033", "ffb0f0"]],
	"Squid": [["6a4f8a", "c08ab0", "2a2f4a", "8a3a3a", "ffe27a"], ["3f7a7a", "9ad0b5", "4a2430", "b08a3a", "ff7a5a"], ["8a4a55", "e0a080", "20403a", "7a6a3a", "9affc0"]],
	"Furry": [["9a6a3a", "e0c8a0", "b03a3a", "3a2a20", "7ae0ff"], ["7a7f8a", "e0e0e5", "2f6aa5", "2a2a30", "ffcf5a"], ["5a3a30", "d0a585", "c9922f", "2a2020", "a5ff7a"]],
	"Crystal": [["4a4f5a", "6a7080", "3a3a3a", "2a2a2a", "4ad8ff"], ["5a4538", "7a6350", "3a3a3a", "2a2a2a", "ff9a3a"], ["3f4a45", "5f7065", "3a3a3a", "2a2a2a", "c06aff"]],
	"Jelly": [["7a5fc0", "ff9ae0", "3a3a5a", "2a2a3a", "ffc8f5"], ["3f8fb0", "a5ffe5", "2a4a5a", "2a2a3a", "c8fff5"], ["c0705a", "ffd9a0", "5a3a3a", "2a2a3a", "fff0c0"]],
	"Crew": [["8a7a70", "8a7a70", "c8ccd2", "4a90d0", "9fe8ff"]],
}
const LEATHER := "2b2420"
const METAL := "a8a39a"
## Seconds between two sips, and how long one takes.
const THIRST := Vector2(8.0, 15.0)
const SIP := 3.4
## How far somebody can turn the head to look at us, in radians, and up to which distance they do.
const NECK_TURN := Vector2(1.15, 0.5)
const NOTICES_WITHIN := 3.6

var species := "Grey"
var doing := Doing.STAND
## Makes everybody a little different.
var number := 0
## How high the seat is, for those who sit.
var seat := 0.0
## How fast somebody walks, in meters per second, and how far they look up.
var pace := 0.0
var looks_up := 0.0
## Raises an arm to wave, from 0 to 1.
var waving := 0.0
## Players look where they want, and drink when they want.
var faces_ahead := false
var sips := false
## What everybody around the table does: who talks, and to whom. Points in the bar, or nowhere.
var looks_at := Vector3.INF
var is_talking := false
## The point that is worth a look because somebody is there, or nowhere.
var visitor := Vector3.INF
## What they have in the right hand.
var held: Node3D

var paint := ShaderMaterial.new()
var skeleton: Skeleton3D

var _bones := PackedInt32Array()
var _rest := PackedVector3Array()
var _turns: Array[Quaternion] = []
var _look := Vector2.ZERO
var _steps := 0.0
var _talk := 0.0
var _sip := 0.0

static var _shapes := {}


## `look` picks one of the sets of colors.
static func make(new_species: String, look := 0) -> Folk:
	var folk := Folk.new()
	folk.species = new_species
	folk._build(look)
	return folk


## One of the smaller things in the model, like a glass, with colors of its own: the same five as in LOOKS,
## and maybe one for its metal.
static func make_thing(name_: String, tints: Array) -> MeshInstance3D:
	var thing := model_of(name_).duplicate() as MeshInstance3D
	thing.transform = Transform3D.IDENTITY
	thing.material_override = painted(tints)
	return thing


static func model_of(name_: String) -> Node:
	if _shapes.is_empty():
		var all := MODELS.instantiate()
		for child in all.get_children():
			_shapes[str(child.name)] = child
			all.remove_child(child)
		all.free()
	return _shapes[name_]


## Forgets the models. Nobody needs them when the bar is closed.
static func forget_shapes() -> void:
	for shape: Node in _shapes.values():
		shape.free()
	_shapes.clear()


static func painted(tints: Array) -> ShaderMaterial:
	var paint_ := ShaderMaterial.new()
	paint_.shader = SHADER
	var list := PackedVector4Array()
	# How much each of them shines: skin, second skin, cloth, second cloth, leather, metal, eyes, light, face.
	var shine: Array[float] = [0.25, 0.25, 0.0, 0.0, 0.35, 0.75, 1.0, 0.0, 0.0]
	var all: Array = [tints[0], tints[1], tints[2], tints[3], LEATHER, tints[5] if tints.size() > 5 else METAL, "050507", tints[4], tints[4]]
	for i in all.size():
		var color := Color(all[i] as String).srgb_to_linear()
		list.append(Vector4(color.r, color.g, color.b, shine[i]))
	paint_.set_shader_parameter(&"paints", list)
	BarPlan.light(paint_)
	return paint_


func _build(look: int) -> void:
	var looks: Array = LOOKS[species]
	paint = painted(looks[posmod(look, looks.size())])
	var model := model_of(species + "Bones").duplicate()
	add_child(model)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0] if not model is Skeleton3D else model
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		part.material_override = paint
		part.custom_aabb = AABB(Vector3(-1.2, -0.6, -1.2), Vector3(2.4, 3.4, 2.4))
	for bone in BONES:
		_bones.append(skeleton.find_bone(bone))
		_rest.append(skeleton.get_bone_rest(_bones[-1]).origin)
		_turns.append(Quaternion.IDENTITY)


## Puts something into the right hand, or takes it away for null.
func hold(thing: Node3D) -> void:
	if held:
		held.get_parent().queue_free()
	held = thing
	if thing:
		attach(thing, HAND_R, Vector3(0, -0.10, -0.055))


## Lets something move along with a part of the body.
func attach(thing: Node3D, bone: int, at := Vector3.ZERO, turn := Vector3.ZERO) -> void:
	var holder := BoneAttachment3D.new()
	skeleton.add_child(holder)
	holder.bone_idx = _bones[bone]
	holder.add_child(thing)
	thing.position = at
	thing.rotation = turn


## Changes one of the paints: 0 to 7 for skin, second skin, cloth, second cloth, leather, metal, eyes and lights.
func tint(row: int, color: Color) -> void:
	var list: PackedVector4Array = paint.get_shader_parameter(&"paints")
	color = color.srgb_to_linear()
	list[row] = Vector4(color.r, color.g, color.b, list[row].w)
	paint.set_shader_parameter(&"paints", list)


# ------------------------------------------------------------------- moving

## Some number between -1 and 1 that wanders around slowly.
func _drift(time: float, which: float) -> float:
	var t := time * 0.31 + number * 7.13 + which * 3.7
	return (sin(t) + sin(t * 1.73 + 1.3) + sin(t * 0.47 + 4.1)) / 3.0


func _bend(bone: int, x: float, y := 0.0, z := 0.0) -> void:
	_turns[bone] = Quaternion.from_euler(Vector3(x, y, z))


## Moves to where everybody is at this time. `beat` is the time of the music.
func pose(time: float, beat: float, delta: float) -> void:
	for i in _turns.size():
		_turns[i] = Quaternion.IDENTITY
	var hips := Vector3.ZERO
	var breath := sin(time * 1.5 + number)
	var wish := Vector2(_drift(time, 1.0) * 0.55, _drift(time, 2.0) * 0.14 + looks_up)
	_talk = move_toward(_talk, float(is_talking), delta * 3.0)
	_bend(SPINE, 0.02 * breath)
	_bend(ARM_L, 0.06, 0.0, -0.10)
	_bend(ARM_R, 0.06, 0.0, 0.10)
	_bend(FORE_L, 0.25)
	_bend(FORE_R, 0.25)
	match doing:
		Doing.STAND:
			var lean := _drift(time, 3.0)
			hips = Vector3(lean * 0.03, 0.0, 0.0)
			_bend(HIPS, 0.0, lean * 0.12, lean * 0.03)
			_bend(LEG_L, 0.03, 0.0, -0.03 - lean * 0.05)
			_bend(LEG_R, 0.03, 0.0, 0.03 - lean * 0.05)
		Doing.STOOL, Doing.BOOTH:
			hips.y = seat + 0.10 - _rest[HIPS].y
			var is_low := doing == Doing.BOOTH
			_bend(HIPS, 0.03 if is_low else -0.05)
			_bend(SPINE, (0.06 if is_low else -0.10) + 0.02 * breath)
			var up := 1.45 if is_low else 1.15
			var swing := 0.05 * sin(time * 1.9 + number) * float(number % 3 == 0)
			_bend(LEG_L, up, 0.0, -0.14)
			_bend(LEG_R, up, 0.0, 0.14)
			_bend(SHIN_L, -up + 0.02 + swing)
			_bend(SHIN_R, -up - 0.05 - swing)
			_bend(ARM_L, 0.62, 0.0, -0.22)
			_bend(FORE_L, 0.95, 0.35)
		Doing.DANCE:
			hips = _dance(beat)
		Doing.DRUMS:
			hips.y = seat + 0.10 - _rest[HIPS].y
			_bend(LEG_L, 1.35, 0.0, -0.35)
			_bend(LEG_R, 1.35 - 0.10 * _hit(beat, 0.0), 0.0, 0.35)
			_bend(SHIN_L, -1.25)
			_bend(SHIN_R, -1.25)
			_drum(beat)
			wish = Vector2(0.25 * sin(beat * PI / 4.0), -0.12 + 0.12 * _hit(beat, 0.0))
		Doing.KEYS:
			var left := _hit(beat * 1.0, 0.5)
			var right := _hit(beat * 2.0, 0.0)
			_bend(ARM_L, 0.75, -0.25 + 0.15 * sin(beat * 0.79), -0.25)
			_bend(FORE_L, 0.85 - 0.16 * left)
			_bend(ARM_R, 0.75, 0.25 + 0.22 * sin(beat * 1.31), 0.25)
			_bend(FORE_R, 0.85 - 0.16 * right)
			_bend(SPINE, 0.10 + 0.05 * _hit(beat, 0.0), 0.08 * sin(beat * PI / 2.0))
			hips.y = -0.02 * _hit(beat, 0.0)
			wish = Vector2(0.3 * sin(beat * 0.4), -0.25)
		Doing.HORN:
			var sway := sin(beat * PI / 2.0)
			_bend(HIPS, 0.0, 0.10 * sway, 0.05 * sway)
			_bend(SPINE, -0.08 - 0.08 * sin(beat * PI / 4.0), 0.0, -0.05 * sway)
			_bend(ARM_L, 0.95, -0.35, -0.05)
			_bend(FORE_L, 1.15, 0.45)
			_bend(ARM_R, 0.95, 0.30, 0.05)
			_bend(FORE_R, 1.15, -0.35)
			_bend(LEG_L, 0.05, 0.0, -0.10 - 0.05 * sway)
			_bend(LEG_R, 0.05, 0.0, 0.10 - 0.05 * sway)
			wish = Vector2(0.0, 0.06 * sway)
		Doing.WALK:
			hips = _walk(delta)
	if doing in [Doing.STAND, Doing.STOOL, Doing.BOOTH, Doing.WALK]:
		_talk_with_hands(time)
		if held:
			wish.y += _drink(time)
		if waving > 0.0:
			_bend(ARM_R, 0.35 * waving, 0.0, 2.45 * waving + 0.1 * (1.0 - waving))
			_bend(FORE_R, 0.25, 0.0, waving * (0.25 + 0.45 * sin(time * 11.0)))
	_look_around(wish, delta)
	# Whatever is on top of the head follows a little later.
	_bend(FEEL_L, 0.10 * _drift(time, 5.0) + 0.10 * sin(beat * PI) * float(doing >= Doing.DANCE and doing <= Doing.HORN), 0.0, 0.14 * _drift(time * 1.7, 6.0))
	_bend(FEEL_R, 0.10 * _drift(time, 7.0) + 0.10 * sin(beat * PI + 0.6) * float(doing >= Doing.DANCE and doing <= Doing.HORN), 0.0, -0.14 * _drift(time * 1.7, 8.0))
	_bend(JAW, -0.05 + 0.03 * breath - _talk * 0.22 * absf(sin(time * 9.0 + number) * sin(time * 5.3)))
	if species == "Jelly":
		hips = _float(time, beat)
	skeleton.set_bone_pose_position(_bones[HIPS], _rest[HIPS] + hips)
	for i in _turns.size():
		if i != HAND_L and i != FOOT_L and i != FOOT_R:
			skeleton.set_bone_pose_rotation(_bones[i], _turns[i])


## 1 at the moment of every beat, and then less.
static func _hit(beat: float, off: float) -> float:
	return exp(-5.0 * fposmod(beat + off, 1.0))


func _dance(beat: float) -> Vector3:
	var style := number % 3
	var bounce := absf(sin(beat * PI))
	var side := sin(beat * PI)
	var slow := sin(beat * PI / 2.0)
	_bend(HIPS, 0.0, 0.35 * slow, 0.12 * side)
	_bend(SPINE, 0.06, -0.20 * slow, -0.14 * side)
	_bend(CHEST, 0.0, -0.15 * slow, -0.08 * side)
	_bend(LEG_L, 0.30 * bounce + 0.10, 0.0, -0.10 - 0.10 * side)
	_bend(LEG_R, 0.30 * bounce + 0.10, 0.0, 0.10 - 0.10 * side)
	_bend(SHIN_L, -0.55 * bounce - 0.10)
	_bend(SHIN_R, -0.55 * bounce - 0.10)
	match style:
		0:  # both arms in the air
			_bend(ARM_L, 0.2, 0.0, -2.5 - 0.25 * side)
			_bend(ARM_R, 0.2, 0.0, 2.5 - 0.25 * side)
			_bend(FORE_L, 0.3, 0.0, 0.5 * side)
			_bend(FORE_R, 0.3, 0.0, 0.5 * side)
		1:  # elbows
			_bend(ARM_L, 0.5 + 0.6 * side, 0.0, -0.45)
			_bend(ARM_R, 0.5 - 0.6 * side, 0.0, 0.45)
			_bend(FORE_L, 1.7)
			_bend(FORE_R, 1.7)
		_:  # one arm at a time
			var turn := smoothstep(-0.3, 0.3, sin(beat * PI / 4.0))
			_bend(ARM_L, 0.4, 0.0, -0.5 - 2.0 * turn)
			_bend(ARM_R, 0.4, 0.0, 0.5 + 2.0 * (1.0 - turn))
			_bend(FORE_L, 0.8 + 0.5 * side)
			_bend(FORE_R, 0.8 - 0.5 * side)
	return Vector3(0.05 * side, -0.055 * bounce - 0.01, 0.0)


func _drum(beat: float) -> void:
	var left := _hit(beat, 0.5)
	var right := _hit(beat * 2.0, 0.0)
	var turn := sin(beat * PI / 4.0)
	_bend(SPINE, 0.08 + 0.04 * left, 0.15 * turn)
	_bend(ARM_L, 0.72, -0.15 + 0.35 * turn, -0.22)
	_bend(FORE_L, 1.30 - 0.60 * left)
	_bend(ARM_R, 0.72, 0.15 + 0.35 * turn, 0.22)
	_bend(FORE_R, 1.30 - 0.50 * right)
	_bend(HAND_R, 0.30 - 0.5 * right)


func _walk(delta: float) -> Vector3:
	# Short legs have to take more steps.
	var long_ := maxf(0.25, _rest[HIPS].y)
	_steps += delta * pace / long_ * 2.6
	var share := clampf(pace / 1.2, 0.0, 1.0)
	var run := clampf((pace - 2.5) / 2.5, 0.0, 1.0)
	var swing := sin(_steps) * lerpf(0.50, 0.85, run) * share
	_bend(HIPS, -0.05 * share - 0.10 * run, 0.10 * swing)
	_bend(SPINE, -0.02, -0.16 * swing)
	_bend(LEG_L, swing)
	_bend(LEG_R, -swing)
	_bend(SHIN_L, -maxf(0.0, cos(_steps)) * lerpf(0.75, 1.35, run) * share - 0.06)
	_bend(SHIN_R, -maxf(0.0, -cos(_steps)) * lerpf(0.75, 1.35, run) * share - 0.06)
	_bend(ARM_L, -swing * 0.75 + 0.05, 0.0, -0.10)
	_bend(ARM_R, swing * 0.75 + 0.05, 0.0, 0.10)
	_bend(FORE_L, 0.30 + 0.9 * run)
	_bend(FORE_R, 0.30 + 0.9 * run)
	return Vector3(0.0, -0.035 * absf(sin(_steps)) * share, 0.0)


func _talk_with_hands(time: float) -> void:
	if _talk <= 0.0:
		return
	var a := _drift(time * 5.0, 11.0)
	var b := _drift(time * 5.0, 12.0)
	var from := _turns[ARM_L]
	var to := Quaternion.from_euler(Vector3(0.75 + 0.35 * a, 0.0, -0.35 - 0.25 * b))
	_turns[ARM_L] = from.slerp(to, _talk)
	_turns[FORE_L] = _turns[FORE_L].slerp(Quaternion.from_euler(Vector3(1.25 + 0.5 * b, 0.3 * a, 0.0)), _talk)
	_turns[SPINE] = _turns[SPINE] * Quaternion.from_euler(Vector3(0.05 * a, 0.08 * b, 0.0) * _talk)


## Lifts the glass now and then. Returns how far the head goes back for that.
func _drink(time: float) -> float:
	var every := lerpf(THIRST.x, THIRST.y, fposmod(number * 0.377, 1.0))
	var at := fposmod(time + number * 3.1, every)
	if faces_ahead:  # it is not up to us when
		_sip = move_toward(_sip, 1.4 if sips else 0.0, get_process_delta_time() * 2.2)
		at = _sip if _sip > 0.0 else every
	var share := smoothstep(0.0, 0.9, at) * (1.0 - smoothstep(SIP - 1.1, SIP, at)) if doing != Doing.WALK else 0.0
	var rests := doing == Doing.STOOL or doing == Doing.BOOTH
	var arm := Vector3(0.72, 0.0, 0.16) if rests else Vector3(0.32, 0.0, 0.16)
	var fore := Vector3(0.98, 0.0, 0.0) if rests else Vector3(1.25, 0.0, 0.0)
	_turns[ARM_R] = Quaternion.from_euler(arm.lerp(Vector3(1.02, 0.0, 0.42), share))
	_turns[FORE_R] = Quaternion.from_euler(fore.lerp(Vector3(1.95, -0.55, 0.0), share))
	# The glass stays upright until it is at the mouth.
	var tip := smoothstep(1.0, 1.5, at) * (1.0 - smoothstep(SIP - 1.5, SIP - 1.0, at)) if doing != Doing.WALK else 0.0
	_turns[HAND_R] = (_turns[ARM_R] * _turns[FORE_R]).inverse() * Quaternion.from_euler(Vector3(0.75 * tip, 0.0, 0.0))
	return 0.22 * tip


## Turns the head to whatever is interesting. `wish` is what it does without anything like that.
func _look_around(wish: Vector2, delta: float) -> void:
	var target := looks_at
	if faces_ahead:
		wish = Vector2(0.0, looks_up)
	elif visitor != Vector3.INF and global_position.distance_to(visitor) < NOTICES_WITHIN and doing < Doing.DANCE:
		target = visitor
	if target != Vector3.INF:
		var way := global_basis.inverse() * (target - (global_position + Vector3.UP * (skeleton.get_bone_global_pose(_bones[HEAD]).origin.y + 0.10)))
		var aim := Vector2(atan2(-way.x, -way.z), atan2(way.y, Vector2(way.x, way.z).length()))
		if absf(aim.x) < 2.0:
			wish = aim
	wish = wish.clamp(-NECK_TURN, NECK_TURN)
	_look = _look.lerp(wish, 1.0 - exp(-5.0 * delta))
	_turns[NECK] = Quaternion.from_euler(Vector3(_look.y * 0.35, _look.x * 0.4, 0.0))
	_turns[HEAD] = Quaternion.from_euler(Vector3(_look.y * 0.65, _look.x * 0.6, 0.0))
	_turns[CHEST] = _turns[CHEST] * Quaternion.from_euler(Vector3(0.0, _look.x * 0.12, 0.0))


## Those without legs only pretend to sit. All of their arms swing like in water.
func _float(time: float, beat: float) -> Vector3:
	var push := maxf(0.0, sin(time * 1.4 + number)) if doing != Doing.DANCE else maxf(0.0, sin(beat * PI))
	for i in 4:
		var first: int = [ARM_L, ARM_R, LEG_L, LEG_R][i]
		var side := -1.0 if i % 2 == 0 else 1.0
		var wave := sin(time * 1.4 + number - 0.9 + i * 0.35)
		_bend(first, 0.12 * wave + (0.15 if i > 1 else 0.0), 0.0, side * (0.18 + 0.16 * wave))
		_bend(first + 1, 0.22 * sin(time * 1.4 + number - 1.8 + i * 0.35), 0.0, side * 0.20 * sin(time * 1.4 + number - 2.0))
	if held:
		_drink(time)
	return Vector3(0.0, maxf(seat + 0.35 - 0.55, 0.0) * 0.6 + 0.05 * push + 0.03 * sin(time * 0.9 + number), 0.0)
