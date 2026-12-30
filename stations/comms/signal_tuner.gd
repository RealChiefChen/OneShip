class_name SignalTuner
extends Control
## The screen of the receiver. The gray wave is the contact's signal and the green
## one is our receiver. Match them to scan. The signal drifts, so keep adjusting:
## drag sideways here, turn the knob, or use the wheel or the tuning keys.

const FEWEST_WAVES := 3.0
const MOST_WAVES := 13.0
const SIGNAL := Color(0.82, 0.88, 0.94, 0.75)
const RECEIVER := Color(0.45, 1.0, 0.65)

## Our receiver, 0 to 1.
var dial := 0.5
## False when there is nothing to scan; `message` says why.
var enabled := false:
	set(new_enabled):
		if new_enabled != enabled:
			enabled = new_enabled
			queue_redraw()
var message := "":
	set(new_message):
		if new_message != message:
			message = new_message
			queue_redraw()

var _shown_signal := 0.5


func _gui_input(event: InputEvent) -> void:
	if enabled and event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		turn(event.relative.x / size.x * 0.9)


func turn(amount: float) -> void:
	dial = clampf(dial + amount, 0.0, 1.0)


func _process(delta: float) -> void:
	var sensors := Game.current.ship.sensors
	_shown_signal = lerpf(_shown_signal, sensors.signal_position, 1.0 - exp(-10.0 * delta))
	if enabled:
		queue_redraw()


func _draw() -> void:
	for i in range(1, 8):
		draw_line(Vector2(size.x * i / 8.0, 0), Vector2(size.x * i / 8.0, size.y), Color(RECEIVER, 0.07), 1.0)
	draw_line(Vector2(0, size.y / 2.0), Vector2(size.x, size.y / 2.0), Color(RECEIVER, 0.16), 1.0)
	if not enabled:
		draw_string(get_theme_default_font(), Vector2(0, size.y / 2.0 + 5.0), message, HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, Console.FAINT)
		return
	var quality := Game.current.ship.sensors.match_quality(dial)
	_draw_wave(_shown_signal, SIGNAL, 1.5, 2.2 * (1.0 - quality))
	_draw_wave(dial, RECEIVER, 2.0, 0.0)


func _draw_wave(at: float, tint: Color, width: float, roughness: float) -> void:
	var points := PackedVector2Array()
	var waves := lerpf(FEWEST_WAVES, MOST_WAVES, at)
	var tall := minf(size.y * 0.36, 48.0)
	# Both waves are pinned at the left edge, so any mismatch opens up to the right.
	var slide := Time.get_ticks_msec() * 0.004
	var steps := int(size.x / 3.0)
	for i in steps + 1:
		var along := float(i) / steps
		var height := sin(along * waves * TAU - slide) * tall * (0.55 + 0.45 * sin(along * PI))
		points.append(Vector2(along * size.x, size.y / 2.0 + height + randf_range(-1.0, 1.0) * roughness))
	draw_polyline(points, tint, width, true)
