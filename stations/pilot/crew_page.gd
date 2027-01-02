extends CockpitPage
## The faces of the five keys on the panel over the Pilot's head: who is at each
## station, how much power it gets and which key moves you there. The model cuts
## this drawing into five, one piece for each key.
##
## They light up like those of the other stations when somebody wants to switch, see StationTab. The keys
## are so small that what V does takes the place of the power in the meantime.

const PIPS_HEIGHT := 14.0

var _pips: Array[PipBar] = []

@onready var _hud := Game.current.hud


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
		_pips[role].visible = _hud.switch_label(role).is_empty()
	if Net.asked_by() != 0 or Net.asked_for() != Roles.NONE:
		queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	var wide := size.x / Roles.COUNT
	var ink := Ink.new()
	# The station of whoever wants to switch with us, and the one that we have asked for.
	var asks := Net.role_of(Net.asked_by())
	var wanted := Net.asked_for()
	for role in Roles.COUNT:
		var tint := Roles.COLORS[role]
		var is_me := Net.holder_of(role) == Net.my_id()
		var key := Rect2(wide * role, 0, wide, size.y)
		ink.rect(key, tint.darkened(0.62) if is_me else Color(0.012, 0.020, 0.028))
		if is_me:
			ink.frame(Rect2(wide * role + 5.0, 5.0, wide - 10.0, size.y - 10.0), tint, 5.0)
		elif role == asks:
			ink.rect(key, Color(tint, Console.pulse()))
		elif role == wanted:
			ink.rect(key, Color(tint, StationTab.DIM))
			ink.rect(Rect2(key.position, Vector2(wide * _hud.force_share(), size.y)), Color(tint, StationTab.FILLED))
	ink.put_on(self)
	for role in Roles.COUNT:
		var tint := Roles.COLORS[role]
		var left := wide * role
		var holder := Net.holder_of(role)
		var is_me := holder == Net.my_id() and holder != 0
		var is_bright := role == asks  # with dark letters
		draw_string(font, Vector2(left + 24, 54), Roles.NAMES[role], HORIZONTAL_ALIGNMENT_LEFT, -1, 41, Console.GLASS if is_bright else tint.lightened(0.45) if is_me or role == wanted else tint)
		draw_string(font, Vector2(left, 52), "F%d" % (role + 1), HORIZONTAL_ALIGNMENT_RIGHT, wide - 22.0, 28, Console.GLASS if is_bright else Color(0.72, 0.79, 0.86))
		var who := "You" if is_me else Net.name_of(holder) if holder else "Empty"
		draw_string(font, Vector2(left + 24, 98), who, HORIZONTAL_ALIGNMENT_LEFT, wide - 48.0, 36, Console.GLASS if is_bright else Color(0.93, 0.97, 1.0, 1.0 if holder else 0.5))
		draw_string(font, Vector2(left, 138), _hud.switch_label(role), HORIZONTAL_ALIGNMENT_CENTER, wide, 30, Console.GLASS if is_bright else Console.BRIGHT)
