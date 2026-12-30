class_name ShipSystem
extends SyncedNode
## Base class for everything the crew operates.
##
## How a button press reaches the ship:
##   1. A station screen calls a public method here, such as power.add_pip().
##   2. That method sends an RPC to the host.
##   3. The host checks that the sender really holds that station, then acts.
##   4. The new values travel back to everyone through synced().

## Controls are let go if a player's messages stop arriving for this long, so a
## frozen computer cannot keep the ship turning or the guns firing. See ControlSender.
const SILENCE := 1.0

@onready var ship: PlayerShip = get_parent()


## Host only, every physics tick.
func simulate(_delta: float) -> void:
	pass


## Host only: whoever held this station has left it.
func on_vacated(_role: int) -> void:
	pass


## Host only: the ship has jumped and arrived somewhere new.
func on_arrival() -> void:
	pass


## Host only: a space station has the ship. It repairs everything and nothing has to cool
## down or load any more.
func on_docked() -> void:
	pass


## True if the RPC being handled came from the player who holds this station, and
## the station is not switched off.
func from_station(role: int) -> bool:
	return Net.role_of(multiplayer.get_remote_sender_id()) == role and (role == Roles.POWER or not ship.power.is_off(role))


## Host only: sends the new state out at once instead of at the next update, so
## that buttons feel immediate.
func changed() -> void:
	Game.current.systems_changed = true
