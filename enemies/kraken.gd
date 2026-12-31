class_name Kraken
extends CharacterBody3D
## The kraken: more than a kilometer long from the tips of its arms to the end of its body.
##
## It minds its own business and swims in a wide circle around its home, until somebody in the crew
## shoots at it. Then it tries to eat the ship: it comes after it, gets hold of it with its arms and
## pulls it into its beak. The crew can hurt it until it lets go, fly away from it at full boost, or
## hide in a space station or a titan. When it has lost interest, it goes back home.
##
## The host decides what it does and where it is. How it looks while it does that is up to
## everyone alone: they know its mood, and the rest follows from where the ship is. The model
## comes from tools/build_kraken.py.

enum Mood {
	CALM,     ## Swims around its home, tail first like a squid.
	HUNTING,  ## Comes after the ship with its arms spread.
	HOLDING,  ## Has got the ship, pulls it in and bites.
	HURT,     ## Has let go and backs away for a moment.
	LEAVING,  ## Has lost interest or something is in its way, so it swims away from there.
	DYING,    ## Falls apart.
}

## This and how much makes it let go are for a full crew. It is weaker if there are fewer.
const MAX_HEALTH := 3600.0
## How fast it swims while it is calm, in meters per second, and how fast it turns then, in
## radians per second.
const CALM_SPEED := 40.0
const CALM_TURN := 0.10
## It hurries when it swims away from something, this many times as fast. It is calm again after so many
## seconds, or later if the ship is still closer than this.
const HURRY := 2.2
const CALMS_DOWN_AFTER := Vector2(15.0, 60.0)
const CALMS_DOWN_BEYOND := 1500.0
## How much it recovers in a second while the ship is far away.
const HEALS := 8.0
## The same while it hunts. It wants to be that much faster than the ship, but it cannot go
## faster than MAX_SPEED, and it takes some time to get there.
const CLOSING_SPEED := 95.0
const MAX_SPEED := 230.0
const ACCELERATION := 44.0
const HUNT_TURN := 0.62
## It can reach the ship when it is this close to the mouth, and loses it at the other distance.
const REACH := 330.0
const OUT_OF_REACH := 430.0
## How it pulls the ship in: how fast, and how strongly in meters per second each second. The
## engines can do 26, and almost 50 with a boost, or even more with extra power.
const PULL_SPEED := 46.0
const PULL := 34.0
## How quickly both of them slow down while it has got the ship.
const HOLD_BRAKE := 12.0
## It bites when the ship is this close to the middle of its mouth, that many seconds apart.
const BITE_WITHIN := 46.0
const BITE_EVERY := 1.15
const BITE_DAMAGE := 42.0
## How much damage makes it let go of the ship, and how many seconds it needs to recover.
const LETS_GO_AFTER := 330.0
const RECOVERS_IN := 6.5
## It gives up when the ship is this far away, or if one of them comes this close to a station,
## a titan or a gate.
const GIVES_UP_BEYOND := 3300.0
const SAFE_NEAR := 350.0
## Seconds that it takes to fall apart.
const DYING_TIME := 9.0
## The middle of its mouth, and a point deep in its throat.
const MOUTH := Vector3(0, 0, -16)
const THROAT := Vector3(0, 0, 90)
## The tip of its body, which comes first when it swims.
const TAIL := Vector3(0, 0, 670)
## It looks for obstacles this far ahead of that, in meters.
const LOOKS_AHEAD: Array[float] = [250.0, 650.0, 1050.0]
## What is solid about its body, as balls: a line from the head to the tail, and a ring around
## the mouth, which is open.
const SPINE: Array[Vector4] = [Vector4(0, 0, 112, 88), Vector4(0, 0, 215, 132), Vector4(0, 0, 330, 134), Vector4(0, 0, 445, 112), Vector4(0, 0, 550, 70)]
## Balls around all that can be seen of its body: the beak and the head, the mantle, the tail and the
## fins.
const AROUND_BODY: Array[Vector4] = [
	Vector4(0, 0, 0, 165), Vector4(0, 0, 90, 170), Vector4(0, 0, 215, 190), Vector4(0, 0, 330, 195), Vector4(0, 0, 450, 170), Vector4(0, 0, 580, 125),
	Vector4(205, 0, 470, 150), Vector4(-205, 0, 470, 150),
]
const LIPS := 8
const LIPS_AT := Vector3(82, 72, 28)
const LIPS_RADIUS := 34.0
## The beak: where its two halves turn, as how high and how deep, how far each of them opens, in
## radians, and how deep in the mouth it is while it is not needed. The same as in
## kraken.gdshaderinc.
const HINGE := Vector2(26, 20)
const OPENS := 0.60
const DRAWN_IN := 34.0
## What is solid about its upper half while it is shut: from where to where, and how thick. The
## lower half is the same upside down.
const HORN: Array[Array] = [
	[Vector3(0, 40, 0), Vector3(0, 12, -68), 11.0],
	[Vector3(26, 22, 8), Vector3(9, 14, -58), 9.0],
	[Vector3(-26, 22, 8), Vector3(-9, 14, -58), 9.0],
]

const LIMBS := 8  # physics layer 4

## The one that has got the ship right now, or null. Every view shakes then.
static var holder: Kraken

var mood := Mood.CALM
var health := 0.0

## Seconds since it got into this mood.
var _clock := 0.0
## Which way it swims while it does not hunt.
var _course := Vector3.FORWARD
## Host only: the middle of the circle that it swims in, and the axis of that circle. That is as long
## as the circle is wide.
var _home: Place
var _ring := Vector3.UP * 1000.0
## Host only: how much it has been hurt since it has got the ship, and how fast both of them fly.
var _hurt := 0.0
var _drift := Vector3.ZERO
var _bite_timer := 0.0
var _slow_timer := 0.0
var _slow_steps := 0
## For the looks: how angry it looks, how far its beak is shut and how far it is out of the mouth,
## and seconds until it is done with a bite, blinks, sings and falls apart in yet another place.
var _rage := 0.0
var _jaw := 1.0
var _thrust := 0.0
var _snap := 0.0
var _blink := 3.0
var _song := 4.0
var _ember := 0.0
## Host only: one shape for every part of an arm, and three for each half of the beak.
var _limbs: Array[CollisionShape3D] = []
var _horns: Array[CollisionShape3D] = []

@onready var contact: Contact = $Contact
@onready var arms: KrakenArms = $Arms
@onready var _eyes: Array[MeshInstance3D] = [$Model/Eye0, $Model/Eye1]
## What its body, its arms, its large and its small eyes and its mouth are painted with, and
## what fills in its body, its arms and its mouth in the Gunner's window.
@onready var _skins: Array[ShaderMaterial] = [_paint("kraken_skin"), _paint("kraken_skin"), _paint("kraken_eye"), _paint("kraken_eye"), _paint("kraken_maw")]
@onready var _fills: Array[ShaderMaterial] = [_paint("kraken_fill"), _paint("kraken_fill"), _paint("kraken_fill")]


## The arms and the beak do not stand in the ship's way, but shots hit them.
class Limb:
	extends StaticBody3D
	var kraken: Kraken

	func take_damage(amount: float, by_crew := true) -> void:
		kraken.take_damage(amount, by_crew)


func _ready() -> void:
	_course = global_basis.z
	mood = contact.setup.get("mood", Mood.CALM)
	_rage = float(_is_angry())
	_thrust = _rage
	_dress()
	set_physics_process(multiplayer.is_server())
	if multiplayer.is_server():
		health = minf(contact.setup.get("health", INF), MAX_HEALTH * _strength())
		_home = Place.new(contact.setup.home[0], contact.setup.home[1]) if contact.setup.has("home") else Game.current.universe.place_of(global_position)
		_ring = contact.setup.home[2] if contact.setup.has("home") else _ring
		_make_solid()
	arms.pose(randf() * 60.0)
	_show_mood()


func _exit_tree() -> void:
	if holder == self:
		holder = null


## How strong it is compared to one that meets a full crew.
func _strength() -> float:
	return lerpf(0.6, 1.1, Game.current.mission.threat())


## Angry enough to be an enemy.
func _is_angry() -> bool:
	return mood == Mood.HUNTING or mood == Mood.HOLDING or mood == Mood.HURT


# ---------------------------------------------------------------------- moods

## Host only.
func _become(next: Mood) -> void:
	if mood != next:
		Game.current.broadcast(self, &"_set_mood", [next])


## Nothing tells the crew about this. They can hear it, and see what it does.
@rpc("authority", "reliable")
func _set_mood(next: Mood) -> void:
	var before := mood
	mood = next
	contact.setup.mood = next  # for players who join later
	_clock = 0.0
	_show_mood()
	match mood:
		Mood.HUNTING:
			if before == Mood.CALM or before == Mood.LEAVING:
				Sfx.play("roar", 0.0)
		Mood.HOLDING:
			Sfx.play("roar", -5.0, 1.25)
		Mood.HURT:
			Sfx.play("roar", -2.0, 1.5)
		Mood.DYING:
			Sfx.play("roar", 0.0, 0.62)


## What follows from its mood for everyone.
func _show_mood() -> void:
	contact.kind = Contact.Kind.HOSTILE if _is_angry() else Contact.Kind.CREATURE
	Game.current.update_lists()
	if mood == Mood.HOLDING:
		holder = self
	elif holder == self:
		holder = null


## Host only. It does not care about anything else than shots of the crew.
func take_damage(amount: float, by_crew := true) -> void:
	if mood == Mood.DYING:
		return
	health -= amount
	_hurt += amount
	if health <= 0.0:
		if by_crew:
			Game.current.mission.kills += 1
		_become(Mood.DYING)
	elif by_crew and not _is_angry():
		_become(Mood.HUNTING)


# -------------------------------------------------------------- host: thinking

func _physics_process(delta: float) -> void:
	if is_queued_for_deletion():
		return  # the ship has just jumped, and nobody else knows this one any more
	_clock += delta
	var game := Game.current
	var ship := game.ship
	var to_ship := ship.global_position - to_global(MOUTH)
	if _is_angry() and (ship.destroyed or game.mission.is_safe()):
		_become(Mood.LEAVING)
	match mood:
		Mood.CALM:
			_course = Orbit.way(game.universe.to_scene(_home), _ring, global_position)
			_swim(_course, delta)
		Mood.LEAVING:
			if _clock <= delta * 1.5:
				_course = _way_out()
			_swim(_course, delta)
			if _clock > (CALMS_DOWN_AFTER.x if to_ship.length() > CALMS_DOWN_BEYOND else CALMS_DOWN_AFTER.y):
				_become(Mood.CALM)
		Mood.HUNTING:
			_hunt(to_ship, ship, delta)
		Mood.HOLDING:
			_hold(to_ship, ship, delta)
		Mood.HURT:
			_turn_mouth_to(to_ship.normalized(), HUNT_TURN * 0.4, delta)
			velocity = velocity.move_toward(ship.velocity - to_ship.normalized() * 70.0, ACCELERATION * 1.5 * delta)
			if _clock > RECOVERS_IN:
				_become(Mood.HUNTING)
		Mood.DYING:
			velocity = velocity.move_toward(Vector3.ZERO, 12.0 * delta)
			if _clock > DYING_TIME:
				game.despawn(contact, false)
				return
	global_position += velocity * delta

	_slow_timer -= delta
	if _slow_timer <= 0.0:
		_slow_timer = 0.05
		_slow_steps += 1
		_move_limbs()
		if _slow_steps % 4 == 0 and contact.is_in_sight():
			game.universe.crush(touches)
		if _slow_steps % 20 == 0 and (mood == Mood.CALM or mood == Mood.LEAVING) and _is_way_blocked():
			_course = _way_out()
			_become(Mood.LEAVING)


## Tail first, with the arms behind.
func _swim(way: Vector3, delta: float) -> void:
	_turn_mouth_to(-way, CALM_TURN if mood == Mood.CALM else HUNT_TURN * 0.5, delta)
	velocity = velocity.move_toward(global_basis.z * CALM_SPEED * (1.0 if mood == Mood.CALM else HURRY), ACCELERATION * 0.5 * delta)


## Where one is now that nobody has seen for so many seconds, and which way it lies: it has gone back
## home and around it. `home` is what it has been set up with. See Encounters.
static func after_a_while(place: Place, home: Array, seconds: float) -> Array:
	var middle := Place.new(home[0], home[1])
	var ring: Vector3 = home[2]
	var radius := ring.length()
	var axis := ring / radius
	var away := middle.to(place)
	var out := Orbit.outwards(away, axis)
	var back := out * radius - away
	var needs := back.length() / (CALM_SPEED * HURRY)
	if seconds < needs:
		var way := -back.normalized()
		return [place.moved(back * seconds / needs), Basis.looking_at(way, Vector3.UP if absf(way.y) < 0.99 else Vector3.RIGHT)]
	out = out.rotated(axis, (seconds - needs) * CALM_SPEED / radius)
	return [middle.moved(out * radius), Basis.looking_at(-axis.cross(out))]


func _hunt(to_ship: Vector3, ship: PlayerShip, delta: float) -> void:
	var away := maxf(to_ship.length(), 0.1)
	if away > GIVES_UP_BEYOND or _is_shelter_near(ship.global_position) or _is_shelter_near(global_position):
		_become(Mood.LEAVING)
		return
	_turn_mouth_to(to_ship / away, HUNT_TURN, delta)
	# It has to turn around first, so it does not swim away from the ship at full speed.
	var facing := clampf(-global_basis.z.dot(to_ship / away) * 1.5, 0.0, 1.0)
	var wanted := ship.velocity + to_ship / away * CLOSING_SPEED * clampf(away / 300.0, 0.35, 1.0)
	velocity = velocity.move_toward((wanted * facing).limit_length(MAX_SPEED), ACCELERATION * delta)
	if away < REACH and facing > 0.5:
		_hurt = 0.0
		_drift = ship.velocity
		_bite_timer = 0.6
		_become(Mood.HOLDING)


## Pulls the ship into its beak. The engines still work, so the ship can pull the other way.
func _hold(to_ship: Vector3, ship: PlayerShip, delta: float) -> void:
	var away := to_ship.length()
	if _hurt > LETS_GO_AFTER * _strength():
		_become(Mood.HURT)
		return
	if away > OUT_OF_REACH:
		_become(Mood.HUNTING)
		return
	_turn_mouth_to(to_ship.normalized(), HUNT_TURN * clampf(away / 120.0, 0.1, 1.0), delta)
	# It flies on with the speed that the ship had, and both of them slow down.
	_drift = _drift.move_toward(Vector3.ZERO, HOLD_BRAKE * delta)
	velocity = velocity.move_toward(_drift, ACCELERATION * 2.0 * delta)
	var in_mouth := clampf(away / 60.0, 0.0, 1.0)
	ship.velocity = ship.velocity.move_toward(velocity - to_ship.normalized() * PULL_SPEED * in_mouth, PULL * delta)
	_bite_timer -= delta
	if _bite_timer <= 0.0 and away < BITE_WITHIN:
		_bite_timer = BITE_EVERY
		Game.current.broadcast(self, &"_show_bite", [])
		ship.take_damage(BITE_DAMAGE, to_global(THROAT))
		if ship.destroyed:
			Game.current.mission.eaten = true


## Whether this is a place where the kraken does not go.
func _is_shelter_near(point: Vector3) -> bool:
	for other in Game.current.contacts():
		if other.body is Dock and not (other.body as Dock).is_clear_of(point, SAFE_NEAR):
			return true
		if other.kind == Contact.Kind.GATE and other.position.distance_to(point) < SAFE_NEAR:
			return true
	return false


## Whether it is about to swim into something. That is hardly ever anything else than a titan,
## because those move as well.
func _is_way_blocked() -> bool:
	return LOOKS_AHEAD.any(func(ahead: float) -> bool: return _is_shelter_near(to_global(TAIL) + _course * ahead))


## Away from the ship, but not through a station, a titan or a gate.
func _way_out() -> Vector3:
	var game := Game.current
	var from := game.universe.place_of(global_position)
	var away := (global_position - game.ship.global_position).normalized()
	for attempt in 24:
		var way := (away + Vector3(randfn(0.0, 1.0), randfn(0.0, 0.5), randfn(0.0, 1.0)) * 0.12 * attempt).normalized()
		if game.encounters.is_way_free(from, way * 5000.0, Encounters.KRAKEN_ROOM):
			return way
	return away


## Turns it so that its mouth points in a direction, and its back is up, more or less.
func _turn_mouth_to(way: Vector3, speed: float, delta: float) -> void:
	var up := Vector3.UP
	if absf(way.y) > 0.95:  # straight up or down, so go by how it is lying in space right now
		up = global_basis.y if absf(global_basis.y.dot(way)) < 0.9 else global_basis.z
	var wanted := Basis.looking_at(way, up).get_rotation_quaternion()
	var now := global_basis.get_rotation_quaternion()
	var angle := now.angle_to(wanted)
	if angle > 0.0001:
		global_basis = Basis(now.slerp(wanted, minf(1.0, speed * delta / angle)))


# ------------------------------------------------------------------ host: body

func _make_solid() -> void:
	var balls_of_body := SPINE.duplicate()
	for i in LIPS:
		var angle := TAU * (i + 0.5) / LIPS
		balls_of_body.append(Vector4(cos(angle) * LIPS_AT.x, sin(angle) * LIPS_AT.y, LIPS_AT.z, LIPS_RADIUS))
	for part: Vector4 in balls_of_body:
		var ball := SphereShape3D.new()
		ball.radius = part.w
		var shape := CollisionShape3D.new()
		shape.shape = ball
		shape.position = Vector3(part.x, part.y, part.z)
		add_child(shape)
	var limb := Limb.new()
	limb.kraken = self
	limb.collision_layer = LIMBS
	limb.collision_mask = 0
	add_child(limb)
	for arm in KrakenArms.ARMS:
		for k in KrakenArms.JOINTS - 1:
			var tube := CapsuleShape3D.new()
			tube.radius = maxf(KrakenArms.thickness(arm, (k + 0.5) / (KrakenArms.JOINTS - 1)), 5.0)
			var shape := CollisionShape3D.new()
			shape.shape = tube
			limb.add_child(shape)
			_limbs.append(shape)
	for half: float in [1.0, -1.0]:
		for horn: Array in HORN:
			var tube := CapsuleShape3D.new()
			tube.radius = horn[2]
			tube.height = horn[0].distance_to(horn[1]) + tube.radius * 2.0
			var shape := CollisionShape3D.new()
			shape.shape = tube
			limb.add_child(shape)
			_horns.append(shape)


## Puts the shapes where the arms and the beak are.
func _move_limbs() -> void:
	if mood == Mood.DYING:
		collision_layer = 0
		for shape in _limbs + _horns:
			shape.disabled = true
		return
	for n in _horns.size():
		var half := 1.0 if n < HORN.size() else -1.0
		var horn: Array = HORN[n % HORN.size()]
		var turned := _beak(half)
		var mirror := Vector3(1.0, half, 1.0)
		_horns[n].transform = _between(turned * (horn[0] * mirror), turned * (horn[1] * mirror))
	var i := 0
	for arm in KrakenArms.ARMS:
		var from := arms.joint(arm, 0)
		for k in range(1, KrakenArms.JOINTS):
			var to := arms.joint(arm, k)
			var tube: CapsuleShape3D = _limbs[i].shape
			var length := from.distance_to(to)
			if absf(tube.height - length - tube.radius * 2.0) > 2.0:
				tube.height = length + tube.radius * 2.0
			_limbs[i].transform = _between(from, to)
			from = to
			i += 1


## How a capsule has to stand to reach from one point to another.
static func _between(from: Vector3, to: Vector3) -> Transform3D:
	var way := (to - from) / maxf(from.distance_to(to), 0.001)
	var side := way.cross(Vector3.RIGHT if absf(way.x) < 0.9 else Vector3.UP).normalized()
	return Transform3D(Basis(side, way, side.cross(way)), (from + to) / 2.0)


## How the upper half of the beak (1) or the lower one (-1) has moved from where it is when it is
## shut. The same as move_maw() in kraken.gdshaderinc.
func _beak(half: float) -> Transform3D:
	var hinge := Vector3(0.0, HINGE.x * half, HINGE.y)
	var turn := Basis(Vector3.RIGHT, OPENS * (1.0 - _jaw) * half)
	return Transform3D(turn, hinge - turn * hinge + Vector3(0.0, 0.0, DRAWN_IN * (1.0 - _thrust)))


## Whether something round touches its body or its arms. Roughly.
func touches(middle: Vector3, radius: float) -> bool:
	var at := to_local(middle)
	if at.length() > contact.reach + radius:
		return false
	for part in SPINE:
		if at.distance_to(Vector3(part.x, part.y, part.z)) < part.w + radius:
			return true
	for arm in KrakenArms.ARMS:
		for k in range(1, KrakenArms.JOINTS, 2):
			if at.distance_to(arms.joint(arm, k)) < 34.0 + radius:
				return true
	return false


## What a round screen around the ship shows of it, seen from above: first the outline of its
## body, then its arms as lines. The screen has a radius of one and shows what is within
## `range_shown` meters.
func on_screen(into_ship: Transform3D, range_shown: float) -> Array[PackedVector2Array]:
	var parts: Array[PackedVector2Array] = []
	var seen := into_ship * global_transform
	var points := PackedVector2Array()
	for ball in SPINE + [Vector4(TAIL.x, TAIL.y, TAIL.z, 12.0)]:
		var at := seen * Vector3(ball.x, ball.y, ball.z)
		for step in 10:
			points.append((Vector2(at.x, at.z) + Vector2.from_angle(TAU * step / 10.0) * ball.w) / range_shown)
	parts.append_array(Geometry2D.intersect_polygons(Geometry2D.convex_hull(points), SensorScope.round_screen()))
	if parts.is_empty():
		parts.append(PackedVector2Array())
	for arm in KrakenArms.ARMS:
		var line := PackedVector2Array()
		for k in KrakenArms.JOINTS:
			var at := seen * arms.joint(arm, k) / range_shown
			line.append(Vector2(at.x, at.z))
		parts.append_array(Geometry2D.intersect_polyline_with_polygon(line, SensorScope.round_screen()))
	return parts


# ----------------------------------------------------------------------- looks

func _paint(shader: String) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = load("res://assets/shaders/%s.gdshader" % shader)
	return paint


func _dress() -> void:
	_skins[1].set_shader_parameter(&"is_arms", true)
	_fills[1].set_shader_parameter(&"is_arms", true)
	_fills[2].set_shader_parameter(&"is_maw", true)
	_skins[3].set_shader_parameter(&"is_small", true)
	arms.mesh = $Model/Arms.mesh
	$Model/Arms.free()
	$Model/Body.material_override = _skins[0]
	arms.material_override = _skins[1]
	$Model/Eyes.material_override = _skins[3]
	$Model/Maw.material_override = _skins[4]
	for i in 2:
		_eyes[i].material_override = _skins[2]
		_eyes[i].set_instance_shader_parameter(&"side", 1.0 - 2.0 * i)
	arms.custom_aabb = AABB(-Vector3.ONE * contact.reach, Vector3.ONE * contact.reach * 2.0)
	$Model/Body.custom_aabb = AABB(Vector3(-320, -260, -40), Vector3(640, 520, 740))
	$Model/Maw.custom_aabb = AABB(Vector3(-90, -130, -110), Vector3(180, 260, 280))


func _process(delta: float) -> void:
	if not multiplayer.is_server():
		_clock += delta
	if not contact.is_in_sight():
		return
	var ship := Game.current.ship.shown().origin
	var angry := _is_angry()
	_rage = move_toward(_rage, float(angry), delta * 0.9)
	arms.spread = move_toward(arms.spread, 1.0 if angry else 0.0, delta * 0.45)
	arms.grip = move_toward(arms.grip, 1.0 if mood == Mood.HOLDING else 0.0, delta * 1.3)
	arms.waving = move_toward(arms.waving, 0.25 if mood == Mood.DYING else 1.25 if mood == Mood.HURT else 0.9 if angry else 0.75, delta)
	arms.pace = move_toward(arms.pace, 0.15 if mood == Mood.DYING else 3.4 if mood == Mood.HURT else 1.7 if angry else 0.65, delta * 2.0)
	arms.prey = to_local(ship)
	arms.pose(delta)
	_move_beak(delta)
	if Settings.is_headless():
		return
	arms.show_on(_skins[1])
	if arms.material_overlay:
		arms.show_on(_fills[1])

	_blink -= delta
	if _blink < -0.35 or angry:  # it does not take its eyes off the ship then
		_blink = randf_range(2.5, 9.0)
	var lids := lerpf(0.66, 1.0, _rage) * (1.0 - smoothstep(0.17, 0.0, absf(_blink + 0.17))) * (0.35 if mood == Mood.HURT else 1.0)
	var decay := clampf(_clock / DYING_TIME, 0.0, 1.0) if mood == Mood.DYING else 0.0
	for skin in _skins + _fills:
		skin.set_shader_parameter(&"bite", _jaw)
		skin.set_shader_parameter(&"thrust", _thrust)
	for skin in _skins:
		skin.set_shader_parameter(&"rage", _rage)
		skin.set_shader_parameter(&"decay", decay)
		skin.set_shader_parameter(&"open", lids)
	for eye in _eyes:
		# It follows the ship, as far as an eye can turn.
		var look := eye.to_local(ship).normalized()
		var off := Vector3.FORWARD.angle_to(look)
		eye.set_instance_shader_parameter(&"look", Vector3.FORWARD.slerp(look, minf(1.0, 0.75 / maxf(off, 0.001))) if off < 3.0 else Vector3.FORWARD)
	_make_noise(delta)


## While it is calm, its beak is drawn in and only chews a little. When it is angry, the beak comes
## out, opens wide as it gets closer to the ship, and snaps shut when it bites.
func _move_beak(delta: float) -> void:
	var away := arms.prey.distance_to(MOUTH)
	var shut := 0.95 + 0.05 * sin(_clock * 0.8)
	_snap = maxf(_snap - delta, 0.0)
	if _snap > 0.0:
		# There is room for the ship inside, but not between the tips.
		shut = lerpf(0.92, 0.50, smoothstep(16.0, BITE_WITHIN, away))
	elif mood == Mood.DYING:
		shut = 0.25
	elif _is_angry():
		shut = 0.55 * clampf(away / 500.0 - 0.6, 0.0, 1.0)
	_jaw = move_toward(_jaw, shut, delta * (8.0 if _snap > 0.0 else 1.3))
	_thrust = move_toward(_thrust, 1.0 if _is_angry() or mood == Mood.DYING else 0.0, delta * 0.8)


func _make_noise(delta: float) -> void:
	var away := contact.distance_to_ship()
	_song -= delta
	if mood == Mood.CALM and _song <= 0.0:
		_song = randf_range(9.0, 18.0)
		Sfx.play_at("song", away * 0.4, -1.0, randf_range(0.8, 1.1))
	if mood == Mood.DYING:
		_ember -= delta
		if _ember <= 0.0:
			_ember = randf_range(0.15, 0.6)
			var part := SPINE[randi() % SPINE.size()]
			var at := Vector3(part.x, part.y, part.z) + Vector3(randfn(0.0, 1.0), randfn(0.0, 1.0), randfn(0.0, 1.0)).normalized() * part.w
			Game.current.effects.show_explosion(to_global(at), randf_range(18.0, 34.0), Color(1.0, 0.45, 0.2))


@rpc("authority", "reliable")
func _show_bite() -> void:
	_snap = 0.2


## Balls around everything that can be seen of it, for the fog, with some room for how far it gets
## until the fog asks again. Whatever is not in one of them would be cut off where the fog begins. See
## SpaceFog.
func balls() -> PackedVector4Array:
	const ROOM := 40.0
	const PART := 3  # joints
	var found := PackedVector4Array()
	for ball in AROUND_BODY:
		var at := to_global(Vector3(ball.x, ball.y, ball.z))
		found.append(Vector4(at.x, at.y, at.z, ball.w + ROOM))
	for arm in KrakenArms.ARMS:
		for first in range(0, KrakenArms.JOINTS - 1, PART):
			var middle := (arms.joint(arm, first) + arms.joint(arm, first + PART)) / 2.0
			var radius := 0.0
			for k in range(first, first + PART + 1):
				radius = maxf(radius, middle.distance_to(arms.joint(arm, k)))
			var at := to_global(middle)
			found.append(Vector4(at.x, at.y, at.z, radius + KrakenArms.thickness(arm, float(first) / (KrakenArms.JOINTS - 1)) + ROOM))
	return found


## Fills it in with a color in the Gunner's window, or not at all without one. See OutlineView.
func fill(tint: Variant) -> void:
	var parts: Array[MeshInstance3D] = [$Model/Body, arms, $Model/Maw]
	for i in parts.size():
		if tint != null:
			_fills[i].set_shader_parameter(&"tint", tint)
		parts[i].material_overlay = _fills[i] if tint != null else null
