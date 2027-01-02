class_name Walker
extends CharacterBody3D
## The player on foot in the space bar, who sees everything through these eyes.

## How fast one is on foot. See config.gd.
const WALK := Config.BAR_WALK
const RUN := Config.BAR_RUN
const HOP := Config.BAR_HOP
const GRAVITY := Config.BAR_GRAVITY
const EYES := 1.64
## How far the player looks around for every pixel that the mouse moves, in radians.
const TURN := 0.0022
const STEEPEST := 1.45
## Meters from one step to the next.
const STRIDE := 0.82

## Which way the player looks: around, and up.
var turn := Vector2.ZERO
var can_move := true
## Some drinks make people very light.
var weight := 1.0
var is_running := false

var _walked := 0.0
var _bob := 0.0
var _was_in_air := false

@onready var camera: Camera3D = $Camera


func _ready() -> void:
	floor_max_angle = deg_to_rad(62.0)  # enough for a small step


## Turns the head, by so many pixels of the mouse.
func look(by: Vector2) -> void:
	by *= TURN * Settings.mouse_sensitivity
	turn.x = wrapf(turn.x - by.x, -PI, PI)
	turn.y = clampf(turn.y - by.y * (-1.0 if Settings.invert_pitch else 1.0), -STEEPEST, STEEPEST)


## One frame of walking. This is not in the physics step, so that it is as smooth as the picture.
func move(delta: float) -> void:
	var wish := Vector2.ZERO
	is_running = false
	if can_move:
		wish = Input.get_vector(&"walk_left", &"walk_right", &"walk_forward", &"walk_back")
		is_running = Input.is_action_pressed(&"run")
		if Input.is_action_just_pressed(&"hop") and is_on_floor():
			velocity.y = HOP
	var way := Basis(Vector3.UP, turn.x) * Vector3(wish.x, 0.0, wish.y) * (RUN if is_running else WALK)
	var grip := 11.0 if is_on_floor() else 2.5
	var flat := Vector3(velocity.x, 0.0, velocity.z).lerp(way, 1.0 - exp(-grip * delta))
	velocity = Vector3(flat.x, velocity.y - GRAVITY * weight * delta, flat.z)
	var before := position
	move_and_slide()
	var went := Vector2(position.x - before.x, position.z - before.z).length()
	if is_on_floor():
		if _was_in_air:
			Sfx.play("step", -8.0, 0.8)
		_walked += went
		if _walked > STRIDE * (1.25 if is_running else 1.0):
			_walked = 0.0
			Sfx.play("step", -15.0 if not is_running else -11.0)
	_was_in_air = not is_on_floor() and velocity.y < -1.0
	_bob = lerpf(_bob, clampf(went / maxf(delta, 0.001) / RUN, 0.0, 1.0), 1.0 - exp(-8.0 * delta))
	_place_camera()


func _place_camera() -> void:
	var step := _walked / STRIDE * PI
	camera.position = Vector3(cos(step) * 0.018 * _bob, EYES - absf(sin(step)) * 0.045 * _bob, 0.0)
	camera.basis = Basis(Vector3.UP, turn.x) * Basis(Vector3.RIGHT, turn.y)


func speed() -> float:
	return Vector2(velocity.x, velocity.z).length()
