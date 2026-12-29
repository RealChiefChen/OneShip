class_name CrewPanel
extends ConsolePlate
## The plate along the top of every station: who is where, what the crew should do
## next and what needs attention. The Pilot has no panel with an intercom, so there
## this one shows the messages as well.

const TAB := preload("res://ui/station_tab.tscn")
## The most warnings shown at once. Fewer if they do not fit.
const MAX_ALERTS := 5
const INTERVAL := 0.2

## Adds a display for the intercom's messages.
@export var show_messages := false
## How wide the button for each station is.
@export var tab_width := 112.0

var _timer := 0.0
var _alert_labels: Array[Label] = []


func _ready() -> void:
	super()
	%Intercom.visible = show_messages
	for role in Roles.COUNT:
		var tab: StationTab = TAB.instantiate()
		tab.role = role
		tab.custom_minimum_size.x = tab_width
		%Tabs.add_child(tab)
	for i in MAX_ALERTS:
		var chip := Label.new()
		chip.theme_type_variation = &"Caption"
		%Alerts.add_child(chip)
		_alert_labels.append(chip)
	%Alerts.move_child(%More, -1)


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = INTERVAL
		var objective := Game.current.mission.objective()
		%Objective.text = objective[1]
		%Objective.add_theme_color_override(&"font_color", Roles.color_of(objective[0]).lerp(Color.WHITE, 0.25))
		_update_alerts()


## Everything that needs attention, as [role that can fix it, text]. Worst first.
## Hull damage is only listed for the Engineer.
func _alerts() -> Array:
	var ship := Game.current.ship
	var found := []
	for side in 4:
		if Net.my_role() == Roles.ENGINEER and ship.damage_control.sections[side] < 35.0:
			found.append([Roles.ENGINEER, "%s critical" % DamageControl.TARGETS[side]])
	if ship.power.scrammed:
		found.append([Roles.POWER, "Reactor down"])
	for role in Roles.COUNT:
		if ship.power.is_tripped(role):
			found.append([Roles.POWER, "%s breaker tripped" % Roles.POWER_FEEDS[role]])
	for role in Roles.COUNT:
		if ship.power.is_off(role):
			found.append([Roles.POWER, "No cooling" if role == Roles.POWER else "%s switched off" % Roles.POWER_FEEDS[role]])
	for engine in 2:
		if not ship.engines.online[engine]:
			found.append([Roles.ENGINEER, "%s out" % Engines.NAMES[engine]])
	for contact in Game.current.hostiles():
		if contact.scene_key == "hostile_torpedo" and contact.distance_to_ship() < 700.0:
			found.append([Roles.GUNNER, "Torpedo inbound"])
			break
	for side in 4:
		if ship.shields.raised and ship.shields.charge[side] < 12.0:
			found.append([Roles.GUNNER, "%s shield down" % PlayerShip.FACING_NAMES[side]])
	for engine in 2:
		if ship.engines.online[engine] and ship.engines.heat[engine] > 85.0:
			found.append([Roles.ENGINEER, "%s hot" % Engines.NAMES[engine]])
	if not ship.power.scrammed and ship.power.heat > 80.0:
		found.append([Roles.POWER, "Reactor hot"])
	if not ship.power.scrammed and ship.power.coverage() < 0.99:
		found.append([Roles.POWER, "Brownout"])
	if ship.weapons.overheated:
		found.append([Roles.GUNNER, "Guns overheated"])
	return found


## Shows the worst ones that there is room for, and how many more there are.
func _update_alerts() -> void:
	var found := _alerts()
	var room: float = %Alerts.get_parent().size.x - 34.0
	var shown := 0
	for i in MAX_ALERTS:
		var chip := _alert_labels[i]
		chip.visible = i < found.size() and shown == i
		if not chip.visible:
			continue
		if chip.text != found[i][1]:
			_write_alert(chip, found[i][1], Roles.color_of(found[i][0]))
		room -= chip.get_combined_minimum_size().x + 6.0
		if room < 0.0:
			chip.visible = false
		else:
			shown += 1
	%More.visible = found.size() > shown
	%More.text = "+%d" % (found.size() - shown)


func _write_alert(chip: Label, text: String, tint: Color) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(tint.darkened(0.72), 0.94)
	box.border_width_left = 3
	box.border_color = tint
	box.content_margin_left = 9
	box.content_margin_right = 9
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	chip.text = text
	chip.add_theme_stylebox_override(&"normal", box)
	chip.add_theme_color_override(&"font_color", tint.lerp(Color.WHITE, 0.35))
