class_name SyncedNode
extends Node
## A node whose state is copied from the host to everyone else.
##
## List the properties to copy in synced(). The host sends them about ten times
## a second if they have changed, so screens can simply read them. To share something
## new, add a variable and put its name in the list. See SharedState.


func synced() -> Array[StringName]:
	return []


## Those of them that this player's own screen knows better than the host. What the host
## sends for them is ignored.
func known_here() -> Array[StringName]:
	return []
