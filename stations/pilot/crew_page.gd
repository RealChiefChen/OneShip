extends CockpitPage
## The faces of the five keys on the panel over the Pilot's head: who is at each
## station, how much power it gets and which key moves you there. The model cuts
## this drawing into five, one piece for each key.

const PIPS_HEIGHT := 14.0

var _pips: Array[PipBar] = []


func _ready() -> void:
	super()
	var wide := size.x / Roles.COUNT
	for role in Roles.COUNT:
		var bar := PipBar.new()
		bar.color = Roles.COLORS[role]
		bar.gap = 5.0
		bar.position = Vector2(wide * role + 24.0, size.y - 20.0 - PIPS_HEIGHT)
		bar.size = Vector2(wide - 48.0, PIPS_HEIGHT)
		add_child(bar)
		watch(bar)
		_pips.append(bar)
	Net.crew_changed.connect(queue_redraw)


func _process(delta: float) -> void:
	if not is_due(delta):
		return
	var power := Game.current.ship.power
	for role in Roles.COUNT:
		_pips[role].filled = power.pips[role]
		_pips[role].tripped = power.is_tripped(role)
		_pips[role].starved = power.pips[role] * (1.0 - power.coverage())


func _draw() -> void:
	var font := get_theme_default_font()
	var wide := size.x / Roles.COUNT
	var ink := Ink.new()
	for role in Roles.COUNT:
		var tint := Roles.COLORS[role]
		var is_me := Net.holder_of(role) == Net.my_id()
		ink.rect(Rect2(wide * role, 0, wide, size.y), tint.darkened(0.62) if is_me else Color(0.012, 0.020, 0.028))
		if is_me:
			ink.frame(Rect2(wide * role + 5.0, 5.0, wide - 10.0, size.y - 10.0), tint, 5.0)
	ink.put_on(self)
	for role in Roles.COUNT:
		var tint := Roles.COLORS[role]
		var left := wide * role
		var holder := Net.holder_of(role)
		var is_me := holder == Net.my_id() and holder != 0
		draw_string(font, Vector2(left + 24, 54), Roles.NAMES[role], HORIZONTAL_ALIGNMENT_LEFT, -1, 41, tint.lightened(0.45) if is_me else tint)
		draw_string(font, Vector2(left, 52), "F%d" % (role + 1), HORIZONTAL_ALIGNMENT_RIGHT, wide - 22.0, 28, Color(0.72, 0.79, 0.86))
		var who := "You" if is_me else Net.name_of(holder) if holder else "Empty"
		draw_string(font, Vector2(left + 24, 98), who, HORIZONTAL_ALIGNMENT_LEFT, wide - 48.0, 36, Color(0.93, 0.97, 1.0, 1.0 if holder else 0.5))
