class_name AtMost
extends Container
## Makes whatever is in it as large as `most`, or smaller if there is less room.

@export var most := Vector2(870, 580)
## Where it is, from 0 for the left or the top to 1 for the right or the bottom.
@export var side := Vector2(0.5, 0.5)


func _notification(what: int) -> void:
	if what == NOTIFICATION_SORT_CHILDREN:
		for child in _parts():
			var area := most.min(size).max(child.get_combined_minimum_size())
			fit_child_in_rect(child, Rect2((size - area) * side, area))


func _get_minimum_size() -> Vector2:
	var least := Vector2.ZERO
	for child in _parts():
		least = least.max(child.get_combined_minimum_size())
	return least


func _parts() -> Array[Control]:
	var found: Array[Control] = []
	for child in get_children():
		if child is Control and (child as Control).visible:
			found.append(child)
	return found
