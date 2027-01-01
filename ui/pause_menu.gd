extends Control
## Opened with Esc during a mission.
##
## If you are playing alone on this computer, everything stops while it is open.
## With a crew the ship keeps flying. Game.request_pause() decides.

signal closed


func _ready() -> void:
	%Resume.pressed.connect(close)
	%Lobby.pressed.connect(Net.return_to_lobby)
	%Leave.pressed.connect(func() -> void: Net.leave())


func open() -> void:
	%Seed.text = "World seed: %s" % Net.world_seed
	var mission := Game.current.mission
	%Job.text = "Our job: %s" % (mission.job_line() if mission.job else "none" if mission.jobs_done else "none yet")
	%Lobby.visible = Net.am_captain()
	%Leave.text = "Close the ship and leave" if Net.my_id() == 1 else "Leave the game"
	show()
	%Resume.grab_focus()
	Game.current.request_pause(true)


func close() -> void:
	hide()
	Settings.save()
	Game.current.request_pause(false)
	closed.emit()


func show_frozen(on: bool) -> void:
	%Heading.text = "Paused" if on else "Menu"
	%Note.text = "Everything has stopped." if on else "The ship keeps flying while this is open."


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"pause"):
		close()
		get_viewport().set_input_as_handled()
