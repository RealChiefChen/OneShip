class_name FrameCounter
extends CanvasLayer
## The frame rate in the corner of the window, for those who switch it on in the settings.

## Seconds between two numbers.
const INTERVAL := 0.5

var _label := Label.new()
var _frames := 0
var _slowest := 0
var _last := Time.get_ticks_usec()
var _since := _last


func _init() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_label.theme = preload("res://ui/theme.tres")
	_label.theme_type_variation = &"FrameCounter"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 6)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	_slowest = maxi(_slowest, now - _last)
	_last = now
	_frames += 1
	if now - _since >= INTERVAL * 1000000.0:
		_label.text = "%d FPS   %.1f ms" % [roundi(_frames * 1000000.0 / (now - _since)), _slowest / 1000.0]
		_since = now
		_frames = 0
		_slowest = 0
