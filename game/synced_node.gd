class_name SyncedNode
extends Node
## A node whose state is copied from the host to everyone else.
##
## List the properties to copy in synced(). The host sends them about ten times
## a second, so screens can simply read them. To share something new, add a
## variable and put its name in the list.


func synced() -> Array[StringName]:
	return []


## Host: the current value of each synced property.
func capture() -> Array:
	var values := []
	for property in synced():
		values.append(get(property))
	return values


## Everyone else: stores the values captured by the host.
func apply(values: Array) -> void:
	var properties := synced()
	for i in mini(properties.size(), values.size()):
		set(properties[i], values[i])
