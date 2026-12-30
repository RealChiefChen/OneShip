class_name ControlSender
extends RefCounted
## Decides when the controls that a player is holding have to be sent to the host.
##
## That is as soon as something has changed, then twice more in case it gets lost on the
## way, and after that only now and then, so that the host can tell that we are still
## there. See ShipSystem.SILENCE.

const REPEATS := 2
## How often to send something that has not changed, in seconds.
const REMINDER := 0.2

## Never more often than this, in seconds.
var _interval: float
var _sent: Array = []
var _left := 0
var _since := 1000.0


func _init(interval := 1.0 / 30.0) -> void:
	_interval = interval


## `controls` is everything that would be sent.
func is_due(controls: Array, delta: float) -> bool:
	_since += delta
	if _since < _interval:
		return false
	if controls != _sent:
		_sent = controls
		_left = REPEATS
	elif _left > 0:
		_left -= 1
	elif _since < REMINDER:
		return false
	_since = 0.0
	return true
