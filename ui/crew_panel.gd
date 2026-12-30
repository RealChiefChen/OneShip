class_name CrewPanel
extends ConsolePlate
## The plate along the top of every station, with a key for each of them that shows who is there and
## how much power it gets. The Pilot has one in the cockpit, see stations/pilot/crew_page.gd, and
## this one only in the view from outside.

const TAB := preload("res://ui/station_tab.tscn")


func _ready() -> void:
	super()
	for role in Roles.COUNT:
		var tab: StationTab = TAB.instantiate()
		tab.role = role
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		$Tabs.add_child(tab)
