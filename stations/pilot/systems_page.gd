extends Control
## The right-hand screen in the cockpit: the ship from above with its hull and
## shields, the heat of both engines, and how much power every role gets.

const INK := Color(0.36, 0.95, 0.55)
const LABELS: Array[String] = ["PLT", "GUN", "ENG", "COM", "PWR"]


func _ready() -> void:
	var diagram := ShipDiagram.new()
	diagram.position = Vector2(82, 34)
	diagram.size = Vector2(220, 210)
	diagram.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(diagram)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.004, 0.014, 0.012))
	var game := Game.current
	if game == null:
		return
	var ship := game.ship
	var font := get_theme_default_font()
	draw_string(font, Vector2(12, 30), "SYSTEMS", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, INK)
	var hull := ship.damage_control.sections[ship.damage_control.weakest()]
	draw_string(font, Vector2(0, 30), "HULL %d" % ceili(hull), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 12, 24, ShipDiagram.health_color(hull))

	for engine in 2:
		var heat := ship.engines.heat[engine]
		var out := ship.engines.online[engine] == 0
		var tint := Console.DANGER if out or heat > 80.0 else INK
		var bar := Rect2(24.0 if engine == 0 else size.x - 50.0, 52, 26, 150)
		draw_rect(bar, Color(tint, 0.45), false, 2.0)
		var filled := bar.size.y * heat / 100.0
		draw_rect(Rect2(bar.position.x + 4, bar.end.y - filled, 18, filled), Color(tint, 0.85))
		draw_line(Vector2(bar.position.x - 5, bar.end.y - 120), Vector2(bar.end.x + 5, bar.end.y - 120), Console.WARNING, 2.0)
		draw_string(font, Vector2(bar.position.x - 20, bar.end.y + 26), "OUT" if out else str(roundi(heat)), HORIZONTAL_ALIGNMENT_CENTER, 66, 22, tint)

	# Power, one row of bars for each role.
	var step := (size.x - 24.0) / 5.0
	for role in Roles.COUNT:
		var left := 12.0 + step * role
		var tint := Roles.COLORS[role] if not ship.power.is_tripped(role) else Color(0.55, 0.60, 0.66)
		draw_string(font, Vector2(left, size.y - 50), LABELS[role], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, tint)
		for i in PowerGrid.MAX_PIPS:
			draw_rect(Rect2(left + i * (step - 10.0) / 8.0, size.y - 40, (step - 10.0) / 8.0 - 2.0, 22), Color(tint, 1.0 if i < ship.power.pips[role] else 0.18))
