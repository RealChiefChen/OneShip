extends Station
## The Pilot's screen: the cockpit, with a virtual stick moved by the mouse.
##
## The stick stays where the mouse leaves it, and the ship keeps turning until
## the stick is back in the middle.

const THROTTLE_SPEED := 0.75
## How far the stick moves for each pixel of mouse movement.
const STICK_SPEED := 0.0022
## The part around the middle where the stick does nothing.
const DEAD_ZONE := 0.07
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

## Where the mouse has pushed the stick. x is right, y is down, each -1 to 1.
var stick := Vector2.ZERO
## The same with the arrow keys added, for the head-up display.
var hand := Vector2.ZERO
var throttle := 0.0
## What is being sent to the ship: pitch up, yaw to port, roll to port.
var turn := Vector3.ZERO
var boosting := false
var braking := false
var firing := false

var _controls := ControlSender.new()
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
	return [["Mouse / Arrows", "Steer"], ["X", "Center the stick"], ["W S", "Throttle"], ["A D", "Roll"], ["Left click", "Mini gun"], ["Shift", "Boost"], ["Space", "Brake"], ["C", "Outside view"]]


func _unhandled_input(event: InputEvent) -> void:
	if not is_active():
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		stick += event.screen_relative * STICK_SPEED * Settings.mouse_sensitivity
		stick = stick.limit_length(1.0)
	elif event.is_action_pressed(&"center_stick"):
		stick = Vector2.ZERO
	elif event.is_action_pressed(&"camera_toggle"):
		_show_outside(not _outside)


func update(delta: float, active: bool) -> void:
	if active:
		_read_controls(delta)
	else:
		turn = Vector3.ZERO
		stick = Vector2.ZERO
		hand = Vector2.ZERO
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
	# Gentle near the middle, for fine corrections.
	var push_out := clampf((stick.length() - DEAD_ZONE) / (1.0 - DEAD_ZONE), 0.0, 1.0)
	var eased := stick.normalized() * pow(push_out, 1.35)
	var arrows := Vector2(Input.get_axis(&"yaw_left", &"yaw_right"), Input.get_axis(&"pitch_up", &"pitch_down"))
	hand = (stick + arrows).limit_length(1.0)
	var pitch := -eased.y - arrows.y
	var yaw := -eased.x - arrows.x
	if Settings.invert_pitch:
		pitch = -pitch
	turn = Vector3(clampf(pitch, -1.0, 1.0), clampf(yaw, -1.0, 1.0), Input.get_axis(&"roll_right", &"roll_left"))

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
