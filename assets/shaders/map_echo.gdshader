shader_type spatial;
// The echo of something huge on a map of space, before anybody knows what it is: a blur.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://assets/shaders/color.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.80, 0.86, 0.92);
uniform float reach = 1.0;

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float inside = 1.0 - smoothstep(reach * 0.93, reach, length(place));
	float flicker = 0.9 + 0.1 * sin(TIME * 5.0 + place.x * 30.0);
	// The light is in the color and not in ALPHA, or some renderers would add more of it than others.
	ALBEDO = to_albedo(from_picker(tint) * pow(facing, 1.6) * 0.26 * inside * flicker);
}
