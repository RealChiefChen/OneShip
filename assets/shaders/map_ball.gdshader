shader_type spatial;
// The ball around a map of space, or an ion storm on one: like a soap bubble, it can only be seen well
// at its rim.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://assets/shaders/color.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.45, 0.89, 0.62);
// How bright it is at the rim and in the middle.
uniform vec2 strength = vec2(0.30, 0.02);

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	// The light is in the color and not in ALPHA, or some renderers would add more of it than others.
	ALBEDO = to_albedo(from_picker(tint) * mix(strength.y, strength.x, pow(1.0 - facing, 3.0)));
}
