extends Station
## The Pilot's screen: the cockpit. The nose of the ship follows the mouse.
##
## Every movement of the mouse is an angle that the ship has to turn by. It turns as fast
## as it can until it has done that, and stops when the mouse stops.

const THROTTLE_SPEED := 0.75
## How far the nose turns for each pixel of mouse movement, in radians.
const MOUSE_SPEED := 0.0022
## How quickly the ship catches up with the mouse. Higher is snappier.
const FOLLOW := 12.0
## The most that the ship may be behind the mouse, in radians. Without this it would go on
## turning for a long time after a wild movement.
const MOST_BEHIND := 0.6
## How often the turn is worked out, in seconds. The same as the controls are sent.
const STEP := 1.0 / 30.0
const CHASE_POSITION := Vector3(0, 9.0, 33.0)
## How far shadows are sharp, in meters: in the cockpit and on the gun in front of it, and on
## the whole ship when it is seen from outside.
const COCKPIT_SHADOWS := 6.0
const OUTSIDE_SHADOWS := 60.0
## Nothing is drawn closer to the camera than this, in meters. The closest part of the
## cockpit is 28 cm away. The larger this is, the better the graphics card can tell what
## is in front of what far away. Otherwise parts of space stations flicker.
const COCKPIT_NEAR := 0.25
const OUTSIDE_NEAR := 5.0
## How far the view leans into a full turn, in radians. Only for show.
const LEAN := 0.15

var throttle := 0.0
## What is being sent to the ship: pitch up, yaw to port, roll to port.
var turn := Vector3.ZERO
var boosting := false
var braking := false
var firing := false

var _controls := ControlSender.new()
## How far the ship still has to turn to be where the mouse wants it, in radians: x is up,
## y is to port.
var _behind := Vector2.ZERO
## The turn that comes from the mouse, each -1 to 1.
var _mouse_turn := Vector2.ZERO
var _since_step := 0.0
var _outside := false
var _stop_at_zero := false
var _chase_basis := Basis.IDENTITY
var _lean := 0.0


func setup() -> void:
	throttle = ship.helm.throttle
	_show_outside(false)


func _show_outside(outside: bool) -> void:
	_outside = outside
	_chase_basis = ship.global_basis
	$Camera/Cockpit.set_shown(not outside)
	%Systems.visible = outside
	camera.near = OUTSIDE_NEAR if outside else COCKPIT_NEAR
	Game.current.universe.sun.sharp_until = OUTSIDE_SHADOWS if outside else COCKPIT_SHADOWS


func keys() -> Array:
	return [["Mouse / Arrows", "Steer"], ["W S", "Throttle"], ["A D", "Roll"], ["Left click", "Mini gun"], ["Shift", "Boost"], ["Space", "Brake"], ["C", "Outside view"]]


func _unhandled_input(event: InputEvent) -> void:
	if not is_active():
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var moved: Vector2 = -event.screen_relative * MOUSE_SPEED * Settings.mouse_sensitivity
		_behind += Vector2(-moved.y if Settings.invert_pitch else moved.y, moved.x)
		_behind = _behind.limit_length(MOST_BEHIND)
	elif event.is_action_pressed(&"camera_toggle"):
		_show_outside(not _outside)


func update(delta: float, active: bool) -> void:
	if active:
		_read_controls(delta)
	else:
		turn = Vector3.ZERO
		_behind = Vector2.ZERO
		_mouse_turn = Vector2.ZERO
		boosting = false
		braking = false
		firing = false
	if _controls.is_due([turn, throttle, boosting, braking, firing], delta):
		ship.helm.steer(turn, throttle, boosting, braking)
		ship.minigun.hold_trigger(firing)
	if ship.minigun.firing:
		_shake = maxf(_shake, 0.1)
	_place_camera(delta)
	var cockpit: Cockpit = $Camera/Cockpit
	cockpit.turn = turn
	cockpit.throttle = throttle


func _read_controls(delta: float) -> void:
	_follow_mouse(delta)
	var pitch := Input.get_axis(&"pitch_down", &"pitch_up")
	if Settings.invert_pitch:
		pitch = -pitch
	var yaw := Input.get_axis(&"yaw_right", &"yaw_left")
	turn = Vector3(clampf(_mouse_turn.x + pitch, -1.0, 1.0), clampf(_mouse_turn.y + yaw, -1.0, 1.0), Input.get_axis(&"roll_right", &"roll_left"))

	# The throttle catches at zero until the key is pressed again.
	var push := Input.get_axis(&"throttle_down", &"throttle_up")
	if push == 0.0:
		_stop_at_zero = false
	elif not _stop_at_zero:
		var next := clampf(throttle + push * THROTTLE_SPEED * delta, -1.0, 1.0)
		if throttle != 0.0 and signf(next) != signf(throttle):
			next = 0.0
			_stop_at_zero = true
		throttle = next
	braking = Input.is_action_pressed(&"full_stop")
	if braking:
		throttle = 0.0
	boosting = Input.is_action_pressed(&"boost")
	firing = Input.is_action_pressed(&"pilot_fire")


## Works out how hard to turn, and takes off how far the ship gets with that.
func _follow_mouse(delta: float) -> void:
	_since_step += delta
	if _since_step < STEP:
		return
	var fastest := ship.helm.turn_speed()
	if ship.helm.has_power():
		var most := Vector2(fastest.x, fastest.y) * _since_step
		var part := (_behind * (1.0 - exp(-FOLLOW * _since_step))).clamp(-most, most)
		_mouse_turn = part / most
		_behind -= part
		if _behind.length() < 0.0003:
			_behind = Vector2.ZERO
	else:
		_behind = Vector2.ZERO
		_mouse_turn = Vector2.ZERO
	_since_step = 0.0


func _place_camera(delta: float) -> void:
	var body := ship.shown()
	_lean = lerpf(_lean, turn.y * LEAN, 1.0 - exp(-3.5 * delta))
	if _outside:
		_chase_basis = _chase_basis.slerp(body.basis.orthonormalized(), 1.0 - exp(-6.0 * delta)).orthonormalized()
		camera.global_transform = Transform3D(_chase_basis, body.origin + _chase_basis * CHASE_POSITION)
	else:
		camera.global_transform = body * Transform3D(Basis(Vector3.BACK, _lean), Helm.EYES)


## The cockpit has dials for all of this, so the plain panel is only for the outside view.
func read_instruments() -> void:
	if not _outside:
		return
	%HelmPower.value = ship.power.level(Roles.PILOT) * 100.0
	for i in 2:
		var meter: Meter = [%PortHeat, %StarboardHeat][i]
		meter.value = ship.engines.heat[i]
		meter.override_text = "" if ship.engines.online[i] else "OUT"
