shader_type spatial;
// Every shot that is flying. The fog hides the ones that are far away, like everything else.
render_mode unshaded, fog_disabled, depth_draw_never, shadows_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/fog.gdshaderinc"

// How much brighter than its color a shot is, so that it glows.
const float BRIGHTNESS = 2.2;

void fragment() {
	ALBEDO = to_albedo(COLOR.rgb) * BRIGHTNESS;
	ALPHA = COLOR.a * fog_clear(length(VERTEX));
}
