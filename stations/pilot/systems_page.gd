extends CockpitPage
## The right-hand screen in the cockpit: the ship from above with its
## shields, the heat of both engines, and how much power every role gets.

const INK := Color(0.36, 0.95, 0.55)
const LABELS: Array[String] = ["PLT", "GUN", "ENG", "COM", "PWR"]


var _shown: Array = []
var _ink := Ink.new()


func _ready() -> void:
	super()
	var diagram := ShipDiagram.new()
	diagram.position = Vector2(82, 34)
	diagram.size = Vector2(220, 210)
	diagram.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(diagram)
	watch(diagram)


## Draws everything again, but only when something on this screen has changed.
func _process(delta: float) -> void:
	if not is_due(delta):
		return
	var ship := Game.current.ship
	var state: Array = [ship.power.pips.duplicate()]
	for engine in 2:
		state.append(ship.engines.online[engine])
		state.append(snappedf(ship.engines.heat[engine], 0.5))
	for role in Roles.COUNT:
		state.append(ship.power.is_tripped(role))
	if state != _shown:
		_shown = state
		queue_redraw()


func _draw() -> void:
	var game := Game.current
	if game == null:
		return
	var ship := game.ship
	var font := get_theme_default_font()
	var step := (size.x - 24.0) / 5.0
	_ink.clear()
	_ink.rect(Rect2(Vector2.ZERO, size), Color(0.004, 0.014, 0.012))
	for engine in 2:
		var tint := _tint_of(ship.engines, engine)
		var bar := _bar(engine)
		var filled := bar.size.y * ship.engines.heat[engine] / 100.0
		_ink.frame(bar, Color(tint, 0.45), 2.0)
		_ink.rect(Rect2(bar.position.x + 4, bar.end.y - filled, 18, filled), Color(tint, 0.85))
		_ink.bar(Vector2(bar.position.x - 5, bar.end.y - 120), Vector2(bar.end.x + 5, bar.end.y - 120), Console.WARNING, 2.0)
	# Power, one row of bars for each role.
	for role in Roles.COUNT:
		var tint := Roles.COLORS[role] if not ship.power.is_tripped(role) else Color(0.55, 0.60, 0.66)
		for i in PowerGrid.MAX_PIPS:
			_ink.rect(Rect2(12.0 + step * role + i * (step - 10.0) / 8.0, size.y - 40, (step - 10.0) / 8.0 - 2.0, 22), Color(tint, 1.0 if i < ship.power.pips[role] else 0.18))
	_ink.put_on(self)

	draw_string(font, Vector2(12, 30), "SYSTEMS", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, INK)
	for engine in 2:
		var bar := _bar(engine)
		var text := str(roundi(ship.engines.heat[engine])) if ship.engines.online[engine] else "OUT"
		draw_string(font, Vector2(bar.position.x - 20, bar.end.y + 26), text, HORIZONTAL_ALIGNMENT_CENTER, 66, 22, _tint_of(ship.engines, engine))
	for role in Roles.COUNT:
		var tint := Roles.COLORS[role] if not ship.power.is_tripped(role) else Color(0.55, 0.60, 0.66)
		draw_string(font, Vector2(12.0 + step * role, size.y - 50), LABELS[role], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, tint)


func _bar(engine: int) -> Rect2:
	return Rect2(24.0 if engine == 0 else size.x - 50.0, 52, 26, 150)


func _tint_of(engines: Engines, engine: int) -> Color:
	return Console.DANGER if engines.online[engine] == 0 or engines.heat[engine] > 80.0 else INK
