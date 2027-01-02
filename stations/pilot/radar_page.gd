extends CockpitPage
## The left-hand screen in the cockpit: a ball with everything around the ship. See RadarMap.

const INK := RadarMap.INK

var _map := RadarMap.new()
var _words: Layer


func _ready() -> void:
	super()
	add_child(_map)
	_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_words = Layer.new()
	_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_words.draw.connect(_draw_words)
	add_child(_words)
	_words.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	watch(_words)


func _process(delta: float) -> void:
	if is_due(delta) and Game.current:
		_map.draw_once()
		_words.queue_redraw()


func _draw_words() -> void:
	var ship := Game.current.ship if Game.current else null
	if ship == null:
		return
	var font := get_theme_default_font()
	_words.draw_string(font, Vector2(12, 30), "RADAR", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, INK)
	_words.draw_string(font, Vector2(0, 30), "%s KM" % String.num(RadarMap.REACH / 1000.0, 1).trim_suffix(".0"), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 12, 24, INK)
	if not ship.sensors.has_power():
		_words.draw_string(font, Vector2(0, size.y / 2.0 + 76.0), "NO SENSORS", HORIZONTAL_ALIGNMENT_CENTER, size.x, 28, RadarMap.HOSTILE)
	elif _map.hostiles > 0:
		_words.draw_string(font, Vector2(12, size.y - 12), "%d HOSTILE" % _map.hostiles, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, RadarMap.HOSTILE)
	_words.draw_string(font, Vector2(0, size.y - 12), "%03d°" % posmod(roundi(rad_to_deg(-ship.global_rotation.y)), 360), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 12, 24, INK)
