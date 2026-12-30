class_name Kraken
extends CharacterBody3D
## The kraken: more than a kilometer long from the tips of its arms to the end of its body.
##
## It minds its own business and glides past the ship, until somebody in the crew shoots at
## it. Then it tries to eat the ship: it comes after it, gets hold of it with its arms and pulls
## it into its mouth. The crew can hurt it until it lets go, fly away from it at full boost, or
## hide in a space station or a titan.
##
## The host decides what it does and where it is. How it looks while it does that is up to
## everyone alone: they know its mood, and the rest follows from where the ship is. The model
## comes from tools/build_kraken.py.

enum Mood {
	CALM,     ## Swims past, tail first like a squid.
	HUNTING,  ## Comes after the ship with its arms spread.
	HOLDING,  ## Has got the ship, pulls it in and bites.
	HURT,     ## Has let go and backs away for a moment.
	LEAVING,  ## Has lost interest and swims away.
	DYING,    ## Falls apart.
}

## What a scan tells about it, for each of its moods.
const NEWS: Array[String] = [
	"Calm. Leave it alone and it will do the same.",
	"Comes after the ship to eat it. Hurt it, or get away.",
	"Has got the ship. Boost away, or hurt it until it lets go.",
	"Hurt, and has let go of the ship. Get away while you can.",
	"Swims away. Leave it alone and it will not come back.",
	"Dying. Hardly anybody has ever seen that.",
]
## This and how much makes it let go are for a full crew. It is weaker if there are fewer.
const MAX_HEALTH := 3600.0
## How fast it swims while it is calm, in meters per second, and how fast it turns then, in
## radians per second.
const CALM_SPEED := 40.0
const CALM_TURN := 0.10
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
const LIPS := 8
const LIPS_AT := Vector3(82, 72, 28)
const LIPS_RADIUS := 34.0
const TINT := Color(1.0, 0.42, 0.34)

const LIMBS := 8  # physics layer 4

## The one that has got the ship right now, or null. Every view shakes then.
static var holder: Kraken

var mood := Mood.CALM
var health := 0.0

## Seconds since it got into this mood.
var _clock := 0.0
## Which way it swims while it does not hunt.
var _course := Vector3.FORWARD
## Host only: how much it has been hurt since it has got the ship, and how fast both of them fly.
var _hurt := 0.0
var _drift := Vector3.ZERO
var _bite_timer := 0.0
var _slow_timer := 0.0
var _slow_steps := 0
## For the looks: how angry it looks, how far its mouth is closed, and seconds until it blinks,
## sings and falls apart in yet another place.
var _rage := 0.0
var _jaw := 0.0
var _blink := 3.0
var _song := 4.0
var _ember := 0.0
## Host only: one shape for every part of an arm.
var _limbs: Array[CollisionShape3D] = []

@onready var contact: Contact = $Contact
@onready var arms: KrakenArms = $Arms
@onready var _eyes: Array[MeshInstance3D] = [$Model/Eye0, $Model/Eye1]
## What its body, its arms, its large and its small eyes and its mouth are painted with, and
## what fills in its body and its arms in the Gunner's window.
@onready var _skins: Array[ShaderMaterial] = [_paint("kraken_skin"), _paint("kraken_skin"), _paint("kraken_eye"), _paint("kraken_eye"), _paint("kraken_maw")]
@onready var _fills: Array[ShaderMaterial] = [_paint("kraken_fill"), _paint("kraken_fill")]


## The arms do not stand in the ship's way, but shots hit them.
class Limb:
	extends StaticBody3D
	var kraken: Kraken

	func take_damage(amount: float, by_crew := true) -> void:
		kraken.take_damage(amount, by_crew)


func _ready() -> void:
	_course = contact.setup.get("way", global_basis.z)
	mood = contact.setup.get("mood", Mood.CALM)
	_rage = float(_is_angry())
	_dress()
	set_physics_process(multiplayer.is_server())
	if multiplayer.is_server():
		health = MAX_HEALTH * _strength()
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


@rpc("authority", "reliable")
func _set_mood(next: Mood) -> void:
	var before := mood
	mood = next
	contact.setup.mood = next  # for players who join later
	_clock = 0.0
	_show_mood()
	var hud := Game.current.hud
	match mood:
		Mood.HUNTING:
			if before == Mood.CALM or before == Mood.LEAVING:
				hud.announce("Kraken", "You have made it angry", "It is coming to eat the ship", TINT)
				Sfx.play("roar", 0.0)
		Mood.HOLDING:
			hud.announce("Kraken", "It has got the ship", "Boost away from it, or hurt it until it lets go", TINT)
			Sfx.play("roar", -5.0, 1.25)
		Mood.HURT:
			hud.announce("Kraken", "It has let go of the ship", "Get away while you can", TINT)
			Sfx.play("roar", -2.0, 1.5)
		Mood.LEAVING:
			if before != Mood.CALM:
				hud.announce("Kraken", "It has lost the ship", "Leave it alone and it will do the same", Color(0.45, 0.89, 0.62))
		Mood.DYING:
			hud.announce("Kraken", "It is dying", "Hardly anybody has ever seen that", Color(0.45, 0.89, 0.62))
			Sfx.play("roar", 0.0, 0.62)


## What follows from its mood for everyone.
func _show_mood() -> void:
	contact.kind = Contact.Kind.HOSTILE if _is_angry() else Contact.Kind.CREATURE
	contact.description = NEWS[mood]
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
		Game.current.ship.sensors.recognize(contact)  # everybody knows now what that is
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
			_swim(_course, delta)
			# It goes on for as long as it takes to be out of sight.
			if _clock > 20.0 and to_ship.dot(_course) < 0.0 and to_ship.length() > 1200.0:
				_become(Mood.LEAVING)
		Mood.LEAVING:
			if _clock <= delta * 1.5:
				_course = _way_out()
			_swim(_course, delta)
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
	velocity = velocity.move_toward(global_basis.z * CALM_SPEED * (1.0 if mood == Mood.CALM else 2.2), ACCELERATION * 0.5 * delta)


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


## Pulls the ship into its mouth. The engines still work, so the ship can pull the other way.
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
			tube.radius = maxf(lerpf(21.0, 5.0, float(k) / (KrakenArms.JOINTS - 1)), 5.0)
			var shape := CollisionShape3D.new()
			shape.shape = tube
			limb.add_child(shape)
			_limbs.append(shape)


## Puts the shapes where the arms are.
func _move_limbs() -> void:
	if mood == Mood.DYING:
		collision_layer = 0
		for shape in _limbs:
			shape.disabled = true
		return
	var i := 0
	for arm in KrakenArms.ARMS:
		var from := arms.joint(arm, 0)
		for k in range(1, KrakenArms.JOINTS):
			var to := arms.joint(arm, k)
			var tube: CapsuleShape3D = _limbs[i].shape
			var length := from.distance_to(to)
			if absf(tube.height - length - tube.radius * 2.0) > 2.0:
				tube.height = length + tube.radius * 2.0
			var way := (to - from) / maxf(length, 0.001)
			var side := way.cross(Vector3.RIGHT if absf(way.x) < 0.9 else Vector3.UP).normalized()
			_limbs[i].transform = Transform3D(Basis(side, way, side.cross(way)), (from + to) / 2.0)
			from = to
			i += 1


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
	if Settings.is_headless():
		return
	arms.show_on(_skins[1])
	if arms.material_overlay:
		arms.show_on(_fills[1])

	# Its mouth opens wide as it gets closer to the ship, and snaps shut when it bites.
	var hungry := 0.30 - 0.30 * clampf(1.5 - arms.prey.length() / 600.0, 0.0, 1.0) if angry else 0.62 + 0.08 * sin(_clock * 0.8)
	_jaw = move_toward(_jaw, hungry, delta * 1.4)
	_blink -= delta
	if _blink < -0.35 or angry:  # it does not take its eyes off the ship then
		_blink = randf_range(2.5, 9.0)
	var lids := lerpf(0.66, 1.0, _rage) * (1.0 - smoothstep(0.17, 0.0, absf(_blink + 0.17))) * (0.35 if mood == Mood.HURT else 1.0)
	var decay := clampf(_clock / DYING_TIME, 0.0, 1.0) if mood == Mood.DYING else 0.0
	for skin in _skins:
		skin.set_shader_parameter(&"rage", _rage)
		skin.set_shader_parameter(&"bite", _jaw)
		skin.set_shader_parameter(&"decay", decay)
		skin.set_shader_parameter(&"open", lids)
	for eye in _eyes:
		# It follows the ship, as far as an eye can turn.
		var look := eye.to_local(ship).normalized()
		var off := Vector3.FORWARD.angle_to(look)
		eye.set_instance_shader_parameter(&"look", Vector3.FORWARD.slerp(look, minf(1.0, 0.75 / maxf(off, 0.001))) if off < 3.0 else Vector3.FORWARD)
	_make_noise(delta)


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
	_jaw = 1.0


## Balls around everything that can be seen of it, for the fog. See SpaceFog.
func balls() -> PackedVector4Array:
	var found := PackedVector4Array()
	for part in SPINE:
		var at := to_global(Vector3(part.x, part.y, part.z))
		found.append(Vector4(at.x, at.y, at.z, part.w * 1.5 + 60.0))
	for arm in KrakenArms.ARMS:
		for k: int in [2, 5, 8, 10]:
			var at := to_global(arms.joint(arm, k))
			found.append(Vector4(at.x, at.y, at.z, 125.0))
	return found


## Fills it in with a color in the Gunner's window, or not at all without one. See OutlineView.
func fill(tint: Variant) -> void:
	for i in 2:
		if tint != null:
			_fills[i].set_shader_parameter(&"tint", tint)
	$Model/Body.material_overlay = _fills[0] if tint != null else null
	arms.material_overlay = _fills[1] if tint != null else null
