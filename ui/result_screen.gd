extends Control
## Shown when the ship is lost.


func _ready() -> void:
	%Lobby.pressed.connect(Net.return_to_lobby)
	%Leave.pressed.connect(func() -> void: Net.leave())


func open(game: Game) -> void:
	var mission := game.mission
	var lost := game.ship.damage_control.weakest()
	%Heading.text = "Ship lost"
	%Heading.add_theme_color_override(&"font_color", Color(1.0, 0.45, 0.38))
	%Story.text = "The kraken has eaten it. Never shoot at one, unless you have a plan for what happens next." if mission.eaten else "The %s gave way. Turn the damaged side away from the enemy and put the shields there while the Engineer works." % DamageControl.TARGETS[lost].to_lower()

	for child in %Stats.get_children():
		child.queue_free()
	var minutes := floori(mission.elapsed / 60.0)
	_add_stat("Jumps made", str(mission.jumps))
	_add_stat("Stations visited", str(mission.visits))
	_add_stat("Distance flown", "%.1f km" % (mission.distance / 1000.0))
	_add_stat("Ships destroyed", str(mission.kills))
	_add_stat("Damage repaired", "%d points" % roundi(game.ship.damage_control.repaired))
	_add_stat("Time", "%d:%02d" % [minutes, int(mission.elapsed) % 60])
	_add_stat("Jobs done", str(mission.jobs_done))
	if mission.job:
		_add_stat("Our job", mission.job_line())
	_add_stat("World seed", Net.world_seed)

	%Lobby.visible = Net.am_captain()
	%Waiting.visible = not Net.am_captain()
	show()


func _add_stat(title: String, value: String) -> void:
	var name_label := Label.new()
	name_label.text = title
	name_label.theme_type_variation = &"Caption"
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var value_label := Label.new()
	value_label.text = value
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	%Stats.add_child(name_label)
	%Stats.add_child(value_label)
