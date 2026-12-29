@tool
class_name ContactButton
extends ConsoleButton
## One line in the list of contacts: what it is, how far the scan has got or who
## has been told about it, and how far away it is.

## Id of the contact on this line, or 0 if the line is empty.
var id := 0

var _title := ""
var _symbol: int = SensorScope.UNKNOWN
var _ink := Color.WHITE
var _distance := ""
## Lights for the scan, 0 to 1. Below zero there are none.
var _progress := -1.0
var _tags: Array[String] = []


func show_nothing() -> void:
	id = 0
	disabled = true
	lit = false
	queue_redraw()


func show_contact(contact: Contact, selected: bool) -> void:
	var sensors := Game.current.ship.sensors
	var known := sensors.is_identified(contact)
	id = contact.id
	disabled = false
	lit = selected
	_title = sensors.label_of(contact)
	_symbol = SensorScope.symbol_of(contact)
	_ink = SensorScope.color_of(contact)
	_distance = "%d m" % roundi(contact.distance_to_ship()) if known or contact.kind != Contact.Kind.GATE else "Unknown"
	_progress = sensors.progress_of(contact) if not known and sensors.progress_of(contact) > 0.0 else -1.0
	_tags.clear()
	if sensors.fire_targets.has(contact.id):
		_tags.append("Gunner")
	if sensors.nav_targets.has(contact.id):
		_tags.append("Helm")
	queue_redraw()


func _draw() -> void:
	super()
	if id == 0:
		return
	var font := get_theme_default_font()
	var middle := size.y / 2.0 - 0.5
	SensorScope.draw_symbol(self, _symbol, Vector2(27, middle), _ink)
	draw_string(font, Vector2(42, middle + 5.0), _title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, _ink.lightened(0.25) if lit else _ink)
	draw_string(font, Vector2(0, middle + 5.0), _distance, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 13.0, 14, Color.WHITE if lit else Console.ENGRAVED)
	var right := size.x - 82.0
	if _progress >= 0.0:
		Console.leds(self, Rect2(right - 72.0, middle - 3.0, 72.0, 6.0), _progress, Console.GOOD)
	for tag in _tags:
		var wide := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 10.0
		var box := Rect2(right - wide, middle - 8.5, wide, 17.0)
		draw_rect(box, Color(0, 0, 0, 0.42))
		draw_rect(box, Color(_ink, 0.6), false, 1.0)
		draw_string(font, Vector2(box.position.x, middle + 4.0), tag, HORIZONTAL_ALIGNMENT_CENTER, wide, 12, _ink)
		right = box.position.x - 5.0
