class_name WeldBar
extends Control
## The Engineer's timing game. A marker sweeps back and forth; press the key
## while it is over the lit zone to weld, or over the bright middle for a
## perfect weld. Each weld in a row makes the marker faster, and a faster torch
## repairs more. A miss jams the torch for a moment and slows it down again.

signal welded(perfect: bool)
signal missed

## How fast the marker is, how wide the zones are, and how long the torch rests. See config.gd.
const SWEEP_TIME := maxf(Config.WELD_SWEEP_TIME, 0.001)
const ZONE := Config.WELD_ZONE
const PERFECT := Config.WELD_ZONE_PERFECT
const PAUSE_AFTER_HIT := Config.WELD_PAUSE
const PAUSE_AFTER_MISS := Config.WELD_PAUSE_MISSED
const HOT := Color(1.0, 0.95, 0.78)
## The speed at which the torch glows its brightest.
const HOTTEST_AT := 3.0

var enabled := true:
	set(new_enabled):
		if new_enabled != enabled:
			enabled = new_enabled
			queue_redraw()
## How fast the marker moves: 1 is normal. Follows DamageControl.torch.
var speed := 1.0

var _time := 0.0
var _marker := 0.0
var _zone_start := 0.4
var _pause := 0.0
var _result := ""
var _result_color := Color.WHITE


func _ready() -> void:
	_move_zone()


func strike() -> void:
	if _pause > 0.0 or not enabled:
		return
	var offset := absf(_marker - (_zone_start + ZONE / 2.0))
	if offset <= PERFECT / 2.0:
		_finish("Perfect weld", Color(1.0, 0.93, 0.62), PAUSE_AFTER_HIT / speed)
		welded.emit(true)
	elif offset <= ZONE / 2.0:
		_finish("Good weld", Color(1.0, 0.74, 0.32), PAUSE_AFTER_HIT / speed)
		welded.emit(false)
	else:
		_finish("Missed: torch jammed and back to normal speed" if speed > 1.0 else "Missed: torch jammed", Color(1.0, 0.36, 0.28), PAUSE_AFTER_MISS)
		missed.emit()


## Adds something to the message about the last weld, such as "+6%".
func add_note(text: String) -> void:
	_result += "  " + text


func _process(delta: float) -> void:
	if _pause > 0.0:
		_pause -= delta
		if _pause <= 0.0:
			_result = ""
			_move_zone()
		queue_redraw()
	elif enabled:
		_time += delta * speed / SWEEP_TIME
		_marker = pingpong(_time, 1.0)
		queue_redraw()


func _finish(text: String, tint: Color, pause: float) -> void:
	_result = text
	_result_color = tint
	_pause = pause


func _move_zone() -> void:
	_zone_start = randf_range(0.12, 0.88 - ZONE)


func _draw() -> void:
	var font := get_theme_default_font()
	var bar := Rect2(0, 26, size.x, 22)
	# The torch glows whiter the faster it gets.
	var heat := clampf((speed - 1.0) / (HOTTEST_AT - 1.0), 0.0, 1.0)
	var tint := Roles.COLORS[Roles.ENGINEER].lerp(HOT, heat * 0.8) if enabled else Color(0.5, 0.56, 0.62)
	var text := _result if not _result.is_empty() else "Press Space in the lit zone to weld" if enabled else "Nothing to repair here"
	draw_string(font, Vector2(0, 16), text, HORIZONTAL_ALIGNMENT_LEFT, size.x - 90.0, 15, _result_color if not _result.is_empty() else Color(0.84, 0.90, 0.95))
	draw_string(font, Vector2(0, 16), "Speed x%s" % String.num(speed, 2), HORIZONTAL_ALIGNMENT_RIGHT, size.x, 15, tint.lightened(0.2) if speed > 1.0 else Color(0.60, 0.69, 0.78))
	draw_rect(bar, Color(tint, 0.12))
	draw_rect(bar, Color(tint, 0.45), false, 1.0)
	if not enabled:
		return
	draw_rect(Rect2(size.x * _zone_start, 26, size.x * ZONE, 22), Color(tint, 0.42))
	draw_rect(Rect2(size.x * (_zone_start + (ZONE - PERFECT) / 2.0), 26, size.x * PERFECT, 22), Color(1.0, 0.93, 0.62, 0.95))
	var x := size.x * _marker
	# A tail behind the marker, longer when it is fast.
	if _pause <= 0.0:
		var back := -1.0 if fposmod(_time, 2.0) < 1.0 else 1.0
		var tail := size.x * 0.045 * speed
		var end := clampf(x + back * tail, 0.0, size.x)
		draw_polygon(PackedVector2Array([Vector2(x, 28), Vector2(x, 46), Vector2(end, 46), Vector2(end, 28)]), PackedColorArray([Color(HOT, 0.55), Color(HOT, 0.55), Color(HOT, 0.0), Color(HOT, 0.0)]))
	draw_rect(Rect2(x - 2.0, 20, 4, 34), Color.WHITE)
