class_name CockpitPage
extends Control
## What one of the small screens in the cockpit shows. Each has a viewport of its own that
## turns it into a picture. That only happens when something in it is drawn again, because
## it is wasted work otherwise.

## Seconds until this page has to look at the ship again.
var _wait := 0.0


func _ready() -> void:
	watch(self)


## Makes a new picture whenever this part of the page is drawn.
func watch(part: CanvasItem) -> void:
	part.draw.connect(func() -> void: (get_viewport() as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE)


## Whether it is time to look at the ship again. That is as often as the settings say, but
## the rest of the cabin moves in every frame.
func is_due(delta: float) -> bool:
	_wait -= delta
	if _wait > 0.0:
		return false
	_wait = maxf(0.0, _wait + 1.0 / Settings.screen_rate) if Settings.screen_rate else 0.0
	return true
