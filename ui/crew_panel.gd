class_name CrewPanel
extends ConsolePlate
## The plate along the top of every station but the Pilot's, with a button for each station that
## shows who is there and how much power it gets. The Pilot
## has a panel in the cockpit instead. See stations/pilot/crew_page.gd.

const TAB := preload("res://ui/station_tab.tscn")


func _ready() -> void:
	super()
	for role in Roles.COUNT:
		var tab: StationTab = TAB.instantiate()
		tab.role = role
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		$Tabs.add_child(tab)
