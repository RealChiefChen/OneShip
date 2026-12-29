class_name Intercom
extends ShipSystem
## COMMS STATION, part 2: how the crew talks.
##
## Everyone can type to the crew, but the intercom runs on Comms' power: when
## Comms is starved, messages arrive full of static.

## A message arrived. The keys are: kind ("chat" or "notice"), from, role, text,
## private (only for whoever holds that role).
signal received(message: Dictionary)

const KEEP := 60
const MAX_LENGTH := 120

## Everything said so far, oldest first.
var history: Array[Dictionary] = []


## 1.0 is a clean line. Lower means more static. Clean at three pips or more.
func clarity() -> float:
	return clampf(remap(ship.power.level(Roles.COMMS), PowerGrid.EMERGENCY_LEVEL, 0.62, 0.45, 1.0), 0.0, 1.0)


# --------------------------------------------------------------- requests

## Anyone: says something to the whole crew.
func say(text: String) -> void:
	_say.rpc_id(1, text)


@rpc("any_peer", "call_local", "reliable")
func _say(text: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	text = text.strip_edges().strip_escapes().left(MAX_LENGTH)
	if Net.crew.has(id) and not text.is_empty():
		_post("chat", Net.name_of(id), Net.role_of(id), _with_static(text), false)


## Host only: a message from the ship's computer. `role` is who should care. If it
## is private, nobody else gets to see it.
func notice(text: String, role := Roles.NONE, private := false) -> void:
	_post("notice", "Computer", role, text, private)


# --------------------------------------------------------------- delivery

func _post(kind: String, from: String, role: int, text: String, private: bool) -> void:
	Game.current.broadcast(self, &"deliver", [{"kind": kind, "from": from, "role": role, "text": text, "private": private}])


@rpc("authority", "reliable")
func deliver(message: Dictionary) -> void:
	history.append(message)
	if history.size() > KEEP:
		history.pop_front()
	received.emit(message)


func _with_static(text: String) -> String:
	var clean := clarity()
	if clean >= 1.0:
		return text
	var noisy := ""
	for letter in text:
		noisy += letter if letter == " " or randf() < clean else "#%*~/:"[randi() % 6]
	return noisy
