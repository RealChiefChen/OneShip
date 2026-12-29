@tool
class_name ContactButton
extends ConsoleButton
## One line in the list of contacts: what it is, how far the scan has got or who
## has been told about it, and how far away it is.

## Id of the contact on this line, or 0 if the line is empty.
var id := 0

var _title := ""
var _symbol: int = SensorScope.UNKNOWN
var _color := Color.WHITE
var _distance := ""
## Lights for the scan, 0 to 1. Below zero there are none.
var _progress := -1.0
var _tags: Array[String] = []
var _shown: Array = []
var _marks := Ink.new()


func show_nothing() -> void:
	id = 0
	disabled = true
	lit = false
	_redraw_if_new()


func show_contact(contact: Contact, selected: bool) -> void:
	var sensors := Game.current.ship.sensors
	var known := sensors.is_identified(contact)
	id = contact.id
	disabled = false
	lit = selected
	_title = sensors.label_of(contact)
	_symbol = SensorScope.symbol_of(contact)
	_color = SensorScope.color_of(contact)
	_distance = Console.meters(contact.distance_to_ship()) if known or not contact.is_beacon() else "Unknown"
	_progress = sensors.progress_of(contact) if not known and sensors.progress_of(contact) > 0.0 else -1.0
	_tags.clear()
	if sensors.fire_targets.has(contact.id):
		_tags.append("Gunner")
	if sensors.nav_targets.has(contact.id):
		_tags.append("Helm")
	_redraw_if_new()


func _redraw_if_new() -> void:
	var state := [id, _title, _symbol, _color, _distance, snappedf(_progress, 0.01), _tags.duplicate()]
	if state != _shown:
		_shown = state
		queue_redraw()


func _draw() -> void:
	super()
	if id == 0:
		return
	var font := get_theme_default_font()
	var middle := size.y / 2.0 - 0.5
	var right := size.x - 82.0
	var boxes: Array[Rect2] = []
	_marks.clear()
	if _progress >= 0.0:
		Console.leds(_marks, Rect2(right - 72.0, middle - 3.0, 72.0, 6.0), _progress, Console.GOOD)
	for tag in _tags:
		var wide := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 10.0
		boxes.append(Rect2(right - wide, middle - 8.5, wide, 17.0))
		_marks.rect(boxes[-1], Color(0, 0, 0, 0.42))
		_marks.frame(boxes[-1], Color(_color, 0.6))
		right -= wide + 5.0
	_marks.put_on(self)
	SensorScope.draw_symbol(self, _symbol, Vector2(27, middle), _color)
	draw_string(font, Vector2(42, middle + 5.0), _title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, _color.lightened(0.25) if lit else _color)
	draw_string(font, Vector2(0, middle + 5.0), _distance, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 13.0, 14, Color.WHITE if lit else Console.ENGRAVED)
	for i in _tags.size():
		draw_string(font, Vector2(boxes[i].position.x, middle + 4.0), _tags[i], HORIZONTAL_ALIGNMENT_CENTER, boxes[i].size.x, 12, _color)
