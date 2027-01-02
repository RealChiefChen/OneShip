class_name JumpTunnel
extends MeshInstance3D
## What the Pilot sees during a jump: the ship goes through a tunnel of light. Nobody else sees any of it. The
## others only hear the jump, and when it is over they are somewhere else.
##
## It starts when Mission says that the ship is jumping, and it opens up again as soon as the new place is
## there. So nobody can see how the world is built around the ship. What it looks like is up to
## jump_tunnel.gdshader.

## The light in the tunnel for each way to jump.
const COLORS := {
	Chart.Way.HYPERDRIVE: [Color(0.16, 0.10, 0.62), Color(0.42, 0.62, 1.0)],
	Chart.Way.GATE: [Color(0.02, 0.22, 0.42), Color(0.32, 0.95, 0.90)],
}
## When the walls start to close and when they have closed, as a share of the jump. Before that, only some
## light rushes past.
const CLOSES := Vector2(0.10, 0.42)
## How wide the hole ahead is before that, as the tangent of the angle from the middle. Nobody sees its edge
## then, not even on the widest screen.
const WIDE := 3.4
## Seconds until the tunnel has opened up again, and until the flash at the other end is over.
const OPENS := 1.15
const FLASH := 0.45
## How fast the walls rush past at most.
const SPEED := 15.0
## If the new place does not turn up after so many seconds, for example because of a bad connection, it opens
## anyway.
const PATIENCE := 1.5
## How much wider the view gets in there, in degrees, and how much everything shakes.
const WIDER := 9.0
const RATTLE := 0.30

## Seconds since the ship came out at the other end. Infinite when there is no jump.
var _out := INF
var _is_in := false
var _waited := 0.0
var _travel := 0.0
var _opening := WIDE

@onready var _paint: ShaderMaterial = material_override


func _ready() -> void:
	visible = false
	Game.current.arrived.connect(_come_out)


## Called every frame. Returns how deep the ship is in the tunnel, from 0 to 1.
func update(delta: float) -> float:
	var mission := Game.current.mission
	var is_jumping := mission.phase == Mission.Phase.JUMP
	if is_jumping and not _is_in and _out == INF:
		_is_in = true
		_waited = 0.0
		var colors: Array = COLORS[Game.current.jump_way]
		_paint.set_shader_parameter(&"deep", colors[0])
		_paint.set_shader_parameter(&"bright", colors[1])
	if _is_in and not is_jumping:
		_waited += delta
		if _waited > PATIENCE:
			_come_out()
	var deep := 0.0
	var flash := 0.0
	if _is_in:
		var share := clampf(mission.shown_clock / Mission.JUMP_TIME, 0.0, 1.0) if is_jumping else 1.0
		var closed := clampf(inverse_lerp(CLOSES.x, CLOSES.y, share), 0.0, 1.0)
		# It closes ever faster, and at the end the hole is a point.
		_opening = lerpf(WIDE, -0.25, 1.0 - pow(1.0 - closed, 2.2))
		deep = smoothstep(0.0, CLOSES.y, share)
		flash = 0.55 * exp(-absf(share - CLOSES.y) * 26.0)
	elif _out < INF:
		_out += delta
		_opening = lerpf(-0.15, WIDE, pow(clampf(_out / OPENS, 0.0, 1.0), 2.0))
		deep = 1.0 - smoothstep(0.0, OPENS * 0.8, _out)
		flash = 0.9 * pow(maxf(0.0, 1.0 - _out / FLASH), 1.5)
		if _out >= OPENS:
			_out = INF
	visible = _is_in or _out < INF
	if visible:
		_travel += SPEED * deep * delta
		_paint.set_shader_parameter(&"hole", _opening)
		_paint.set_shader_parameter(&"travel", _travel)
		_paint.set_shader_parameter(&"light", deep)
		_paint.set_shader_parameter(&"flash", flash)
	else:
		_travel = 0.0
	return deep


## The new place is there.
func _come_out() -> void:
	if _is_in:
		_is_in = false
		_out = 0.0
